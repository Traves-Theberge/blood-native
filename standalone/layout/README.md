# Plasma layout experiment

This standalone Blood package computes frames without linking Yoga. The iOS and Android app renderers still use Yoga. Only the comparison executable links both engines.

Run `blood test` here with Blood 0.0.23. Build Plasma Tour on both platforms first to populate the Yoga cache. Then run `tests/run.sh IOS_SIMULATOR_UDID ANDROID_SERIAL` with a booted arm64 simulator and emulator. Set `PLASMA_BUILD_ROOT` to the absolute path of another checkout's .build directory to reuse its cache.

The checks compare frames before pixel rounding to within 0.001 points. On the iPhone 18 Pro Max simulator and Android API 36 emulator the suite matched 1,728 single lines, 1,728 wrapped layouts and 18 nested layouts on each.

## Buffer contract

All lengths count floats. A return value of 1 means success. Discard output on failure. Buffers must be separate.

- `bn_line` and `bn_wrap` take groups of four values, main size, cross size, grow and shrink. They overwrite each group with main offset, cross offset, main size and cross size. Wrapped lines pack from the cross start.
- `bn_tree` takes breadth-first records of 12 floats per node. Each record gives the first child index, child count, width, height, grow, shrink, uniform padding, gap, direction, justification, alignment and wrap flag. Leaves use zero for both child fields. Root dimensions are supplied separately. Scratch and output each require four floats per node. The output is parent-relative left, top, width and height.
- A cross size of -1 means automatic. Tree dimensions encode percentages as -2 minus the percentage. Direction indexes column, reversed column, row and reversed row. Justification indexes start, center, end, between, around and evenly. Alignment indexes start, center, end and stretch.

This is a constrained test API. Callers must supply measured sizes. It does not implement intrinsic text or image measurement, margins, per-edge styling, min/max constraints, absolute positioning, scroll layout, right-to-left flow or pixel snapping. Run real screen comparisons before changing either app renderer.
