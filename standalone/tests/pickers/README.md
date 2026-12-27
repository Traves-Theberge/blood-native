# Pick files and images

Use these methods from a foreground Blood app. The separate Expo target keeps its existing packages. These hosts use the system picker for each selection, without a photo library scan or a storage permission.

| Call | Arguments |
| --- | --- |
| `documentPicker.pick` | `[]` or `[{"type":["text/*","application/pdf"],"multiple":true,"selectionLimit":3}]` |
| `imagePicker.pick` | `[]` or `[{"multiple":true,"selectionLimit":3}]` |

Ask once per user action with a view task, then clear the request flag in the message handler. Leaving the view cancels the request. Here the app defines a `Picked` message accepting a reply.

```blood
if s.choosing {
    v.call("photo", "imagePicker", "pick", "[]") { move reply => .Picked(move reply) }
}
```

A successful reply has status 200. Parse `reply.body` as JSON. Check `canceled` before reading the assets.

```json
{"canceled":false,"assets":[{"name":"notes.txt","uri":"file:///…/Picks/…/random.txt","size":42,"mimeType":"text/plain"}]}
```

Images include width, height, fileName, fileSize and type. Dimensions refer to the stored image in pixels. Treat names and MIME information as untrusted display metadata. Each imported file gets a random destination inside the app cache. Cache URLs are temporary and local to the app. Images keep the provider representation, which can include location metadata.

Cancelling in the system picker returns `{"canceled":true,"assets":null}`. An invalid request returns 400. A second concurrent picker returns 409. More than ten items or a combined size above 32 MiB returns 413. An import failure returns 422. A missing system picker or window returns 503. When a request is cancelled from Blood, its result is dropped. Android may leave the system chooser visible until the user closes it.

## Scope

The aliases `ExpoDocumentPicker.getDocumentAsync` and `ExponentImagePicker.launchImageLibraryAsync` support the options above and `allowsMultipleSelection`. The document filter accepts a single MIME string or an array. Wildcards include `*/*`, `image/*`, `audio/*`, `video/*` and `text/*`. The image picker selects still images. Every selection copies to cache. The aliases do not provide editing, camera launch, video selection, base64, EXIF export or recovery after process death. Other options may be ignored.

iOS presents UIDocumentPickerViewController or PHPickerViewController. Android uses ACTION_OPEN_DOCUMENT for documents and the platform photo picker for images on Android 13 or later, with the document chooser on earlier versions.

The API shape follows Expo's [document picker](https://github.com/expo/expo/tree/ba99e9a0cd1faeda4fa1ae4607d0ab3e8bbc62f7/packages/expo-document-picker) and [image picker](https://github.com/expo/expo/tree/ba99e9a0cd1faeda4fa1ae4607d0ab3e8bbc62f7/packages/expo-image-picker). These native implementations use platform SDKs directly.

## Checks

On a Mac with Xcode, JAVA_HOME and ANDROID_HOME, run `standalone/tests/pickers/run.sh`. The host tests exercise options, file size limits, duplicate names, symlink refusal, image dimensions and cleanup. The script also compiles the Android adapter and typechecks the iOS adapter. It does not operate a device picker.

On both devices, select two files with matching names and confirm distinct URLs. Cancel a second request, confirm no stale reply, then reopen the picker. Select a photo and verify pixel dimensions. Navigate away during a large import and confirm that no callback changes the next page. Check that no broad media permission prompt appears.
