//
//  LyricsShareCardSheet.swift
//  Trop
//
//  Select lyric lines and export a styled shareable image card.
//

import SwiftUI
import UIKit

enum LyricCardTheme: String, CaseIterable, Identifiable {
    case artwork = "Artwork"
    case midnight = "Midnight"
    case sunset = "Sunset"
    case light = "Light"

    var id: String { rawValue }
}

struct LyricsShareCardSheet: View {
    let lines: [LyricLine]
    let initialIndex: Int

    @Environment(\.dismiss) private var dismiss
    private let np = NowPlaying.shared

    @State private var selectedIndices: Set<Int> = []
    @State private var theme: LyricCardTheme = .artwork
    @State private var renderedImage: UIImage?
    @State private var showShareSheet = false

    private var nonEmptyLines: [(index: Int, text: String)] {
        lines.enumerated().compactMap { idx, line in
            let trimmed = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != "♪" else { return nil }
            return (idx, trimmed)
        }
    }

    private var selectedTexts: [String] {
        selectedIndices.sorted().compactMap { idx in
            guard lines.indices.contains(idx) else { return nil }
            let t = lines[idx].text.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    LyricCardCanvas(
                        lines: selectedTexts.isEmpty ? ["Select up to 5 lyric lines below"] : selectedTexts,
                        title: np.title,
                        artist: np.displayArtist,
                        artwork: np.thumbnailUIImage,
                        dominantColors: np.dominantColors,
                        theme: theme
                    )
                    .shadow(color: .black.opacity(0.28), radius: 14, y: 8)
                    .padding(.horizontal, 20)

                    Picker("Theme", selection: $theme) {
                        ForEach(LyricCardTheme.allCases) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Select Lines (\(selectedIndices.count)/5)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if !selectedIndices.isEmpty {
                                Button("Clear") { selectedIndices.removeAll() }
                                    .font(.caption.weight(.semibold))
                            }
                        }
                        .padding(.horizontal, 20)

                        LazyVStack(spacing: 8) {
                            ForEach(nonEmptyLines, id: \.index) { item in
                                let isSelected = selectedIndices.contains(item.index)
                                Button {
                                    toggle(item.index)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                        Text(item.text)
                                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                            .foregroundStyle(.primary)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(isSelected ? Color.accentColor.opacity(0.16) : Color(.secondarySystemBackground))
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
                .padding(.vertical, 16)
            }
            .navigationTitle("Share Lyric Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        renderAndShare()
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                    }
                    .disabled(selectedTexts.isEmpty)
                }
            }
            .onAppear {
                if selectedIndices.isEmpty {
                    let start = nonEmptyLines.first(where: { $0.index >= initialIndex })?.index
                        ?? nonEmptyLines.first?.index
                    if let s = start {
                        selectedIndices.insert(s)
                        if let pos = nonEmptyLines.firstIndex(where: { $0.index == s }),
                           pos + 1 < nonEmptyLines.count {
                            selectedIndices.insert(nonEmptyLines[pos + 1].index)
                        }
                    }
                }
            }
            .sheet(isPresented: $showShareSheet) {
                if let img = renderedImage {
                    ActivityShareSheet(items: [img])
                }
            }
        }
    }

    private func toggle(_ index: Int) {
        if selectedIndices.contains(index) {
            selectedIndices.remove(index)
        } else if selectedIndices.count < 5 {
            selectedIndices.insert(index)
        }
    }

    @MainActor
    private func renderAndShare() {
        let card = LyricCardCanvas(
            lines: selectedTexts,
            title: np.title,
            artist: np.displayArtist,
            artwork: np.thumbnailUIImage,
            dominantColors: np.dominantColors,
            theme: theme
        )
        .frame(width: 360)

        let renderer = ImageRenderer(content: card)
        renderer.scale = 3.0
        if let image = renderer.uiImage {
            renderedImage = image
            showShareSheet = true
        }
    }
}

private struct LyricCardCanvas: View {
    let lines: [String]
    let title: String
    let artist: String
    let artwork: UIImage?
    let dominantColors: [Color]
    let theme: LyricCardTheme

    private var foregroundColor: Color {
        theme == .light ? .black : .white
    }

    private var gradientColors: [Color] {
        switch theme {
        case .artwork:
            let first = dominantColors.first ?? Color.indigo
            let second = dominantColors.dropFirst().first ?? Color.black
            return [first, second]
        case .midnight:
            return [Color(red: 0.08, green: 0.1, blue: 0.22), Color(red: 0.03, green: 0.04, blue: 0.09)]
        case .sunset:
            return [Color(red: 0.85, green: 0.25, blue: 0.35), Color(red: 0.35, green: 0.1, blue: 0.45)]
        case .light:
            return [Color(white: 0.96), Color(white: 0.89)]
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                if let artwork {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(foregroundColor.opacity(0.15))
                        .frame(width: 48, height: 48)
                        .overlay(Image(systemName: "music.note").foregroundStyle(foregroundColor))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(foregroundColor)
                        .lineLimit(1)
                    Text(artist)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(foregroundColor.opacity(0.75))
                        .lineLimit(1)
                }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, text in
                    Text(text)
                        .font(.system(size: 21, weight: .bold, design: .rounded))
                        .foregroundStyle(foregroundColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 6)

            HStack {
                Image(systemName: "waveform")
                    .font(.caption.weight(.bold))
                Text("Trop")
                    .font(.caption.weight(.bold))
                    .tracking(1)
                Spacer()
            }
            .foregroundStyle(foregroundColor.opacity(0.55))
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
    }
}
