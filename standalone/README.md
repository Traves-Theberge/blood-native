# Blood Native Plasma

Run the same app on the iPhone simulator and an Android emulator. The compiler reads the app's Blood files directly. The two hosts call the same [Blood entry points](host/host.blood) and apply the resulting operations using [Blood layout](layout/README.md) and native views. No Node, JavaScript bundle, Metro, Expo, React Native or Gradle is needed for either build.

Blood Native Plasma includes the native hosts and the local `plasma` command. Both ship as source in the Blood Native repository. Existing Expo apps keep their usual entry point.

## Build without installing

From the repository root, add the local tool to your current shell.

```sh
export PATH="$PWD/standalone:$PATH"
plasma doctor ios
plasma doctor android
plasma build ios
plasma build ios-sim
plasma build android
```

The doctor checks local tool paths and the Blood version. An iOS build targets an arm64 iPhone and writes `.build/standalone/device/Tour.app`. It needs provisioning and signing before installation. The simulator build writes `.build/standalone/Tour.app`. Android produces a debug-signed arm64 APK at `.build/android/Tour.apk`. These commands leave installed apps alone.

## Create an app

```sh
plasma create firstapp
plasma run ios firstapp "$IOS_UDID"
plasma run android firstapp emulator-5580
```

Open `firstapp/src/main.blood` to edit the counter and run the command again. The name starts with a lowercase letter and accepts up to 40 lowercase letters and digits. The launcher refuses to overwrite an existing folder. Choose a unique name. The generated `plasma.name` sets the display name, the development ID `dev.bloodnative.plasma.firstapp` and the URL scheme `plasmafirstapp`. Two folders with the same name in this file target the same installation.

## Try Tour

Use Blood 0.0.23. Each target compiles the layout package from this checkout. Android downloads ZXing Core 3.5.3 from Maven Central and verifies its SHA-256 for QR decoding.

* **iOS** requires Apple silicon, Xcode and a booted arm64 iPhone simulator with iOS 17.4 or later.
* **Android** requires JDK 21, SDK platform 36, build tools 36.0.0, platform tools, the NDK (tested with 27.1.12297006), zip and an arm64 emulator. Set JAVA_HOME, ANDROID_HOME and ANDROID_NDK_HOME. Pass the emulator serial from `adb devices`.

From the repository root, choose one of these commands.

```sh
plasma run ios
plasma run android examples/tour emulator-5580
```

If multiple simulators are running, use `plasma run ios examples/tour "$IOS_UDID"`. To try a second app, run `standalone/run ios examples/counter` or `standalone/run android examples/counter emulator-5580`. Tap More twice, then Less. The counter should show 1. Run the original command again to restore Tour.

These are development shells. Apps without a plasma.name file share Tour's identifiers and storage. All builds still include Tour's resources and native module declarations. Run only trusted examples. The launcher expects a src/package.blood named app with a default State, Msg, draw and on, as in Counter. It does not generate arbitrary native projects or provision app store builds.

Try the [voice note example](voice/README.md) to record and play a temporary audio clip with native APIs.

Try the [locked note example](unlock/README.md) to check biometric availability and request a local match.

## More native modules

* [SQLite batches](tests/sqlite/README.md) commit related changes together and roll back on failure.
* [Image transforms](tests/imageops/README.md) crop, resize, flip and rotate a photo selected with the system picker.
* [Drafts and links](tests/compose/README.md) open mail, SMS, calendar and HTTPS handlers. People decide whether to send or save. The same guide covers plain text printing with system confirmation.
* [UUIDs and digests](tests/crypto/README.md) use system libraries on each platform.

## Verify

```sh
standalone/tests/create.sh
standalone/voice/test.sh
standalone/unlock/test.sh
standalone/ios/tests/run.sh
standalone/android/tests/services.sh emulator-5580
standalone/android/tests/render/run.sh emulator-5580
standalone/android/tests/device/run.sh emulator-5580
standalone/ios/tests/device/run.sh
standalone/tests/pickers/run.sh
standalone/tests/compose/run.sh emulator-5580
standalone/tests/imageops/run.sh emulator-5580 "$IOS_UDID"
python3 standalone/android/tests/tour.py emulator-5580
```

The Android UI test requires Tour installed on an unlocked emulator at default font size with all menu items visible. It drives the foreground app, resets the example badge, and saves captures in .build/android/screens. It skips the camera to leave permission decisions to the tester. The service tests use their own package and remove it after testing.

## Boundaries

[Tour coverage](../docs/STANDALONE-COVERAGE.md) lists the gaps. The iOS host uses Swift and UIKit. The Android host uses Java, JNI and Android Views. Blood computes view frames. Native controls measure text and handle scrolling. The Liquid replacement runs a Blood wave simulation. The camera preview requires device testing. Android QR decoding passed a generated image test. A live lens and a physical QR code still need testing. Neither target implements all Expo services.

[The iOS guide](ios/README.md) describes the call protocol. Both hosts support sqlite.execute and sqlite.batch with positional bindings. On Android use one SELECT, INSERT, UPDATE, DELETE, REPLACE, CREATE, DROP or ALTER per call. Comments, explicit transaction statements, PRAGMA, CTEs and database attachments are unsupported. Device storage is local to each app.

Both hosts accept `speech.speak` with one string and `speech.stop` with no arguments. Success means the system queued the text. On Android, the first request starts TextToSpeech and waits up to ten seconds for initialization. Missing engines, rejected utterances and requests stopped during startup return 503. Empty text or text beyond the system length limit returns 400. The Android service tests use an injected voice so they run silently.
