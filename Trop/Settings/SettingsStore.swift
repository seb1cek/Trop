//
//  SettingsStore.swift
//  Trop
//
//  Created by 686udjie on 20/08/2026.
//

import SwiftUI

protocol SettingsOption: CaseIterable, Hashable, Identifiable, RawRepresentable where RawValue == String {
    var displayName: String { get }
}

enum ShakeAction: String, CaseIterable, Identifiable, SettingsOption {
    case off
    case skipNext
    case shuffleQueue

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return "Off"
        case .skipNext: return "Skip to Next Track"
        case .shuffleQueue: return "Shuffle Queue"
        }
    }
}

enum AutomixStyle: String, CaseIterable, Identifiable, SettingsOption {
    case smart
    case club
    case smooth
    case echoOut
    case tapeStop
    case quick

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .smart: return "Smart DJ (Auto)"
        case .club: return "Club Bass Swap"
        case .smooth: return "Smooth Filter"
        case .echoOut: return "Echo Out"
        case .tapeStop: return "Tape Stop"
        case .quick: return "Quick Cut"
        }
    }

    /// Default transition length when the Crossfade slider is at 0
    var defaultDuration: TimeInterval {
        switch self {
        case .smart: return 8
        case .club: return 8
        case .smooth: return 8
        case .echoOut: return 7
        case .tapeStop: return 5
        case .quick: return 4
        }
    }

    /// Resolves `.smart` to a concrete DJ effect deterministically per track pair
    func resolved(for videoId: String, nextVideoId: String) -> AutomixStyle {
        guard self == .smart else { return self }
        let choices: [AutomixStyle] = [.club, .smooth, .echoOut, .club, .tapeStop]
        let hash = (videoId + nextVideoId).unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        return choices[abs(hash) % choices.count]
    }
}
enum ThemeMode: String, CaseIterable, Identifiable, SettingsOption {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

enum PlayerBackgroundStyle: String, CaseIterable, Identifiable, SettingsOption {
    case dynamic
    case solid

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .dynamic: return "Album Art"
        case .solid: return "Solid"
        }
    }
}

enum LyricsAlignment: String, CaseIterable, Identifiable, SettingsOption {
    case left
    case center
    case right

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .left: return "Left"
        case .center: return "Center"
        case .right: return "Right"
        }
    }

    var iconName: String {
        switch self {
        case .left: return "text.alignleft"
        case .center: return "text.aligncenter"
        case .right: return "text.alignright"
        }
    }

    var textAlignment: Alignment {
        switch self {
        case .left: return .leading
        case .center: return .center
        case .right: return .trailing
        }
    }

    var multilineTextAlignment: TextAlignment {
        switch self {
        case .left: return .leading
        case .center: return .center
        case .right: return .trailing
        }
    }
}

/// Order of albums, artists and playlists in the library
enum LibraryCollectionSort: String, CaseIterable, Identifiable, SettingsOption {
    case name
    case nameDescending
    case recentlyAdded

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .name: return "Name (A–Z)"
        case .nameDescending: return "Name (Z–A)"
        case .recentlyAdded: return "Recently Added"
        }
    }
}

extension AudioQuality: SettingsOption {
    public var displayName: String {
        switch self {
        case .auto: return "Auto"
        case .high: return "High"
        case .medium: return "Medium"
        case .low: return "Low"
        }
    }
}

extension DownloadQuality: SettingsOption {
    public var displayName: String {
        switch self {
        case .auto: return "Auto"
        case .high: return "High (128–192 kbps)"
        case .standard: return "Standard (64–96 kbps)"
        }
    }
}

struct AccentPreset: Identifiable, Hashable {
    let name: String
    let color: Color

    var id: String { name }

    static let all: [AccentPreset] = [
        AccentPreset(name: "Red", color: Color(red: 0.91, green: 0.22, blue: 0.22)),
        AccentPreset(name: "Blue", color: Color(red: 0, green: 0.48, blue: 1)),
        AccentPreset(name: "Orange", color: Color(red: 0.95, green: 0.45, blue: 0.13)),
        AccentPreset(name: "Amber", color: Color(red: 0.98, green: 0.70, blue: 0.15)),
        AccentPreset(name: "Green", color: Color(red: 0.18, green: 0.72, blue: 0.32)),
        AccentPreset(name: "Teal", color: Color(red: 0.12, green: 0.65, blue: 0.60)),
        AccentPreset(name: "Cyan", color: Color(red: 0.15, green: 0.70, blue: 0.90)),
        AccentPreset(name: "Purple", color: Color(red: 0.60, green: 0.35, blue: 0.90)),
        AccentPreset(name: "Pink", color: Color(red: 0.94, green: 0.35, blue: 0.66)),
        AccentPreset(name: "Indigo", color: Color(red: 0.33, green: 0.40, blue: 0.95)),
        AccentPreset(name: "Lime", color: Color(red: 0.55, green: 0.75, blue: 0.20)),
        AccentPreset(name: "Brown", color: Color(red: 0.62, green: 0.43, blue: 0.30))
    ]
}

