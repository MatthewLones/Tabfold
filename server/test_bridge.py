"""Exercise both MCP transports against a temporary loopback ledger."""
import asyncio
from contextlib import asynccontextmanager
import os
from pathlib import Path
import secrets
import socket
import sys
import tempfile
import unittest
import uuid
from unittest.mock import patch

import httpx
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client
from mcp.client.streamable_http import streamable_http_client
import uvicorn

import api
import service


def auth(value):
    return {"Authorization": "Bearer " + value}


@asynccontextmanager
async def remote_session(address, token):
    async with httpx.AsyncClient(headers=auth(token)) as client:
        async with streamable_http_client(address + "/mcp", http_client=client) as (reader, writer, _):
            async with ClientSession(reader, writer) as session:
                await session.initialize()
                yield session


class BridgeTest(unittest.IsolatedAsyncioTestCase):
    async def test_round_trip(self):
        with tempfile.TemporaryDirectory() as tmp, socket.socket() as sock:
            setup = secrets.token_urlsafe(32)
            sock.bind(("127.0.0.1", 0))
            address = "http://127.0.0.1:" + str(sock.getsockname()[1])
            config = uvicorn.Config(service.app, log_level="error", lifespan="on", ws="none")
            server = uvicorn.Server(config)
            with patch.object(api, "DB", tmp + "/test.sqlite"), patch.dict(os.environ, TABFOLD_SETUP=setup):
                task = asyncio.create_task(server.serve(sockets=[sock]))
                try:
                    async with asyncio.timeout(25):
                        while not server.started:
                            await asyncio.sleep(.05)
                        await self.exercise(address, setup)
                finally:
                    server.should_exit = True
                    await task

    async def exercise(self, address, setup):
        async with httpx.AsyncClient(base_url=address) as client:
            data = dict(id=str(uuid.uuid4()), name="Porto", currency="EUR", people=["A","B","C"], me="A")
            owner = (await client.post("/groups", headers=auth(setup), json=data)).json()["token"]
            key = (await client.post("/keys", headers=auth(owner), json=dict(person="A", agent=True))).json()["token"]
            params = StdioServerParameters(command=sys.executable,
                args=[str(Path(__file__).with_name("bridge.py"))], env={"TABFOLD_CODE":address + "#" + key})
            async with stdio_client(params) as streams, ClientSession(*streams) as session:
                await session.initialize()
                self.assertEqual({t.name for t in (await session.list_tools()).tools},
                                 {"history","balances","add_expense"})
                args = dict(title="Museum", amount_cents=2500, currency="EUR", request_id=str(uuid.uuid4()),
                            occurred_at="2026-01-22T15:00:00Z")
                for _ in range(2):
                    result = await session.call_tool("add_expense", args)
                    self.assertFalse(result.isError, result)
                balance = await session.call_tool("balances", {})
                self.assertEqual(balance.structuredContent["cents"], {"A":1666,"B":-833,"C":-833})
                history = await session.call_tool("history", {})
                self.assertEqual(len(history.structuredContent["entries"]), 1)
                book = (await client.get("/group", headers=auth(owner))).json()
                self.assertEqual(book["entries"], history.structuredContent["entries"])
                self.assertTrue(book["entries"][0]["agent"])
                self.assertEqual((await client.post("/mcp")).status_code, 401)
                self.assertEqual((await client.post("/mcp", headers=auth(owner))).status_code, 403)
                invite = await client.post("/keys", headers=auth(owner), json=dict(person="B", agent=False))
                other = await client.post("/keys", headers=auth(invite.json()["token"]),
                                          json=dict(person="B", agent=True))
                await self.exercise_remote(address, key, other.json()["token"], args, balance, book)
                await client.post("/keys", headers=auth(owner), json=dict(person="A", agent=True, revoke=True))
                self.assertEqual((await client.post("/mcp", headers=auth(key))).status_code, 401)
                self.assertTrue((await session.call_tool("history", {})).isError)

    async def exercise_remote(self, address, key, other_key, args, balance, book):
        async with remote_session(address, key) as remote, remote_session(address, other_key) as other:
            # Concurrent sessions must stay scoped to their own member.
            first, second = await asyncio.gather(remote.call_tool("balances", {}),
                                                 other.call_tool("balances", {}))
            self.assertEqual(first.structuredContent, balance.structuredContent)
            self.assertEqual(first.structuredContent["me"], "A")
            self.assertEqual(second.structuredContent["me"], "B")
            backdated = args | dict(title="Flight", request_id=str(uuid.uuid4()),
                                    occurred_at="2026-01-02T13:00:00Z")
            for _ in range(2):
                saved = await remote.call_tool("add_expense", backdated)
                self.assertFalse(saved.isError, saved)
                self.assertEqual(saved.structuredContent["sequence"], 2)
            page = (await other.call_tool("history", {"offset": 1})).structuredContent
            self.assertEqual(page["first_sequence"], 2)
            self.assertEqual(page["total"], 2)
            self.assertEqual(page["entries"][0]["title"], "Flight")
            self.assertEqual(page["entries"][0]["author"], "A")
            self.assertGreaterEqual(page["entries"][0]["recordedAt"], book["entries"][0]["recordedAt"])
