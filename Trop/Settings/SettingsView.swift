//
//  SettingsView.swift
//  Trop
//
//  Created by 686udjie on 16/07/2026.
//

import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Bindable private var accountState = AccountSheetState.shared
    @State private var exportDocument: SettingsBackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var backupAlertMessage: String?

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
                Button {
                    if let data = settings.exportSettingsJSON() {
                        exportDocument = SettingsBackupDocument(data: data)
                        showExporter = true
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.and.arrow.up.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(Color.cyan.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        Text("Export Settings Backup")
                            .foregroundStyle(.primary)
                    }
                }
                Button {
                    showImporter = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.and.arrow.down.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(Color.mint.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        Text("Import Settings Backup")
                            .foregroundStyle(.primary)
                    }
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
        .fileExporter(
            isPresented: $showExporter,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "trop-settings-backup"
        ) { result in
            if case .success = result {
                backupAlertMessage = "Settings backup exported."
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json]
        ) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    let count = settings.importSettingsJSON(data)
                    backupAlertMessage = count > 0
                        ? "Restored \(count) settings. Restart Trop to apply all changes."
                        : "No valid Trop settings found in that file."
                }
            }
        }
        .alert("Settings Backup", isPresented: Binding(
            get: { backupAlertMessage != nil },
            set: { if !$0 { backupAlertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(backupAlertMessage ?? "")
        }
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

private struct SettingsBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