@Observable
final class SettingsStore {
    static let shared = SettingsStore()

    // MARK: - Appearance

    var themeMode: ThemeMode {
        didSet { Self.defaults.set(themeMode.rawValue, forKey: Keys.themeMode) }
    }

    /// The accent the whole app tints with
    var accentColor: Color { palette?.accent ?? presetAccentColor }

    var onAccentColor: Color { palette?.onAccent ?? Self.label(on: presetAccentColor) }

    /// White, unless it falls under WCAG's 3:1 for icons and large text, as on Amber
    private static func label(on color: Color) -> Color {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: nil)
        func linear(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return 1.05 / (luminance + 0.05) >= 3 ? .white : .black
    }

    /// The picked preset's color, also the theme's seed while the artwork gives none
    private var presetAccentColor: Color {
        AccentPreset.all.first { $0.name == accentName }?.color ?? AccentPreset.all[0].color
    }

    var accentName: String {
        didSet {
            Self.defaults.set(accentName, forKey: Keys.accentName)
            refreshPalette()
        }
    }

    /// Colors the whole app from the playing song's artwork, Material You style
    var matchArtwork: Bool {
        didSet {
            Self.defaults.set(matchArtwork, forKey: Keys.matchArtwork)
            refreshPalette()
        }
    }

    /// Uses native iOS 26 Liquid Glass surfaces when enabled, or calm translucent cards when disabled
    var useLiquidGlass: Bool {
        didSet { Self.defaults.set(useLiquidGlass, forKey: Keys.useLiquidGlass) }
    }

    /// Uses true black (#000000) backgrounds in Dark Mode for OLED screens
    var pureBlackOLED: Bool {
        didSet { Self.defaults.set(pureBlackOLED, forKey: Keys.pureBlackOLED) }
    }

    /// Intensity (0.0...1.0) of the drifting mesh gradient behind the full player
    var meshBackgroundIntensity: Double {
        didSet { Self.defaults.set(meshBackgroundIntensity, forKey: Keys.meshBackgroundIntensity) }
    }

    /// Set by NowPlaying; nil when the artwork has no usable color
    var artworkSeedColor: UIColor? {
        didSet { refreshPalette() }
    }

    /// The artwork theme's colors; nil keeps the system look
    private(set) var palette: ThemePalette?

    /// Changes with the effective accent, for menu pickers that only repaint their tint when rebuilt
    var accentIdentity: String { palette?.id ?? accentName }

    private func refreshPalette() {
        palette = matchArtwork ? ThemePalette(seed: artworkSeedColor ?? UIColor(presetAccentColor)) : nil
    }

    var playerBackgroundStyle: PlayerBackgroundStyle {
        didSet { Self.defaults.set(playerBackgroundStyle.rawValue, forKey: Keys.playerBackgroundStyle) }
    }

