# Native image transforms

Pass the file URI of an asset from the [system picker](../pickers/README.md) to `image.transform`. The five positional arguments are the URI, target width, target height, clockwise rotation in degrees and a horizontal flip flag. For example, supply this JSON as the argument string of a Blood `v.call` using the actual selected URI.

```json
["file:///…/Picks/…/photo.jpg", 600, 400, 90, true]
```

Both hosts resize to the exact pixel dimensions, flip horizontally if requested, then rotate. This example returns an image 400 pixels wide and 600 pixels tall. Use 0 for **both** dimensions to preserve the decoded size. Rotation accepts 0, 90, 180 or 270. The original stays unchanged. The response includes `uri`, `width` and `height`. The new PNG lives alongside the original in the picker cache and can be transformed again. Only the first frame is processed. Cache files are temporary.

For a rectangular selection call `image.crop` with `[uri, x, y, width, height]`. All coordinates are whole pixels measured from the top left of the oriented image. For example, `[uri, 10, 20, 100, 80]` extracts a 100 by 80 pixel PNG beginning 10 pixels from the left and 20 from the top. The rectangle must have positive dimensions and fit completely inside the image. The response and picker cache rules are the same as for `image.transform`.

The hosts reject paths outside the app's picker batches and invalid arguments with 400. Input is limited to 32 MiB, 64 million pixels and 32,768 per side. Output is limited to 8 million pixels and 8,192 per side. Limits return 413. Decode failures return 422. Other processing errors return 503. The iOS decoder downsamples resized inputs to at most 4,096 per side before rendering. Use the original for archival copies.

From the repository root, run the following command with a test emulator and a booted Apple silicon simulator.

```sh
standalone/tests/imageops/run.sh emulator-5580 "$IOS_UDID"
```

The tests generate a two-pixel image, check the exact color order after a flip and rotation, sample right and bottom crops, resize the result and reject out-of-bounds crops, an outside file, a symlink to it, invalid dimensions, invalid types, oversized output and corrupt data. They run against native decoders in the iPhone simulator and Android emulator. No photos, permissions or real devices are needed.
