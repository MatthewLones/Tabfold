#!/usr/bin/env python3
"""Check the real Swift and Kotlin clients against one temporary edensplit server.

From the repo root on macOS with server/requirements.txt, Xcode, a JDK and Kotlin:
    JSON_JAR=/path/to/org-json.jar python3 android/tests/cross_platform.py

KOTLINC and KOTLIN_STDLIB can override the compiler and kotlin-stdlib.jar paths.
No phones, existing accounts, ledger files or live servers are used.
"""
import csv
import json
import os
from pathlib import Path
import secrets
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
from unittest.mock import patch

import uvicorn

TESTS = Path(__file__).resolve().parent
ROOT = TESTS.parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "server"))
import api


def compile_clients(tmp):
    compiler = shutil.which(os.environ.get("KOTLINC", "kotlinc"))
    if not compiler or not os.environ.get("JSON_JAR"):
        sys.exit("Set JSON_JAR and put kotlinc on PATH or set KOTLINC")
    stdlib = Path(compiler).resolve().parents[1] / "lib/kotlin-stdlib.jar"
    jars = [Path(os.environ.get("KOTLIN_STDLIB", stdlib)), Path(os.environ["JSON_JAR"])]
    classpath = os.pathsep.join(str(jar.resolve(strict=True)) for jar in jars)
    kotlin = ROOT / "android/app/src/main/java/app/tabfold"
    swift = ROOT / "Tabfold"
    subprocess.run([
        "xcrun", "swiftc", swift / "Ledger.swift", swift / "Timeline.swift",
        swift / "Store.swift", TESTS / "AppleClient.swift", "-o", tmp / "apple",
    ], check=True)
    subprocess.run([
        compiler, "-cp", classpath, kotlin / "Ledger.kt", kotlin / "Connection.kt",
        TESTS / "CrossClient.kt", "-d", tmp / "android.jar",
    ], check=True)
    return [tmp / "apple"], ["java", "-cp", classpath + os.pathsep + "android.jar",
                             "app.tabfold.CrossClientKt"]


def exercise(tmp, apple, android, address, setup):
    def run(client, phase, token):
        # Supply credentials over pipes, never as arguments, files or test log messages.
        proc = subprocess.run([*client, phase], cwd=tmp, capture_output=True,
                              input=f"{address}#{token}\n", text=True, timeout=40,
                              env={k: v for k, v in os.environ.items() if not k.startswith("TABFOLD_")})
        if proc.returncode:
            diagnostic = proc.stderr[:1000].replace(token, "[redacted]")
            raise RuntimeError(f"{phase} failed ({proc.returncode})\n{diagnostic}")
        return proc.stdout.splitlines()

    owner, guest = run(android, "create", setup)
    agent, = run(apple, "expense", guest)
    run(android, "correct", owner)
    run(apple, "income", guest)
    run(android, "repay", owner)
    run(apple, "settle", guest)
    run(android, "export", owner)

    credentials = {setup, owner, guest, agent}
    assert len(credentials) == 4 and all(credentials)
    for ext in ("csv", "json"):
        exports = [(tmp / f"{name}.{ext}").read_bytes() for name in ("apple", "android")]
        for data in exports:
            assert all(value.encode() not in data for value in (*credentials, address))
        if ext == "csv":
            assert exports[0] == exports[1], "CSV differs"
            rows = list(csv.DictReader(exports[0].decode().splitlines()))
            assert [row["amount_cents"] for row in rows] == ["1001", "1003", "101", "402", "301"]
            assert rows[2]["title"] == "'=Refund"
        else:
            history = json.loads(exports[0])
            assert history == json.loads(exports[1]), "History differs"
            records = history["records"]
            assert [r["sequence"] for r in records] == [1, 2, 3, 4, 5]
            assert [r["kind"] for r in records] == [
                "Expense", "Correction", "Income", "Reimbursement", "Reimbursement"]
            assert records[0]["replacedBySequence"] == 2 and records[1]["replacesSequence"] == 1
            assert records[0]["entry"]["agent"] and records[2]["entry"]["date"] < records[0]["entry"]["date"]


def main():
    if not __debug__:
        sys.exit("Run without -O to enable assertions")
    with tempfile.TemporaryDirectory() as directory, socket.socket() as sock:
        tmp = Path(directory)
        apple, android = compile_clients(tmp)
        setup = secrets.token_urlsafe(32)
        sock.bind(("127.0.0.1", 0))
        address = f"http://127.0.0.1:{sock.getsockname()[1]}"
        server = uvicorn.Server(uvicorn.Config(api.app, log_level="error", ws="none"))
        worker = threading.Thread(target=server.run, kwargs={"sockets": [sock]}, daemon=True)
        with patch.object(api, "DB", str(tmp / "test.sqlite")), patch.dict(os.environ, TABFOLD_SETUP=setup):
            worker.start()
            try:
                deadline = time.monotonic() + 10
                while not server.started:
                    if not worker.is_alive() or time.monotonic() > deadline:
                        raise RuntimeError("Loopback server did not start")
                    time.sleep(.05)
                exercise(tmp, apple, android, address, setup)
            finally:
                server.should_exit = True
                worker.join(10)
    print("PASS Swift ↔ Kotlin sync, agent expense, retries, corrections, cent splits, income, "
          "settlement and matching credential-free CSV/JSON history")


if __name__ == "__main__":
    main()
