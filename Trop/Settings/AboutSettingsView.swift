//
//  AboutSettingsView.swift
//  Trop
//
//  Created by 686udjie on 26/08/2026.
//

import Observation
import SwiftUI

struct AppUpdateInfo: Sendable, Equatable {
    let version: String
    let buildVersion: String
    let notes: String
    let dateString: String?
    let downloadURL: URL?
}

@MainActor
@Observable
final class AppUpdateChecker {
    static let shared = AppUpdateChecker()

    enum Status: Equatable {
        case idle
        case checking
        case updateAvailable(AppUpdateInfo)
        case upToDate
        case failed
    }

    private(set) var status: Status = .idle
    private static let sourceURL = URL(string: "https://github.com/seb1cek/Trop/releases/download/nightly/altstore.json")!

    private struct AltStoreSource: Decodable {
        struct App: Decodable {
            struct Version: Decodable {
                let version: String
                let buildVersion: String?
                let date: String?
                let localizedDescription: String?
                let downloadURL: String?
            }
            let versions: [Version]
        }
        let apps: [App]
    }

    private init() {}

    func checkForUpdates(force: Bool = false) async {
        if !force, case .checking = status { return }
        status = .checking

        var request = URLRequest(url: Self.sourceURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                status = .failed
                return
            }
            let decoded = try JSONDecoder().decode(AltStoreSource.self, from: data)
            guard let latest = decoded.apps.first?.versions.first else {
                status = .failed
                return
            }

            let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
            let currentBuild = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0") ?? 0
            let latestBuild = Int(latest.buildVersion ?? "0") ?? 0

            let isNewerVersion = Self.compareVersion(latest.version, isGreaterThan: currentVersion)
            let isNewerBuild = latestBuild > currentBuild && latestBuild > 0

            if isNewerVersion || isNewerBuild {
                let info = AppUpdateInfo(
                    version: latest.version,
                    buildVersion: latest.buildVersion ?? "",
                    notes: latest.localizedDescription ?? "A newer nightly build of Trop is ready to install.",
                    dateString: latest.date,
                    downloadURL: latest.downloadURL.flatMap(URL.init(string:))
                )
                status = .updateAvailable(info)
            } else {
                status = .upToDate
            }
        } catch {
            status = .failed
        }
    }

    private static func compareVersion(_ lhs: String, isGreaterThan rhs: String) -> Bool {
        let a = lhs.split(separator: ".").compactMap { Int($0) }
        let b = rhs.split(separator: ".").compactMap { Int($0) }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }
}

struct AboutSettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.openURL) private var openURL
    private let updater = AppUpdateChecker.shared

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
                    Text("Personal fork of SwiftyMedia/Trop · GPLv3")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            .listRowBackground(Color.clear)

            updateSection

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
        .task {
            await updater.checkForUpdates()
        }
    }

    @ViewBuilder
    private var updateSection: some View {
        Section {
            switch updater.status {
            case .updateAvailable(let info):
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.down.app.fill")
                            .font(.title2)
                            .foregroundStyle(settings.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Update Available")
                                .font(.headline)
                            Text("v\(versionString) → v\(info.version)" + (info.buildVersion.isEmpty ? "" : " (Build \(info.buildVersion))"))
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(settings.accentColor)
                        }
                        Spacer()
                    }

                    Text(info.notes)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button {
                            if let url = URL(string: "sidestore://") {
                                openURL(url)
                            }
                        } label: {
                            Label("Open SideStore", systemImage: "arrow.triangle.2.circlepath")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(settings.accentColor)

                        if let releaseURL = URL(string: "https://github.com/seb1cek/Trop/releases/tag/nightly") {
                            Link(destination: releaseURL) {
                                Label("Release", systemImage: "safari")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
                .padding(.vertical, 6)

            case .checking:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Checking for updates...")
                        .foregroundStyle(.secondary)
                }

            case .upToDate:
                HStack {
                    Label("You're up to date", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Spacer()
                    Button("Check Again") {
                        Task { await updater.checkForUpdates(force: true) }
                    }
                    .font(.subheadline.weight(.medium))
                }

            case .idle, .failed:
                Button {
                    Task { await updater.checkForUpdates(force: true) }
                } label: {
                    HStack {
                        Label("Check for Updates", systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        if case .failed = updater.status {
                            Text("Offline / Retry")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        } header: {
            Text("Software Update")
        }
    }
}
