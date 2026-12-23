//
//  PerDeviceEqualizer.swift
//  Trop
//
//  Automatically switches equalizer presets/curves based on the active audio output route.
//

import AVFoundation
import Foundation
import Observation

enum AudioOutputCategory: String, CaseIterable, Identifiable, Codable {
    case headphones
    case speaker
    case car
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .headphones: return "Headphones"
        case .speaker: return "Speaker"
        case .car: return "Car Audio"
        case .other: return "External"
        }
    }

    var systemImage: String {
        switch self {
        case .headphones: return "airpodspro"
        case .speaker: return "iphone"
        case .car: return "car.fill"
        case .other: return "hifispeaker.fill"
        }
    }
}

struct DeviceEQProfile: Codable, Equatable {
    var enabled: Bool
    var presetID: String
    var gains: [Double]
}

@MainActor
@Observable
final class PerDeviceEQManager {
    static let shared = PerDeviceEQManager()

    private(set) var activeCategory: AudioOutputCategory = .speaker
    private(set) var activePortName: String = "iPhone Speaker"
    private var observer: NSObjectProtocol?
    private var isApplyingProfile = false

    private init() {
        refreshCurrentRoute()
    }

    func startObserving() {
        guard observer == nil else { return }
        refreshCurrentRoute()
        observer = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                PerDeviceEQManager.shared.handleRouteChange()
            }
        }
        if SettingsStore.shared.perDeviceEQEnabled {
            applyProfile(for: activeCategory)
        }
    }

    func handleRouteChange() {
        let previous = activeCategory
        refreshCurrentRoute()
        guard SettingsStore.shared.perDeviceEQEnabled else { return }
        if activeCategory != previous {
            applyProfile(for: activeCategory)
        }
    }

    func refreshCurrentRoute() {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        guard let output = outputs.first else {
            activeCategory = .speaker
            activePortName = "Speaker"
            return
        }
        activePortName = output.portName.isEmpty ? "Audio Output" : output.portName
        switch output.portType {
        case .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .headphones, .usbAudio:
            activeCategory = .headphones
        case .carAudio:
            activeCategory = .car
        case .builtInSpeaker, .builtInReceiver:
            activeCategory = .speaker
        default:
            activeCategory = .other
        }
    }

    func saveCurrentEQToActiveDevice() {
        guard !isApplyingProfile else { return }
        let settings = SettingsStore.shared
        guard settings.perDeviceEQEnabled else { return }
        let profile = DeviceEQProfile(
            enabled: settings.equalizerEnabled,
            presetID: settings.equalizerPresetID,
            gains: settings.equalizerGains
        )
        settings.setDeviceEQProfile(profile, for: activeCategory)
    }

    func applyProfile(for category: AudioOutputCategory) {
        let settings = SettingsStore.shared
        guard let profile = settings.deviceEQProfile(for: category),
              profile.gains.count == equalizerFrequencies.count else { return }
        isApplyingProfile = true
        settings.equalizerEnabled = profile.enabled
        settings.equalizerPresetID = profile.presetID
        settings.equalizerGains = profile.gains
        isApplyingProfile = false
        PlayerController.shared.applyPlaybackSettings()
    }
}
