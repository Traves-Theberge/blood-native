# Local biometric check

The demo displays a sample note after a successful biometric prompt. Opening the app only checks availability. Tap Unlock to start the system prompt. Lock now hides the note immediately. The note also disappears after 15 seconds or when the app enters the background.

The note is a literal string in the demo. The host reports a local match to Blood. It does not encrypt data, identify an account, protect a key or sign a server challenge.

## Try it

Use the [standalone toolchain](../README.md) and the simulator or emulator identifier on your machine. This example replaces the development shell's current screen. Run the same command with `examples/tour` to restore Tour.

```sh
standalone/run ios standalone/unlock "$IOS_UDID"
standalone/run android standalone/unlock "$ANDROID_SERIAL"
```

With no enrolled biometrics, check that the note stays hidden and Check again refreshes availability. On a device with enrollment, cancel the prompt, try again, authenticate, then background and reopen the app. It should require a new check. The hosts never request a device passcode as a fallback.

## Blood API

Both methods use `v.call` on the `biometrics` module. See [main.blood](src/main.blood) for the request and reply handling.

| Method | Arguments | Example result |
| --- | --- | --- |
| `status` | `[]` | `{"available":false,"reason":"notEnrolled"}` |
| `authenticate` | `["Reveal the sample note"]` | `{"authenticated":true,"reason":"ok"}` |

A 200 response means the call completed. Require `authenticated` to be true and `reason` to be `ok` on an authentication reply. Other reasons include `unavailable`, `notEnrolled`, `locked`, `cancelled` and `failed`. Specific errors depend on what the platform reports. Invalid arguments return 400. A new authentication request during another prompt or in the background returns 409. Removing the request cancels the prompt and ignores late callbacks.

iOS uses [LocalAuthentication](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthenticationwithbiometrics). Android uses [BiometricPrompt](https://developer.android.com/identity/sign-in/biometric-auth). Android 11 and up request BIOMETRIC_STRONG. Android 10 uses the platform biometric default. This host reports unavailable on Android 9.

Run `standalone/unlock/test.sh` for the Blood state tests. Native tests use substitutes for biometric sessions and never enroll a face or fingerprint.
