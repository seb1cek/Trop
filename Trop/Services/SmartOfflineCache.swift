//
//  SmartOfflineCache.swift
//  Trop
//
//  Automatically keeps top-played tracks downloaded for offline playback on Wi-Fi.
//

import Foundation
import GRDB
import Network
import os

@MainActor
@Observable
final class SmartOfflineCache {
    static let shared = SmartOfflineCache()

    private(set) var isSyncing = false
    private(set) var lastStatus: String = "Idle"
    private(set) var queuedCount = 0

    private var hasSyncedThisLaunch = false
    private init() {}

    func syncOnLaunchIfEnabled() {
        guard !hasSyncedThisLaunch else { return }
        hasSyncedThisLaunch = true
        guard SettingsStore.shared.smartOfflineCacheEnabled else { return }
        Task(priority: .utility) {
            try? await Task.sleep(for: .seconds(8))
            await syncNow(requireWiFi: true)
        }
    }

    func syncNow(requireWiFi: Bool = true) async {
        guard !isSyncing else { return }
        let settings = SettingsStore.shared
        guard settings.smartOfflineCacheEnabled || !requireWiFi else {
            lastStatus = "Disabled"
            return
        }

        if requireWiFi {
            let onWiFi = await Self.isOnUnmeteredWiFi()
            guard onWiFi else {
                lastStatus = "Waiting for Wi-Fi"
                return
            }
        }

        isSyncing = true
        lastStatus = "Checking top tracks..."
        defer { isSyncing = false }

        let limit = max(5, min(100, settings.smartOfflineCacheLimit))
        let candidates = await Self.fetchTopCandidates(limit: limit)
        let missing = candidates.filter { !DownloadManager.shared.isDownloaded(videoId: $0.videoId) }
        queuedCount = missing.count

        guard !missing.isEmpty else {
            lastStatus = "Up to date (\(candidates.count) tracks cached)"
            return
        }

        let maxBytes: Int64 = settings.smartOfflineCacheMaxGB > 0
            ? Int64(settings.smartOfflineCacheMaxGB * 1_073_741_824.0)
            : 0
        var done = 0
        for song in missing {
            if requireWiFi, !(await Self.isOnUnmeteredWiFi()) {
                lastStatus = "Paused (left Wi-Fi)"
                return
            }
            if maxBytes > 0 {
                let usedBytes = await DownloadManager.shared.totalStorageBytes()
                if usedBytes >= maxBytes {
                    lastStatus = "Storage limit reached (\(Int(settings.smartOfflineCacheMaxGB)) GB)"
                    queuedCount = 0
                    return
                }
            }
            lastStatus = "Downloading \(done + 1)/\(missing.count)..."
            await DownloadManager.shared.download(song: song)
            done += 1
        }
        queuedCount = 0
        lastStatus = "Cached \(done) new track\(done == 1 ? "" : "s")"
    }

    private static func fetchTopCandidates(limit: Int) async -> [SongItem] {
        do {
            let entities = try await DatabaseService.shared.read { db -> [SongEntity] in
                let thirtyDaysAgo = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
                let recentTop = try SongEntity.fetchAll(db, sql: """
                    SELECT song.* FROM song
                    JOIN (
                        SELECT song_id, SUM(play_time) AS ms
                        FROM event
                        WHERE timestamp >= ?
                        GROUP BY song_id
                        ORDER BY ms DESC
                        LIMIT ?
                    ) AS top ON song.id = top.song_id
                    ORDER BY top.ms DESC
                """, arguments: [thirtyDaysAgo, limit])
                if recentTop.count >= min(5, limit) { return recentTop }
                return try SongEntity.fetchAll(db, sql: """
                    SELECT * FROM song
                    WHERE total_play_time > 0
                    ORDER BY total_play_time DESC
                    LIMIT ?
                """, arguments: [limit])
            }
            return entities.map { SongItem(entity: $0) }
        } catch {
            Log.player.error("SmartOfflineCache DB fetch failed: \(error)")
            return []
        }
    }

    private static func isOnUnmeteredWiFi() async -> Bool {
        await withCheckedContinuation { continuation in
            let monitor = NWPathMonitor()
            let queue = DispatchQueue(label: "trop.smartOfflineCache.wifi")
            let resumed = OSAllocatedUnfairLock(initialState: false)
            let finish: @Sendable (Bool) -> Void = { value in
                let shouldResume = resumed.withLock { already -> Bool in
                    if already { return false }
                    already = true
                    return true
                }
                guard shouldResume else { return }
                monitor.cancel()
                continuation.resume(returning: value)
            }
            monitor.pathUpdateHandler = { path in
                let unmetered = path.status == .satisfied
                    && !path.isExpensive
                    && !path.isConstrained
                    && !path.usesInterfaceType(.cellular)
                finish(unmetered)
            }
            monitor.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 2) {
                finish(false)
            }
        }
    }
}