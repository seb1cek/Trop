//
//  SmartOfflineCache.swift
//  Trop
//
//  Automatically keeps top-played tracks downloaded for offline playback on Wi-Fi.
//

import Foundation
import GRDB
import Network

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

        var done = 0
        for song in missing {
            if requireWiFi, !(await Self.isOnUnmeteredWiFi()) {
                lastStatus = "Paused (left Wi-Fi)"
                return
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
            let monitor = NWPathMonitor(requiredInterfaceType: .wifi)
            let queue = DispatchQueue(label: "trop.smartOfflineCache.wifi")
            var resumed = false
            monitor.pathUpdateHandler = { path in
                guard !resumed else { return }
                resumed = true
                monitor.cancel()
                continuation.resume(returning: path.status == .satisfied && !path.isExpensive && !path.isConstrained)
            }
            monitor.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 2) {
                guard !resumed else { return }
                resumed = true
                monitor.cancel()
                continuation.resume(returning: false)
            }
        }
    }
}