//
//  WidgetSharedStore.swift
//  TropShared
//

import Foundation
import SwiftUI
import UIKit

struct WidgetRecentTrack: Codable, Hashable, Identifiable, Sendable {
    var id: String { videoId }
    let videoId: String
    let title: String
    let artist: String
    let artworkFilename: String?
}

struct WidgetNowPlayingSnapshot: Codable, Equatable, Sendable {
    var videoId: String?
    var title: String
    var artist: String
    var isPlaying: Bool
    var isAutomixActive: Bool
    var automixStyleLabel: String
    var nextTrackTitle: String
    var nextTrackArtist: String
    var currentLyricLine: String
    var accentHex: String
    var artworkFilename: String?
    var recentTracks: [WidgetRecentTrack]
    var updatedAt: Date

    static let placeholder = WidgetNowPlayingSnapshot(
        videoId: nil,
        title: "Not Playing",
        artist: "Open Trop to start listening",
        isPlaying: false,
        isAutomixActive: true,
        automixStyleLabel: "Smart DJ",
        nextTrackTitle: "",
        nextTrackArtist: "",
        currentLyricLine: "",
        accentHex: "#FF2D55",
        artworkFilename: nil,
        recentTracks: [],
        updatedAt: Date()
    )
}

enum WidgetSharedStore {
    static let defaultAppGroupID = "group.com.686udjie.Trop"
    private static let snapshotKey = "trop.widget.nowPlayingSnapshot.v1"

    /// Resolves the active App Group identifier, supporting SideStore/AltStore's
    /// rewritten `ALTAppGroups` Info.plist key when re-signed with a personal Apple ID.
    static var resolvedAppGroupID: String? {
        if let altGroups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
           let first = altGroups.first, !first.isEmpty {
            return first
        }
        if Bundle.main.bundleURL.pathExtension == "appex" {
            let appURL = Bundle.main.bundleURL
                .deletingLastPathComponent()
                .deletingLastPathComponent()
            if let appBundle = Bundle(url: appURL),
               let altGroups = appBundle.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
               let first = altGroups.first, !first.isEmpty {
                return first
            }
        }
        return defaultAppGroupID
    }

    static var sharedDefaults: UserDefaults {
        if let groupID = resolvedAppGroupID,
           let suite = UserDefaults(suiteName: groupID) {
            return suite
        }
        return .standard
    }

    static var sharedContainerURL: URL? {
        if let groupID = resolvedAppGroupID,
           let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) {
            return url
        }
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    }

    private static var artworkDirectoryURL: URL? {
        guard let base = sharedContainerURL else { return nil }
        let dir = base.appendingPathComponent("WidgetArtwork", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func saveSnapshot(_ snapshot: WidgetNowPlayingSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        sharedDefaults.set(data, forKey: snapshotKey)
    }

    static func loadSnapshot() -> WidgetNowPlayingSnapshot {
        guard let data = sharedDefaults.data(forKey: snapshotKey),
              let snapshot = try? JSONDecoder().decode(WidgetNowPlayingSnapshot.self, from: data) else {
            return .placeholder
        }
        return snapshot
    }

    /// Saves a downscaled JPEG (max 240 px) into the shared App Group container so
    /// widgets and Live Activities stay well under the 30 MB extension memory limit.
    @discardableResult
    static func saveArtwork(_ image: UIImage, for filename: String) -> String? {
        guard let dir = artworkDirectoryURL else { return nil }
        let safeName = filename.replacingOccurrences(of: "/", with: "_")
        let url = dir.appendingPathComponent(safeName)
        let resized = downscale(image, maxDimension: 240)
        guard let jpeg = resized.jpegData(compressionQuality: 0.78) else { return nil }
        do {
            try jpeg.write(to: url, options: .atomic)
            pruneOldArtwork(in: dir, keepMax: 18)
            return safeName
        } catch {
            return nil
        }
    }

    /// Encodes a compact JPEG thumbnail (<= maxBytes) suitable for ActivityKit ContentState (< 4 KB limit).
    static func encodeInlineArtwork(
        _ image: UIImage,
        maxDimension: CGFloat = 64,
        maxBytes: Int = 1800
    ) -> Data? {
        let resized = downscale(image, maxDimension: maxDimension)
        for quality in [0.55, 0.4, 0.25] as [CGFloat] {
            if let data = resized.jpegData(compressionQuality: quality), data.count <= maxBytes {
                return data
            }
        }
        return nil
    }

    static func loadArtwork(named filename: String?) -> UIImage? {
        guard let filename, !filename.isEmpty,
              let dir = artworkDirectoryURL else { return nil }
        let safeName = filename.replacingOccurrences(of: "/", with: "_")
        let url = dir.appendingPathComponent(safeName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    private static func downscale(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }
        let scale = maxDimension / longest
        let target = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    private static func pruneOldArtwork(in dir: URL, keepMax: Int) {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: .skipsHiddenFiles
        ), urls.count > keepMax else { return }
        let sorted = urls.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da < db
        }
        for stale in sorted.prefix(urls.count - keepMax) {
            try? fm.removeItem(at: stale)
        }
    }
}

extension Color {
    init(widgetHex: String) {
        let cleaned = widgetHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((int >> 16) & 0xFF) / 255
            g = Double((int >> 8) & 0xFF) / 255
            b = Double(int & 0xFF) / 255
        } else {
            r = 1
            g = 0.18
            b = 0.33
        }
        self.init(red: r, green: g, blue: b)
    }
}
