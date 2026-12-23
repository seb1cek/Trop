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
    @State private var searchText = ""
    @State private var exportDocument: SettingsBackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var backupAlertMessage: String?
    private let updater = AppUpdateChecker.shared

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func matches(_ title: String, keywords: String = "") -> Bool {
        guard !query.isEmpty else { return true }
        return title.lowercased().contains(query) || keywords.lowercased().contains(query)
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    private var equalizerStatus: String {
        guard settings.equalizerEnabled else { return "Off" }
        return EqualizerPresets.allWithAutoEQ.first(where: { $0.id == settings.equalizerPresetID })?.name ?? "On"
    }

    private var lyricsStatus: String {
        settings.translateLyrics ? "Translate" : "Synced"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                searchBar

                if query.isEmpty {
                    profileCard
                    quickTogglesRow
                }

                playbackSection
                interfaceSection
                moreSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 110)
        }
        .miniPlayerTracksScroll()
        .themedBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .loginSheet(state: accountState)
        .task {
            await updater.checkForUpdates()
        }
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


    // MARK: - Search

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(settings.accentColor)
            TextField("Search settings", text: $searchText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .tropCapsuleSurface(interactive: true)
    }

    // MARK: - Profile Hero

    private var profileCard: some View {
        HStack(spacing: 14) {
            CachedAvatarView(
                url: accountState.isLoggedIn ? accountState.accountImageUrl.flatMap(URL.init(string:)) : nil,
                size: 50
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(accountState.isLoggedIn ? accountState.accountName : "Guest")
                    .font(.headline)
                    .lineLimit(1)
                Text(accountState.isLoggedIn ? "YouTube Music connected" : "Sign in to sync your library")
                    .font(.caption)
                    .foregroundStyle(.primary.opacity(0.75))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if accountState.isLoggedIn {
                Button(action: accountState.signOut) {
                    Text("Sign out")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.10), in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    accountState.isLoginSheetPresented = true
                } label: {
                    Text("Sign in")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(settings.onAccentColor)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(settings.accentColor, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .tropSurface(cornerRadius: 20)
    }

    // MARK: - Quick Toggles

    private var quickTogglesRow: some View {
        HStack(spacing: 10) {
            quickTile(
                title: "Automix",
                subtitle: settings.automixEnabled ? settings.automixStyle.displayName : "Off",
                icon: "waveform",
                isActive: settings.automixEnabled
            ) {
                settings.automixEnabled.toggle()
            }

            quickTile(
                title: "Equalizer",
                subtitle: settings.equalizerEnabled ? "Active" : "Off",
                icon: "slider.horizontal.3",
                isActive: settings.equalizerEnabled
            ) {
                settings.equalizerEnabled.toggle()
                PlayerController.shared.applyPlaybackSettings()
            }

            quickTile(
                title: "Match Art",
                subtitle: settings.matchArtwork ? "On" : "Off",
                icon: "sparkles",
                isActive: settings.matchArtwork
            ) {
                settings.matchArtwork.toggle()
            }
        }
    }

    private func quickTile(
        title: String,
        subtitle: String,
        icon: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.snappy(duration: 0.22)) {
                action()
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isActive ? settings.accentColor : .secondary)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(isActive ? settings.accentColor : .secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .tropSurface(cornerRadius: 16, interactive: true)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isActive ? settings.accentColor.opacity(0.16) : .clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isActive ? settings.accentColor.opacity(0.45) : .clear, lineWidth: 0.85)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Sections

    @ViewBuilder
    private var playbackSection: some View {
        let showPlayer = matches("Player & Automix", keywords: "crossfade gapless speed volume sponsorblock skip")
        let showEQ = matches("Equalizer & Audio", keywords: "eq bass limiter headphones airpods sony quality normalization")
        let showDownloads = matches("Downloads & Storage", keywords: "offline cache storage")
        if showPlayer || showEQ || showDownloads {
            sectionBlock(title: "PLAYBACK") {
                if showPlayer {
                    navRow("Player & Automix", icon: "waveform.badge.magnifyingglass", value: settings.automixEnabled ? settings.automixStyle.displayName : "Off") {
                        PlayerSettingsView()
                    }
                    if showEQ || showDownloads { rowDivider }
                }
                if showEQ {
                    navRow("Equalizer & Audio", icon: "slider.horizontal.3", value: equalizerStatus) {
                        EqualizerView()
                    }
                    if showDownloads { rowDivider }
                }
                if showDownloads {
                    navRow("Downloads & Storage", icon: "arrow.down.circle") {
                        DownloadSettingsView()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var interfaceSection: some View {
        let showAppearance = matches("Appearance & Icon", keywords: "theme dark light accent app icon home filters")
        let showLyrics = matches("Lyrics", keywords: "translation romanize provider sync font offset")
        let showContent = matches("Content & Home", keywords: "region language podcasts home shortcuts")
        if showAppearance || showLyrics || showContent {
            sectionBlock(title: "INTERFACE") {
                if showAppearance {
                    navRow("Appearance & Icon", icon: "paintpalette", value: settings.themeMode.displayName) {
                        AppearanceSettingsView()
                    }
                    if showLyrics || showContent { rowDivider }
                }
                if showLyrics {
                    navRow("Lyrics", icon: "text.quote", value: lyricsStatus) {
                        LyricsSettingsView()
                    }
                    if showContent { rowDivider }
                }
                if showContent {
                    navRow("Content & Home", icon: "rectangle.grid.2x2") {
                        ContentSettingsView()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var moreSection: some View {
        let showIntegrations = matches("Integrations", keywords: "discord sponsorblock cast")
        let showBackup = matches("Backup & Restore", keywords: "export import json settings backup")
        let showAbout = matches("About Trop", keywords: "version update github licenses")
        if showIntegrations || showBackup || showAbout {
            sectionBlock(title: "MORE") {
                if showIntegrations {
                    navRow("Integrations", icon: "link") {
                        IntegrationsSettingsView()
                    }
                    if showBackup || showAbout { rowDivider }
                }
                if showBackup {
                    Menu {
                        Button {
                            if let data = settings.exportSettingsJSON() {
                                exportDocument = SettingsBackupDocument(data: data)
                                showExporter = true
                            }
                        } label: {
                            Label("Export Settings Backup", systemImage: "square.and.arrow.up")
                        }
                        Button {
                            showImporter = true
                        } label: {
                            Label("Import Settings Backup", systemImage: "square.and.arrow.down")
                        }
                    } label: {
                        rowContent(title: "Backup & Restore", icon: "icloud.and.arrow.up", value: "JSON")
                    }
                    .buttonStyle(.plain)
                    if showAbout { rowDivider }
                }
                if showAbout {
                    let hasUpdate: Bool = {
                        if case .updateAvailable = updater.status { return true }
                        return false
                    }()
                    NavigationLink {
                        AboutSettingsView()
                    } label: {
                        if hasUpdate {
                            HStack(spacing: 14) {
                                Image(systemName: "info.circle")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(settings.accentColor)
                                    .frame(width: 24)
                                Text("About Trop")
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text("Update")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.green, in: Capsule())
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 13)
                            .contentShape(Rectangle())
                        } else {
                            rowContent(title: "About Trop", icon: "info.circle", value: appVersion)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Helpers


    private var rowDivider: some View {
        Divider()
            .padding(.leading, 48)
            .opacity(0.45)
    }

    private func sectionBlock<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 6)

            VStack(spacing: 0) {
                content()
            }
            .tropSurface(cornerRadius: 18)
        }
    }

    private func navRow<Destination: View>(
        _ title: String,
        icon: String,
        value: String? = nil,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            rowContent(title: title, icon: icon, value: value)
        }
        .buttonStyle(.plain)
    }

    private func rowContent(title: String, icon: String, value: String? = nil) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.primary.opacity(0.85))
                .frame(width: 24)

            Text(title)
                .font(.body)
                .foregroundStyle(.primary)

            Spacer(minLength: 8)

            if let value {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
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