    var preferredColorScheme: ColorScheme? {
        switch themeMode {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var defaultTab: Int {
        didSet { Self.defaults.set(defaultTab, forKey: Keys.defaultTab) }
    }

    // MARK: - Lyrics appearance

    var lyricsFontSize: Double {
        didSet { Self.defaults.set(lyricsFontSize, forKey: Keys.lyricsFontSize) }
    }

    var lyricsAlignment: LyricsAlignment {
        didSet { Self.defaults.set(lyricsAlignment.rawValue, forKey: Keys.lyricsAlignment) }
    }

    /// Shifts lyric timing by this many seconds (positive = later, negative = earlier).
    var lyricsOffsetSeconds: Double {
        didSet { Self.defaults.set(lyricsOffsetSeconds, forKey: Keys.lyricsOffsetSeconds) }
    }

    /// Optional per-track lyric timing overrides keyed by videoId.
    var perSongLyricsOffsets: [String: Double] {
        didSet { Self.defaults.set(perSongLyricsOffsets, forKey: Keys.perSongLyricsOffsets) }
    }

    func effectiveLyricsOffset(for videoId: String?) -> Double {
        if let videoId, let override = perSongLyricsOffsets[videoId] {
            return override
        }
        return lyricsOffsetSeconds
    }

    func setLyricsOffset(_ offset: Double, for videoId: String?) {
        guard let videoId, !videoId.isEmpty else {
            lyricsOffsetSeconds = offset
            return
        }
        var updated = perSongLyricsOffsets
        if offset == 0 {
            updated.removeValue(forKey: videoId)
        } else {
            updated[videoId] = offset
        }
        perSongLyricsOffsets = updated
    }

    /// Shows a progress ring during long instrumental gaps in synced lyrics.
    var showIntervalIndicator: Bool {
        didSet { Self.defaults.set(showIntervalIndicator, forKey: Keys.showIntervalIndicator) }
    }

    /// Displays romanized lyrics for Japanese/Korean/Cyrillic lines when available.
    var romanizeCurrentTrack: Bool {
        didSet { Self.defaults.set(romanizeCurrentTrack, forKey: Keys.romanizeCurrentTrack) }
    }

    /// Translates lyric lines on-device using Apple's Translation framework.
    var translateLyrics: Bool {
        didSet { Self.defaults.set(translateLyrics, forKey: Keys.translateLyrics) }
    }

    /// ISO language code target for lyric translations (e.g. "cs", "en").
    var lyricsTranslationLanguage: String {
        didSet { Self.defaults.set(lyricsTranslationLanguage, forKey: Keys.lyricsTranslationLanguage) }
    }

    // MARK: - Playback

    var equalizerEnabled: Bool {
        didSet { Self.defaults.set(equalizerEnabled, forKey: Keys.equalizerEnabled) }
    }
    var equalizerLimiterEnabled: Bool {
        didSet { Self.defaults.set(equalizerLimiterEnabled, forKey: Keys.equalizerLimiterEnabled) }
    }

    /// The id of the selected preset, or "custom" when the user edited bands manually.
    var equalizerPresetID: String {
        didSet { Self.defaults.set(equalizerPresetID, forKey: Keys.equalizerPresetID) }
    }

    /// Current band gains in dB, one per `equalizerFrequencies`.
    var equalizerGains: [Double] {
        didSet { Self.defaults.set(equalizerGains, forKey: Keys.equalizerGains) }
    }

    var audioQuality: AudioQuality {
        didSet { Self.defaults.set(audioQuality.rawValue, forKey: Keys.audioQuality) }
    }

    var audioNormalization: Bool {
        didSet { Self.defaults.set(audioNormalization, forKey: Keys.audioNormalization) }
    }

    var gaplessPlayback: Bool {
        didSet { Self.defaults.set(gaplessPlayback, forKey: Keys.gaplessPlayback) }
    }

    /// Seconds one song's end overlaps the next one's start; 0 is off
    var crossfadeSeconds: Double {
        didSet { Self.defaults.set(crossfadeSeconds, forKey: Keys.crossfadeSeconds) }
    }

    /// Plays consecutive tracks of the same album without a crossfade
    var crossfadeKeepAlbumsGapless: Bool {
        didSet { Self.defaults.set(crossfadeKeepAlbumsGapless, forKey: Keys.crossfadeKeepAlbumsGapless) }
    }

    /// DJ-style automix transitions (EQ bass-swap / filter sweep + silence trimming)
    var automixEnabled: Bool {
        didSet { Self.defaults.set(automixEnabled, forKey: Keys.automixEnabled) }
    }

    /// Active DJ transition style when Automix is enabled
    var automixStyle: AutomixStyle {
        didSet { Self.defaults.set(automixStyle.rawValue, forKey: Keys.automixStyle) }
    }

    /// Trims leading dead silence on incoming tracks during Automix transitions
    /// Asks before replacing an active queue of 5+ tracks
    var queueGuardEnabled: Bool {
        didSet { Self.defaults.set(queueGuardEnabled, forKey: Keys.queueGuardEnabled) }
    }

    var automixSkipSilence: Bool {
        didSet { Self.defaults.set(automixSkipSilence, forKey: Keys.automixSkipSilence) }
    }

    /// Playback speed for podcast episodes; songs use `songPlaybackSpeed`
    var podcastPlaybackSpeed: Double {
        didSet { Self.defaults.set(podcastPlaybackSpeed, forKey: Keys.podcastPlaybackSpeed) }
    }

    /// Playback speed for songs; the key stays unless linked or moved by `songPitch`
    var songPlaybackSpeed: Double {
        didSet { Self.defaults.set(songPlaybackSpeed, forKey: Keys.songPlaybackSpeed) }
    }

    /// Song pitch shift in semitones; the tempo stays
    var songPitch: Int {
        didSet { Self.defaults.set(songPitch, forKey: Keys.songPitch) }
    }

    /// Song pitch follows the speed, like a record played faster; `songPitch` waits until it's off
    var songSpeedPitchLinked: Bool {
        didSet { Self.defaults.set(songSpeedPitchLinked, forKey: Keys.songSpeedPitchLinked) }
    }

    var autoplaySimilar: Bool {
        didSet { Self.defaults.set(autoplaySimilar, forKey: Keys.autoplaySimilar) }
    }

    var persistQueue: Bool {
        didSet { Self.defaults.set(persistQueue, forKey: Keys.persistQueue) }
    }

    var lastRadioStyle: RadioStyle {
        didSet { Self.defaults.set(lastRadioStyle.rawValue, forKey: Keys.lastRadioStyle) }
    }

    var lastRadioLimit: Int {
        didSet { Self.defaults.set(lastRadioLimit, forKey: Keys.lastRadioLimit) }
    }

    var lastRadioAllowExplicit: Bool {
        didSet { Self.defaults.set(lastRadioAllowExplicit, forKey: Keys.lastRadioAllowExplicit) }
    }

    var playerVolume: Double {
        didSet { Self.defaults.set(playerVolume, forKey: Keys.playerVolume) }
    }

    // MARK: - Sleep timer

    var sleepTimerDefaultMinutes: Int {
        didSet { Self.defaults.set(sleepTimerDefaultMinutes, forKey: Keys.sleepTimerDefaultMinutes) }
    }

    var sleepTimerFinishCurrentSong: Bool {
        didSet { Self.defaults.set(sleepTimerFinishCurrentSong, forKey: Keys.sleepTimerFinishCurrentSong) }
    }

    var sleepTimerFadeSeconds: Int {
        didSet { Self.defaults.set(sleepTimerFadeSeconds, forKey: Keys.sleepTimerFadeSeconds) }
    }

    var sleepTimerFadeOut: Bool {
        didSet { Self.defaults.set(sleepTimerFadeOut, forKey: Keys.sleepTimerFadeOut) }
    }

    var artworkSwipeNavigation: Bool {
        didSet { Self.defaults.set(artworkSwipeNavigation, forKey: Keys.artworkSwipeNavigation) }
    }

    var rowSwipeActions: Bool {
        didSet { Self.defaults.set(rowSwipeActions, forKey: Keys.rowSwipeActions) }
    }

    var shakeAction: ShakeAction {
        didSet { Self.defaults.set(shakeAction.rawValue, forKey: Keys.shakeAction) }
    }

    var perDeviceEQEnabled: Bool {
        didSet { Self.defaults.set(perDeviceEQEnabled, forKey: Keys.perDeviceEQEnabled) }
    }

    func deviceEQProfile(for category: AudioOutputCategory) -> DeviceEQProfile? {
        guard let data = Self.defaults.data(forKey: Keys.deviceEQProfiles),
              let map = try? JSONDecoder().decode([String: DeviceEQProfile].self, from: data) else {
            return nil
        }
        return map[category.rawValue]
    }

    func setDeviceEQProfile(_ profile: DeviceEQProfile, for category: AudioOutputCategory) {
        var map: [String: DeviceEQProfile] = [:]
        if let data = Self.defaults.data(forKey: Keys.deviceEQProfiles),
           let existing = try? JSONDecoder().decode([String: DeviceEQProfile].self, from: data) {
            map = existing
        }
        map[category.rawValue] = profile
        if let encoded = try? JSONEncoder().encode(map) {
            Self.defaults.set(encoded, forKey: Keys.deviceEQProfiles)
        }
    }

    // MARK: - Live Activity & Widgets

    var liveActivityEnabled: Bool {
        didSet {
            Self.defaults.set(liveActivityEnabled, forKey: Keys.liveActivityEnabled)
            let enabled = liveActivityEnabled
            Task { @MainActor in
                if !enabled {
                    LiveActivityManager.shared.endActivity()
                } else {
                    LiveActivityManager.shared.syncNowPlaying(force: true)
                }
            }
        }
    }

    var liveActivityShowLyrics: Bool {
        didSet {
            Self.defaults.set(liveActivityShowLyrics, forKey: Keys.liveActivityShowLyrics)
            Task { @MainActor in
                LiveActivityManager.shared.syncNowPlaying(force: true)
            }
        }
    }

    // MARK: - Content

    var hideExplicit: Bool {
        didSet { Self.defaults.set(hideExplicit, forKey: Keys.hideExplicit) }
    }

    var showQuickPicks: Bool {
        didSet { Self.defaults.set(showQuickPicks, forKey: Keys.showQuickPicks) }
    }
    var hideHomePodcasts: Bool {
        didSet { Self.defaults.set(hideHomePodcasts, forKey: Keys.hideHomePodcasts) }
    }
    var compactHomeShortcutsOnly: Bool {
        didSet { Self.defaults.set(compactHomeShortcutsOnly, forKey: Keys.compactHomeShortcutsOnly) }
    }

    var topListsLength: Int {
        didSet { Self.defaults.set(topListsLength, forKey: Keys.topListsLength) }
    }

    var contentCountry: String {
        didSet {
            Self.defaults.set(contentCountry, forKey: Keys.contentCountry)
            Task { await InnerTubeClient.tropShared.syncTropLocale() }
        }
    }

    // MARK: - Lyrics providers

    var disabledLyricsProviders: Set<String> {
        didSet { Self.defaults.set(disabledLyricsProviders.sorted(), forKey: Keys.disabledLyricsProviders) }
    }

    // MARK: - Privacy

    var trackSearchHistory: Bool {
        didSet { Self.defaults.set(trackSearchHistory, forKey: Keys.trackSearchHistory) }
    }

    var trackPlayHistory: Bool {
        didSet { Self.defaults.set(trackPlayHistory, forKey: Keys.trackPlayHistory) }
    }

    // MARK: - Downloads & storage

    var downloadQuality: DownloadQuality {
        didSet { Self.defaults.set(downloadQuality.rawValue, forKey: Keys.downloadQuality) }
    }

    /// Keeps the video of downloads that have one, next to their audio
    var downloadVideos: Bool {
        didSet { Self.defaults.set(downloadVideos, forKey: Keys.downloadVideos) }
    }

    var wifiOnlyDownloads: Bool {
        didSet { Self.defaults.set(wifiOnlyDownloads, forKey: Keys.wifiOnlyDownloads) }
    }

    /// Automatically downloads top-played tracks when on Wi-Fi
    var smartOfflineCacheEnabled: Bool {
        didSet { Self.defaults.set(smartOfflineCacheEnabled, forKey: Keys.smartOfflineCacheEnabled) }
    }

    /// Maximum number of tracks maintained by Smart Offline Cache
    var smartOfflineCacheLimit: Int {
        didSet { Self.defaults.set(smartOfflineCacheLimit, forKey: Keys.smartOfflineCacheLimit) }
    }

    /// Maximum total offline storage in GB for Smart Offline Cache (0 = unlimited)
    var smartOfflineCacheMaxGB: Double {
        didSet { Self.defaults.set(smartOfflineCacheMaxGB, forKey: Keys.smartOfflineCacheMaxGB) }
    }

    var autoDownloadOnLike: Bool {
        didSet { Self.defaults.set(autoDownloadOnLike, forKey: Keys.autoDownloadOnLike) }
    }

    var autoDownloadNewEpisodes: Bool {
        didSet { Self.defaults.set(autoDownloadNewEpisodes, forKey: Keys.autoDownloadNewEpisodes) }
    }

    // MARK: - Library

    var libraryCollectionSort: LibraryCollectionSort {
        didSet { Self.defaults.set(libraryCollectionSort.rawValue, forKey: Keys.libraryCollectionSort) }
    }

    /// Grid columns on iPhone (2 or 3); wider screens add two more
    var libraryGridColumns: Int {
        didSet { Self.defaults.set(libraryGridColumns, forKey: Keys.libraryGridColumns) }
    }

    // MARK: - Sync

    var syncArtists: Bool {
        didSet { Self.defaults.set(syncArtists, forKey: Keys.syncArtists) }
    }

    var syncPlaylists: Bool {
        didSet { Self.defaults.set(syncPlaylists, forKey: Keys.syncPlaylists) }
    }

    var syncAlbums: Bool {
        didSet { Self.defaults.set(syncAlbums, forKey: Keys.syncAlbums) }
    }

    var syncPodcasts: Bool {
        didSet { Self.defaults.set(syncPodcasts, forKey: Keys.syncPodcasts) }
    }

    var syncSongs: Bool {
        didSet { Self.defaults.set(syncSongs, forKey: Keys.syncSongs) }
    }

    // MARK: - Spotify Canvas

    var canvasEnabled: Bool {
        didSet { Self.defaults.set(canvasEnabled, forKey: Keys.canvasEnabled) }
    }

    var canvasOverCellular: Bool {
        didSet { Self.defaults.set(canvasOverCellular, forKey: Keys.canvasOverCellular) }
    }

    /// Replaces 16:9 YouTube video thumbnails with square 1000x1000 covers via iTunes Search API.
    var hdSquareArtworkFallback: Bool {
        didSet { Self.defaults.set(hdSquareArtworkFallback, forKey: Keys.hdSquareArtworkFallback) }
    }

    /// Prevents the screen from dimming or sleeping while LyricsView is open.
    var keepScreenAwakeOnLyrics: Bool {
        didSet { Self.defaults.set(keepScreenAwakeOnLyrics, forKey: Keys.keepScreenAwakeOnLyrics) }
    }

    /// Subtle haptic feedback on player controls.
    var hapticsEnabled: Bool {
        didSet { Self.defaults.set(hapticsEnabled, forKey: Keys.hapticsEnabled) }
    }

    /// Exports all `settings.*` keys from UserDefaults to pretty-printed JSON.
    func exportSettingsJSON() -> Data? {
        let all = Self.defaults.dictionaryRepresentation()
        var filtered: [String: Any] = [:]
        for (k, v) in all where k.hasPrefix("settings.") {
            if JSONSerialization.isValidJSONObject([k: v]) {
                filtered[k] = v
            }
        }
        return try? JSONSerialization.data(withJSONObject: filtered, options: [.prettyPrinted, .sortedKeys])
    }

    /// Restores `settings.*` keys from a previously exported JSON backup.
    @discardableResult
    func importSettingsJSON(_ data: Data) -> Int {
        guard let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return 0
        }
        var count = 0
        for (k, v) in dict where k.hasPrefix("settings.") {
            Self.defaults.set(v, forKey: k)
            count += 1
        }
        keepScreenAwakeOnLyrics = Self.load(Keys.keepScreenAwakeOnLyrics, default: true)
        hapticsEnabled = Self.load(Keys.hapticsEnabled, default: true)
        hdSquareArtworkFallback = Self.load(Keys.hdSquareArtworkFallback, default: true)
        useLiquidGlass = Self.load(Keys.useLiquidGlass, default: true)
        if let offsets = Self.defaults.dictionary(forKey: Keys.perSongLyricsOffsets) as? [String: Double] {
            perSongLyricsOffsets = offsets
        }
        return count
    }

    // MARK: - Keys

    private enum Keys {
        static let themeMode = "settings.themeMode"
        static let accentName = "settings.accentName"
        static let matchArtwork = "settings.matchArtwork"
        static let useLiquidGlass = "settings.useLiquidGlass"
        static let pureBlackOLED = "settings.pureBlackOLED"
        static let meshBackgroundIntensity = "settings.meshBackgroundIntensity"
        static let playerBackgroundStyle = "settings.playerBackgroundStyle"
        static let defaultTab = "settings.defaultTab"
        static let lyricsFontSize = "settings.lyricsFontSize"
        static let lyricsAlignment = "settings.lyricsAlignment"
        static let lyricsOffsetSeconds = "settings.lyricsOffsetSeconds"
        static let perSongLyricsOffsets = "settings.perSongLyricsOffsets"
        static let showIntervalIndicator = "settings.showIntervalIndicator"
        static let romanizeCurrentTrack = "settings.romanizeCurrentTrack"
        static let translateLyrics = "settings.translateLyrics"
        static let lyricsTranslationLanguage = "settings.lyricsTranslationLanguage"
        static let equalizerEnabled = "settings.equalizerEnabled"
        static let equalizerLimiterEnabled = "settings.equalizerLimiterEnabled"
        static let equalizerPresetID = "settings.equalizerPresetID"
        static let equalizerGains = "settings.equalizerGains"
        static let audioQuality = "settings.audioQuality"
        static let audioNormalization = "settings.audioNormalization"
        static let gaplessPlayback = "settings.gaplessPlayback"
        static let crossfadeSeconds = "settings.crossfadeSeconds"
        static let crossfadeKeepAlbumsGapless = "settings.crossfadeKeepAlbumsGapless.v2"
        static let automixEnabled = "settings.automixEnabled"
        static let automixStyle = "settings.automixStyle"
        static let automixSkipSilence = "settings.automixSkipSilence"
        static let queueGuardEnabled = "settings.queueGuardEnabled"
        static let podcastPlaybackSpeed = "settings.podcastPlaybackSpeed"
        static let songPlaybackSpeed = "settings.songPlaybackSpeed"
        static let songPitch = "settings.songPitch"
        static let songSpeedPitchLinked = "settings.songSpeedPitchLinked"
        static let libraryCollectionSort = "settings.libraryCollectionSort"
        static let libraryGridColumns = "settings.libraryGridColumns"
        static let autoplaySimilar = "settings.autoplaySimilar"
        static let persistQueue = "settings.persistQueue"
        static let lastRadioStyle = "settings.lastRadioStyle"
        static let lastRadioLimit = "settings.lastRadioLimit"
        static let lastRadioAllowExplicit = "settings.lastRadioAllowExplicit"
        static let playerVolume = "settings.playerVolume"
        static let sleepTimerDefaultMinutes = "settings.sleepTimerDefaultMinutes"
        static let sleepTimerFinishCurrentSong = "settings.sleepTimerFinishCurrentSong"
        static let sleepTimerFadeSeconds = "settings.sleepTimerFadeSeconds"
        static let sleepTimerFadeOut = "settings.sleepTimerFadeOut"
        static let smartOfflineCacheEnabled = "settings.smartOfflineCacheEnabled"
        static let smartOfflineCacheMaxGB = "settings.smartOfflineCacheMaxGB"
        static let smartOfflineCacheLimit = "settings.smartOfflineCacheLimit"
        static let artworkSwipeNavigation = "settings.artworkSwipeNavigation"
        static let hideExplicit = "settings.hideExplicit"
        static let showQuickPicks = "settings.showQuickPicks"
        static let hideHomePodcasts = "settings.hideHomePodcasts"
        static let compactHomeShortcutsOnly = "settings.compactHomeShortcutsOnly"
        static let topListsLength = "settings.topListsLength"
        static let contentCountry = "settings.contentCountry"
        static let disabledLyricsProviders = "settings.disabledLyricsProviders"
        static let trackSearchHistory = "settings.trackSearchHistory"
        static let trackPlayHistory = "settings.trackPlayHistory"
        static let downloadQuality = "settings.downloadQuality"
        static let downloadVideos = "settings.downloadVideos"
        static let wifiOnlyDownloads = "settings.wifiOnlyDownloads"
        static let autoDownloadOnLike = "settings.autoDownloadOnLike"
        static let autoDownloadNewEpisodes = "settings.autoDownloadNewEpisodes"
        static let syncArtists = "settings.syncArtists"
        static let syncPlaylists = "settings.syncPlaylists"
        static let syncAlbums = "settings.syncAlbums"
        static let syncPodcasts = "settings.syncPodcasts"
        static let syncSongs = "settings.syncSongs"
        static let canvasEnabled = "settings.canvasEnabled"
        static let canvasOverCellular = "settings.canvasOverCellular"
        static let hdSquareArtworkFallback = "settings.hdSquareArtworkFallback"
        static let keepScreenAwakeOnLyrics = "settings.keepScreenAwakeOnLyrics"
        static let hapticsEnabled = "settings.hapticsEnabled"
        static let rowSwipeActions = "settings.rowSwipeActions"
        static let shakeAction = "settings.shakeAction"
        static let perDeviceEQEnabled = "settings.perDeviceEQEnabled"
        static let deviceEQProfiles = "settings.deviceEQProfiles"
        static let liveActivityEnabled = "settings.liveActivityEnabled"
        static let liveActivityShowLyrics = "settings.liveActivityShowLyrics"
    }

    private static let defaults: UserDefaults = .standard

    private static func load<T>(_ key: String, default defaultValue: T) -> T {
        defaults.object(forKey: key) as? T ?? defaultValue
    }

    private static func loadString(_ key: String, default defaultValue: String) -> String {
        defaults.string(forKey: key) ?? defaultValue
    }

    private static func loadEnum<E: RawRepresentable>(_ key: String, default defaultValue: E) -> E where E.RawValue == String {
        E(rawValue: defaults.string(forKey: key) ?? "") ?? defaultValue
    }

    private init() {
        let d = Self.defaults
        themeMode = Self.loadEnum(Keys.themeMode, default: .system)
        accentName = d.string(forKey: Keys.accentName) ?? AccentPreset.all[0].name
        matchArtwork = Self.load(Keys.matchArtwork, default: false)
        useLiquidGlass = Self.load(Keys.useLiquidGlass, default: true)
        pureBlackOLED = Self.load(Keys.pureBlackOLED, default: false)
        meshBackgroundIntensity = min(1, max(0, Self.load(Keys.meshBackgroundIntensity, default: 1.0 as Double)))
        playerBackgroundStyle = Self.loadEnum(Keys.playerBackgroundStyle, default: .dynamic)
        // Migrated when Explore took index 2 (was Search): stored 2 → 3.
        let storedTab = Self.load(Keys.defaultTab, default: 0)
        defaultTab = storedTab == 2 ? 3 : storedTab
        lyricsFontSize = Self.load(Keys.lyricsFontSize, default: 17)
        lyricsAlignment = Self.loadEnum(Keys.lyricsAlignment, default: .center)
        lyricsOffsetSeconds = Self.load(Keys.lyricsOffsetSeconds, default: 0)
        perSongLyricsOffsets = (Self.defaults.dictionary(forKey: Keys.perSongLyricsOffsets) as? [String: Double]) ?? [:]
        showIntervalIndicator = Self.load(Keys.showIntervalIndicator, default: true)
        romanizeCurrentTrack = Self.load(Keys.romanizeCurrentTrack, default: true)
        translateLyrics = Self.load(Keys.translateLyrics, default: false)
        lyricsTranslationLanguage = Self.loadString(Keys.lyricsTranslationLanguage, default: "cs")
        equalizerEnabled = Self.load(Keys.equalizerEnabled, default: false)
        equalizerLimiterEnabled = Self.load(Keys.equalizerLimiterEnabled, default: true)
        equalizerPresetID = Self.loadString(Keys.equalizerPresetID, default: "flat")
        if let saved = d.array(forKey: Keys.equalizerGains) as? [Double], saved.count == equalizerFrequencies.count {
            equalizerGains = saved
        } else {
            equalizerGains = EqualizerPresets.all.first?.gains ?? Array(repeating: 0, count: equalizerFrequencies.count)
        }
        audioQuality = Self.loadEnum(Keys.audioQuality, default: .auto)
        audioNormalization = Self.load(Keys.audioNormalization, default: false)
        gaplessPlayback = Self.load(Keys.gaplessPlayback, default: true)
        crossfadeSeconds = min(12, max(0, Self.load(Keys.crossfadeSeconds, default: 0 as Double)))
        crossfadeKeepAlbumsGapless = Self.load(Keys.crossfadeKeepAlbumsGapless, default: false)
        automixEnabled = Self.load(Keys.automixEnabled, default: true)
        automixStyle = Self.loadEnum(Keys.automixStyle, default: .smart)
        automixSkipSilence = Self.load(Keys.automixSkipSilence, default: true)
        queueGuardEnabled = Self.load(Keys.queueGuardEnabled, default: true)
        podcastPlaybackSpeed = min(3, max(0.5, Self.load(Keys.podcastPlaybackSpeed, default: 1 as Double)))
        songPlaybackSpeed = min(2, max(0.5, Self.load(Keys.songPlaybackSpeed, default: 1 as Double)))
        songPitch = min(12, max(-12, Self.load(Keys.songPitch, default: 0)))
        songSpeedPitchLinked = Self.load(Keys.songSpeedPitchLinked, default: false)
        autoplaySimilar = Self.load(Keys.autoplaySimilar, default: true)
        persistQueue = Self.load(Keys.persistQueue, default: true)
        lastRadioStyle = Self.loadEnum(Keys.lastRadioStyle, default: .similar)
        lastRadioLimit = Self.load(Keys.lastRadioLimit, default: 25)
        lastRadioAllowExplicit = Self.load(Keys.lastRadioAllowExplicit, default: true)
        playerVolume = Self.load(Keys.playerVolume, default: 1)
        sleepTimerDefaultMinutes = Self.load(Keys.sleepTimerDefaultMinutes, default: 15)
        sleepTimerFinishCurrentSong = Self.load(Keys.sleepTimerFinishCurrentSong, default: false)
        sleepTimerFadeSeconds = Self.load(Keys.sleepTimerFadeSeconds, default: 15)
        sleepTimerFadeOut = Self.load(Keys.sleepTimerFadeOut, default: true)
        smartOfflineCacheEnabled = Self.load(Keys.smartOfflineCacheEnabled, default: false)
        smartOfflineCacheLimit = Self.load(Keys.smartOfflineCacheLimit, default: 20)
        smartOfflineCacheMaxGB = max(0, Self.load(Keys.smartOfflineCacheMaxGB, default: 0 as Double))
        artworkSwipeNavigation = Self.load(Keys.artworkSwipeNavigation, default: true)
        hideExplicit = Self.load(Keys.hideExplicit, default: false)
        showQuickPicks = Self.load(Keys.showQuickPicks, default: true)
        hideHomePodcasts = Self.load(Keys.hideHomePodcasts, default: false)
        compactHomeShortcutsOnly = Self.load(Keys.compactHomeShortcutsOnly, default: false)
        topListsLength = Self.load(Keys.topListsLength, default: 8)
        contentCountry = Self.loadString(Keys.contentCountry, default: "US")
        disabledLyricsProviders = Set(d.stringArray(forKey: Keys.disabledLyricsProviders) ?? [])
        trackSearchHistory = Self.load(Keys.trackSearchHistory, default: true)
        trackPlayHistory = Self.load(Keys.trackPlayHistory, default: true)
        downloadQuality = Self.loadEnum(Keys.downloadQuality, default: .auto)
        downloadVideos = Self.load(Keys.downloadVideos, default: false)
        wifiOnlyDownloads = Self.load(Keys.wifiOnlyDownloads, default: false)
        autoDownloadOnLike = Self.load(Keys.autoDownloadOnLike, default: false)
        autoDownloadNewEpisodes = Self.load(Keys.autoDownloadNewEpisodes, default: false)
        libraryCollectionSort = Self.loadEnum(Keys.libraryCollectionSort, default: .name)
        libraryGridColumns = min(3, max(2, Self.load(Keys.libraryGridColumns, default: 2)))
        syncArtists = Self.load(Keys.syncArtists, default: true)
        syncPlaylists = Self.load(Keys.syncPlaylists, default: true)
        syncAlbums = Self.load(Keys.syncAlbums, default: true)
        syncPodcasts = Self.load(Keys.syncPodcasts, default: true)
        syncSongs = Self.load(Keys.syncSongs, default: true)
        canvasEnabled = Self.load(Keys.canvasEnabled, default: false)
        canvasOverCellular = Self.load(Keys.canvasOverCellular, default: false)
        hdSquareArtworkFallback = Self.load(Keys.hdSquareArtworkFallback, default: true)
        useLiquidGlass = Self.load(Keys.useLiquidGlass, default: true)
        keepScreenAwakeOnLyrics = Self.load(Keys.keepScreenAwakeOnLyrics, default: true)
        hapticsEnabled = Self.load(Keys.hapticsEnabled, default: true)
        rowSwipeActions = Self.load(Keys.rowSwipeActions, default: true)
        shakeAction = Self.loadEnum(Keys.shakeAction, default: .off)
        perDeviceEQEnabled = Self.load(Keys.perDeviceEQEnabled, default: false)
        liveActivityEnabled = Self.load(Keys.liveActivityEnabled, default: true)
        liveActivityShowLyrics = Self.load(Keys.liveActivityShowLyrics, default: true)
        refreshPalette()
    }
}

// MARK: - Environment Key

private struct SettingsStoreKey: EnvironmentKey {
    static let defaultValue: SettingsStore = .shared
}

extension EnvironmentValues {
    var settingsStore: SettingsStore {
        get { self[SettingsStoreKey.self] }
        set { self[SettingsStoreKey.self] = newValue }
    }
}
