//
//  TropLiveActivityAttributes.swift
//  TropShared
//

import ActivityKit
import Foundation

struct TropLiveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var videoId: String
        var title: String
        var artist: String
        var isPlaying: Bool
        var isAutomixActive: Bool
        var automixStyleLabel: String
        var lyricLine: String
        var translatedLine: String
        var nextTrackTitle: String
        var progress: Double
        var duration: TimeInterval
        var playbackStartDate: Date?
        var artworkFilename: String?
        var artworkData: Data?
        var accentHex: String
    }

    var sessionId: String
}
