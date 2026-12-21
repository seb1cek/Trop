//
//  IntegrationsSettingsView.swift
//  Trop
//

import SwiftUI

struct IntegrationsSettingsView: View {
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        ThemedList {
            Section {
                SettingsNavigationRow(
                    "Discord",
                    icon: "gamecontroller.fill",
                    tint: .indigo,
                    value: DiscordIntegration.shared.isEnabled ? "On" : "Off"
                ) {
                    DiscordSettingsView()
                }
                SettingsNavigationRow(
                    "Canvas",
                    icon: "film.fill",
                    tint: .pink,
                    value: settings.canvasEnabled ? "On" : "Off"
                ) {
                    CanvasSettingsView()
                }
                SettingsNavigationRow(
                    "SponsorBlock",
                    icon: "forward.end.fill",
                    tint: .red,
                    value: SponsorBlock.isEnabled ? "On" : "Off"
                ) {
                    SponsorBlockSettingsView()
                }
                SettingsNavigationRow(
                    "ListenBrainz",
                    icon: "waveform.path.ecg",
                    tint: .orange,
                    value: ListenBrainzConfig.shared.isEnabled && ListenBrainzConfig.shared.hasToken ? "On" : "Off"
                ) {
                    ListenBrainzSettingsView()
                }
            } footer: {
                Text("Connect external services to enhance your experience.")
            }
        }
        .navigationTitle("Integrations")
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayerTracksScroll()
    }
}
