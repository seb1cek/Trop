# Trop (Personal Fork)

A free, open source YouTube Music client for iOS, forked from [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop). Built natively with SwiftUI and `libmpv` with synced lyrics, offline downloads, Google Cast, AirPlay, local audio import, and library sync.

<p>
	<img src=".github/assets/1.png" width="25%" alt="Homepage" />
	<img src=".github/assets/2.png" width="25%" alt="Player" />
	<img src=".github/assets/3.png" width="25%" alt="Queue" />
</p>

## Highlights

- **Native YouTube Music client** - browse, search, and stream tracks from YouTube Music with `libmpv`.
- **SponsorBlock** - optional skipping of non-music sections, intros, and outros.
- **Synced lyrics** - word- and line-synced lyrics from BetterLyrics, Paxsenix, LRCLIB, Musixmatch, Netease, Kugou, and Genius, with per-song offset adjustment.
- **Library sync** - keep playlists, albums, artists, and podcasts in sync.
- **Offline downloads & local files** - save tracks for offline listening and import your own audio files (MP3, M4A, FLAC, WAV, AAC, OPUS).
- **Casting & playback** - Google Cast (with hardware volume forwarding), AirPlay 2, equalizer, audio normalization, and crossfade/Automix.
- **Shortcuts & recognition** - ShazamKit song recognition and Siri/App Intents shortcuts.

## Installation

Requires iOS 26 or later and a YouTube Music account (sign in through the in-app web view).

### SideStore / AltStore / Feather

Add this fork's nightly source, then install the latest build. Builds are unsigned, so your client re-signs them with your Apple ID:

```
https://github.com/seb1cek/Trop/releases/download/nightly/altstore.json
```

> **Note:** AltStore PAL is not supported.

Nightly builds are published on the [Releases page](../../releases) from the [Actions](../../actions) tab.

### Manual Installation

To build an unsigned IPA locally, run `./build_ipa.sh`; the output is `build/Trop.ipa`.

## Notable mentions

- [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop) - upstream project
- [InnerTubeX](https://github.com/MetrolistGroup/innertubex) - eXtended InnerTube API library for Kotlin
- [zemer-cipher](https://github.com/ZemerTeam/zemer-cipher) - YouTube cipher deobfuscation and PoToken generation
- [Metrolist](https://github.com/MetrolistGroup/Metrolist) - YouTube Music client for Android

## Disclaimer

This repository is an independent, unofficial fork provided as-is for personal and educational purposes.

- **No affiliation:** Trop is not affiliated with, endorsed by, or sponsored by Google, YouTube, Apple, Shazam, or any other mentioned service. All trademarks belong to their respective owners.
- **No hosted media:** This project does not host, upload, or distribute any audio, video, or lyrics content. All media is streamed directly from third-party services at the user's request.
- **Terms of Service:** Third-party clients accessing YouTube Music may violate YouTube's Terms of Service. Users are solely responsible for how they use this software and any associated account risk.

## License

This repository is licensed under the [GNU General Public License v3.0 (GPLv3)](LICENSE.txt), preserving the license and attribution of the upstream [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop) project.
