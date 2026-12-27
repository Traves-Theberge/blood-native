# UUIDs and text digests

Both standalone hosts expose these calls through the `crypto` module. Responses are plain text.

| Method | Arguments | Result |
| --- | --- | --- |
| `randomUUID` | `[]` | A lowercase version 4 UUID with hyphens |
| `digest` | `["SHA256", "abc"]` | A lowercase hexadecimal digest of the UTF-8 text |

Use SHA256, SHA384 or SHA512. The uppercase hyphenated names SHA-256, SHA-384 and SHA-512 work too. An unsupported algorithm, wrong argument count or non-string argument returns 400. The host passes the UTF-8 bytes directly to CryptoKit on iOS and MessageDigest on Android.

Run the native tests from the repository root. They compare the same known outputs for ASCII, empty text and an emoji on both platforms.

```sh
standalone/ios/tests/modules.sh "$IOS_UDID"
standalone/android/tests/services.sh "$ANDROID_SERIAL"
```
