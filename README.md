# Edensplit

An ad-free iPhone and Android ledger for shared expenses. Split a bill in a few taps, keep every correction, and let a trusted assistant record expenses with your permission.

<p>
  <img src="Docs/Groups.png" width="240" alt="Group cards with individual icons">
  <img src="Docs/Expenses.png" width="240" alt="A group’s daily ledger">
  <img src="Docs/Balances.png" width="240" alt="How much each person owes or is owed">
  <img src="Docs/History.png" width="240" alt="Group entries in the order added">
</p>

## Try it

Open **[android](android)** in Android Studio to run the native Kotlin app on Android 9 or later. It starts empty. Choose **Join with a code** to use your personal invitation. Long-press the launcher icon for **Add expense**. See the [Android build and test guide](android/README.md).

Open **Tabfold.xcodeproj** in Xcode and run the **Tabfold** scheme on an iPhone simulator. The app targets iOS 18 and later. Choose your own signing team and bundle identifier to run on a device. Fresh installs start empty. Only automated UI tests seed the sample groups. The internal project name and app identifiers remain unchanged so existing installations keep their data.

### First launch

<p>
  <img src="Docs/Welcome.png" width="200" alt="Introduction with an illustrated pizza and receipt">
  <img src="Docs/Practice.png" width="200" alt="Choose who shares a practice bill">
  <img src="Docs/Correction.png" width="200" alt="Original and corrected totals">
</p>

Try splitting a $48 pizza bill. Toggle a friend to see the shares change, then apply a $6 discount and see how History preserves both amounts. The example stays in memory. It never writes to your groups or contacts a server. Choose **Skip** at any step. With an empty ledger you can also create a group at the end or join with a personal code from any step.

A standard release remembers completion or skipping. To replay on launch and after returning from the background, use the Android debug build or pass `-previewWelcome` to the iPhone debug build. A signed iPhone preview can also be built with the `EDENSPLIT_PREVIEW` Swift compilation condition. Leave that condition off for distribution. Replay preserves the underlying screen, including open forms, while the app remains in memory.

### Using Edensplit

- **Groups** shows each group’s total and your balance. Tap + to create a group, choose its emoji, and add friends. New groups default to CAD. You can start alone and add people later. Tap any group card to open its ledger. Use the group menu to edit the name or icon, add people to a local group, archive it, or open its full history.
- **Expenses** shows each day's bills and payments. **Your share** shows your share of bills less your share of income, regardless of who paid. Equal splits assign spare cents in roster order. Exact splits must match the bill total.
- **Add expense** starts with the amount and supports bills, income and transfers. Income reduces net spending and credits each participant's share against the person who received the funds. A transfer records money already sent between two members and leaves spending unchanged. When entering a foreign amount, also enter the amount actually charged in the group currency. Exports keep both values. Receipt photos stay in the group album on this phone.
- **Balances** shows how much each person owes or is owed. Tap a person for their bills. Tap the summary or **View reimbursements** for your own suggested payments and everyone else's. **Mark as paid** records a payment after confirmation. The share actions send a plain-text suggestion or list, with no access keys. Use the group's **Invitations** menu to give another phone access. edensplit never moves money.
- **Photos** keeps a private album on this device for each group. Select pictures using the system picker. edensplit saves smaller JPEG copies. Removing a copy leaves your camera roll intact. Photos stay out of sync and agent tools.
- **History** opens the selected group’s original ledger. The clock button beside the group title opens it directly. Entries are numbered in the order they were added. Search, filter, or reverse the list. Tap a record to see its original split, author, edit links and balances immediately after that event. Tap the group name to reopen its page.
- **Profile** holds group invitations and agent connections. There is no settings screen.
- **Shortcuts** offers “Add an expense” for a bill you paid. Enter a unique group name, a description and a decimal amount. Review the equal split before confirming.

