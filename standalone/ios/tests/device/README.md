# Standalone iOS device calls

Install these bindings once with `modules.installDeviceServices()`. In Blood, call a module by name and supply an array of arguments as JSON. For example, to check foreground location access without prompting, define a `LocationStatus` message in your app and handle the reply.

```blood
v.call("location-status", "location", "permission", "[]") { move reply => .LocationStatus(reply.body.clone()) }
```

Call `request` only after the person chooses the feature. Installation, permission checks, reading a location and scheduling a notification never request authorization themselves. Use a call that expects a reply for location and sensor reads so the host can cancel them when the view disappears.

| Module | Method | Arguments | Result |
| --- | --- | --- | --- |
| location, notifications | permission, request | `[]` | JSON with status (granted, denied or undetermined), granted and canAskAgain. Only request can prompt when undetermined. |
| location | current | `[]` | One foreground reading with latitude, longitude, accuracy in meters and timestamp in Unix milliseconds. The host requests hundred-meter accuracy. |
| sensors | gyroscope | `[]` | Rotation rate x, y and z in radians per second. |
| sensors | magnetometer | `[]` | Raw x, y and z in microteslas. |
| sensors | motion | `[]` | Roll, pitch and yaw in radians under lowercase keys. Yaw has an arbitrary origin. |
| notifications | schedule | `["break","Pause","Stretch",60]` | The plain identifier of a one-time local alert. Identifiers take 1–128 UTF-8 bytes. Delays take 1–31,536,000 whole seconds. The same identifier replaces a pending alert. |
| notifications | list | `[]` | Sorted JSON array of pending identifiers created through this module. |
| notifications | cancel | `["break"]` | Requests removal of the pending alert. |
| notifications | cancelAll | `[]` | Requests removal of all pending alerts owned by this module. |

A denied permission check returns the status in a successful reply. A location read or schedule call without access returns 403. Invalid arguments return 400, unavailable services return 503 and timeouts return 504. Location has a 15-second timeout and motion samples have two seconds. No background location, continuous streams, push delivery, recurring triggers or foreground banner delegate are provided. iOS controls notification presentation.

Run `standalone/ios/tests/device/run.sh <booted-simulator-udid>` from the repository root. The tests inject authorization, coordinates and notification storage, build real notification requests and check missing motion hardware on a simulator. They do not show prompts or schedule system notifications. Validate actual sensor readings, permission changes and background delivery on an iPhone before release.

The scope follows Expo's [location](https://github.com/expo/expo/tree/ba99e9a0cd1faeda4fa1ae4607d0ab3e8bbc62f7/packages/expo-location/ios), [sensors](https://github.com/expo/expo/tree/ba99e9a0cd1faeda4fa1ae4607d0ab3e8bbc62f7/packages/expo-sensors/ios) and [notifications](https://github.com/expo/expo/tree/ba99e9a0cd1faeda4fa1ae4607d0ab3e8bbc62f7/packages/expo-notifications/ios) examples. The host talks directly to Core Location, Core Motion and User Notifications.
