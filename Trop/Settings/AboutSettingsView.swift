//
//  AboutSettingsView.swift
//  Trop
//
//  Created by 686udjie on 26/08/2026.
//

import SwiftUI

struct AboutSettingsView: View {
    @Environment(SettingsStore.self) private var settings

    private var versionString: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }

    private var buildString: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
    }

    var body: some View {
        ThemedList {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: "waveform.circle.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(settings.accentColor.gradient)
                    Text("Trop")
                        .font(.title2.bold())
                    Text("Version \(versionString) (Build \(buildString))")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text("Personal fork of SwiftyMedia/Trop ? GPLv3")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            .listRowBackground(Color.clear)

            Section {
                HStack {
                    Text("Version")
                    Spacer()
                    Text(versionString)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                HStack {
                    Text("Build")
                    Spacer()
                    Text(buildString)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }

            Section {
                if let forkURL = URL(string: "https://github.com/seb1cek/Trop") {
                    Link(destination: forkURL) {
                        Label("GitHub (seb1cek/Trop)", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
                if let upstreamURL = URL(string: "https://github.com/SwiftyMedia/Trop") {
                    Link(destination: upstreamURL) {
                        Label("Upstream (SwiftyMedia/Trop)", systemImage: "arrow.triangle.branch")
                    }
                }
                if let discordURL = URL(string: "https://discord.gg/QrMwZAfU97") {
                    Link(destination: discordURL) {
                        Label("Discord", systemImage: "bubble.left.and.bubble.right")
                    }
                }
            } header: {
                Text("Links")
            } footer: {
                Text("Trop is not affiliated with, endorsed by, or sponsored by Google or YouTube.")
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayerTracksScroll()
    }
}
