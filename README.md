<p align="center">
  <img src="Trop/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="96" height="96" alt="Trop App Icon" />
</p>

<h1 align="center">Trop (Personal Fork)</h1>

<p align="center">
  A free, open-source YouTube Music client for iOS, forked and extended from <a href="https://github.com/SwiftyMedia/Trop">SwiftyMedia/Trop</a>.<br />
  Built natively with SwiftUI and <code>libmpv</code> — featuring DJ Automix, 60 FPS word-synced lyrics, offline downloads, local audio import, ShazamKit, Recap stats, and Siri Shortcuts.
</p>

<p align="center">
  <a href="LICENSE.txt">GPLv3 License</a> ·
  <strong>iOS 26+</strong> ·
  <a href="https://github.com/SwiftyMedia/Trop">Upstream (SwiftyMedia/Trop)</a> ·
  <a href="../../releases">Nightly Releases</a>
</p>

## Screenshots

<p align="center">
  <img src=".github/assets/home.jpg" width="28%" alt="Home screen with glass Quick Picks" />
  <img src=".github/assets/player.jpg" width="28%" alt="Cinema full-bleed player with Automix" />
  <img src=".github/assets/lyrics.jpg" width="28%" alt="Synced lyrics with on-device translation" />
</p>

<p align="center">
  <sub>Illustrative UI previews of Home, Cinema Player (Automix), and Synced Lyrics + Translation using original placeholder artwork and fictional track names (no third-party copyrighted covers or Spotify Canvas video loops).</sub>
</p>

## Comparison: Classic Trop vs. This Fork

This fork tracks upstream [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop) via an automated sync workflow while adding 170+ commits of audio, UI, offline, and quality-of-life enhancements:

| Area | Classic [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop) | This Fork (`seb1cek/Trop`) |
| --- | --- | --- |
| **Playback & Transitions** | Standard `libmpv` streaming & basic crossfade | **DJ Automix** (Smart Auto, Club Bass Swap, 2-stage DJ Filter Wash, Echo Out, Tape Stop, Quick Cut, Silence Trim, Smart Outro, BPM Beat-Match, long-mix skip, live Automix badge & quick style switcher) |
| **Equalizer & Audio** | Global equalizer & audio normalization | **Per-Device Equalizer**, **Headphone Auto-EQ**, soft limiter, and `dynaudnorm` normalization fallback |
| **Lyrics** | Line-synced lyrics (Musixmatch, Netease, Kugou, LRCLIB, Genius) | **60 FPS word-by-word karaoke sweep** (TTML via Paxsenix & BetterLyrics prioritized), Apple Music-style blur/glow/morph UI, **on-device Lyrics Translation**, per-song offset overrides, Keep Screen Awake, and **Lyrics Share Cards** |
| **Player & UI** | Native SwiftUI player & themes | **Cinema full-bleed player**, ambient glass cards, Home/Explore glass bubbles & filters, Library 2×2 quick-access grid, **HD square iTunes artwork upgrade**, **Dark App Icon switcher**, **Driving Mode**, haptics, double-tap Like burst, shake gesture, and redesigned Settings with search |
| **Offline & Local Files** | Manual offline downloads | **Wi-Fi Smart Offline Cache**, **local audio import** (MP3, M4A, FLAC, WAV, AAC, OPUS), **Offline-Only Search** (auto-switches offline), **Retry Failed Downloads**, and disk-cached Home/Explore with track pre-resolving |
| **Queue & Session** | Queue management & history | **Queue Guard** confirmation, **Smart Shuffle** (artist spread), and automatic **session & timestamp restore** on launch |
| **Stats & Playlists** | Listening history | Local-only **Monthly Stats & Year Wrapped Recap** (with Share Cards) and GRDB-powered **Smart Playlists** |
| **Casting & Routing** | Google Cast & AirPlay | **Google Cast hardware volume forwarding**, AirPlay 2 route recovery, and **Google Cast analytics logging disabled** |
| **Integrations & System** | Discord Rich Presence, SponsorBlock | **ShazamKit** song recognition, **Siri / App Intents** shortcuts, Home Screen Quick Actions, **`trop://` universal link handler** (YouTube, Spotify, Apple Music, Shazam), instant **`song.link`** sharing & Discord button, and **JSON Settings Backup/Restore** |
| **Updates & Builds** | Stable releases & GitHub Actions | Auto-incrementing **Nightly SideStore/AltStore/Feather feed**, in-app **Update Checker**, Codemagic builds, and automated upstream sync |

