//
//  ListenBrainzSettingsView.swift
//  Trop
//

import SwiftUI

struct ListenBrainzSettingsView: View {
    @State private var isEnabled = ListenBrainzConfig.shared.isEnabled
    @State private var syncRecap = ListenBrainzConfig.shared.syncRecap
    @State private var serverURL = ListenBrainzConfig.shared.serverURL
    @State private var username = ListenBrainzConfig.shared.username
    @State private var hasToken = ListenBrainzConfig.shared.hasToken
    @State private var tokenInput = ""
    @State private var isVerifying = false
    @State private var statusMessage: String?
    @State private var isError = false

    var body: some View {
        ThemedList {
            Section {
                if let username, hasToken {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.title2)
                            .foregroundStyle(.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Connected as \(username)")
                                .font(.headline)
                            Text(serverURL)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button("Disconnect", role: .destructive) {
                            ListenBrainzConfig.shared.disconnect()
                            self.username = nil
                            self.hasToken = false
                            self.isEnabled = false
                            self.tokenInput = ""
                            self.statusMessage = nil
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 4)
                }

                SecureField(hasToken ? "Enter new token to replace" : "User Token", text: $tokenInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                TextField("Server URL", text: $serverURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Button {
                    Task { await verifyAndSave() }
                } label: {
                    HStack {
                        Text(hasToken && tokenInput.isEmpty ? "Re-verify Connection" : "Connect & Verify")
                        Spacer()
                        if isVerifying {
                            ProgressView()
                        }
                    }
                }
                .disabled(isVerifying || (!hasToken && tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))

                if let statusMessage {
                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(isError ? .red : .green)
                }
            } header: {
                Text("Account")
            } footer: {
                Text(
                    "Paste your token from listenbrainz.org/settings, or point Server URL to any "
                        + "self-hosted ListenBrainz-compatible server (Maloja, Koito, Multi-Scrobbler). "
                        + "Your token is stored in Keychain."
                )
            }

            Section {
                Toggle("Scrobble Plays", isOn: $isEnabled)
                    .disabled(!hasToken)
                Toggle("Sync into Recap", isOn: $syncRecap)
                    .disabled(!hasToken || !isEnabled)
            } header: {
                Text("Options")
            } footer: {
                Text(
                    "Merges listens from other devices (such as Aeri on desktop or other "
                        + "ListenBrainz clients) into Trop's Recap with automatic duplicate detection."
                )
            }
        }
        .navigationTitle("ListenBrainz")
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayerTracksScroll()
        .onChange(of: isEnabled) { _, newValue in
            ListenBrainzConfig.shared.isEnabled = newValue
        }
        .onChange(of: syncRecap) { _, newValue in
            ListenBrainzConfig.shared.syncRecap = newValue
        }
    }

    private func verifyAndSave() async {
        isVerifying = true
        statusMessage = nil
        isError = false

        let candidateToken = tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (ListenBrainzConfig.shared.token ?? "")
            : tokenInput
        let normalizedURL = ListenBrainzConfig.normalizeServerURL(serverURL)

        do {
            let resolvedUser = try await ListenBrainzService.shared.validateToken(candidateToken, serverURL: normalizedURL)
            ListenBrainzConfig.shared.serverURL = normalizedURL
            ListenBrainzConfig.shared.saveToken(candidateToken)
            ListenBrainzConfig.shared.username = resolvedUser
            ListenBrainzConfig.shared.isEnabled = true

            serverURL = normalizedURL
            username = resolvedUser
            hasToken = true
            isEnabled = true
            tokenInput = ""
            statusMessage = "Connected as \(resolvedUser)."
        } catch {
            isError = true
            statusMessage = error.localizedDescription
        }
        isVerifying = false
    }
}
