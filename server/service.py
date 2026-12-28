"""Serve the ledger API and a stateless MCP endpoint on one host."""
from starlette.datastructures import Headers
from starlette.responses import JSONResponse
from starlette.concurrency import run_in_threadpool

import api
from bridge import mcp

transport = mcp.streamable_http_app()


def require_agent(header):
    with api.transaction() as db:
        _, agent = api.authorize(db, header)
        api.check(agent, "Use a dedicated agent key.", 403)


async def app(scope, receive, send):
    if scope["type"] == "lifespan":
        # Only the transport has startup/shutdown tasks.
        return await transport(scope, receive, send)
    if scope["type"] == "http" and scope["path"] == "/mcp":
        try:
            await run_in_threadpool(require_agent, Headers(scope=scope).get("authorization", ""))
        except api.HTTPException as error:
            response = JSONResponse({"detail": error.detail}, status_code=error.status_code,
                                    headers={"WWW-Authenticate": "Bearer"})
            return await response(scope, receive, send)
        return await transport(scope, receive, send)
    return await api.app(scope, receive, send)
