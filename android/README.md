# edensplit for Android

This native Kotlin client uses the same [ledger service](../README.md#sharing), per-member invitations and [MCP permissions](../README.md#connect-an-mcp-agent) as the iPhone app. Groups start local. Shared groups refresh every eight seconds while open in the foreground. Pull down or choose **… → Refresh** to check immediately. Photos and receipts remain on the phone.

<p>
  <img src="../Docs/Android/groups.png" width="200" alt="Android group list">
  <img src="../Docs/Android/expenses.png" width="200" alt="Android expenses">
  <img src="../Docs/Android/add.png" width="200" alt="Add an expense">
  <img src="../Docs/Android/balances.png" width="200" alt="Balances">
</p>

## Try the app

<p>
  <img src="../Docs/Android/welcome.png" width="200" alt="Start the tour or join by invitation">
  <img src="../Docs/Android/practice.png" width="200" alt="Interactive practice split">
  <img src="../Docs/Android/correction.png" width="200" alt="History after correcting a bill">
</p>

Debug builds include the `src/debug/assets/replay-welcome` marker. They repeat the practice bill on each launch and return from the background. The release build omits the marker and remembers when you complete or skip the tour.

Use Android 9 or later. Open this directory in Android Studio with Android SDK 36, build tools 36.0.0 and a compatible JDK. Run the app on a device or emulator. From this directory you can also run `./gradlew :app:assembleDebug` and install `app/build/outputs/apk/debug/app-debug.apk`. Keep the same signing key for updates. Uninstalling to change signing keys can erase local data.

1. Choose **Create a group**. You can start with just your own name, in CAD by default.
2. With a reachable HTTPS host, the owner selects **… → Share group** and enters the host setup code. This uploads all group entries. Keep that code private.
3. In **… → Invitations**, use **Add person** as needed, then issue a separate code for each friend. A new member can read the full history. Past splits stay unchanged. Each friend chooses **Profile → Join a group** on either phone platform and enters their own code. Independently created groups with the same name remain separate.
4. Add a bill on one device and check the other. Record a correction or repayment and compare **History** on both devices. In the history view, use the arrows to switch groups or the export button for a complete CSV or JSON file. Exports are readable by anyone with access to the file.

## Tests

Run `./gradlew :app:testDebugUnitTest` using JDK 21 or later for the Robolectric UI tests. The JVM uses a test-only key provider. Check the camera, system picker, haptic feedback, Keystore and recent-apps preview on hardware before distributing a build.

On macOS, run the cross-platform check from the repository root with Xcode, Kotlin, a JDK, the server Python environment and an org.json JVM jar. The test starts an isolated loopback server, uses synthetic data and removes its temporary ledger afterward.

```sh
export JSON_JAR=/absolute/path/to/json.jar
.venv/bin/python android/tests/cross_platform.py
kotlinc android/app/src/main/java/app/tabfold/Ledger.kt android/tests/ModelTest.kt \
  -cp "$JSON_JAR" -include-runtime -d /tmp/tabfold-model.jar
java -cp "/tmp/tabfold-model.jar:$JSON_JAR" app.tabfold.ModelTestKt
```

The shared-server test compiles the Swift and Kotlin clients and checks invitations, retries, corrections, income, agent attribution and reimbursements. It compares CSV bytes and decoded JSON, including revision links. It checks that the test host and credentials stay out of the exports.
