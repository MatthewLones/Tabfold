# Tabfold

An ad-free iPhone ledger for shared expenses. Split a bill in a few taps, keep every correction, and let a trusted assistant record expenses with your permission.

<p>
  <img src="Docs/Home.png" width="300" alt="Tabfold with sample expenses in Lisbon">
  <img src="Docs/Agent.png" width="300" alt="An agent added an 84 euro dinner shared by four people">
</p>

## Try it

Open **Tabfold.xcodeproj** in Xcode and run the **Tabfold** scheme on an iPhone simulator. The app targets iOS 18 and later. Debug builds start with a fictional Lisbon trip. You can remove it under Settings. Release builds start empty. Choose a signing team and a unique bundle identifier to run on a device.

- **Groups** creates a local ledger with a fixed roster and one currency. Use distinct names. The first name belongs to the owner. Archiving hides a group from active use on that device.
- **Home** shows the selected group. Tap its title to switch groups. Swipe between pages or drag the bottom bar and release to select.
- **Add expense** supports equal and exact splits. Money is stored in integer cents. The first participants in roster order receive any extra cents.
- **Settle up** records a suggested payment that already happened. Tabfold never transfers money. The receipt shows spending and your share separately from the net balance.
- **History** includes payments and all previous versions. Tap a current bill to correct it. Share the ledger as CSV text for your own records.
- **Shortcuts** offers “Add an expense” for a bill you paid. Enter a unique group name, a description and a decimal amount. Review the equal split before confirming.

Local groups work without an account or a network. Personal data stays in the app container unless you share it or use a connected service. Removing the app can erase local history. Keep a separate backup.

## Sharing

This is a development build. No hosted service or tracking is bundled. The app works locally first. The optional Python service provides a common ledger for phones and agents. The simulator can reach the Mac through loopback.

From the repository root, use Python 3.11 or later. The tests use Python 3.13.

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r server/requirements.txt
.venv/bin/python server/host.py
```

1. Keep the terminal open. The private setup code changes each time the process starts. Existing group keys stay valid in the same database.
2. Open your group, tap the people icon, paste the **host setup code**, and choose **Share this group**. This sends all member names and entries to the host. Only share with everyone's permission.
3. Reopen **Members & agents** and tap **Invite** beside a friend. Send their private code directly. They paste it in **Groups → Join a group**. A replacement invitation invalidates their previous phone and agent keys.
4. The open group refreshes every eight seconds in the foreground. Pull down to refresh immediately. Shared ledgers need connectivity for writes. A cached copy remains readable offline.

The loopback host is for Simulator development. To connect physical phones, run the service behind a trusted HTTPS endpoint reachable by all participants. Set a long random `TABFOLD_SETUP` secret and an absolute persistent `TABFOLD_DB` path, then run `.venv/bin/python -m uvicorn api:app --app-dir server --host 127.0.0.1 --port 8741` behind the proxy. The setup code is the HTTPS origin followed by `#` and the secret. Keep that code with the host. Give friends only their individual invitations.

## Connect an MCP agent

1. In the shared group, open **Members & agents → Create agent key → Share private code**. Creating another key revokes the previous one for that member. Each bridge process serves one group.
2. Set the environment variable `TABFOLD_CODE` in your MCP client's secret settings to the full agent code including its server address. Never use the owner's setup code or a phone invitation. Never paste keys into a prompt, issue or repository.
3. Configure a **stdio** server with the absolute path to the virtual environment's Python executable and the absolute path to `server/bridge.py` as its only argument. For clients that inherit the variable from their launch environment, a typical configuration is below.

```json
{
  "mcpServers": {
    "tabfold": {
      "command": "/absolute/path/Tabfold/.venv/bin/python",
      "args": ["/absolute/path/Tabfold/server/bridge.py"]
    }
  }
}
```

Ask “I paid €84 for dinner. Split it equally among the four of us.” The agent should check the currency and roster with `balances`, request approval, then call `add_expense` with 8400 cents, an ISO date with timezone, and a fresh UUID. Retries must reuse the original arguments. Use `history` to retrieve prior records. Agent entries show a sparkle.

Agent keys can read the full group history and add bills paid by their linked member. They cannot edit, record payments or issue invitations. The client must enforce approval for writes. The key itself can authorize a write without an additional phone prompt. Disconnect it from **Members & agents → Revoke agent access**.

## Tests

Use **Product → Test** in Xcode for the simulator flows. Tests use a separate local ledger. From the repository root, run the arithmetic checks, API tests and a real MCP subprocess round trip with temporary storage.

```sh
xcrun swiftc Tabfold/Ledger.swift Tests/LedgerTests.swift -o /tmp/tabfold-ledger-tests
/tmp/tabfold-ledger-tests
.venv/bin/python -m unittest discover -s server -v
```

## Before a public launch

Treat codes like passwords. The app saves phone credentials in Keychain. The service stores key digests and readable ledger data in SQLite. Hosts and authorized members can read group history. There is no end-to-end encryption, managed backup, owner recovery or self-service server deletion yet. Protect the database, add access controls and rate limiting at the host, and review data retention and third-party AI disclosures before using sensitive data. Payments currently have no reversal control. This project has no App Store release.
