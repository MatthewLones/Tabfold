"""Smoke test a real stdio MCP client and an isolated loopback service."""
import asyncio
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
import uvicorn

import api


class BridgeTest(unittest.IsolatedAsyncioTestCase):
    async def test_round_trip(self):
        with tempfile.TemporaryDirectory() as tmp, socket.socket() as sock:
            setup = secrets.token_urlsafe(32)
            sock.bind(("127.0.0.1", 0))
            address = "http://127.0.0.1:" + str(sock.getsockname()[1])
            config = uvicorn.Config(api.app, log_level="error", lifespan="off", ws="none")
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
        def auth(value):
            return {"Authorization": "Bearer " + value}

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
                await client.post("/keys", headers=auth(owner), json=dict(person="A", agent=True, revoke=True))
                self.assertTrue((await session.call_tool("history", {})).isError)
