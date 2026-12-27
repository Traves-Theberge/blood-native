# Standalone Android device calls

The Android host uses LocationManager, SensorManager, NotificationManager and AlarmManager. It takes no Expo dependency. The API review used Expo's [location](https://github.com/expo/expo/tree/ba99e9a0cd1faeda4fa1ae4607d0ab3e8bbc62f7/packages/expo-location), [sensors](https://github.com/expo/expo/tree/ba99e9a0cd1faeda4fa1ae4607d0ab3e8bbc62f7/packages/expo-sensors) and [notifications](https://github.com/expo/expo/tree/ba99e9a0cd1faeda4fa1ae4607d0ab3e8bbc62f7/packages/expo-notifications) packages.

Pass the module and method separately to Blood's `v.call`. All calls take `[]` unless shown below. Only `location.request`, `notifications.request` and `audio.requestPermission` can open a permission prompt. Call those in response to a user action. Wait for one permission reply before asking for another.

| Module and method | Reply |
| --- | --- |
| `location.permission`, `location.request` | JSON with status, granted and canAskAgain. Accepts approximate location. |
| `location.current` | One foreground fix with latitude, longitude, accuracy in meters and timestamp in epoch milliseconds. Times out after 15 seconds. |
| `notifications.permission`, `notifications.request` | Same permission fields. On Android 12 and earlier the user manages notifications in Settings. |
| `notifications.schedule` | Pass `["id","title","body",60]` for one local reminder in about a minute. Returns the plain ID. Reuse an ID to replace its pending reminder. |
| `notifications.list`, `notifications.cancel`, `notifications.cancelAll` | Lists pending IDs as JSON, cancels the pending reminder in `["id"]` or cancels all pending reminders. |
| `sensors.gyroscope`, `sensors.magnetometer` | One x, y, z sample in radians per second or microteslas. |
| `sensors.motion` | Android rotation vector expressed as roll, pitch and yaw in radians. Platform axes differ. |
| `audio.permission`, `audio.requestPermission` | JSON with granted and canAskAgain for the microphone. |
| `audio.record`, `audio.finish` | Start an authorized recording, then replace the previous clip with the completed AAC recording in the app cache. |
| `audio.play`, `audio.stop`, `audio.clear` | Play the saved clip, stop playback or discard an unfinished recording, or stop and remove the saved clip. |
| `audio.status` | JSON with recording, playing and hasClip. |
| `sensors.barometer`, `sensors.light` | Pressure in hPa or illuminance in lux. |

Sensor calls time out after three seconds. Cancelling a pending call releases its listener. Errors include 400 for invalid arguments, 403 for permission denial, 409 for a busy permission prompt, 503 for an unavailable provider and 504 for timeout.

Reminder IDs use 1 to 128 UTF-8 bytes. Delays are whole seconds between 1 and 31,536,000. The system may defer [inexact alarms](https://developer.android.com/develop/background-work/services/alarms/schedule) during idle periods. Reminders survive normal app exit but are not restored after reboot. Remote push, recurring notifications and background location are outside this implementation.

From the repository root, run `standalone/android/tests/device/run.sh --build-only` to compile and verify the test APK. Pass a booted emulator serial in place of `--build-only` to run an isolated instrumentation suite. The tests read permission status without asking for access. They check invalid requests, denied paths, sensor samples or missing hardware and cancellation. They do not test the permission dialog, actual location fixes or delivery of a reminder.

Recording and playback stop when the activity goes into the background. An unfinished recording is discarded. The system can remove cached clips at any time. The tests substitute a silent recorder and player to check conflicts, permission gating, failed recording, background cleanup and playback completion. Test actual audio and microphone permissions on a phone.

## Local biometrics

Call `biometrics.status` with `[]` to read `available` and `reason` without showing a prompt. Call `biometrics.authenticate` with a single nonblank title such as `["Unlock"]` after a user action. Check `authenticated` in the reply. A 200 response can also describe a cancellation, a failed check or an unavailable sensor. Reasons are `ok`, `unavailable`, `notEnrolled`, `locked`, `cancelled` and `failed`. Invalid arguments return 400. A second prompt or a request while backgrounded returns 409.

Android 11 and newer use [BIOMETRIC_STRONG](https://developer.android.com/reference/android/hardware/biometrics/BiometricPrompt.Builder#setAllowedAuthenticators(int)). Android 10 uses the system default biometric strength. Neither enables device credentials. Android 9 reports unavailable because it lacks the platform BiometricManager enrollment check. This is a local user-presence check. It does not bind a key or authorize a server request.

The emulator checks use an injected prompt and exercise cancellation, late callbacks and backgrounding. Verify sensor matching and lockout on hardware.
