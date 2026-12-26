//
//  WidgetControlIntents.swift
//  TropShared
//

import AppIntents
import Foundation

struct TropWidgetPlayPauseIntent: AudioPlaybackIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Play or Pause Trop"
    static let description = IntentDescription("Toggles playback from a Trop widget or Live Activity.")

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run {
            PlayerController.shared.togglePlayPause()
            LiveActivityManager.shared.syncNowPlaying(force: true)
        }
        #endif
        return .result()
    }
}

struct TropWidgetNextIntent: AudioPlaybackIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Next Track in Trop"
    static let description = IntentDescription("Skips to the next track from a Trop widget or Live Activity.")

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run {
            NowPlaying.shared.playNext()
            LiveActivityManager.shared.syncNowPlaying(force: true)
        }
        #endif
        return .result()
    }
}

struct TropWidgetPreviousIntent: AudioPlaybackIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Previous Track in Trop"
    static let description = IntentDescription("Returns to the previous track from a Trop widget or Live Activity.")

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run {
            NowPlaying.shared.playPrevious()
            LiveActivityManager.shared.syncNowPlaying(force: true)
        }
        #endif
        return .result()
    }
}

struct TropWidgetToggleAutomixIntent: AudioPlaybackIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Toggle DJ Automix"
    static let description = IntentDescription("Switches DJ Automix on or off from a Trop widget or Live Activity.")

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run {
            SettingsStore.shared.automixEnabled.toggle()
            PlayerController.shared.applyPlaybackSettings()
            LiveActivityManager.shared.syncNowPlaying(force: true)
        }
        #endif
        return .result()
    }
}

struct TropWidgetSmartShuffleIntent: AudioPlaybackIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Smart Shuffle Queue"
    static let description = IntentDescription("Shuffles the Trop queue while spreading out artists.")

    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run {
            NowPlaying.shared.shuffleQueue()
            LiveActivityManager.shared.syncNowPlaying(force: true)
        }
        #endif
        return .result()
    }
}
