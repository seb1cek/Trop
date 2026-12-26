<p align="center">
  <img src=".github/assets/banner.png" width="100%" alt="Trop — Native iOS YouTube Music Client" />
</p>

<p align="center">
  <img src="Trop/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="72" height="72" alt="Trop App Icon" />
</p>

<h1 align="center">Trop</h1>

<p align="center">
  A free, open-source, native YouTube Music client for iOS — forked and heavily extended from <a href="https://github.com/SwiftyMedia/Trop">SwiftyMedia/Trop</a>.<br />
  Built with SwiftUI, <code>libmpv</code>, and <code>ffmpeg-kit-next</code>, featuring Dynamic Island Live Activities, Home &amp; Lock Screen Widgets, DJ Automix, smart Audio/Video switching, 60 FPS word-synced lyrics with translation, offline-first listening, local stats, ListenBrainz scrobbling, ShazamKit, and Siri Shortcuts.
</p>

<p align="center">
  <a href="LICENSE.txt"><img src="https://img.shields.io/badge/License-GPLv3-blue.svg" alt="License: GPLv3" /></a>
  <img src="https://img.shields.io/badge/iOS-26%2B-000000?logo=apple&logoColor=white" alt="iOS 26+" />
  <img src="https://img.shields.io/badge/SwiftUI-libmpv-8C0616?logo=swift&logoColor=white" alt="SwiftUI + libmpv" />
  <a href="https://github.com/seb1cek/Trop/releases"><img src="https://img.shields.io/badge/Release-v0.2.2-brightgreen" alt="v0.2.2 Release" /></a>
  <a href="https://github.com/SwiftyMedia/Trop"><img src="https://img.shields.io/badge/Upstream-SwiftyMedia%2FTrop-informational" alt="Upstream SwiftyMedia/Trop" /></a>
  <a href="https://github.com/seb1cek/Trop/releases/tag/nightly"><img src="https://img.shields.io/badge/SideStore-Nightly%20Feed-purple" alt="Nightly SideStore Feed" /></a>
</p>

---

## Showcase

<p align="center">
  <img src=".github/assets/home.jpg" width="31%" alt="Home screen with Liquid Glass Quick Picks and Keep Listening carousel" />
  <img src=".github/assets/player.jpg" width="31%" alt="Cinema full-bleed player with live Automix badge" />
  <img src=".github/assets/lyrics.jpg" width="31%" alt="60 FPS word-synced lyrics with translation" />
</p>

<p align="center">
  <img src=".github/assets/library.jpg" width="31%" alt="Library tab with 2x2 Bento quick-access grid and filter chips" />
  <img src=".github/assets/appearance.jpg" width="31%" alt="Appearance settings with Themes, Pure Black OLED, Liquid Glass, and 12 accent colors" />
  <img src=".github/assets/equalizer.jpg" width="31%" alt="Per-Device Equalizer with 10-band curve and Soft Limiter" />
</p>

<p align="center">
  <img src=".github/assets/smart-playlists.jpg" width="31%" alt="Dynamic Smart Playlists auto-mix cards powered by GRDB" />
  <img src=".github/assets/settings.jpg" width="31%" alt="Redesigned Settings with search and quick playback tiles" />
  <img src=".github/assets/recap.jpg" width="31%" alt="Local Monthly Stats and Year Wrapped Recap view" />
</p>

<p align="center">
  <sub><em>Row 1 shows illustrative UI previews; Rows 2–3 are real iOS simulator captures. All artwork, track names, and listening stats are original fictional placeholders (no copyrighted third-party album covers, artist names, or Spotify Canvas video loops).</em></sub>
</p>

### Adaptive App Icons (Light & Dark / Tinted)

<p align="center">
  <img src="Trop/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="96" height="96" alt="Trop Light App Icon" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="Trop/Assets.xcassets/AppIcon.appiconset/DarkAppIcon.png" width="96" height="96" alt="Trop Dark and Tinted App Icon" />
