//
//  LiveActivityManager.swift
//  Trop
//

import ActivityKit
import Foundation
import SwiftUI
import UIKit
import WidgetKit

@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    private var activity: Activity<TropLiveActivityAttributes>?
    private var lyricsVideoId: String?
    private var syncedLines: [LyricLine] = []
    private var translatedLines: [String?] = []
    private var lyricsFetchTask: Task<Void, Never>?

    private var lastActivityState: TropLiveActivityAttributes.ContentState?
    private var lastSyncedVideoId: String?
    private var lastArtworkVersion: Int = -1
    private var lastArtworkFilename: String?
    private var lastArtworkInlineData: Data?
    private var lastKnownPlaybackTime: TimeInterval = 0
    private var lastWidgetReloadAt: Date = .distantPast
    private var lastLyricIndex: Int?
    private var started = false

    private init() {}

    func start() {
        guard !started else { return }
        started = true

        NotificationCenter.default.addObserver(
            forName: .tropLyricsDidUpdate,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reloadLyricsForCurrentTrack()
            }
        }

        // Adopt or clean up any orphaned Live Activities left from a previous launch
        Task { @MainActor in
            let existing = Activity<TropLiveActivityAttributes>.activities
            if let first = existing.first {
                self.activity = first
                for extra in existing.dropFirst() {
                    await extra.end(nil, dismissalPolicy: .immediate)
                }
            }
            self.syncNowPlaying(force: true)
        }
    }

    /// Called every 250 ms from `NowPlaying.timerTick()`.
    func tick() {
        let np = NowPlaying.shared
        guard let videoId = np.videoId, !videoId.isEmpty else {
            if activity != nil {
                endActivity()
            }
            return
        }

        let trackChanged = videoId != lastSyncedVideoId
        let artworkChanged = np.thumbnailVersion != lastArtworkVersion
        let jumped = abs(np.currentTime - lastKnownPlaybackTime) > 2.2
        lastKnownPlaybackTime = np.currentTime

        if trackChanged {
            loadLyricsIfNeeded(for: videoId)
        }

        let activeIndex = activeLyricIndex(for: np.currentTime, videoId: videoId)
        let lyricChanged = activeIndex != lastLyricIndex

        if trackChanged || artworkChanged || jumped || lyricChanged || lastActivityState?.isPlaying != np.isPlaying {
            lastLyricIndex = activeIndex
            syncNowPlaying(force: trackChanged || artworkChanged)
        }
    }

    func syncNowPlaying(force: Bool = false) {
        let np = NowPlaying.shared
        let settings = SettingsStore.shared

        guard let videoId = np.videoId, !videoId.isEmpty else {
            endActivity()
            return
        }

        if videoId != lastSyncedVideoId {
            lastSyncedVideoId = videoId
            lastLyricIndex = nil
            lastArtworkFilename = nil
            lastArtworkInlineData = nil
            if np.thumbnailVersion == lastArtworkVersion {
                lastArtworkVersion = -1
            }
            loadLyricsIfNeeded(for: videoId)
        } else if settings.liveActivityShowLyrics && lyricsVideoId != videoId {
            loadLyricsIfNeeded(for: videoId)
        }

        if np.thumbnailVersion != lastArtworkVersion, let image = np.thumbnailUIImage {
            lastArtworkVersion = np.thumbnailVersion
            let safeId = Self.sanitizedFilename(videoId)
            lastArtworkFilename = WidgetSharedStore.saveArtwork(image, for: "track_\(safeId).jpg")
            lastArtworkInlineData = WidgetSharedStore.encodeInlineArtwork(image)
        }

        let (lyricLine, translatedLine) = currentLyricPair(
            at: np.currentTime,
            videoId: videoId,
            enabled: settings.liveActivityShowLyrics
        )

        let nextSong = np.upcomingSongs(prefixLimit: 1).first
        let accentHex = Self.hexString(from: np.accentColor ?? settings.accentColor)
        let startDate: Date? = np.isPlaying && np.duration > 1
            ? Date().addingTimeInterval(-max(0, np.currentTime))
            : nil

        let state = TropLiveActivityAttributes.ContentState(
            videoId: videoId,
            title: np.title.isEmpty ? "Trop" : np.title,
            artist: np.artist,
            isPlaying: np.isPlaying,
            isAutomixActive: settings.automixEnabled,
            automixStyleLabel: settings.automixStyle.rawValue.capitalized,
            lyricLine: lyricLine,
            translatedLine: translatedLine,
            nextTrackTitle: nextSong?.title ?? "",
            progress: Double(np.progress),
            duration: np.duration,
            playbackStartDate: startDate,
            artworkFilename: lastArtworkFilename,
            artworkData: lastArtworkInlineData,
            accentHex: accentHex
        )

        updateWidgetSnapshot(
            nowPlaying: np,
            state: state,
            nextSong: nextSong,
            forceReload: force
        )

        if settings.liveActivityEnabled {
            updateLiveActivity(with: state, force: force)
        } else {
            endActivity()
        }
    }

    func endActivity() {
        guard let current = activity else { return }
        activity = nil
        lastActivityState = nil
        Task {
            await current.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Ends all active Live Activities briefly before process exit on force-quit.
    func endAllActivitiesOnTerminate() {
        let current = activity
        let active = Activity<TropLiveActivityAttributes>.activities
        activity = nil
        lastActivityState = nil
        guard current != nil || !active.isEmpty else { return }

        let semaphore = DispatchSemaphore(value: 0)
        Task.detached(priority: .userInitiated) {
            if let current {
                await current.end(nil, dismissalPolicy: .immediate)
            }
            for item in active where item.id != current?.id {
                await item.end(nil, dismissalPolicy: .immediate)
            }
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 0.35)
    }

    // MARK: - Live Activity Updates

    private func updateLiveActivity(with state: TropLiveActivityAttributes.ContentState, force: Bool) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let staleDate = Date().addingTimeInterval(state.isPlaying ? 600 : 60)
        if let current = activity {
            guard force || current.content.state != state else { return }
            lastActivityState = state
            let content = ActivityContent(state: state, staleDate: staleDate)
            Task {
                await current.update(content)
            }
            return
        }

        // Start a Live Activity only once playback is actually active
        guard state.isPlaying else { return }
        let attributes = TropLiveActivityAttributes(sessionId: UUID().uuidString)
        let content = ActivityContent(state: state, staleDate: staleDate)
        do {
            activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
            lastActivityState = state
        } catch {
            Log.player.debug("LiveActivity request skipped: \(error.localizedDescription)")
        }
    }

    // MARK: - WidgetKit Snapshot Bridge

    private func updateWidgetSnapshot(
        nowPlaying: NowPlaying,
        state: TropLiveActivityAttributes.ContentState,
        nextSong: SongItem?,
        forceReload: Bool
    ) {
        let existing = WidgetSharedStore.loadSnapshot()
        var recents = existing.recentTracks

        if !state.videoId.isEmpty && !state.title.isEmpty {
            let item = WidgetRecentTrack(
                videoId: state.videoId,
                title: state.title,
                artist: state.artist,
                artworkFilename: state.artworkFilename
            )
            recents.removeAll { $0.videoId == state.videoId }
            recents.insert(item, at: 0)
            if recents.count > 6 {
                recents = Array(recents.prefix(6))
            }
        }

        let snapshot = WidgetNowPlayingSnapshot(
            videoId: state.videoId,
            title: state.title,
            artist: state.artist,
            isPlaying: state.isPlaying,
            isAutomixActive: state.isAutomixActive,
            automixStyleLabel: state.automixStyleLabel,
            nextTrackTitle: nextSong?.title ?? "",
            nextTrackArtist: nextSong?.artists.map(\.name).joined(separator: ", ") ?? "",
            currentLyricLine: state.lyricLine,
            accentHex: state.accentHex,
            artworkFilename: state.artworkFilename,
            recentTracks: recents,
            updatedAt: Date()
        )

        let changed = existing.videoId != snapshot.videoId
            || existing.isPlaying != snapshot.isPlaying
            || existing.isAutomixActive != snapshot.isAutomixActive
            || existing.artworkFilename != snapshot.artworkFilename
            || existing.nextTrackTitle != snapshot.nextTrackTitle
            || existing.currentLyricLine != snapshot.currentLyricLine

        guard forceReload || changed else { return }
        WidgetSharedStore.saveSnapshot(snapshot)

        let now = Date()
        if forceReload || now.timeIntervalSince(lastWidgetReloadAt) >= 3 {
            lastWidgetReloadAt = now
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: - Lyrics & Translation Lookup

    private func reloadLyricsForCurrentTrack() {
        guard let videoId = NowPlaying.shared.videoId, !videoId.isEmpty else { return }
        lyricsVideoId = nil
        loadLyricsIfNeeded(for: videoId)
    }

    private func loadLyricsIfNeeded(for videoId: String) {
        guard SettingsStore.shared.liveActivityShowLyrics else { return }
        guard lyricsVideoId != videoId else { return }
        lyricsVideoId = videoId
        syncedLines = []
        translatedLines = []
        lyricsFetchTask?.cancel()

        let targetLang = SettingsStore.shared.lyricsTranslationLanguage
        lyricsFetchTask = Task { [weak self] in
            let fetched = (try? await LyricsService.shared.fetchLyrics(videoId: videoId)) ?? []
            guard !Task.isCancelled else { return }
            let timed = fetched.filter { $0.startTime != nil }
            let cachedTranslations = Self.loadDiskTranslations(
                videoId: videoId,
                target: targetLang,
                expectedCount: fetched.count
            )
            await MainActor.run {
                guard let self, self.lyricsVideoId == videoId else { return }
                self.syncedLines = timed
                // Align translations by original index if counts match
                if let cachedTranslations, cachedTranslations.count == fetched.count {
                    var aligned: [String?] = []
                    aligned.reserveCapacity(timed.count)
                    for (idx, line) in fetched.enumerated() where line.startTime != nil {
                        aligned.append(cachedTranslations[idx])
                    }
                    self.translatedLines = aligned
                } else {
                    self.translatedLines = []
                }
                self.lastLyricIndex = nil
                self.syncNowPlaying(force: false)
            }
        }
    }

    private func activeLyricIndex(for time: TimeInterval, videoId: String) -> Int? {
        guard !syncedLines.isEmpty else { return nil }
        let offset = SettingsStore.shared.effectiveLyricsOffset(for: videoId)
        let adjusted = time + offset
        var active: Int?
        for (idx, line) in syncedLines.enumerated() {
            guard let start = line.startTime else { continue }
            if start <= adjusted + 0.15 {
                active = idx
            } else {
                break
            }
        }
        return active
    }

    private func currentLyricPair(at time: TimeInterval, videoId: String, enabled: Bool) -> (String, String) {
        guard enabled, let idx = activeLyricIndex(for: time, videoId: videoId), syncedLines.indices.contains(idx) else {
            return ("", "")
        }
        let text = syncedLines[idx].text.trimmingCharacters(in: .whitespacesAndNewlines)
        let translated: String
        if SettingsStore.shared.translateLyrics,
           translatedLines.indices.contains(idx),
           let line = translatedLines[idx]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !line.isEmpty,
           line != text {
            translated = line
        } else {
            translated = ""
        }
        return (text, translated)
    }

    private static func loadDiskTranslations(videoId: String, target: String, expectedCount: Int) -> [String?]? {
        guard expectedCount > 0,
              let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let safeId = sanitizedFilename(videoId)
        let safeTarget = sanitizedFilename(target)
        let url = caches
            .appendingPathComponent("trop_lyrics_translations", isDirectory: true)
            .appendingPathComponent("\(safeId)_\(safeTarget).json")
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String?].self, from: data),
              decoded.count == expectedCount else { return nil }
        return decoded
    }

    private static func sanitizedFilename(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        return raw.components(separatedBy: allowed.inverted).joined(separator: "_")
    }

    private static func hexString(from color: Color) -> String {
        let ui = UIColor(color)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}
