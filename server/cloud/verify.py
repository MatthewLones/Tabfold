"""Exercise a development Worker using the Swift, Kotlin and MCP clients.

Creates two synthetic groups. Defaults to the local Wrangler dev server.
Use --host-file only with a private test host whose data you control.
"""
import argparse
import asyncio
from pathlib import Path
import re
import sys
import tempfile
from urllib.parse import urlsplit

import httpx

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "android/tests"))
sys.path.insert(0, str(ROOT / "server"))

from cross_platform import compile_clients, exercise
from test_bridge import BridgeTest


def main():
    if not __debug__:
        sys.exit("Run without -O to enable assertions")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host-file", type=Path, help="File containing the HTTPS setup code")
    options = parser.parse_args()
    if options.host_file:
        url, _, secret = options.host_file.read_text().strip().partition("#")
        origin = urlsplit(url)
        if not (origin.scheme == "https" and origin.hostname and not origin.username and
                not origin.password and url == "https://" + origin.netloc):
            sys.exit("Use an HTTPS origin followed by # and a setup secret.")
    else:
        url = "http://127.0.0.1:8874"
        secret = Path(__file__).with_name(".dev.vars").read_text().strip().removeprefix("TABFOLD_SETUP=")
    if not re.fullmatch(r"[A-Za-z0-9_-]{32,128}", secret):
        sys.exit("Check the setup secret format.")
    with httpx.Client(base_url=url, timeout=12) as client:
        assert client.get("/health").json() == {"status": "ok"}
        assert client.get("/group").status_code == 401
        assert client.post("/groups", json={}).status_code == 401
        assert client.post("/mcp", json={}).status_code == 401
    with tempfile.TemporaryDirectory() as directory:
        temp = Path(directory)
        apple, android = compile_clients(temp)
        exercise(temp, apple, android, url, secret)
    print("PASS Swift and Kotlin sync and exports")
    asyncio.run(BridgeTest().exercise(url, secret))
    print("PASS local and remote MCP, agent isolation and revocation")


if __name__ == "__main__":
    main()
