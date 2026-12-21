//
//  SongRowView.swift
//  Trop
//
// Created by 686udjie on 12/09/2026.
//

import SwiftUI
import UIKit

/// Trailing ⋮ button shared by every song row.
struct MoreButton: View {
    @Environment(SettingsStore.self) private var settings
    let action: () -> Void

    var body: some View {
        Button(action: action, label: {
            VerticalEllipsis(font: .body.weight(.bold))
                .foregroundStyle(settings.accentColor)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        })
        .buttonStyle(.plain)
        .accessibilityLabel("More")
    }
}

/// Apple’s standard horizontal ellipsis, rotated for a consistent vertical
/// overflow affordance across rows, players, comments, and detail headers.
struct VerticalEllipsis: View {
    var font: Font = .body.weight(.bold)

    var body: some View {
        Image(systemName: "ellipsis")
            .font(font)
            .rotationEffect(.degrees(90))
    }
}

/// The "E" badge before explicit songs' and albums' subtitles, sized and coloured by the surrounding font and style
struct ExplicitBadgeView: View {
    var body: some View {
        Image(systemName: "e.square.fill")
            .accessibilityLabel("Explicit")
    }
}

/// Unified song row: artwork + title + artists • duration + overflow menu.
/// Replaces AlbumSongRow, PlaylistSongRow, PodcastEpisodeRow, DownloadedSongRow
/// and the song branch of YouTubeListItemView.
struct SongRowView: View {
    let song: SongItem
    var artSize: CGFloat = DesignTokens.thumbSmall
    var artRadius: CGFloat = DesignTokens.thumbRadius
    var onTap: () -> Void
    var onNavigate: ((DetailRoute) -> Void)?

    @State private var durations = DurationResolver()
    @State private var showSongMenu = false
    @State private var swipeOffset: CGFloat = 0
    @State private var swipeFeedbackText: String?
    @ObservedObject private var downloadManager = DownloadManager.shared
    @ObservedObject private var likeStore = LikeStore.shared
    @Environment(\.settingsStore) private var settings
    @Environment(\.isRowSelectionActive) private var isRowSelectionActive
    @Environment(\.isRowSelected) private var isRowSelected

    var body: some View {
        HStack(spacing: DesignTokens.rowSpacing) {
            AsyncImageView(url: song.thumbnailUrl)
                .frame(width: artSize, height: artSize)
                .clipShape(RoundedRectangle(cornerRadius: artRadius, style: .continuous))
                .selectionDimmedArtwork(active: isRowSelectionActive, selected: isRowSelected)

            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(.primary)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    if song.videoId.hasPrefix("local_") {
                        Text("LOCAL")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.teal)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.teal.opacity(0.18), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    if !song.videoId.hasPrefix("local_"), downloadManager.isDownloaded(videoId: song.videoId) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.teal)
                            .accessibilityLabel("Downloaded")
                    }
                    if song.isExplicit {
                        ExplicitBadgeView()
                    }
                    Text(song.subtitleLine(duration: durations.effectiveDuration(known: song.duration)))
                        .lineLimit(1)
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }

            Spacer()

            HStack(spacing: 2) {
                if !isRowSelectionActive {
                    MoreButton {
                        showSongMenu = true
                    }
                    .transition(.opacity)
                }
            }
            .sheet(isPresented: $showSongMenu) {
                SongMenuSheet(
                    song: song,
                    onNavigate: { onNavigate?($0) }
                )
            }
        }
        .background(DownloadCellProgressView(song: song))
        .padding(.horizontal, DesignTokens.screenHPadding)
        .padding(.vertical, DesignTokens.rowVPadding)
        .background(Color.clear)
        .offset(x: swipeOffset)
        .background(swipeActionBackground)
        .overlay(alignment: .trailing) {
            if let feedback = swipeFeedbackText {
                Text(feedback)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(settings.accentColor, in: Capsule())
                    .padding(.trailing, DesignTokens.screenHPadding + 4)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .simultaneousGesture(rowSwipeGesture)
        .task { await durations.resolve(videoId: song.videoId, knownDuration: song.duration) }
        .onReceive(NotificationCenter.default.publisher(for: .durationDidUpdate)) { notification in
            durations.handleUpdate(notification, videoId: song.videoId)
        }
    }

    @ViewBuilder
    private var swipeActionBackground: some View {
        if swipeOffset > 8 {
            HStack {
                Label("Play Next", systemImage: "text.insert")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(settings.accentColor, in: Capsule())
                    .padding(.leading, DesignTokens.screenHPadding)
                Spacer()
            }
        } else if swipeOffset < -8 {
            let isDeepDownload = swipeOffset < -125 && !song.videoId.hasPrefix("local_")
            let isLiked = likeStore.isLiked(videoId: song.videoId)
            HStack {
                Spacer()
                Label(
                    isDeepDownload ? "Download" : (isLiked ? "Unlike" : "Like"),
                    systemImage: isDeepDownload ? "arrow.down.circle.fill" : (isLiked ? "heart.slash.fill" : "heart.fill")
                )
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(isDeepDownload ? Color.teal : Color.pink, in: Capsule())
                .padding(.trailing, DesignTokens.screenHPadding)
            }
        }
    }

    private var rowSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 24)
            .onChanged { value in
                guard settings.rowSwipeActions, !isRowSelectionActive else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                guard abs(dx) > abs(dy) * 1.6 else { return }
                swipeOffset = max(-160, min(110, dx * 0.85))
            }
            .onEnded { _ in
                guard settings.rowSwipeActions, !isRowSelectionActive else {
                    swipeOffset = 0
                    return
                }
                let finalOffset = swipeOffset
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    swipeOffset = 0
                }
                if finalOffset > 64 {
                    triggerPlayNext()
                } else if finalOffset < -125, !song.videoId.hasPrefix("local_") {
                    triggerDownload()
                } else if finalOffset < -64 {
                    triggerLikeToggle()
                }
            }
    }

    private func triggerPlayNext() {
        let np = NowPlaying.shared
        let insertIndex = min(np.queueIndex + 1, np.queueSongs.count)
        np.queueSongs.insert(song, at: insertIndex)
        np.repairQueueIndex()
        np.persistQueueState()
        if settings.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
        showSwipeFeedback("Up Next")
    }

    private func triggerLikeToggle() {
        let willLike = !likeStore.isLiked(videoId: song.videoId)
        if settings.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        showSwipeFeedback(willLike ? "Liked" : "Unliked")
        Task { await likeStore.toggle(song: song) }
    }

    private func triggerDownload() {
        if settings.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
        if downloadManager.isDownloaded(videoId: song.videoId) {
            showSwipeFeedback("Downloaded")
        } else {
            showSwipeFeedback("Downloading")
            Task { await downloadManager.download(song: song) }
        }
    }

    private func showSwipeFeedback(_ text: String) {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
            swipeFeedbackText = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            withAnimation(.easeOut(duration: 0.25)) {
                if swipeFeedbackText == text {
                    swipeFeedbackText = nil
                }
            }
        }
    }
}

/// Full-cell progress background shown while a song is downloading.
struct DownloadCellProgressView: View {
    let song: SongItem
    @ObservedObject private var downloadManager = DownloadManager.shared
    @Environment(\.settingsStore) private var settings

    var body: some View {
        let state = downloadManager.state(for: song.videoId)
        return GeometryReader { geo in
            if case .downloading(let fraction) = state {
                settings.accentColor.opacity(0.25)
                    .frame(
                        width: geo.size.width * CGFloat(min(max(fraction, 0), 1)),
                        height: geo.size.height
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: state)
    }
}