## Highlights

- **Native YouTube Music client** — browse, search, and stream tracks with `libmpv`, pre-resolved queues, and instant disk-cached Home/Explore views.
- **DJ Automix & Audio Engine** — beat-matched and filter-washed transitions, per-device EQ, headphone Auto-EQ, soft limiter, and configurable sleep timer fade-out.
- **Word-Synced Lyrics & Translation** — 60 FPS word-level karaoke sweep across BetterLyrics, Paxsenix, LRCLIB, Musixmatch, Netease, Kugou, and Genius, with on-device translation, per-song offset tuning, and shareable lyric cards.
- **Offline-First & Local Library** — Wi-Fi Smart Offline Cache, automatic Offline-Only Search, retryable downloads, and local audio file import with metadata and artwork.
- **Local Stats & Smart Playlists** — private on-device Monthly Stats / Year Wrapped Recap and dynamic Smart Playlists powered by GRDB.
- **System Integrations** — ShazamKit recognition, Siri / App Intents, `trop://` universal music links, `song.link` sharing, Google Cast, AirPlay 2, SponsorBlock, and Discord Rich Presence.

## Installation

Requires **iOS 26 or later** and a YouTube Music account (sign in through the in-app web view).

### SideStore / AltStore / Feather

Add this fork's nightly source, then install the latest build. Builds are unsigned, so your sideloading client re-signs them with your Apple ID:

```text
https://github.com/seb1cek/Trop/releases/download/nightly/altstore.json
```

> **Note:** AltStore PAL is not supported.

Nightly IPA builds are published on the [Releases page](../../releases) from the [Actions](../../actions) tab.

### Manual Build

To build an unsigned IPA locally on macOS with Xcode, run:

```bash
./build_ipa.sh
```

The resulting IPA is written to `build/Trop.ipa`.

## Notable Mentions & Upstream Credits

- [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop) — original upstream project
- [InnerTubeX](https://github.com/MetrolistGroup/innertubex) — eXtended InnerTube API library for Kotlin
- [zemer-cipher](https://github.com/ZemerTeam/zemer-cipher) — YouTube cipher deobfuscation and PoToken generation
- [Metrolist](https://github.com/MetrolistGroup/Metrolist) — YouTube Music client for Android

## Legal, Disclaimer & Privacy

### Notice of Modification (GPLv3 §5)

This project is an independent, modified fork of [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop), modified by `seb1cek` in 2026. All modifications and their commit history are publicly documented in this repository, and the corresponding source code for all distributed builds is available here in compliance with GNU GPLv3 §§4–6.

### Disclaimer & Third-Party Trademarks

This software is provided for personal and educational use only:

- **No affiliation:** Trop and this fork are not affiliated with, endorsed by, sponsored by, or associated with Google, YouTube, YouTube Music, Apple, AirPlay, Siri, Shazam, Spotify, Discord, SponsorBlock, Odesli (`song.link`), or any lyrics provider. All product names, logos, and trademarks are the property of their respective owners.
- **No hosted media:** This repository does not host, upload, store, or distribute any copyrighted audio, video, lyrics, or artwork. All content is fetched or streamed directly from third-party services at the user's own request.
- **Terms of Service:** Accessing YouTube Music, Spotify, Discord, or other third-party services through an unofficial client may violate those services' Terms of Service. You are solely responsible for how you use this software and for any resulting account restrictions or other consequences.
- **No warranty (GPLv3 §§15–16):** This program is distributed in the hope that it will be useful, but **WITHOUT ANY WARRANTY**; without even the implied warranty of **MERCHANTABILITY** or **FITNESS FOR A PARTICULAR PURPOSE**. See [LICENSE.txt](LICENSE.txt) for full details.

### Privacy

Listening history, Monthly Stats / Recap, Smart Playlists, and JSON settings backups remain local on your device. Google Cast analytics logging is disabled in this fork. Optional third-party integrations (such as Discord Rich Presence, SponsorBlock, Odesli `song.link`, and lyrics providers) only contact their respective services when enabled or invoked by you.

## License

This repository is licensed under the **[GNU General Public License v3.0 (GPLv3)](LICENSE.txt)**, preserving the license, copyleft terms, and copyright attribution of the upstream [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop) project.
