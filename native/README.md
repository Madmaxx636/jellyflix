# Jellyflix, native

The next generation of the app: no browser engine, no web page. Qt 6 (QML) for the windows and libmpv for video.

- **Plays everything.** mpv decodes any video and audio format and shows any subtitle format on this computer (hardware
  decoding when the computer has it), so the server never converts anything: every title is played as the file it is.
- **Real window.** The system's own window, full screen and keyboard handling, with the four looks drawn in QML.
- **Small.** About 2 MB of the app's own code, plus Qt and mpv.

Build (needs Qt 6.5 or newer with Quick and OpenGL, CMake, and libmpv with its development files):

```bash
cmake -S native -B native/build -DCMAKE_BUILD_TYPE=Release
cmake --build native/build -j8
native/build/jellyflix
```

Self-test, with no window and no sound (needs `node` and `ffmpeg` for the made-up server and its test clip):

```bash
native/tests/selftest.sh
```

It signs in to the made-up server and goes through the app: home, collections, a title, playing the file with mpv, pausing,
seeking, the screen being kept on, search, settings, back and forward, the four looks, the update path, and signing out
(about 70 checks). `SELFTEST_MODE=modern|oldroutes|legacy|collapse` runs it against a server that behaves like Jellyfin 12, an
older routes-only one, one older than 10.7, or a user with "Group movies into collections" on. `SELFTEST_SETTINGS` starts with
saved options (for example `'{"scale":1.5,"touchMode":"on"}'`), `SELFTEST_FULL=<file>` keeps the app's whole log (to look for
warnings), and `JELLYFLIX_SHOTS=<folder>` saves a picture of each page in each look.

The app's own code is in `src/` (C++: the player, the network, the system's media controls) and `qml/` (the pages). The old
Electron app is still in the repository's `src/` folder at the top level.
