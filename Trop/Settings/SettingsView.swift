//
//  SettingsView.swift
//  Trop
//
//  Created by 686udjie on 16/07/2026.
//

import SwiftUI

struct SettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Bindable private var accountState = AccountSheetState.shared

    var body: some View {
        ThemedList {
            accountSection

            Section {
                SettingsNavigationRow(
                    "Appearance",
                    icon: "paintpalette.fill",
                    tint: .pink,
                    value: settings.themeMode.displayName
                ) {
                    AppearanceSettingsView()
                }
                SettingsNavigationRow(
                    "Content",
                    icon: "globe",
                    tint: .blue
                ) {
                    ContentSettingsView()
                }
                SettingsNavigationRow(
                    "Lyrics",
                    icon: "text.quote",
                    tint: .purple
                ) {
                    LyricsSettingsView()
                }
            } header: {
                Text("General")
            }

            Section {
                SettingsNavigationRow(
                    "Player",
                    icon: "play.fill",
                    tint: .orange,
                    value: settings.automixEnabled ? "Automix" : nil
                ) {
                    PlayerSettingsView()
                }
                SettingsNavigationRow(
                    "Equalizer",
                    icon: "slider.vertical.3",
                    tint: .green,
                    value: settings.equalizerEnabled ? "On" : "Off"
                ) {
                    EqualizerView()
                }
                SettingsNavigationRow(
                    "Downloads",
                    icon: "arrow.down.circle.fill",
                    tint: .teal
                ) {
                    DownloadSettingsView()
                }
            } header: {
                Text("Playback & Offline")
            }

            Section {
                SettingsNavigationRow(
                    "Integrations",
                    icon: "puzzlepiece.extension.fill",
                    tint: .indigo
                ) {
                    IntegrationsSettingsView()
                }
                SettingsNavigationRow(
                    "About",
                    icon: "info.circle.fill",
                    tint: .gray,
                    value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
                ) {
                    AboutSettingsView()
                }
            } header: {
                Text("More")
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayerTracksScroll()
        .loginSheet(state: accountState)
        .task {
            await accountState.restoreSession()
            await accountState.fetchAccountInfo()
        }
    }

    private var accountSection: some View {
        Section {
            HStack(spacing: 14) {
                CachedAvatarView(
                    url: accountState.isLoggedIn ? accountState.accountImageUrl.flatMap(URL.init(string:)) : nil,
                    size: 48
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(accountState.isLoggedIn ? accountState.accountName : "Guest")
                        .font(.headline)
                        .lineLimit(1)
                    Text(accountState.isLoggedIn ? "YouTube Music connected" : "Sign in to sync your library")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if accountState.isLoggedIn {
                    Button("Logout", action: accountState.signOut)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(settings.accentColor)
                } else {
                    Button("Login") { accountState.isLoginSheetPresented = true }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .tint(settings.accentColor)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }
}
