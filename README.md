# Jellyflix

A desktop client for [Jellyfin](https://jellyfin.org) that can look and work like Netflix, Hulu, HBO or Disney+.
From version 1.0 it is a native program (Qt 6 for the windows, mpv for the video; the code is in `native/`), so every video,
audio and subtitle format plays as the file it is, and the server converts nothing unless you ask for a lower quality. Releases 0.x were built with
Electron, React and TypeScript (the code is still in `src/`). Runs on Linux and Windows (the macOS build exists and passes its
tests, but is not released yet).

**Install:** the release page has a Windows installer (`-setup.exe`, which also updates itself) and a `.zip` (unzip it anywhere
and run `jellyflix.exe`); neither is signed, so SmartScreen warns once. For Linux it has a `.deb`
(`sudo apt install ./Jellyflix-…-linux-amd64.deb`), an `.rpm` and an Arch `.pkg.tar.zst`. Everything below describes the
features; the sections on Electron, packaging and the web-engine tests describe the 0.x app.

The four looks are approximations of how those services are laid out and worded. They use no logos or artwork from
any of them. Every look has the same features; the look changes the layout, the wording and the styling.

Jellyflix is an independent project. It is not affiliated with, endorsed by or sponsored by Netflix, Hulu, HBO, Max,
Disney, Disney+ or the Jellyfin project. Those names belong to their owners and are used here only to say which service
each look is modelled on.

## What it does

**Browse**
- Home: a banner, Continue Watching, Next Up, your list, recommendations ("Because you watched…", "Directed by…",
  "Starring…"), top rated, recently added, and genre rows.
- Libraries: every library as a tile, plus collections. Video libraries can be filtered by genre, watched state, decade,
  age rating and picture quality, sorted (name, recently added, release date, rating, shuffle), jumped through from A to Z,
  and scroll endlessly. Right-click or hold a poster to play, queue, download or mark it.
- Movies, TV, Genres, a page per genre (with a Movies / Shows switch), Collections, New & Popular, and People
  (everything in your library with one actor or director).
- Search across movies, shows, episodes and people, with filter chips, recent searches and suggestions.
- Music libraries (albums, artists, songs) with a player bar that keeps going while you browse.
- Live TV: what is on now, a guide with recording, and your recordings.
- Downloads: films, episodes or whole seasons kept on the computer, playable without the server (if the server lets your
  account download). Settings > Downloads can keep smaller 1080p, 720p or 480p copies instead, one choice for TV and one
  for films (the server converts them, and their text subtitles come with them), and can swap each finished episode for
  the next ones. Subtitle files kept beside a video are not downloaded with an original copy.
- Watch together (Jellyfin SyncPlay), and remote control from the Jellyfin app on a phone or another client.
- Others watching (profile menu): with an administrator account, who on your server is watching what right now, what each
  person has watched most, and what is popular with them that you haven't started. Any account sees the watch together
  groups, and "Let others join" in the player opens one around what you are watching. Only people shown on the server's
  sign-in screen appear, and adult titles (rated X, NC-17 or R-18, from Vivamax, or marked adult) are left out.

**Your list and watched state**
- A + button on every card, banner and title page saves it to your list (Jellyfin's favourites). It has its own page and
  a row on Home. A watched button marks titles and single episodes. Changes show at once and roll back if the server
  refuses them.

**Title pages**
- Description, genres (links), cast and crew with photos, studio, available audio and subtitle languages, trailer
  button, extras, "More like this", a version choice when there are several, Download and Add to queue, and for shows and
  collections Play all, Shuffle and a season menu with episode thumbnails, progress and "Mark season watched".

**Player**
- Each look has its own: where the title, the clocks and the controls sit, what the pop-ups look like and what they are
  called (see the table below). All of them offer the same things:
- Audio track and subtitle choice (remembered for the rest of a show), subtitle search and download, subtitle and audio
  delay, zoom to fill, chapters, a play queue, a sleep timer, playback information, night mode, speed, an episode list, a scrub bar with intro and
  credits marked, Skip Intro (a button, or automatic), a "Next episode" card with a countdown and autoplay, and resume
  from where you stopped. Progress is reported back to Jellyfin so Continue Watching stays right.
- Keys: Space or K play/pause, ←/→ or J/L back and forward (10 s unless you change it), ↑/↓ volume, M mute, F full screen, C subtitles on/off, N next episode,
  Page Up / Page Down ±1 minute, Home back to the start, , and . for the previous and next chapter, Z / X subtitle
  delay, A zoom to fill, I playback information, Esc closes a menu, leaves full screen, then goes back.
- A refused or failing stream says so, with a Back button. Media keys
  and the system's "now playing" show and control the title. On Windows, and on Linux desktops with a screen saver service
  (KDE Plasma, GNOME and most others), the screen stays on while a video plays (the display, screen saver and lock screen
  wait) and is let go when you pause or leave.

**Settings**
- Playback: autoplay next episode, its countdown and an optional "Are you still watching?", what to do with something part
  watched (carry on, ask, or start again), how far the skip buttons jump, streaming quality for a slow connection, skip
  intros, preferred version and audio language, subtitles (when, language, size, colour, position, lettering), sound
  output and receiver passthrough, remote control, default speed.
- Downloads: quality for TV episodes and for films, and how many next episodes to keep ready.
- Appearance: the look, poster size, featured banner, carousel rotation, reduced motion.
- Home screen: which rows to show and how many genre rows.
- Account: who you are and which server; switch profile, sign out, reset settings.

**Profiles**
- If the server lists its users, the sign-in screen shows them as a "Who's watching?" picker.
- "Switch profile" keeps you signed in: everyone signed in on this computer, on any server, is one click away.

**Everyday behaviour**
- Back and Forward (buttons in the top bar, Alt+Left / Alt+Right, or a mouse's side buttons) walk through every page you opened; Home
  (Alt+Home) goes to the start. Back returns to where you were, with a grid's loaded titles and scroll position intact. Pages show placeholders while
  loading and a "Try again" message when something fails. If the server ends your session you are signed out with the
  reason shown.
- Everything can be reached from the keyboard: the arrow keys or Tab move around, Enter opens, Esc goes back.
- The window remembers its size and place, and starting the app twice brings the open window forward.
- Touch screens: touching the screen switches to touch controls by itself (bigger buttons, cards that show their buttons
  without hovering, swipeable rows and banner) and moving a mouse switches back. In the player a tap shows or hides the
  controls and a double tap skips back or forward (or pauses, in the middle). Settings > Touch controls can
  force it on or off.
- Updates: see below.

## The four looks

| | Netflix | Hulu | HBO | Disney+ |
|---|---|---|---|---|
| Cards | tall posters | wide tiles | wide tiles | tall posters |
| Banner | one title | carousel | carousel | carousel and brand tiles |
| Top bar | Home · TV Shows · Movies · New & Popular · My List · Browse | Home · TV · Movies · My Stuff · Hubs · Browse | Home · Series · Movies · Hubs · My List · More | Home · Search · Watchlist · Movies · Series · Brands · More |
| Search | icon that opens a box | box in the bar | its own page | its own page |
| Your list is called | My List | My Stuff | My List | Watchlist |
| Libraries are called | Libraries | Hubs | Hubs | Brands |
| Settings are called | Account | Account | Settings | App Settings |
| Settings layout | ruled sections | cards | side menu | list of rows |
| Title page | stacked sections | tabs | tabs | tabs |
| Player | red line with the time left, title in the middle of the bar, a "You're watching" panel on pause, a speed button | green line with the time so far and left, title and episode up top, one Settings pop-up (quality, speed) | hairline, spaced capitals, square controls, Settings | white line, rewind / play / forward in the middle of the bar, Settings |
| Extra | numbered "Top 10" row | | | |

The top bar folds into a menu button when the window is narrow.

## Works with

Current Jellyfin, including 12.x, where the old `X-Emby-*` headers and `api_key` are switched off by default. Signing in
is confirmed on a real server; the rest has been checked against test servers that behave like 12.x and like an older,
routes-only server, not yet against real libraries.
The app signs in with the standard `Authorization: MediaBrowser …` header and passes the stream token as `ApiKey`.
Newer routes (`/UserViews`, `/UserItems/Resume`, `/Items/Latest`, `/Items/{id}`, `/UserFavoriteItems`,
`/UserPlayedItems`) are tried first and the older `/Users/{id}/…` ones are used when a server doesn't know them.

- The seek bar shows a preview picture when you point at it, if the library has made them (Jellyfin 10.9 and later,
  "Trickplay" in the library settings).
- The window can be as small as 420 px wide, so it fits half a screen; the player and the pages rearrange themselves.
- Skipping intros and credits needs the markers Jellyfin keeps as media segments (10.10 and later).
- Every file is played as it is by mpv, whatever its video, audio or subtitle format. The server converts only when a
  lower streaming or download quality is chosen (which needs a server able to do it), and may repackage a Live TV channel
  it can't hand over directly.
- A server with a certificate it made itself: the first time, the app shows the certificate and asks whether to trust
  that server. The choice is remembered for that exact certificate (a changed one is asked about again), and Settings > About
  can forget it.
- Books and photo libraries are hidden.
- Music, Live TV, downloads, the lower streaming and download qualities, watch together, remote control and "Others
  watching" have only been checked against the test server, not a real one.

## Android and Google TV

The 0.x releases came with an `.apk` for Android phones, tablets and Google TV (Android 7 or newer); it is one app and works
with a TV remote. The 1.0 releases are desktop only for now, so they have no `.apk` yet. The source of the Android app is in
`android/`.

## Updates

The app asks GitHub for the newest release when it starts and every six hours, and tells you when there is one. On Windows
(installed with the setup program) and on Linux installs from the `.deb`, `.rpm` or Arch package, "Update now" downloads the
new package, checks it against the release's SHA-256 checksum, installs it (Linux asks for your password) and starts the new
version. Anything else (the unzipped Windows folder, a build you made yourself) shows a "Download" button that opens the release
page. Settings > About has "Check now" and a switch to turn the automatic check off. Nothing is sent to GitHub besides the
request for the release.

## Security

- The page runs in a sandbox with no Node access. Its only way to the main process is a small preload script that lets it
  ask about updates. The only permission it can get is full screen.
- It can't navigate away from the app; web addresses (such as trailers) open in the system browser, and only http and
  https ones are offered.
- Pictures, video and API calls go to whichever server you sign in to, so the content policy can't pin them to one
  address; it does forbid plugins, frames, a `<base>` tag and form posts, and allows scripts only from the app.
- Your sign-in token is kept in the app's local storage, in its profile folder, unencrypted. Signing out removes it.
  The video address carries the token as `ApiKey`, because a video element can't send headers.

## Development
```bash
npm install
npm run dev          # the app, with live reload
npm run check        # type check, lint and unit tests
npm run build        # what `npm run test:e2e` runs against
```

Where things are:

```
src/main              the Electron side: the window, permissions and navigation limits, remembered window place
src/shared            the little that both sides use
src/renderer/src
  api/                the Jellyfin client (types, session, http, connect, client); import it from api/jellyfin
  hooks/              loading with cancel and retry, Back memory, scroll restoration, address parameters
  components/         cards, rows, the top bar, the banner, and the player's parts (components/player)
  pages/              one file per screen
  styles/             one stylesheet each for the base, the top bar, the pages and the player
  theme.tsx           everything that differs between the four looks
  settingsModel.ts    what the settings are and the logic around them
tests/unit            vitest
tests/e2e             end-to-end checks against fake servers (see its README)
build/icon.png        the app icon; `node scripts/make-icon.mjs` draws it again
```

## Packaging
```bash
npm run dist   # AppImage/deb on Linux, nsis on Windows, dmg on macOS (build on each OS)
```

## Testing
```bash
npm test               # unit tests
npm run test:e2e       # drives the built app through every look (about 25 minutes; see tests/e2e/README.md)
npm run test:e2e:signin
```
`JELLYFLIX_HIDDEN=1` runs the app offscreen with no window, so it can be driven over `--remote-debugging-port` against a
test server without anything appearing on the desktop. The end-to-end tests use it.

## License

MIT. See [LICENSE](LICENSE). The libraries the app bundles keep their own licenses: see [THIRD-PARTY-NOTICES.txt](THIRD-PARTY-NOTICES.txt).
