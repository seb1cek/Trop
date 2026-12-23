//
//  DownloadSettingsView.swift
//  Trop
//

import SwiftUI

struct DownloadSettingsView: View {
    @Environment(\.settingsStore) private var settings
    @ObservedObject private var downloadManager = DownloadManager.shared
    @State private var storageBytes: Int64 = 0
    @State private var trackCount = 0

    private var storageLabel: String {
        ByteCountFormatter.string(fromByteCount: storageBytes, countStyle: .file)
    }

    var body: some View {
        @Bindable var settings = settings

        ThemedList {
            Section {
                storageCard
                    .listRowInsets(.init(top: 8, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)
            }

            Section {
                SettingsPickerRow("Download Quality", icon: "waveform", selection: $settings.downloadQuality)
                SettingsToggleRow("Wi-Fi Only", icon: "wifi", isOn: $settings.wifiOnlyDownloads)
                SettingsToggleRow("Auto-Download on Like", icon: "heart.fill", isOn: $settings.autoDownloadOnLike)
            } header: {
                Text("Preferences")
            } footer: {
                Text("Auto-download saves liked songs for offline playback. Wi-Fi Only blocks downloads on cellular data.")
            }

            Section {
                SettingsToggleRow("Smart Cache on Wi-Fi", icon: "bolt.horizontal.circle.fill", isOn: $settings.smartOfflineCacheEnabled)
                if settings.smartOfflineCacheEnabled {
                    Picker("Top Tracks to Keep", selection: $settings.smartOfflineCacheLimit) {
                        Text("10 tracks").tag(10)
                        Text("20 tracks").tag(20)
                        Text("30 tracks").tag(30)
                        Text("50 tracks").tag(50)
                    }
                    Picker("Storage Limit", selection: $settings.smartOfflineCacheMaxGB) {
                        Text("Unlimited").tag(0.0)
                        Text("1 GB").tag(1.0)
                        Text("2 GB").tag(2.0)
                        Text("5 GB").tag(5.0)
                        Text("10 GB").tag(10.0)
                    }
                    Button {
                        Task { await SmartOfflineCache.shared.syncNow(requireWiFi: true) }
                    } label: {
                        HStack {
                            Label(
                                SmartOfflineCache.shared.isSyncing ? "Syncing..." : "Sync Now (Wi-Fi)",
                                systemImage: "arrow.triangle.2.circlepath"
                            )
                            Spacer()
                            if SmartOfflineCache.shared.isSyncing {
                                ProgressView()
                            } else {
                                Text(SmartOfflineCache.shared.lastStatus)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .disabled(SmartOfflineCache.shared.isSyncing)
                }
            } header: {
                Text("Smart Offline Cache")
            } footer: {
                Text("Automatically keeps your most played tracks from Recap downloaded when connected to unmetered Wi-Fi.")
            }

            Section {
                SettingsToggleRow("Download Videos", icon: "film", isOn: $settings.downloadVideos)
            } header: {
                Text("Videos")
            } footer: {
                Text("Also saves the video of downloads that have one. Videos take up much more space, and existing downloads stay audio only.")
            }

            Section {
                SettingsToggleRow("Auto-Download New Episodes", icon: "antenna.radiowaves.left.and.right", isOn: $settings.autoDownloadNewEpisodes)
            } header: {
                Text("Podcasts")
            } footer: {
                Text("Trop checks subscribed podcasts a few times a day. Episodes found in the background download when you next open Trop.")
            }
        }
        .navigationTitle("Download Settings")
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayerTracksScroll()
        .task { await refreshStats() }
        .onChange(of: downloadManager.persistedDownloadCount) { _, _ in
            Task { await refreshStats() }
        }
        // A video is saved after its song was already counted
        .onChange(of: downloadManager.activeDownloads.count) { _, _ in
            Task { await refreshStats() }
        }
    }

    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(storageLabel)
                        .font(.title2.weight(.bold))
                    Text("\(trackCount) offline \(trackCount == 1 ? "track" : "tracks")")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                Button("Clear Cache") {
                    if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
                        let names = (try? FileManager.default.contentsOfDirectory(atPath: caches.path)) ?? []
                        for name in names where name.hasPrefix("trop_") {
                            try? FileManager.default.removeItem(at: caches.appendingPathComponent(name))
                        }
                    }
                    Task { await refreshStats() }
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.themed(\.groupedRow, else: Color(.secondarySystemGroupedBackground)))
        )
    }

    private func refreshStats() async {
        storageBytes = await downloadManager.totalStorageBytes()
        trackCount = downloadManager.persistedDownloadCount
    }
}
