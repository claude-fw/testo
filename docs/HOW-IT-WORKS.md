# How Testo works

Testo is deliberately small: one Swift file for the native shell and one HTML file for everything you see.

| File | What it does |
|---|---|
| `main.swift` | Menu-bar app (`NSStatusItem`), window, global shortcut, reading and controlling Spotify, lyrics cache on disk |
| `index.html` | The whole interface: layout, settings, lyrics search, scrolling engine, colours, StandBy, living cover |
| `Info.plist` | Bundle info, `testo://` URL scheme, the Automation permission text |
| `build.sh` | Compiles with `swiftc`, assembles `Testo.app`, signs it, copies it to `~/Applications` |
| `check.sh` | Builds without installing and runs quick checks (bundle, signature, page syntax, lyrics helpers) |
| `pacchetto.sh` | Universal build (arm64 + x86_64) zipped with Italian instructions, to share |

No Xcode project, no dependencies.

## The native side (`main.swift`)

- **Window.** A borderless-looking `NSWindow` with an `NSVisualEffectView` (frosted glass) and a transparent
  `WKWebView` on top. The app runs as an *accessory* (no Dock icon); the menu-bar icon toggles the window, right-click
  opens the options menu.
- **Reading Spotify.** Every 0.5 s while the window is visible (1 s if only the menu-bar line is on, never when hidden)
  one AppleScript asks Spotify for state, title, artist, album, duration, position, artwork URL, track id, shuffle,
  repeat and volume. It runs on a background queue, so the interface never waits for Spotify. The result goes to the
  page as JSON through `ricevi(...)`.
- **Controlling Spotify.** The page posts messages (`cmd`, `vol`, `seek`, …) and Swift turns them into AppleScript
  commands (`playpause`, `next track`, `set player position to …`). Spotify stays the single source of truth, so
  changes made from the keyboard, Siri or the Spotify window show up in Testo, and the other way round.
- **Audio output.** CoreAudio gives the name of the current output device; the page keeps a separate sync offset for
  each one (Bluetooth speakers add latency).
- **Lyrics cache.** A `WKScriptMessageHandlerWithReply` called `archivio` reads and writes one JSON file per track in
  `~/Library/Application Support/Testo/testi/`.
- **Other glue.** Carbon hot key ⌃⌥T, `SMAppService` for launch at login, the `testo://` URL scheme, opening
  automatically when Spotify launches and hiding when it quits.

## The page (`index.html`)

### Finding the right lyrics

`cercaTesto()` queries LRCLIB in rounds and stops at the first good answer:

1. exact lookup by title, artist, album and duration;
2. search by cleaned title + main artist; then free text; then title only, accepting any of the credited artists.

Titles are cleaned of things like `(feat. …)`, `- Remastered`, `(Slowed)`, `#hashtags` before comparing. A candidate
must match **artist and title**; then, in order of preference:

| Result | Shown as |
|---|---|
| synced lyrics within 6 s of the song's length | normal |
| instrumental flag | "Brano strumentale" |
| slowed / sped-up / nightcore track: synced lyrics of the original, timestamps scaled by the length ratio | note |
| synced lyrics of another version within 25 s | note with the difference |
| plain lyrics only: lines spread over the song by their length | note "estimated" |

Requests to LRCLIB are spaced out (≥ 450 ms) and retried after `429 Too Many Requests` or server errors, honouring
`Retry-After`.

### Smooth scrolling without fighting the eye

- The playback position is **interpolated** locally with `performance.now()` between Spotify updates, and re-based only
  when Spotify's position differs by more than 0.3 s. Re-basing on every update made the lyrics jitter.
- The list moves with a single `translate3d` on one element, driven by a **critically damped spring**
  (`v += (k·Δ − 2√k·v)·dt`, k = 200): it starts softly and lands without bouncing, so the eye can stay on the line.
- Changing the active line only changes **opacity** (CSS transition). Scaling the active line looked nice but forced
  the text layer to re-rasterise every frame and caused stutter.
- Manual scrolling (wheel/trackpad) moves the same spring target; after 4 s without input it returns to the sung line.

### Colours, backgrounds, living cover

- When the cover loads it is drawn on a 20×20 canvas: the average colour tints the glass, the most vivid one becomes the
  accent, and a tiny k-means (4 clusters) gives the palette for the moving gradient. The colours are registered with
  CSS `@property`, so they cross-fade between songs.
- The moving background is four large radial gradients animated with `transform` only (GPU-friendly).
- The **living cover** is a WebGL fragment shader that offsets texture coordinates with a few sine waves, faded to zero
  near the edges so the border never moves. An earlier SVG `feTurbulence` version ran on the CPU and slowed the whole
  page; the shader costs almost nothing. It runs only while music plays.

### StandBy

A CSS class on `<body>`: the clock grows, the controls fade out, the window goes full screen once (leaving StandBy
does not leave full screen). Moving the mouse brings the buttons back.

## Translating the interface

All visible text is in `index.html` (labels, settings, messages) plus two strings in `main.swift` (menu items) and the
permission text in `Info.plist`. Replace them, run `./build.sh`, done.
