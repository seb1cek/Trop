//
//  LyricsSettingsView.swift
//  Trop
//
//  Created by 686udjie on 20/08/2026.
//

import SwiftUI

struct LyricsSettingsView: View {
    @Environment(\.settingsStore) private var settings

    var body: some View {
        @Bindable var settings = settings

        ThemedList {
            Section {
                ForEach(LyricsProviderRegistry.all, id: \.id) { provider in
                    Toggle(isOn: Binding(
                        get: { !settings.disabledLyricsProviders.contains(provider.id) },
                        set: { enabled in
                            var disabled = settings.disabledLyricsProviders
                            if enabled {
                                disabled.remove(provider.id)
                            } else {
                                disabled.insert(provider.id)
                            }
                            settings.disabledLyricsProviders = disabled
                        }
                    )) {
                        Label(provider.name, systemImage: "music.note")
                    }
                }
            } header: {
                Text("Providers")
            } footer: {
                Text("Disabled providers are skipped when fetching lyrics.")
            }

            Section {
                SettingsToggleRow(
                    "Translate Lyrics",
                    icon: "translate",
                    isOn: $settings.translateLyrics
                )
                Picker(selection: $settings.lyricsTranslationLanguage) {
                    Text("Czech").tag("cs")
                    Text("English").tag("en")
                    Text("Slovak").tag("sk")
                    Text("German").tag("de")
                    Text("Spanish").tag("es")
                    Text("French").tag("fr")
                    Text("Polish").tag("pl")
                    Text("Japanese").tag("ja")
                } label: {
                    Label("Target Language", systemImage: "character.bubble")
                }
            } header: {
                Text("Translation")
            } footer: {
                Text("Uses on-device translation to display translated lines beneath each lyric.")
            }

            Section {
                NavigationLink {
                    LyricsProviderOrderView()
                } label: {
                    Label("Provider Order", systemImage: "list.number")
                }
                SettingsToggleRow(
                    "Keep Screen Awake",
                    icon: "sun.max",
                    isOn: $settings.keepScreenAwakeOnLyrics
                )
            } footer: {
                Text("Prevents your display from sleeping while viewing lyrics.")
            }
        }
        .navigationTitle("Lyrics")
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayerTracksScroll()
    }
}
