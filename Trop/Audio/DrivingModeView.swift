//
//  DrivingModeView.swift
//  Trop
//
//  High-contrast, large-target Car / Driving Mode player interface.
//

import SwiftUI
import UIKit

struct DrivingModeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(SettingsStore.self) private var settings
    @Bindable private var np = NowPlaying.shared
    @ObservedObject private var likeStore = LikeStore.shared
    private let player = PlayerController.shared

    private var currentSong: SongItem? {
        np.queueSongs.indices.contains(np.queueIndex) ? np.queueSongs[np.queueIndex] : nil
    }

    private var isLiked: Bool {
        guard let song = currentSong else { return false }
        return likeStore.isLiked(videoId: song.videoId)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let accent = np.accentColor {
                LinearGradient(
                    colors: [accent.opacity(0.32), Color.black],
                    startPoint: .top,
                    endPoint: .center
                )
                .ignoresSafeArea()
            }

            VStack(spacing: 24) {
                topBar
                Spacer(minLength: 8)
                artworkAndInfo
                progressSection
                transportControls
                bottomQuickRow
                Spacer(minLength: 12)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .preferredColorScheme(.dark)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var topBar: some View {
        HStack {
            Label("Driving Mode", systemImage: "car.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.white.opacity(0.14), in: Capsule())

            Spacer()

            Button {
                triggerHaptic(.light)
                dismiss()
            } label: {
                Text("Exit")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Color.white, in: Capsule())
            }
            .accessibilityLabel("Exit Driving Mode")
        }
    }

    private var artworkAndInfo: some View {
        VStack(spacing: 18) {
            Group {
                if let uiImage = np.thumbnailUIImage {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        Color.white.opacity(0.12)
                        Image(systemName: "music.note")
                            .font(.system(size: 56))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
            }
            .frame(width: 180, height: 180)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.5), radius: 16, y: 8)

            VStack(spacing: 6) {
                Text(np.title.isEmpty ? "Nothing Playing" : np.title)
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)

                Text(np.displayArtist)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
        }
    }

    private var progressSection: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.2))
                    Capsule().fill(Color.white)
                        .frame(width: max(6, geo.size.width * CGFloat(min(max(np.progress, 0), 1))))
                }
            }
            .frame(height: 10)

            HStack {
                Text(DurationFormat.playbackTime(np.currentTime))
                Spacer()
                Text(DurationFormat.playbackTime(np.duration))
            }
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(.white.opacity(0.75))
        }
    }

    private var transportControls: some View {
        HStack(spacing: 28) {
            Button {
                triggerHaptic(.medium)
                np.playPrevious()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(np.hasPrevious ? .white : .white.opacity(0.3))
                    .frame(width: 82, height: 82)
                    .background(.white.opacity(0.14), in: Circle())
            }
            .disabled(!np.hasPrevious)
            .accessibilityLabel("Previous Track")

            Button {
                triggerHaptic(.heavy)
                player.togglePlayPause()
            } label: {
                Image(systemName: np.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 46, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 108, height: 108)
                    .background(Color.white, in: Circle())
            }
            .accessibilityLabel(np.isPlaying ? "Pause" : "Play")

            Button {
                triggerHaptic(.medium)
                np.playNext()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(np.hasNext ? .white : .white.opacity(0.3))
                    .frame(width: 82, height: 82)
                    .background(.white.opacity(0.14), in: Circle())
            }
            .disabled(!np.hasNext)
            .accessibilityLabel("Next Track")
        }
        .padding(.vertical, 8)
    }

    private var bottomQuickRow: some View {
        HStack(spacing: 16) {
            Button {
                guard let song = currentSong else { return }
                triggerHaptic(.medium)
                Task { await likeStore.toggle(song: song) }
            } label: {
                Label(isLiked ? "Liked" : "Like", systemImage: isLiked ? "heart.fill" : "heart")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(isLiked ? .pink : .white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .background(.white.opacity(isLiked ? 0.2 : 0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            Button {
                triggerHaptic(.medium)
                if np.isShuffleOn {
                    np.disableShuffle()
                } else {
                    np.shuffleQueue()
                }
            } label: {
                Label(np.isShuffleOn ? "Shuffled" : "Shuffle", systemImage: "shuffle")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(np.isShuffleOn ? settings.accentColor : .white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .background(.white.opacity(np.isShuffleOn ? 0.2 : 0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    private func triggerHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard settings.hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
}
