//
//  TropAppIntents.swift
//  Trop
//
//  In-app App Intents and Shortcuts (0 extra App IDs — runs inside main app target).
//

import AppIntents
import Foundation
import SwiftUI

struct RecognizeSongIntent: AppIntent {
    static let title: LocalizedStringResource = "Recognize Song in Trop"
    static let description = IntentDescription("Opens Trop and listens for music playing around you using ShazamKit.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.openSongRecognizer()
        return .result()
    }
}

struct TogglePlaybackIntent: AppIntent {
    static let title: LocalizedStringResource = "Play or Pause in Trop"
    static let description = IntentDescription("Toggles playback in Trop.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult {
        PlayerController.shared.togglePlayPause()
        return .result()
    }
}

struct SkipTrackIntent: AppIntent {
    static let title: LocalizedStringResource = "Next Track in Trop"
    static let description = IntentDescription("Skips to the next track in the queue.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult {
        NowPlaying.shared.playNext()
        return .result()
    }
}

struct PreviousTrackIntent: AppIntent {
    static let title: LocalizedStringResource = "Previous Track in Trop"
    static let description = IntentDescription("Goes back to the previous track in the queue.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult {
        NowPlaying.shared.playPrevious()
        return .result()
    }
}

struct SmartShuffleQueueIntent: AppIntent {
    static let title: LocalizedStringResource = "Smart Shuffle Queue in Trop"
    static let description = IntentDescription("Shuffles the current queue while spreading out artists.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult {
        NowPlaying.shared.shuffleQueue()
        return .result()
    }
}

struct ToggleAutomixIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle DJ Automix in Trop"
    static let description = IntentDescription("Turns DJ Automix transitions on or off.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult {
        SettingsStore.shared.automixEnabled.toggle()
        PlayerController.shared.applyPlaybackSettings()
        let state = SettingsStore.shared.automixEnabled ? "on" : "off"
        return .result(dialog: "DJ Automix is now \(state).")
    }
}

struct StartSleepTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Trop Sleep Timer"
    static let description = IntentDescription("Starts a sleep timer in Trop. Use 0 minutes to turn it off.")
    static let openAppWhenRun = false

    @Parameter(title: "Minutes", default: 30)
    var minutes: Int

    @MainActor
    func perform() async throws -> some IntentResult {
        if minutes <= 0 {
            SleepTimerController.shared.turnOff()
            return .result(dialog: "Sleep timer turned off.")
        }
        let clamped = SleepTimerController.clamped(minutes: minutes)
        SleepTimerController.shared.start(minutes: clamped)
        return .result(dialog: "Sleep timer set for \(clamped) minutes.")
    }
}


struct OpenSearchIntent: AppIntent {
    static let title: LocalizedStringResource = "Search in Trop"
    static let description = IntentDescription("Opens Trop directly to the Search tab.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.selectedTabIndex = 3
        return .result()
    }
}

struct OpenLikedSongsIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Liked Songs in Trop"
    static let description = IntentDescription("Opens your Liked Songs in Trop.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.selectedTabIndex = 1
        AppRouter.shared.libraryPath.append(DetailRoute.autoPlaylist(.likedSongs))
        return .result()
    }
}

struct TropAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: RecognizeSongIntent(),
            phrases: [
                "Recognize song in \(.applicationName)",
                "Shazam with \(.applicationName)",
                "What song is this in \(.applicationName)"
            ],
            shortTitle: "Recognize Song",
            systemImageName: "waveform"
        )
        AppShortcut(
            intent: SmartShuffleQueueIntent(),
            phrases: [
                "Smart shuffle in \(.applicationName)",
                "Shuffle my queue in \(.applicationName)"
            ],
            shortTitle: "Smart Shuffle",
            systemImageName: "shuffle"
        )
        AppShortcut(
            intent: ToggleAutomixIntent(),
            phrases: [
                "Toggle Automix in \(.applicationName)",
                "Switch DJ Automix in \(.applicationName)"
            ],
            shortTitle: "Toggle Automix",
            systemImageName: "waveform.path.ecg"
        )
        AppShortcut(
            intent: StartSleepTimerIntent(),
            phrases: [
                "Start sleep timer in \(.applicationName)"
            ],
            shortTitle: "Sleep Timer",
            systemImageName: "moon.zzz"
        )
        AppShortcut(
            intent: TogglePlaybackIntent(),
            phrases: [
                "Play or pause in \(.applicationName)",
                "Toggle playback in \(.applicationName)"
            ],
            shortTitle: "Play / Pause",
            systemImageName: "playpause.fill"
        )
        AppShortcut(
            intent: SkipTrackIntent(),
            phrases: [
                "Skip song in \(.applicationName)",
                "Next track in \(.applicationName)"
            ],
            shortTitle: "Next Track",
            systemImageName: "forward.fill"
        )
        AppShortcut(
            intent: OpenLikedSongsIntent(),
            phrases: [
                "Open liked songs in \(.applicationName)",
                "Show my liked songs in \(.applicationName)"
            ],
            shortTitle: "Liked Songs",
            systemImageName: "heart.fill"
        )
        AppShortcut(
            intent: OpenSearchIntent(),
            phrases: [
                "Search music in \(.applicationName)"
            ],
            shortTitle: "Search",
            systemImageName: "magnifyingglass"
        )
    }
}
