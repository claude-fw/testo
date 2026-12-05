# Testo

**Synced lyrics for Spotify on the Mac — line by line, Apple-style.**

Testo is a small menu-bar app for macOS. While a song plays in the Spotify desktop app, it shows the lyrics next to
the cover and keeps the line being sung in place, scrolling smoothly as the song goes on. No karaoke word highlighting,
no blocky jumps: just the current line, clearly readable, with the others fading around it.

![Lyrics view with the cover on the left and synced lyrics on the right](docs/images/lyrics.png)

> The interface is in Italian (the app was built for an Italian listener). Everything is plain HTML/CSS in one file,
> so translating it is easy — see [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md).

## Features

- **Synced lyrics** from [LRCLIB](https://lrclib.net), a free, community-run lyrics archive. Results are cached on disk,
  so a song is fetched only once.
- **Honest matching**: only the same artist and title are accepted. When the exact version is missing, Testo falls back
  to (and tells you about) another version of the same song, a slowed/sped-up version with retimed lines, or plain
  lyrics with estimated timing.
- **Click a line** to jump there in the song. Scroll freely with the mouse or trackpad; after a few seconds the view
  returns to the sung line.
- **Three scrolling styles**: *Riga* (the sung line stays put), *Pagina* (page turns), *Continuo* (slow continuous).
- **Player controls** as in iOS: previous / play-pause / next, seek bar, volume, shuffle, repeat, current audio output.
  Everything goes through Spotify itself, so the keyboard, Siri and the Spotify window stay in sync.
- **Cover view**: click the cover to switch between a big centred cover and cover + lyrics.
- **Backgrounds**: frosted glass tinted with the cover colour, light, black, or a slowly moving gradient built from the
  cover's palette.
- **Living cover** (optional): the artwork ripples gently like water, drawn on the GPU with WebGL.
- **StandBy**: full screen, big clock and date, cover and lyrics, controls hidden until you move the mouse.
- **Bluetooth delay compensation**, remembered per audio output.
- Opens by itself when Spotify starts, global shortcut **⌃⌥T**, optional current line in the menu bar, launch at login.

![StandBy: big clock, cover and lyrics](docs/images/standby.png)

## Requirements

- macOS 14 Sonoma or later (Apple silicon or Intel)
- The Spotify desktop app
- Xcode Command Line Tools to build (`xcode-select --install`)

## Build and run

```sh
git clone https://github.com/claude-fw/testo.git
cd testo
./build.sh            # builds Testo.app and copies it to ~/Applications
open ~/Applications/Testo.app
```

`./check.sh` builds without installing and runs quick checks (bundle, signature, page syntax and the lyrics
helpers; the last two need Node.js).

The first time, macOS asks whether Testo may control Spotify: choose **OK**. (If you missed it: System Settings ›
Privacy & Security › Automation › Testo › Spotify.)

`./pacchetto.sh` builds a universal (Apple silicon + Intel) copy and zips it to `~/Desktop/Testo.zip` with short
instructions in Italian, ready to give to a friend. Those builds are ad-hoc signed, so on another Mac the first launch
needs right-click › **Open**.

**Optional — stable signature.** macOS remembers permissions per code signature, and an ad-hoc signature changes at
every build. If you rebuild often, create a self-signed *Code Signing* certificate in Keychain Access
(Certificate Assistant › Create a Certificate…) and build with it:

```sh
SIGN_IDENTITY="My Code Signing Cert" ./build.sh
# or write the certificate name once in a file called .sign-identity (it is git-ignored)
```

## Using it

| Key | Action |
|---|---|
| ⌃⌥T | show / hide Testo from any app |
| space | play / pause |
| ← → | previous / next song |
| ↑ ↓ | volume |
| V | change view (cover · cover + lyrics · lyrics only) |
| F | full screen |
| S | StandBy |
| , | settings |
| esc | close |

The `testo://` URL scheme opens it from other apps or scripts: `testo://mostra` (show), `testo://nascondi` (hide),
`testo://cambia` (toggle), `testo://standby`.

**Pre-fetching a list of songs.** Testo downloads lyrics when a song plays. If the file
`~/Library/Application Support/Testo/testi/_preferiti.json` exists — a JSON array of
`{"id": "spotify:track:…", "titolo": "…", "artista": "…", "album": "…", "durata": seconds}` — it also fetches all of
them in the background, gently, and writes a coverage report to `_rapporto.json` in the same folder.

## Privacy

Testo has no account, no analytics and no server of its own. It talks to:

- **Spotify**, locally, through AppleScript (current song, position, playback commands);
- **lrclib.net**, to look up lyrics by title, artist, album and duration;
- **i.scdn.co**, Spotify's image server, to load the cover.

Lyrics and settings stay on your Mac (`~/Library/Application Support/Testo` and the app's preferences).

## How it works

A small Swift app hosts a single HTML page in a transparent `WKWebView`. File map, data flow and the reasoning behind
the smooth scrolling: [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md).

## Credits and licence

Lyrics: [LRCLIB](https://lrclib.net) and its contributors. Not affiliated with Spotify.
Code released under the [MIT licence](LICENSE).
