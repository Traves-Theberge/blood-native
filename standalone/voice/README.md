# Voice note

Run this standalone Blood example on a simulator or emulator from the repository root. It replaces the Tour demo in the same development shell. Use the device identifier from `xcrun simctl list devices booted` or `adb devices`.

```sh
standalone/run ios standalone/voice "$IOS_UDID"
standalone/run android standalone/voice "$ANDROID_SERIAL"
```

The example checks for a clip on launch. Only Record asks for microphone access. Allow access to start a take, then tap Finish and Play. Stop ends playback. Delete clip removes the saved take. Discard take and backgrounding the app both drop an unfinished take. To verify denial, deny the first request and check that recording never starts.

The host keeps one temporary AAC clip in app storage. iOS tracks it for the session. Android can find it again in the app cache after relaunch. Treat it as temporary on either platform. Delete the clip before switching examples.

## Blood calls

Use `v.call("voice", "audio", method, "[]")` as in [the example](src/main.blood). Every method takes an empty argument list.

| Method | Result |
| --- | --- |
| permission | Reads granted and canAskAgain without prompting. |
| requestPermission | Asks if needed and returns the same two fields. |
| status | Returns recording, playing and hasClip as booleans. |
| record | Starts a take if permission is already granted. |
| finish | Saves the take and replaces any previous clip. |
| play | Starts playback of the saved clip. |
| stop | Stops playback or discards the current take. |
| clear | Stops audio and deletes the saved clip. |

Check reply status for invalid arguments (400), permission denial (403), no clip (404), a conflicting action (409) or a device failure (503). A successful permission query can still report granted as false.

Run `standalone/voice/test.sh` for silent Blood tests. The iOS module and Android device suites use injected audio devices. Actual sound quality, routing and permission dialogs require manual testing.
