//
//  AppearanceSettingsView.swift
//  Trop
//
//  Created by 686udjie on 20/08/2026.
//

import SwiftUI

struct AppearanceSettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @State private var currentIconName: String? = UIApplication.shared.alternateIconName

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 6)

    var body: some View {
        @Bindable var settings = settings

        ThemedList {
            Section {
                SettingsPickerRow("Theme Mode", icon: "sun.max", selection: $settings.themeMode)
                SettingsToggleRow(
                    "Match Artwork",
                    icon: "paintpalette",
                    // A spring keeps its speed when a quick second tap turns it around
                    isOn: $settings.matchArtwork.animation(.smooth(duration: 0.5))
                )
                SettingsToggleRow(
                    "Pure Black (OLED)",
                    icon: "moon.stars.fill",
                    isOn: $settings.pureBlackOLED.animation(.easeInOut(duration: 0.25))
                )
                SettingsToggleRow(
                    "Liquid Glass Surfaces",
                    icon: "drop.halffull",
                    isOn: $settings.useLiquidGlass
                )
                ZStack {
                    LinearGradient(
                        colors: [
                            settings.accentColor.opacity(0.55),
                            Color.purple.opacity(0.45),
                            Color.blue.opacity(0.4)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    HStack(spacing: 12) {
                        Image(systemName: settings.useLiquidGlass ? "sparkles" : "square.on.square")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(settings.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(settings.useLiquidGlass ? "Liquid Glass Active" : "Solid Matte Active")
                                .font(.subheadline.weight(.semibold))
                            Text("Live preview of Home, Search, Recap & Settings cards")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .tropSurface(cornerRadius: 14)
                    .id(settings.useLiquidGlass)
                    .padding(10)
                }
                .padding(.vertical, 2)
            } header: {
                Text("Theme")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Choose how the app follows your device appearance.")
                    Text("Switch between iOS Liquid Glass and calm translucent cards.")
                }
            }

            Section {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(AccentPreset.all) { preset in
                        Button {
                            if settings.hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            withAnimation(.easeInOut(duration: 0.2)) {
                                settings.accentName = preset.name
                            }
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(preset.color)
                                    .frame(width: 34, height: 34)
                                if settings.accentName == preset.name {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                            }
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(preset.name)
                        .accessibilityAddTraits(settings.accentName == preset.name ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Accent Color")
            } footer: {
                Text(
                    settings.matchArtwork
                        ? LocalizedStringKey("Used when the artwork has no color.")
                        : LocalizedStringKey("Applies to buttons, highlights, and selected items.")
                )
            }

            Section {
                SettingsPickerRow("Player Background", icon: "photo", selection: $settings.playerBackgroundStyle)
                if settings.playerBackgroundStyle == .dynamic {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("Mesh Intensity", systemImage: "aqi.medium")
                            Spacer()
                            Text("\(Int(round(settings.meshBackgroundIntensity * 100)))%")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $settings.meshBackgroundIntensity, in: 0...1, step: 0.05)
                    }
                    .padding(.vertical, 2)
                }
                SettingsToggleRow("HD Square Covers", icon: "square.stack.3d.up", isOn: $settings.hdSquareArtworkFallback)
            } header: {
                Text("Player")
            } footer: {
                Text("Replaces 16:9 video thumbnails with square album covers when available.")
            }

            Section {
                SettingsPickerRow("Lyrics Alignment", icon: settings.lyricsAlignment.iconName, selection: $settings.lyricsAlignment)
                Stepper(value: $settings.lyricsFontSize, in: 12...28) {
                    HStack(spacing: 8) {
                        Label("Lyrics Font Size", systemImage: "textformat.size")
                        Spacer(minLength: 8)
                        Text("\(Int(settings.lyricsFontSize)) pt")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Lyrics")
            }

            Section {
                SettingsToggleRow("Hide Podcasts", icon: "mic.slash", isOn: $settings.hideHomePodcasts)
                SettingsToggleRow("Shortcuts Only", icon: "square.grid.2x2", isOn: $settings.compactHomeShortcutsOnly)
            } header: {
                Text("Home Filters")
            } footer: {
                Text("Hide podcast shelves or keep Home focused on Quick Picks and Keep Listening.")
            }

            if UIApplication.shared.supportsAlternateIcons {
                Section {
                    Button {
                        setAppIcon(nil)
                    } label: {
                        HStack {
                            Label("Default", systemImage: "app.fill")
                            Spacer()
                            if currentIconName == nil {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(settings.accentColor)
                            }
                        }
                    }
                    .foregroundStyle(.primary)

                    Button {
                        setAppIcon("AppIconDark")
                    } label: {
                        HStack {
                            Label("Dark", systemImage: "moon.fill")
                            Spacer()
                            if currentIconName == "AppIconDark" {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(settings.accentColor)
                            }
                        }
                    }
                    .foregroundStyle(.primary)
                } header: {
                    Text("App Icon")
                }
            }

            Section {
                SettingsToggleRow("Haptic Feedback", icon: "iphone.radiowaves.left.and.right", isOn: $settings.hapticsEnabled)
                HStack {
                    Picker("Default Tab", selection: $settings.defaultTab) {
                        Text("Home").tag(0)
                        Text("Library").tag(1)
                        Text("Explore").tag(2)
                        Text("Search").tag(3)
                    }
                    .id(settings.accentIdentity)
                    .transition(.identity)
                }
            } header: {
                Text("General")
            }
        }
        .tint(settings.accentColor)
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayerTracksScroll()
    }

    private func setAppIcon(_ name: String?) {
        guard UIApplication.shared.alternateIconName != name else { return }
        UIApplication.shared.setAlternateIconName(name) { error in
            if error == nil {
                Task { @MainActor in
                    currentIconName = name
                }
            }
        }
    }
}