The bottom bar contains Groups, History and Profile. Only committed page changes trigger tab haptics. The app covers the group and any open sheets with a blue edensplit screen when iOS makes its scene inactive. This protects the app switcher preview. It does not require a passcode to return to the app.

Android uses a blue cover while paused and secure windows. The system may show a blank or icon-only recent-apps card and will block screenshots.

Read the [privacy policy](PRIVACY.md) for details about sharing and agent access. Local groups work without an account or a network. Personal data stays in the app container unless you share it or use a connected service. Removing the app can erase local history. Keep a separate backup.

## Private iPhone testing

edensplit uses ad hoc distribution for private iPhone testing. The public repository contains source code and screenshots with fictional data. Each iPhone needs to be registered and included in the signed build. A setup code or personal invitation only connects an installed app to the ledger.

1. Collect each tester’s device ID privately. [Register the iPhone with Apple](https://developer.apple.com/help/account/devices/register-a-single-device/) under the team signing edensplit.
2. In Xcode, select the Tabfold scheme and a physical iOS destination, then choose **Product → Archive**. The scheme archives the Release configuration.
3. In Organizer, select the archive and choose **Distribute App → Release Testing**. Check that the intended phones are included before exporting. For manual device selection, [create an ad hoc provisioning profile](https://developer.apple.com/help/account/provisioning-profiles/create-an-ad-hoc-provisioning-profile/).
4. Send the exported `.ipa` privately to those testers. Follow [Apple’s installation instructions](https://developer.apple.com/documentation/xcode/distributing-apps-to-your-development-devices) for registered devices. Keep device lists, signing files and signed builds out of GitHub.

Installing the app gives each tester a local ledger. For access to an existing shared group, issue a separate [personal invitation](#sharing). Android testers use an Android build and can join the same group.

## Export a group

Use **… → Export history** inside the group or the export icon on History. Save a CSV spreadsheet or JSON archive in Files. Both include the entire group history even when a search or filter is active. They contain member names and private expenses. Neither includes photos, credentials or host details.

- Sequence numbers start at 1. A bill's date is separate from the time it was recorded. Older records without a known recording time keep their position and leave that time blank.
- CSV has a row per event, UTC timestamps, original payer, recipient, author, linked revision numbers and one share column per member. All amounts are integer cents. An empty share means the member was excluded. Spreadsheet formula prefixes are escaped.
- JSON preserves the exact original text, UUIDs, member shares and timestamps in Unix seconds. To reproduce a past balance, take records through the desired sequence, discard events replaced within that prefix and apply the remaining splits and transfers. For income, reverse the signs of both the receiver's amount and the participants' shares. Suggested payments are never saved until confirmed.

## Sharing

The apps start with local storage. To sync phones and agents, use one [Cloudflare Worker with durable SQLite storage](server/cloud/README.md) or run the Python service below. Both hosts support the same clients and invitation codes. Each host keeps a separate database. No private endpoint or credentials are bundled in the apps.

If you already have an invitation, choose **Profile → Join a group**. The group owner can use a host setup code in **… → Share group** and issue personal codes under **… → Invitations**.

### Python host

From the repository root, use Python 3.11 or later. The tests use Python 3.13.

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r server/requirements.txt
.venv/bin/python server/host.py
```

1. Keep the terminal open. The private setup code changes each time the process starts. Existing group keys stay valid in the same database.
2. Open your group, choose **… → Share group**, paste the **host setup code**, and choose **Share this group**. This sends all member names and entries to the host. Only share with everyone's permission.
3. Open **… → Invitations**. For a new housemate, enter their name and tap **Add person**. Only the owner can do this. Past splits stay unchanged. Tap **Invite** beside their name and select **Create invitation**. Send their private code directly. They paste it in **Profile → Join a group**. A replacement invitation invalidates their previous phone and agent keys.
4. The open group refreshes every eight seconds in the foreground. Pull down to refresh immediately. Shared ledgers need connectivity for writes. A cached copy remains readable offline.

For the Android emulator, substitute `10.0.2.2` for `127.0.0.1` in the setup or invitation code. Keep the port and everything from `#` onward unchanged. The iPhone Simulator uses `127.0.0.1`. These addresses reach the same Mac from different simulators. To connect physical phones, run the service behind a trusted HTTPS endpoint reachable by all participants. Set a long random `TABFOLD_SETUP` secret and an absolute persistent `TABFOLD_DB` path, and set `TABFOLD_ORIGIN` to the exact public HTTPS origin without a trailing slash. Run `.venv/bin/python -m uvicorn service:app --app-dir server --host 127.0.0.1 --port 8741` behind the proxy. The setup code is the HTTPS origin followed by `#` and the secret. Keep that code with the host. Give friends only their individual invitations.

## Connect an MCP agent

An agent key is specific to one member in one group. Open **… → Agent access → Create agent key** after setting up sharing. Creating another key immediately revokes the previous one for that member. Keep keys out of prompts, logs and repositories.

### Streamable HTTP

In an MCP client that supports a private bearer token, use the displayed server URL ending in `/mcp` and set the token from **Share bearer key** in the client's secret field. Only agent tokens are accepted. The host must be reachable from that client. Clients that require OAuth need a separate integration. Use the address shown by your group’s host.

### Local stdio

1. Use **Share private code** for the full connection string. Each bridge process serves one group.
2. Set the environment variable `TABFOLD_CODE` in your MCP client's secret settings to the full agent code including its server address. Never use the owner's setup code or a phone invitation. Never paste keys into a prompt, issue or repository.
3. Configure a **stdio** server with the absolute path to the virtual environment's Python executable and the absolute path to `server/bridge.py` as its only argument. For clients that inherit the variable from their launch environment, a typical configuration is below.

```json
{
  "mcpServers": {
    "edensplit": {
      "command": "/absolute/path/Tabfold/.venv/bin/python",
      "args": ["/absolute/path/Tabfold/server/bridge.py"]
    }
  }
}
```

Ask “I paid CAD 84 for dinner. Split it equally among the four of us.” The agent should check the currency and roster with `balances`, request approval, then call `add_expense` with 8400 cents, an ISO date with timezone, and a fresh UUID. Retries must reuse the original arguments. Use `history` with a zero-based offset and a limit of 1–100 for the original entries in append order. Each page includes its first sequence number and total record count. Agent entries show a sparkle.

Agent keys can read the full group history and add bills paid by their linked member. They cannot edit, record payments or issue invitations. The client must enforce approval for writes. The key itself can authorize a write without an additional phone prompt. Disconnect it from **… → Agent access → Revoke agent access**.

## Tests

Use **Product → Test** in Xcode for the simulator flows. Tests use a separate local ledger. From the repository root, run the arithmetic checks, API tests and real stdio and HTTP MCP round trips with temporary storage.

```sh
xcrun swiftc Tabfold/Ledger.swift Tabfold/Timeline.swift Tests/LedgerTests.swift -o /tmp/tabfold-ledger-tests
/tmp/tabfold-ledger-tests
.venv/bin/python -m unittest discover -s server -v
```

## Typography

[Montserrat](https://github.com/JulietaUla/Montserrat) is distributed under the [SIL Open Font License](Tabfold/Fonts/OFL.txt). The Edensplit wordmark uses Montserrat. The iPhone interface uses standard and rounded system fonts with Dynamic Type and SF Symbols. Android uses native system fonts and drawn navigation icons. Both use system emoji.

## Before a public launch

Treat codes like passwords. iPhone saves phone credentials in Keychain. Android encrypts ledger and connection data with a device Keystore key. Local JPEGs are stored separately in app-private storage. The service stores key digests and readable ledger data in SQLite. Hosts and authorized members can read group history. There is no end-to-end encryption, managed backup, owner recovery or self-service server deletion yet. Protect the database, add access controls and rate limiting at the host, and review data retention and third-party AI disclosures before using sensitive data. Payments currently have no reversal control. This project has no App Store release.
