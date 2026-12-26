//
//  PlayerSettingsView.swift
//  Trop
//
//  Created by 686udjie on 20/08/2026.
//

import SwiftUI

struct PlayerSettingsView: View {
    @Environment(\.settingsStore) private var settings

    var body: some View {
        @Bindable var settings = settings

        ThemedList {
            Section {
                SettingsNavigationRow("Equalizer", icon: "slider.vertical.3") {
                    EqualizerView()
                }
            } header: {
                Text("Equalizer")
            } footer: {
                Text("Adjust the sound with presets or a custom curve.")
            }

            Section {
                SettingsPickerRow("Audio Quality", icon: "waveform", selection: $settings.audioQuality)
                SettingsToggleRow("Audio Normalization", icon: "speaker.wave.2", isOn: $settings.audioNormalization)
                SettingsToggleRow("Gapless Playback", icon: "arrow.right.arrow.left", isOn: $settings.gaplessPlayback)
            } header: {
                Text("Audio")
            }

            Section {
                SettingsNavigationRow("TV Sign-In", icon: "tv") {
                    TVSignInView()
                }
            } footer: {
                Text("For YouTube Premium audio quality.")
            }

            Section {
                SettingsToggleRow(
                    "Automix (DJ Transition)",
                    icon: "dial.medium",
                    isOn: $settings.automixEnabled
                )
                if settings.automixEnabled {
                    SettingsPickerRow(
                        "Transition Style",
                        icon: "waveform.path.ecg",
                        selection: $settings.automixStyle
                    )
                    SettingsToggleRow(
                        "Skip Silent Intros",
                        icon: "scissors",
                        isOn: $settings.automixSkipSilence
                    )
                }
                SettingsToggleRow("Queue Guard", icon: "lock.shield", isOn: $settings.queueGuardEnabled)
                CrossfadeSliderRow(seconds: $settings.crossfadeSeconds)
                if settings.automixEnabled || settings.crossfadeSeconds > 0 {
                    SettingsToggleRow(
                        "Keep Albums Gapless",
                        icon: "square.stack",
                        isOn: $settings.crossfadeKeepAlbumsGapless
                    )
                }
            } header: {
                Text("Automix & Crossfade")
            } footer: {
                Text("Automix blends songs with DJ-style EQ bass swap or filter sweeps and trims silent intros. Set Crossfade to 0 to use each style's default length.")
            }

            Section {
                SettingsToggleRow("Autoplay Similar", icon: "infinity", isOn: $settings.autoplaySimilar)
                SettingsToggleRow("Persist Queue", icon: "clock.arrow.circlepath", isOn: $settings.persistQueue)
            } header: {
                Text("Queue")
            } footer: {
                Text("Persist Queue restores your queue, shuffle, and repeat state when the app relaunches.")
            }

            Section {
                SettingsToggleRow(
                    "Live Activity & Dynamic Island",
                    icon: "platter.filled.top.and.arrow.up.iphone",
                    isOn: $settings.liveActivityEnabled
                )
                if settings.liveActivityEnabled {
                    SettingsToggleRow(
                        "Show Live Lyrics",
                        icon: "quote.bubble",
                        isOn: $settings.liveActivityShowLyrics
                    )
                }
            } header: {
                Text("Live Activity & Widgets")
            } footer: {
                Text("Shows Now Playing, live synced lyrics, and Automix controls on the Lock Screen and Dynamic Island.")
            }

            Section {
                SettingsToggleRow("Swipe Artwork to Skip", icon: "hand.draw", isOn: $settings.artworkSwipeNavigation)
                SettingsToggleRow("Swipe Song Rows", icon: "hand.point.right", isOn: $settings.rowSwipeActions)
                SettingsPickerRow("Shake Gesture", icon: "iphone.gen3.radiowaves.left.and.right", selection: $settings.shakeAction)
            } header: {
                Text("Gestures")
            } footer: {
                Text("Swipe right on any song row for Play Next, or swipe left to Like or Download. Shake your iPhone to skip or shuffle.")
            }
        }
        .navigationTitle("Player")
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayerTracksScroll()
    }
}

/// Crossfade length, 0 (off) to 12 seconds
private struct CrossfadeSliderRow: View {
    @Binding var seconds: Double

    private var valueText: String {
        seconds < 1
            ? String(localized: "Off")
            : String(format: String(localized: "%lld s"), Int(seconds))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Crossfade", systemImage: "wave.3.right")
                Spacer()
                Text(valueText)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: $seconds, in: 0...12, step: 1) {
                Text("Crossfade")
            } minimumValueLabel: {
                Text("0")
            } maximumValueLabel: {
                Text("12")
            }
            .accessibilityValue(valueText)
        }
        .padding(.vertical, 4)
    }
}
