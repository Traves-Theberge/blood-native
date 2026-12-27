# Standalone Android device calls

The Android host uses LocationManager, SensorManager, NotificationManager and AlarmManager. It takes no Expo dependency. The API review used Expo's [location](https://github.com/expo/expo/tree/ba99e9a0cd1faeda4fa1ae4607d0ab3e8bbc62f7/packages/expo-location), [sensors](https://github.com/expo/expo/tree/ba99e9a0cd1faeda4fa1ae4607d0ab3e8bbc62f7/packages/expo-sensors) and [notifications](https://github.com/expo/expo/tree/ba99e9a0cd1faeda4fa1ae4607d0ab3e8bbc62f7/packages/expo-notifications) packages.

Pass the module and method separately to Blood's `v.call`. All calls take `[]` unless shown below. Only the two `request` methods can open a permission prompt. Call those in response to a user action. Only one permission prompt can be pending at a time.

| Module and method | Reply |
| --- | --- |
| `location.permission`, `location.request` | JSON with status, granted and canAskAgain. Accepts approximate location. |
| `location.current` | One foreground fix with latitude, longitude, accuracy in meters and timestamp in epoch milliseconds. Times out after 15 seconds. |
| `notifications.permission`, `notifications.request` | Same permission fields. On Android 12 and earlier the user manages notifications in Settings. |
| `notifications.schedule` | Pass `["id","title","body",60]` for one local reminder in about a minute. Returns the plain ID. Reuse an ID to replace its pending reminder. |
| `notifications.list`, `notifications.cancel`, `notifications.cancelAll` | Lists pending IDs as JSON, cancels the pending reminder in `["id"]` or cancels all pending reminders. |
| `sensors.gyroscope`, `sensors.magnetometer` | One x, y, z sample in radians per second or microteslas. |
| `sensors.motion` | Android rotation vector expressed as roll, pitch and yaw in radians. Platform axes differ. |
| `sensors.barometer`, `sensors.light` | Pressure in hPa or illuminance in lux. |

Sensor calls time out after three seconds. Cancelling a pending call releases its listener. Errors include 400 for invalid arguments, 403 for permission denial, 409 for a busy permission prompt, 503 for an unavailable provider and 504 for timeout.

Reminder IDs use 1 to 128 UTF-8 bytes. Delays are whole seconds between 1 and 31,536,000. The system may defer [inexact alarms](https://developer.android.com/develop/background-work/services/alarms/schedule) during idle periods. Reminders survive normal app exit but are not restored after reboot. Remote push, recurring notifications and background location are outside this implementation.

From the repository root, run `standalone/android/tests/device/run.sh --build-only` to compile and verify the test APK. Pass a booted emulator serial in place of `--build-only` to run an isolated instrumentation suite. The tests read permission status without asking for access. They check invalid requests, denied paths, sensor samples or missing hardware and cancellation. They do not test the permission dialog, actual location fixes or delivery of a reminder.