</p>

<p align="center">
  <sub>Light icon (left) and Dark / Tinted icon (right) — switchable inside <strong>Settings → Appearance</strong>.</sub>
</p>

---

## From Base `SwiftyMedia/Trop` to `seb1cek/Trop v0.2.2`

This fork branches from upstream [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop) (`f1ffad4`, *Feat/parity #43*) and tracks upstream fixes via an automated weekly sync workflow. As of **v0.2.2**, `seb1cek/Trop` builds on **v0.2.0** (185+ commits, 49+ non-`[skip ci]` feature commits, 12+ new Swift modules, and synced upstream fixes including `SwiftyTube 0.1.7`) with **Dynamic Island / Lock Screen Live Activities**, **Home & Lock Screen Widgets**, the **`5a12a96` Home speedup & pull-to-refresh port**, and the **Liquid Glass Surfaces** fix.

| Area | Classic [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop) | `seb1cek/Trop` v0.2.2 |
| --- | --- | --- |
| **Live Activities & Widgets** | None | **Dynamic Island & Lock Screen Live Activity** (artwork, live synced lyrics + translation, `MIX` badge, live progress timer, compact `< 160 pt` layout, background `AppIntents` controls, force-quit dismissal) and **Small / Medium / Large Home & Lock Screen Widgets** |
| **Playback & DJ Automix** | Standard `libmpv` streaming & basic crossfade | **DJ Automix**: Smart Auto / Smart DJ, Club Bass Swap, 2-stage DJ Filter Wash, Echo Out, Tape Stop, Quick Cut, Silence Trim, Smart Outro, BPM Beat-Match, long-mix skip, volume-spike tail fix, live Automix badge & quick style switcher |
| **Audio / Video Switching** | Separate manual video playback | **Smart Audio/Video toggle** capsule inside the player & player menu (`vid=no` + `video-remove` keeping exact position & queue), **`VideoWarmPolicy` saver mode** (auto-suspends video on Low Data Mode or Low Power + cellular), and live **audio quality / offline badge** |
| **Equalizer & Audio Engine** | Global equalizer & basic normalization | **Per-Device Equalizer** (saved per audio route), **Headphone Auto-EQ**, soft limiter, `dynaudnorm` 75 ms fallback, **Driving Mode**, and configurable sleep timer fade-out |
| **Lyrics & Translation** | Line-synced lyrics (Musixmatch, Netease, Kugou, LRCLIB, Genius) | **60 FPS word-by-word karaoke sweep** (TTML nested spans via Paxsenix & BetterLyrics prioritized), Apple Music-style blur/glow/morph UI, **on-device Apple Translation** with **online fallback** (`translate.googleapis.com`, incl. Czech/Slovak), **persistent translation cache** (up to 400 tracks), inline **Translate Menu** (8 quick languages), inline `-0.5s` / `+0.5s` / reset offset controls, Keep Screen Awake, and **Lyrics Share Cards** |
| **Player, UI & Themes** | Native SwiftUI player & accent colors | **Cinema full-bleed player**, **Liquid Glass / Translucent surface toggle** with live preview, **Pure Black (OLED)** dark mode, adjustable **Mesh Intensity** slider (0–100%), redesigned **Quick Picks** & chip cards, Home/Explore glass bubbles & filters, **Dark App Icon switcher**, **HD square iTunes artwork upgrade**, haptics, double-tap Like burst, shake gesture, row swipe actions, and redesigned Settings with search |
| **Offline, Library & Local Audio** | Manual offline downloads | **Library Bento Grid** quick access, **`.offline` filter chip**, **Playlist offline-only toggle**, **Queue batch `Save (N)` download**, **`SmartOfflineCache`** (unmetered Wi-Fi + configurable storage limit: Unlimited / 1 / 2 / 5 / 10 GB), **local audio import** (MP3, M4A, FLAC, WAV, AAC, OPUS with `LOCAL` badge), **Retry Failed Downloads**, GRDB-powered **Smart Playlists**, and disk-cached Home/Explore with track pre-resolving |
| **Search & Discovery** | Standard YouTube Music search | **Direct song matches shown first**, **text-only search history**, and **Offline-Only Search** (automatically activates offline via `NWPathMonitor`) |
| **Queue, Stats & Scrobbling** | Queue management & listening history | **Queue Guard** confirmation, **Smart Shuffle** (artist spread), automatic **session & timestamp restore** on launch, local-only **Monthly Stats & Year Wrapped Recap** (with Share Cards), and **ListenBrainz scrobbling & cross-device Recap sync** |
| **Casting, Routing & Integrations** | Google Cast, AirPlay, Discord Rich Presence, SponsorBlock | **Google Cast hardware volume forwarding**, **Google Cast analytics logging disabled**, **AirPlay 2 route recovery**, **ShazamKit** song recognition, **Siri / App Intents** shortcuts, Home Screen Quick Actions, **`trop://` universal music links** (YouTube, Spotify, Apple Music, Shazam), instant **`song.link` sharing** & Discord button, **JSON Settings Backup/Restore**, and in-app **Update Checker** |
| **Upstream Sync & Stability** | Periodic upstream releases | Synced upstream fixes (playlists, metadata, live streams, Match Artwork, **`SwiftyTube 0.1.7`**), strict Swift 6 concurrency fixes, **GitHub Actions `Release` & `Nightly`**, **`SwiftLint`**, weekly **`Upstream Sync Check`**, and **Codemagic M2** builds |

---

## v0.2.2 Highlights (What's New since `v0.2.0`)

Includes commits `23d5652`, `14c6982`, and `1ae4878`:

- **Dynamic Island & Lock Screen Live Activity (`TropWidgetsExtension`)** — Displays Now Playing artwork, live synced lyrics with optional translations, a high-contrast single-line **`MIX`** Automix badge, a live timer progress bar, and background playback/Automix controls powered by `AppIntents` (`AudioPlaybackIntent` + `LiveActivityIntent` with `Metadata.appintents`). Uses a compact `< 160 pt` layout to prevent clipping, resolves parent `.app` `ALTAppGroups` plus an inline artwork fallback (`<= 1,800` B JPEG) for SideStore compatibility, reloads lyrics immediately when toggled mid-song, clears stale artwork between tracks, and dismisses cleanly on force-quit (`applicationWillTerminate`).
- **Home Screen & Lock Screen Widgets** — Adds **Small / Medium / Large Now Playing** widgets (with Up Next and Recently Played), a **Quick Actions** hub (Resume/Pause, ShazamKit Recognize, Liked Songs, Smart Shuffle), and **Circular / Rectangular Lock Screen** accessories.
- **Faster Home & Pull-to-Refresh Fix** — Ports the Home startup and pull-to-refresh improvements from upstream [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop) (`5a12a96`) while preserving `SwiftyTube 0.1.7` (`73f701f`), `trop_home_cache.json` disk caching, parallel local/network loading, and first-3 Quick Picks pre-warming.
- **Liquid Glass Surfaces Toggle Fix** — Delivers a clear visual distinction between native iOS 26 Liquid Glass and calm Solid Matte cards across Home, Library, Search, Recap, Settings, and selection sheets, backed by a colorful gradient live preview inside **Settings → Appearance**.

---

## v0.2.0 Release Highlights

- **Smart Audio/Video Switch & Saver Policy** — Seamlessly toggle between `Audio` and `Video` inside the full player or menu sheet without losing playback position or queue state. `VideoWarmPolicy` automatically suspends video decoding on constrained networks or when cellular + Low Power Mode are active, accompanied by a subtle leaf indicator and live codec/bitrate/offline badge beneath the scrubber.
- **Liquid Glass, Pure Black OLED & Mesh Intensity** — Switch between Liquid Glass and translucent surfaces with live preview, enable **Pure Black (OLED)** backgrounds in dark mode, fine-tune **Mesh Intensity** (0–100%), and enjoy redesigned Quick Picks, chip cards, 44 pt touch targets, and subtle mini-player/swatch haptics.
- **Offline-First Library & Queue Batch Saving** — Redesigned Library Bento Grid with a dedicated `.offline` filter chip, per-playlist **offline-only mode**, one-tap **`Save (N)`** batch downloads in the queue header with live progress, and **`SmartOfflineCache`** storage limits (`Unlimited`, `1`, `2`, `5`, or `10` GB) with improved unmetered Wi-Fi detection.
- **Enhanced Lyrics Translation & Offset Controls** — Prioritizes Apple's on-device Translation framework and automatically falls back to `translate.googleapis.com` when on-device packs are unavailable or unsupported (including Czech and Slovak). Translations are cached locally (up to 400 songs), controlled via an inline **Translate Menu** (8 quick languages), and paired with inline **`-0.5s` / `+0.5s` / reset** offset buttons.
- **Search & Discovery Polish** — Shows direct song matches first and keeps clean, text-only search history.
- **ListenBrainz & Cross-Device Recap** — Connect your ListenBrainz account to scrobble listens and sync Recap statistics across devices.
- **Upstream Fixes & Concurrency Hardening** — Incorporates 5 synced fixes from `SwiftyMedia/Trop` (playlists, metadata, live streams, Match Artwork, and `SwiftyTube 0.1.7`), plus Swift 6 strict-concurrency fixes across `CrossfadeController`, `PerDeviceEqualizer`, `SongSelection`, and `View+App`.
- **Automatic In-App Update Check** — Automatically checks for newer releases when opening Settings and surfaces a green **Update** badge on **About Trop**.

---

## Installation & Updates

### Requirements

- **iOS 26.0 or later**
- A YouTube Music account (sign in via the in-app web view; browsing/search/local files work seamlessly)

### SideStore / AltStore / Feather

All published IPAs are **unsigned**. SideStore, AltStore, and Feather automatically re-sign the app with your Apple ID.

**Release Source (`v0.2.2` and stable releases):**

```text
https://raw.githubusercontent.com/seb1cek/Trop/main/altstore.json
```

**Nightly Feed (bleeding-edge pre-releases):**

```text
https://github.com/seb1cek/Trop/releases/download/nightly/altstore.json
```

> **SideStore Extensions Tip:** When installing or refreshing Trop in SideStore with a personal Apple ID, choose **Keep App Extensions (Use Main Profile)** so `TropWidgetsExtension` (Dynamic Island Live Activity and Home/Lock Screen Widgets) installs cleanly alongside the main app.

> **Note:** AltStore PAL is **not** supported.

Prebuilt IPAs are attached to the [Releases page](https://github.com/seb1cek/Trop/releases) and built via [GitHub Actions](https://github.com/seb1cek/Trop/actions).

### Manual Build (macOS + Xcode)

To build an unsigned IPA locally on macOS with Xcode and Python 3:

```bash
chmod +x ./build_ipa.sh
./build_ipa.sh
```

The script automatically generates localized `.strings` files, builds or restores `ffmpeg-kit-next` (`v9.0.0`) with `fk_`-prefixed frameworks to avoid case-insensitive collisions with `MPVKit`, patches Swift runtime rpaths, and writes the unsigned archive to:

```text
build/Trop.ipa
```

### CI Workflows & Secrets

| Workflow | Trigger | Purpose |
| --- | --- | --- |
| `Release` (`.github/workflows/release.yml`) | Manual (`workflow_dispatch`, optional `version`) | Builds `build/Trop.ipa`, publishes a tagged GitHub release, and updates `altstore.json` & `MARKETING_VERSION` |
| `Nightly Build` (`.github/workflows/nightly.yml`) | Manual (`workflow_dispatch`) | Publishes unsigned nightly `Trop.ipa` + `altstore.json` to the `nightly` pre-release tag |
| `Upstream Sync Check` (`.github/workflows/sync-upstream.yml`) | Weekly cron (`17 6 * * 1`) & manual | Checks `SwiftyMedia/Trop:main` and opens a draft PR on `upstream-sync` if the merge is clean |
| `SwiftLint` (`.github/workflows/lint.yml`) | Pull requests / pushes | Enforces repository Swift style rules |
| Codemagic (`codemagic.yaml`) | Push to `main` (`mac_mini_m2`) | Alternate macOS M2 build pipeline skipping `[skip ci]` metadata commits |

> **Discord Social SDK Secret:** To bundle Discord Rich Presence in your own fork's CI builds, configure the repository secret **`DISCORD_SOCIAL_SDK_URL`** pointing to your Discord Social SDK archive (cached automatically by `.github/actions/fetch-discord-sdk`).

---

## Project Architecture & Key Files

### New Modules Added in This Fork (12 Swift Files)

| File | Responsibility |
| --- | --- |
| `Trop/History/RecapView.swift` | Local Monthly Stats & Year Wrapped Recap dashboard and Share Card renderer |
| `Trop/ListenBrainz/ListenBrainzService.swift` | ListenBrainz scrobbling client and cross-device Recap sync |
| `Trop/Settings/ListenBrainzSettingsView.swift` | ListenBrainz account configuration and sync preferences |
| `Trop/Library/SmartPlaylistsView.swift` | GRDB-powered dynamic Smart Playlists |
| `Trop/Audio/Lyrics/LyricsShareCardSheet.swift` | Shareable, styled lyric card generator |
| `Trop/Search/SongRecognizerView.swift` | ShazamKit song recognition sheet |
| `Trop/Utilities/MusicLinkHandler.swift` | `trop://` universal link parser (YouTube, Spotify, Apple Music, Shazam) |
| `Trop/Audio/DrivingModeView.swift` | Simplified high-contrast Driving Mode player interface |
| `Trop/Utilities/TropAppIntents.swift` | Siri & Shortcuts App Intents integration |
| `Trop/Services/SmartOfflineCache.swift` | Wi-Fi-aware automatic offline caching with configurable GB storage limit |
| `Trop/Audio/PerDeviceEqualizer.swift` | Per-route equalizer presets and Headphone Auto-EQ manager |
| `Trop/Utilities/QuickActionsManager.swift` | iOS Home Screen Quick Actions and force-quit Live Activity cleanup |
| `Trop/Services/LiveActivityManager.swift` | ActivityKit Live Activity lifecycle, lyrics sync, and WidgetKit snapshot bridge |
| `TropShared/` | Shared `ActivityAttributes`, App Group store, inline artwork encoder, and `AppIntents` |
| `TropWidgetsExtension/` | Dynamic Island, Lock Screen Live Activity, and Home/Lock Screen WidgetKit extension |

### Core Directory Layout

```text
Trop/
├── Audio/            # libmpv PlayerController, VideoWarmPolicy, DJ Automix, EQ, Driving Mode,
│   ├── Cast/         #   Google Cast integration (analytics disabled)
│   ├── Comments/     #   Track comments UI & service
│   ├── Lyrics/       #   LyricsManager, 60 FPS word-synced view, Share Cards, Providers/, Romanizer/
│   └── PlayerController/
├── Auth/             # In-app YouTube Music web-view sign-in
├── Canvas/           # Looping canvas artwork renderer (disabled during external playback)
├── Components/       # Shared Liquid Glass / OLED surfaces, FilterChipBar, selection rows
├── Database/         # GRDB schema, history, offline records, and migrations
├── Detail/           # Album, Artist, and Playlist detail views (incl. offline-only toggle)
├── Discord/          # Optional Discord Rich Presence integration
├── Explore/          # Explore feed with glass bubbles & disk caching
├── History/          # Listening history and local RecapView
├── Home/             # Home feed, redesigned Quick Picks & Keep Listening
├── Library/          # Library Bento Grid, SmartPlaylistsView, local audio import
├── ListenBrainz/     # Scrobbling & cross-device Recap sync
├── Search/           # Direct-match search, Offline-Only Search, ShazamKit recognizer
├── Services/         # DownloadManager, SmartOfflineCache, SyncBridge, LikeStore, LibraryOrganizer
├── Settings/         # Appearance, Player, Lyrics, Downloads, Integrations, Backup, Update Checker
├── SponsorBlock/     # Optional SponsorBlock segment skipping
└── Utilities/        # App Intents, Quick Actions, MusicLinkHandler, view helpers
languages/            # Source localization JSON catalogs (en.json, zh.json)
scripts/              # Localization generator (generate_localizations.py)
```

---

## Localization & Contributing

Contributions, bug reports, and translations are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.

- Translations live in [`languages/`](languages/) (`en.json`, `zh.json`).
- Run `python3 scripts/generate_localizations.py` to regenerate iOS `.lproj/Localizable.strings` files after updating translation JSON files. (This script also runs automatically inside `./build_ipa.sh`.)
- Keep pull requests focused, follow `.swiftlint.yml` conventions, and avoid adding copyrighted media assets.

---

## Credits & Notable Mentions

### Upstream & Inspiration

- [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop) — Original upstream iOS YouTube Music client by **`686udjie`** (including the `5a12a96` Home loading & pull-to-refresh improvements ported in `v0.2.2`)
- [InnerTubeX](https://github.com/MetrolistGroup/innertubex) — eXtended InnerTube API library for Kotlin
- [zemer-cipher](https://github.com/ZemerTeam/zemer-cipher) — YouTube cipher deobfuscation and PoToken generation
- [Metrolist](https://github.com/MetrolistGroup/Metrolist) — YouTube Music client for Android

### Core Libraries & SDKs

- [MPVKit](https://github.com/mpvkit/MPVKit) (`1.0.0`) — `libmpv` playback engine for iOS
- [ffmpeg-kit-next](https://github.com/arthenica/ffmpeg-kit-next) (`v9.0.0`) — FFmpeg XCFrameworks (renamed with `fk_` prefix during bundling)
- [SwiftyTube](https://github.com/SwiftyMedia/SwiftyTube) (`0.1.7`) & [SwiftyJS](https://github.com/SwiftyMedia/SwiftyJS) (`0.0.1`) — InnerTube & JS extraction layer
- [GRDB.swift](https://github.com/groue/GRDB.swift) (`6.29.3`) — SQLite toolkit powering local history, offline metadata, and Smart Playlists
- [Nuke](https://github.com/kean/Nuke) (`12.9.0`) — Image loading and caching pipeline
- [Marquee](https://github.com/SwiftUIKit/Marquee) (`0.3.0`) — Smooth scrolling track titles
- [Google Cast iOS SDK](https://github.com/googlecast/google-cast-ios-sdk) (`4.8.6`) — Chromecast casting (with analytics logging disabled)
- [Discord Social SDK](https://discord.com/developers/docs/developer-tools/social-sdk) — Optional Rich Presence integration (fetched in CI via `DISCORD_SOCIAL_SDK_URL`)
- [SponsorBlock](https://sponsor.ajay.app) — Optional crowd-sourced non-music segment skipping

### Lyrics Providers

BetterLyrics, Paxsenix, LRCLIB, LRCred, Musixmatch, Netease, Kugou, Genius, SimpMusic, Unison, and YouTube Music Lyrics.

---

## Legal, Compliance, Disclaimer & Privacy

### Notice of Modification (GNU GPLv3 §5)

This repository is an independent, modified fork of **[SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop)**, modified by **`seb1cek`** in **2026**. All modifications and their commit history are publicly documented in this repository, and the corresponding source code for all distributed builds is made available here in compliance with **GNU GPLv3 §§4–6**.

### No Affiliation & Third-Party Trademarks

Trop and this fork are **not affiliated with, endorsed by, sponsored by, or associated with** Google, YouTube, YouTube Music, Apple, iOS, AirPlay, Dynamic Island, Live Activities, WidgetKit, Siri, Shazam, ShazamKit, Spotify, Discord, ListenBrainz, SponsorBlock, Odesli (`song.link`), LRCLIB, Musixmatch, Netease, Kugou, Genius, BetterLyrics, Paxsenix, or any other third-party service or lyrics provider. All product names, logos, service marks, and trademarks belong to their respective owners and are referenced solely to describe interoperability.

### No Hosted Media, DMCA & Terms of Service

- **No hosted media:** This repository and its releases do **not** host, upload, mirror, store, or distribute any copyrighted audio, video, lyrics, or album artwork. All screenshots and showcase graphics use original fictional placeholder artwork and track names.
- **Direct third-party access:** All media, lyrics, and metadata are fetched or streamed directly from third-party services at the user's explicit request, or imported from files the user already owns locally.
- **User responsibility & Terms of Service:** Using an unofficial client to access YouTube Music, Spotify, Discord, or other third-party services may violate those services' Terms of Service. You are solely responsible for your use of this software, ensuring you have the right to access or cache any content, and accepting any account restrictions or other consequences.
- **DMCA / Takedown notices:** Because no copyrighted media is hosted or served by this project, takedown requests regarding streamed content should be directed to the originating third-party platform.

### Privacy Summary

- **Local-first by default:** Listening history, Monthly Stats / Year Wrapped Recap, Smart Playlists, offline downloads, lyrics translation cache, Live Activity / Widget snapshots and artwork thumbnails (stored inside the local App Group container and ActivityKit with zero telemetry), and JSON settings backups remain stored **locally on your device**.
- **Google Cast analytics disabled:** Built-in Google Cast SDK analytics/telemetry logging is explicitly disabled in this fork.
- **No tracking or ads:** This app contains no advertising SDKs, behavioral analytics, or developer-operated tracking servers.
- **Optional & user-triggered network requests:** External services are contacted only when required for playback or when you enable or trigger the corresponding feature:
  - **YouTube / YouTube Music (InnerTube)** — account sign-in, browsing, search, streaming, and requested downloads.
  - **Lyrics providers** (BetterLyrics, Paxsenix, LRCLIB, LRCred, Musixmatch, Netease, Kugou, Genius, SimpMusic, Unison, YouTube Music) — when fetching lyrics for the playing track.
  - **Online lyrics translation fallback (`translate.googleapis.com`)** — only when lyrics translation is turned on and Apple's on-device Translation framework is unavailable or returns no translation for the selected language.
  - **iTunes Search API** — only when upgrading or matching square HD album artwork.
  - **ListenBrainz** — only when configured with your ListenBrainz token for scrobbling or cross-device Recap sync.
  - **Discord Rich Presence** — only when enabled and linked to your Discord account.
  - **SponsorBlock** — only when enabled to skip non-music segments.
  - **Odesli (`song.link`)** — only when you invoke link sharing.
  - **GitHub API** — only for the in-app Update Checker comparing your installed version against published releases.

### No Warranty (GNU GPLv3 §§15–16)

This program is distributed in the hope that it will be useful, but **WITHOUT ANY WARRANTY**; without even the implied warranty of **MERCHANTABILITY** or **FITNESS FOR A PARTICULAR PURPOSE**. See [LICENSE.txt](LICENSE.txt) for the full terms.

---

## License

This repository is licensed under the **[GNU General Public License v3.0 (GPLv3)](LICENSE.txt)**, preserving the license, copyleft terms, and copyright attribution of the upstream [SwiftyMedia/Trop](https://github.com/SwiftyMedia/Trop) project.
