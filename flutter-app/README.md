# Home Control — CSE322

Android Flutter application for the existing TM4C123GH6PM + HC-05 firmware. UI is English, with a dark mint dashboard, real-time temperature chart, two relay controls, door status, local event history and settings. No third-party runtime Flutter packages. Native Android Java implements Bluetooth Classic RFCOMM/SPP and local SharedPreferences; Dart communicates using Flutter platform channels.

## Build an APK (Windows)

Prerequisite: Flutter (Dart >= 3.4), Android SDK and accepted Android licenses. Check `flutter doctor` and run `flutter doctor --android-licenses` if required. Internet may be needed on the first build for Gradle/SDK artifacts. Extract the ZIP, then in PowerShell in this folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\build_apk.ps1
```

The script generates missing Android project scaffold files from your installed Flutter SDK, preserves `MainActivity.java`, the custom manifest, icon and Dart code, runs `flutter pub get`, analysis and tests, then builds a universal APK. The APK is copied to `Home_Control.apk` in this folder. It also exists at `build/app/outputs/flutter-apk/app-release.apk`. Flutter's standard debug signing for the generated release configuration is intended for local demonstration, not Play Store distribution. If you only want to initialize and open the project in VS Code: `powershell -ExecutionPolicy Bypass -File .\build_apk.ps1 -SetupOnly`. Linux/macOS: `bash build_apk.sh`.

The Android scaffold/Gradle wrapper is generated locally to use the installed Flutter SDK's compatible tooling; it is not prebundled. No APK was compiled in the preparation environment because Flutter and Android SDK were missing and SDK downloads could not resolve. Dart analysis, Flutter tests, Android compilation, APK installation and physical-device tests must therefore be run on your machine. The included tests are source tests, not reported passes.

## Connect and test

1. With mains disconnected, run the firmware on the Tiva C. Pair HC-05 in Android system Bluetooth settings (use the module's configured PIN; common defaults are 1234 or 0000). Disconnect the old Serial Bluetooth Terminal app so it releases the connection.
2. Install the built APK and open Home Control. Allow Nearby devices permission on Android 12+. Tap Connect device, select the paired HC-05. If it does not appear, use the Bluetooth settings option and pair first.
3. The app sends `STATUS?`, waits for the board state and live temperature, and enables controls only after synchronization. Temperature arrives every second from the board. A reading older than five seconds is treated as stale.
4. Toggle Lamp and Power plug. The UI only updates after a matching ACK or explicit status reply. Relay state is **not** physical lamp feedback: the parallel manual switch may keep the lamp lit. Turning off the relay is not electrical isolation.
5. Open/close the magnetic door. Each observed change is timestamped using the phone clock and saved locally; Activity shows the list and can copy all events as CSV. The first observed door state is a baseline, not a movement. Disconnected events cannot be recovered because firmware does not store history. No guaranteed background recording after Android terminates the app.
6. Set a whole-number temperature limit. For a room at 24°C, set 10 then 40 and check alarm on/off. The firmware `STATUS?` does not return the limit, so the app intentionally shows it as unconfirmed until a matching `ACK:LIMIT` in the current session. It does not silently overwrite board settings on connect. The firmware's boot default is 30°C. If the board resets while the Bluetooth link stays active, a previously confirmed limit can be stale until set again; the protocol has no boot identifier or limit query.
7. Test unplug/reconnect, permission rejection, Bluetooth disabled, ACK timeout, stale data and history after app restart. Refresh board status if needed. Connection is user-initiated, with manual reconnection rather than automatic reconnect.
8. Only have the TA/qualified person energize mains after checking ratings, isolation, enclosure, fuse and other safety conditions. Verify LM35 accuracy separately.

## Protocol

ASCII, LF ending, 9600 UART baud (HC-05 serial side). App commands `LAMP:0/1`, `PLUG:0/1`, `LIMIT:<integer -999..999>`, `STATUS?`. Board sends `LAMP:0/1`, `PLUG:0/1`, `DOOR:OPEN/CLOSED`, `TEMP:24.1`, `ALARM:0/1`, `ACK:<command>`, `ERR:<command>`. Bluetooth socket is SPP UUID 00001101-0000-1000-8000-00805F9B34FB. No BLE scanning, internet, location, account or cloud required; only already-paired devices are listed.

## Source map

- `lib/main.dart`: Material 3 UI and temperature chart.
- `lib/controller.dart`: connection state, synchronization, ACK timeout, history.
- `lib/protocol.dart`: ASCII frame assembly, message validation, door event model.
- `android/app/src/main/java/com/homecontrol/home_control/MainActivity.java`: native Bluetooth transport, permissions, persistence.
- `android/app/src/main/AndroidManifest.xml`: required Bluetooth permissions and app entry point.
- `test/protocol_test.dart`: framing, parsing and persistence model tests.

Official references: https://developer.android.com/develop/connectivity/bluetooth/connect-bluetooth-devices ; https://developer.android.com/develop/connectivity/bluetooth/bt-permissions ; https://docs.flutter.dev/platform-integration/platform-channels ; https://docs.flutter.dev/deployment/android .

## GitHub Actions
Push this directory (including `.github/workflows/android.yml`) to the root of a GitHub repository on `main` or `master`. The workflow generates missing Android scaffold files, analyzes, tests and builds the APK with Flutter stable, then uploads `Home_Control.apk` in the `Home-Control-APK` artifact. It can also be started manually from Actions. No Play Store account or production signing secrets are required for the generated project's default local-testing signing configuration. Install only for testing; production distribution requires your own signing setup. Private repository Actions usage is subject to account quotas.
