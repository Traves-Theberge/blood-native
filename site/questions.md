## Common questions

### What is Blood Native?

Blood Native is an open source framework for building iOS and Android apps in [Blood](https://blood-lang.org/). You write the app's state, event handlers and screen layout in Blood. The host creates the native views.

### Can I build an app without Expo or JavaScript?

Yes. [Plasma](https://github.com/erkamyaman/blood-native/tree/main/standalone) compiles Blood for the phone. Its Swift and Java hosts connect the app to iOS and Android. To try a small project, run `plasma create firstapp` after setting up Plasma.

### When should I use Expo?

Use Expo if you want to preview your app in Expo Go or use Expo modules. Check the [supported features](https://github.com/erkamyaman/blood-native#limits) before choosing a host. The project is in early alpha.

### Is the phone on this page a simulator?

The browser runs WebAssembly in a phone frame. Switching between iOS and Android changes the frame and viewport. Test platform behavior on a simulator or emulator, and check camera and haptics on a real device.

Written by [Erkam Yaman](https://github.com/erkamyaman). [Source and examples](https://github.com/erkamyaman/blood-native).
