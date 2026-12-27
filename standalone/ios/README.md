# Blood Native Tour on an iPhone simulator

This experimental target uses the same [Tour sources](../../examples/tour/src) and [Blood runtime](../../blood/native) as Expo. It builds an arm64 simulator app with Blood 0.0.23, Xcode and Git. The first build downloads Yoga 3.2.1 and checks its commit. Node, npm, Expo, Metro and React Native are absent from this build path.

Boot an Apple silicon iPhone simulator running iOS 17.4 or newer. From the repository root, run

```sh
standalone/ios/run.sh
standalone/ios/tests/run.sh
```

Pass a simulator UDID as the first argument when several are booted. The test command also builds and launches Tour, checks its direct linked frameworks and packaged files, then runs module and renderer tests. The renderer tests inject events into the real engine. Test gestures and assistive technology separately.

Tap **Explore demos**. Try Pulse, the input form, a sheet and the jump to row 5,000. To start on one page for a screenshot, run

```sh
SIMCTL_CHILD_TOUR_PAGE=springs xcrun simctl launch --terminate-running-process booted dev.bloodnative.tour.standalone
```

## What runs where

Blood owns state, messages, drawing, reconciliation, springs and the Liquid wave simulation. The Swift host decodes Blood operations, lays out UIKit views through Yoga and maps system calls to Apple frameworks. Liquid draws a one-dimensional wave with Core Graphics in place of the Expo demo's WebGL simulation. The SVG subset supports the Tour artwork. Native video uses AVPlayer. The remote sample needs a connection.

The target uses a separate bundle identifier and the bloodtour URL scheme. The Expo project's dependencies and launch commands stay unchanged. Build outputs live under .build/standalone, outside the Tour source tree.

## Adding a module

Register a method in a Swift extension of Modules, then install it alongside installServices in App.swift. The Blood side calls the method using the existing view call API.

```blood
v.call("language", "locale", "current", "[]") { move reply => .Language(reply.body.clone()) }
```

The app supplies its own Language message. The first string identifies the request within the view. The next two choose the module and method. The final string encodes a JSON argument array. Complete each request once with success, status and text. Use registerCancellable for work that should stop when its view disappears. See [Services.swift](Services.swift) for URLSession and [Storage.swift](Storage.swift) for Keychain.

See [coverage and remaining work](../../docs/STANDALONE-COVERAGE.md). This simulator target does not provide device signing, Android, arbitrary third-party modules or hosted build services. Check camera preview, QR scanning, motion and tactile feedback on hardware before release.
