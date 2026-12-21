//
//  FullPlayerView.swift
//  Trop
//
//  Created by 686udjie on 18/07/2026.
//

import SwiftUI

struct FullPlayerView: View {
    let onCollapse: () -> Void

    @Environment(SettingsStore.self) private var settings
    private let player = PlayerController.shared
    @Bindable private var np = NowPlaying.shared
    private var crossfade: CrossfadeController { CrossfadeController.shared }
    private var eqManager: PerDeviceEQManager { PerDeviceEQManager.shared }
    @State private var showEqualizerSheet = false
    @State private var editingProgress: Float = 0
    @State private var isEditingSlider = false
    @State private var collapseOffset: CGFloat = 0

    @ObservedObject private var likeStore = LikeStore.shared
    private var isLiked: Bool {
        guard let song = np.queueSongs.indices.contains(np.queueIndex) ? np.queueSongs[np.queueIndex] : nil else { return false }
        return likeStore.isLiked(videoId: song.videoId)
    }
    @State private var showLyrics = false
    @State private var showQueue = false
    @State private var isQueueSelecting = false
    @State private var queueListFrame: CGRect = .zero
    @Namespace private var queueMorph
    @State private var pendingRoute: DetailRoute?
    @State private var showSongMenu = false
    @State private var artworkEntryOffset: CGFloat = 0
    @State private var showLikeBurst = false
    @State private var lyricPreview = LyricPreview.empty
    @State private var lyricPreviewVideoId: String?
    @State private var canvasDominantColors: [Color]?

    private var playerBackgroundColors: [Color] {
        canvasDominantColors ?? np.dominantColors
    }

    /// Artwork is small in the queue header
    private var artworkInQueue: Bool {
        showQueue && !np.isVideoMode && !showLyrics
    }

    /// True once lyrics (synced or plain) have been fetched for this track.
    /// Used to offer an entry point even when the provider only returned
    /// unsynced lyrics and there is no "current line" to preview.
    private var hasLyricsForCurrentTrack: Bool {
        guard let videoId = np.videoId else { return false }
        return LyricsState.shared.availableVideoIds.contains(videoId)
    }

    var body: some View {
        GeometryReader { geometry in
            let horizontalPadding: CGFloat = geometry.size.width < 375 ? 24 : 32
            let isCompact = geometry.size.height < 700

            ZStack {
                // Opaque base for every mode. The gradient fades out over it
                // for video: swapping whole background views made the old one
                // vanish in a frame, showing the app behind the player.
                Color.black
                    .ignoresSafeArea()
                if settings.playerBackgroundStyle != .solid {
                    // Subtle Cinema ambient glow over pure OLED black
                    NowPlayingMeshBackground(colors: playerBackgroundColors, isPaused: np.isVideoMode)
                        .ignoresSafeArea()
                        .opacity(np.isVideoMode ? 0 : 0.45)
                }

                // Full-bleed Cinema artwork slot; the queue header holds the other
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: min(
                        (geometry.size.height + geometry.safeAreaInsets.top) * 0.68,
                        geometry.size.height * 0.72
                    ))
                    .matchedGeometryEffect(id: QueueMorphID.heroArtwork, in: queueMorph)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)

                // One artwork view shrinks into the queue header; kept at opacity 0 in video mode so it fades, not cuts
                let songArtworkVisible = !showLyrics && !showQueue && !np.isVideoMode
                if !showLyrics {
                    songArtwork
                        .compositingGroup()
                        .mask { artworkMask(inQueue: artworkInQueue) }
                        .clipShape(.rect(cornerRadius: artworkInQueue ? 8 : 0, style: .continuous))
                        .matchedGeometryEffect(
                            id: artworkInQueue ? QueueMorphID.queueArtwork : QueueMorphID.heroArtwork,
                            in: queueMorph,
                            isSource: false
                        )
                        .opacity(np.isVideoMode ? 0 : 1)
                        .allowsHitTesting(songArtworkVisible)
                }

                if songArtworkVisible {
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.55), location: 0),
                            .init(color: .black.opacity(0.18), location: 0.16),
                            .init(color: .clear, location: 0.32)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                }

                VStack(spacing: 0) {
                    Capsule()
                        .fill(.white.opacity(0.35))
                        .frame(width: 36, height: 5)
                        .padding(.top, 12)
                        .padding(.bottom, 10)
                        .contentShape(Rectangle().size(width: 60, height: 30))
                        .onTapGesture {
                            guard showLyrics else { return }
                            withAnimation(.easeInOut(duration: 0.3)) {
                                showLyrics = false
                            }
                        }
                        .gesture(lyricsCloseDrag)
                        .accessibilityLabel(showLyrics ? "Close lyrics" : "Collapse player")

                    if showLyrics {
                        LyricsView(
                            showLyrics: $showLyrics,
                            pendingRoute: $pendingRoute,
                            progressSlider: { progressSlider(horizontalPadding: horizontalPadding) }
                        )
                    } else if np.isVideoMode {
                        musicVideoContent
                    } else {
                        if showQueue {
                            QueueView(
                                showQueue: $showQueue,
                                isShuffleOn: $np.isShuffleOn,
                                isRepeatOn: $np.isRepeatOn,
                                pendingRoute: $pendingRoute,
                                morphNamespace: queueMorph,
                                onSelectingChange: { isQueueSelecting = $0 },
                                onListFrameChange: { queueListFrame = $0 }
                            )
                        } else {
                            cinemaTopBar(horizontalPadding: horizontalPadding)
                                .padding(.bottom, isCompact ? 4 : 8)

                            Spacer(minLength: isCompact ? 8 : 16)

                            if crossfade.isMixing {
                                Menu {
                                    Section("Automix Style") {
                                        ForEach(AutomixStyle.allCases) { style in
                                            Button {
                                                settings.automixEnabled = true
                                                settings.automixStyle = style
                                            } label: {
                                                Label(style.displayName, systemImage: settings.automixEnabled && settings.automixStyle == style ? "checkmark" : "waveform")
                                            }
                                        }
                                    }
                                    Button(role: .destructive) {
                                        settings.automixEnabled = false
                                    } label: {
                                        Label("Turn Off Automix", systemImage: "xmark.circle")
                                    }
                                } label: {
                                    AutomixIndicatorBadge(styleName: crossfade.activeMixStyleName, progress: crossfade.mixProgress)
                                }
                                .padding(.bottom, 8)
                                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                            }

                            titleAndActionsRow
                                .padding(.horizontal, horizontalPadding)
                                .padding(.bottom, isCompact ? 10 : 12)
                                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: crossfade.isMixing)

                            LyricsEntryRow(
                                preview: lyricPreview,
                                hasLyrics: hasLyricsForCurrentTrack,
                                horizontalPadding: horizontalPadding,
                                onOpen: {
                                    withAnimation(.easeInOut(duration: 0.3)) {
                                        showLyrics = true
                                    }
                                }
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: 44, alignment: .bottom)
                        }

                        // Shared with the queue so the transport holds still while the layout changes
                        if !(showQueue && isQueueSelecting) {
                            playerTransport(horizontalPadding: horizontalPadding, isCompact: isCompact)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .offset(y: collapseOffset)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: collapseOffset)
            .animation(.playerQueueMorph, value: showQueue)
            .animation(SelectionAnimation.swap, value: isQueueSelecting)
            .simultaneousGesture(collapseDrag)
            .onChange(of: np.videoId) { _, _ in
                // Video mode carries over to the next track (NowPlaying swaps
                // the stage once its verdict is in); only reset the song view.
                if !np.prefersVideoMode {
                    np.isVideoMode = false
                }
                if !np.isVideoMode {
                    showQueue = false
                }
                showLyrics = false
                preloadLyrics()
            }
            .onAppear {
                np.isFullPlayerVisible = true
                np.continueVideoModeIfPreferred()
                player.warmVideoIfUseful()
            }
            .onDisappear {
                np.isFullPlayerVisible = false
                player.coolWarmVideo()
            }
            .onChange(of: np.isVideoMode) { _, isVideoMode in
                // Leaving video (by hand or for a track without one) lands
                // on the artwork player, not the queue the stage sat above.
                if !isVideoMode { showQueue = false }
            }
            .onChange(of: np.queueSongs.count) { _, _ in
                np.preloadNeighborArtwork()
                preloadLyrics()
            }
            .onChange(of: np.queueIndex) { _, _ in
                np.preloadNeighborArtwork()
            }
            .onChange(of: showQueue) { _, newValue in
                if newValue { np.preloadNeighborArtwork() }
            }
            .task { np.preloadNeighborArtwork() }
            .task(id: np.videoId) { await loadCurrentLyrics() }
            .onChange(of: LyricsState.shared.refreshToken) { _, _ in
                Task { await loadCurrentLyrics() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .tropLyricsDidUpdate)) { notification in
                guard let updatedVideoId = notification.object as? String,
                      updatedVideoId == np.videoId else { return }
                Task { await loadCurrentLyrics() }
            }
            .sheet(isPresented: $showSongMenu) {
                if let song = np.queueSongs.indices.contains(np.queueIndex) ? np.queueSongs[np.queueIndex] : nil {
                    PlayerMenuSheet(song: song, onCollapseRequest: { onCollapse() })
                }
            }
            .sheet(isPresented: $showEqualizerSheet) {
                NavigationStack {
                    EqualizerView()
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Done") {
                                    showEqualizerSheet = false
                                }
                            }
                        }
                }
                .presentationDragIndicator(.visible)
            }
            .background(
                Color.clear
                    .detailRouteSheet(item: $pendingRoute)
            )
        }
    }

    // MARK: - Gestures

    /// Swipe left/right on the artwork to skip tracks (toggleable in Settings).
    /// Blocked at the queue's ends (no movement); on skip, the incoming
    /// artwork slides in from the swipe direction.
    private var artworkSwipe: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { value in
                guard settings.artworkSwipeNavigation else { return }
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                if value.translation.width < -60, np.hasNext {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    np.playNext()
                    slideInArtwork(fromLeft: false)
                } else if value.translation.width > 60, np.hasPrevious {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    np.playPrevious()
                    slideInArtwork(fromLeft: true)
                }
            }
    }

    private func slideInArtwork(fromLeft: Bool) {
        artworkEntryOffset = fromLeft ? -600 : 600
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            artworkEntryOffset = 0
        }
    }

    /// Swipe down anywhere to collapse, except on the queue list, which only scrolls. Vertical-dominant drags only
    private var collapseDrag: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { value in
                guard !showLyrics,
                      !startsOnQueueList(value),
                      value.translation.height > 0,
                      value.translation.height > abs(value.translation.width) else { return }
                collapseOffset = value.translation.height
            }
            .onEnded { value in
                defer { collapseOffset = 0 }
                guard !showLyrics, !startsOnQueueList(value) else { return }
                let isVertical = value.translation.height > abs(value.translation.width)
                if isVertical, value.translation.height > 140 {
                    onCollapse()
                }
            }
    }

    /// The queue list shows in queue mode and under the video stage
    private func startsOnQueueList(_ value: DragGesture.Value) -> Bool {
        (showQueue || np.isVideoMode) && queueListFrame.contains(value.startLocation)
    }

    /// The lyric page closes only when the user drags the top grabber/footer.
    /// Keeping this gesture off `LyricsView` leaves its inner ScrollView free
    /// to move through previous and following lines.
    private var lyricsCloseDrag: some Gesture {
        DragGesture(minimumDistance: 12)
            .onEnded { value in
                guard showLyrics,
                      value.translation.height > abs(value.translation.width),
                      value.translation.height > 100 else { return }
                withAnimation(.easeInOut(duration: 0.3)) {
                    showLyrics = false
                }
            }
    }

    // MARK: - Player Content

    private func preloadLyrics() {
        guard let id = np.videoId else { return }
        let upcoming = np.upcomingSongs(prefixLimit: 3).map(\.videoId)
        Task { await LyricsService.shared.preload(videoId: id, upcoming: upcoming) }
    }

    private func loadCurrentLyrics() async {
        guard let videoId = np.videoId else {
            lyricPreview = .empty
            lyricPreviewVideoId = nil
            return
        }
        if lyricPreviewVideoId != videoId {
            lyricPreview = .empty
            lyricPreviewVideoId = videoId
        }
        let lines: [LyricLine]
        do {
            lines = try await LyricsService.shared.fetchLyrics(videoId: videoId)
        } catch {
            if !Task.isCancelled, np.videoId == videoId { lyricPreview = .empty }
            return
        }
        guard !Task.isCancelled, np.videoId == videoId else { return }
        let preview = LyricPreview(lines: lines)
        if preview != lyricPreview { lyricPreview = preview }
    }

    /// Clean Cinema top bar: active audio output + EQ pill on the left, Driving Mode button on the right
    private func cinemaTopBar(horizontalPadding: CGFloat) -> some View {
        let activePresetName = EqualizerPresets.all.first(where: { $0.id == settings.equalizerPresetID })?.name ?? "Custom"

        return HStack(spacing: 10) {
            Button {
                if settings.hapticsEnabled {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                showEqualizerSheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: eqManager.activeCategory.systemImage)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))

                    Text(eqManager.activePortName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)

                    if settings.equalizerEnabled {
                        Text("·")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.45))
                        Text(activePresetName)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(.white.opacity(0.18), lineWidth: 0.75)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Audio output and equalizer")

            Spacer(minLength: 8)

            Button {
                if settings.hapticsEnabled {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                AppRouter.shared.openDrivingMode()
            } label: {
                Image(systemName: "car.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .frame(width: 34, height: 34)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(.white.opacity(0.18), lineWidth: 0.75)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open Driving Mode")
        }
        .padding(.horizontal, horizontalPadding)
    }

    private var titleAndActionsRow: some View {
        HStack(alignment: .center, spacing: 12) {
            PlayerTitleBlock(
                title: np.title,
                artist: np.displayArtist,
                spacing: 4,
                titleFont: .title2.weight(.bold),
                titleHeight: 30
            )
            .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
            .id(np.videoId ?? "")
            .transition(.opacity.combined(with: .offset(y: 6)))
            .animation(.easeInOut(duration: 0.45), value: np.videoId)
            .frame(maxWidth: .infinity, alignment: .leading)
            .matchedGeometryEffect(id: QueueMorphID.title, in: queueMorph, properties: .position, anchor: .leading)
            .layoutPriority(1)

            HStack(spacing: 8) {
                PlayerLikeButton(isLiked: isLiked) {
                    guard let song = np.queueSongs.indices.contains(np.queueIndex) ? np.queueSongs[np.queueIndex] : nil else { return }
                    Task { await likeStore.toggle(song: song) }
                }

                if np.queueSongs.indices.contains(np.queueIndex) {
                    PlayerOptionsButton {
                        showSongMenu = true
                    }
                }
            }
            .matchedGeometryEffect(id: QueueMorphID.actions, in: queueMorph, properties: .position, anchor: .trailing)
        }
    }

    /// Fades the full-bleed Cinema artwork smoothly into OLED black; whole in the queue header
    private func artworkMask(inQueue: Bool) -> some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: .white, location: 0),
                    .init(color: .white, location: 0.48),
                    .init(color: .white.opacity(0.65), location: 0.72),
                    .init(color: .clear, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .opacity(inQueue ? 0 : 1)
            Color.white.opacity(inQueue ? 1 : 0)
        }
    }

    /// Scrubber, floating Cinema transport capsule, and the AirPlay/queue row
    @ViewBuilder
    private func playerTransport(horizontalPadding: CGFloat, isCompact: Bool) -> some View {
        progressSlider(horizontalPadding: horizontalPadding)
            .padding(.top, 6)
            .padding(.bottom, isCompact ? 10 : 14)

        PlaybackControlsRow(
            isPlaying: np.isPlaying,
            hasPrevious: np.hasPrevious,
            hasNext: np.hasNext,
            onPrevious: {
                if SettingsStore.shared.hapticsEnabled {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                np.playPrevious()
            },
            onPlayPause: {
                if SettingsStore.shared.hapticsEnabled {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }
                player.togglePlayPause()
            },
            onNext: {
                if SettingsStore.shared.hapticsEnabled {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                np.playNext()
            },
            onSkip: np.isPodcastEpisode ? { player.skip(by: $0) } : nil
        )
        .padding(.vertical, isCompact ? 0 : 2)
        .background {
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(
                    Capsule()
                        .fill(.white.opacity(0.05))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(.white.opacity(0.16), lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(0.45), radius: 16, y: 6)
        }
        .padding(.horizontal, max(16, horizontalPadding - 8))
        .scaleEffect(isCompact ? 0.94 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: np.isPlaying)
        .padding(.bottom, isCompact ? 2 : 6)

        SecondaryActionsRow(
            showQueue: $showQueue,
            isRepeatOn: $np.isRepeatOn,
            showsSpeed: np.isPodcastEpisode
        )
        .scaleEffect(isCompact ? 0.92 : 1)

        Color.clear.frame(height: isCompact ? 2 : 8)
    }

    private var musicVideoContent: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        np.leaveVideoMode()
                        showQueue = false
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.black.opacity(0.48), in: Circle())
                }
                .accessibilityLabel("Return to artwork player")

                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)

            musicVideoStage

            QueueView(
                showQueue: $showQueue,
                isShuffleOn: $np.isShuffleOn,
                isRepeatOn: $np.isRepeatOn,
                pendingRoute: $pendingRoute,
                morphNamespace: queueMorph,
                isVideoMode: true,
                onListFrameChange: { queueListFrame = $0 }
            )
            .frame(maxHeight: .infinity)
        }
    }

    private var musicVideoStage: some View {
        videoArtwork
            .aspectRatio(16 / 9, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .clipped()
    }

    /// The video stage: mpv's picture, with the song artwork over it until
    /// the first frame is ready.
    private var videoArtwork: some View {
        ZStack {
            VideoPlayerView()
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .white, location: 0.12),
                            .init(color: .white, location: 0.95),
                            .init(color: .clear, location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            if !np.isVideoReady {
                artworkImage
                    .transition(.opacity)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .animation(.easeInOut(duration: 0.35), value: np.isVideoReady)
        .offset(x: artworkEntryOffset)
        .gesture(artworkSwipe)
    }

    /// The big artwork of the song player; tapping it flips to video.
    /// Separate from `videoArtwork` on purpose: as one view switching on
    /// isVideoMode, the copy fading out with the song layout re-rendered as
    /// a black video stage and took the shared video layer.
    private var songArtwork: some View {
        ZStack {
            artworkImage
            CanvasVideoView(
                videoId: np.videoId,
                title: np.title,
                artist: np.artist,
                album: np.albumTitle.isEmpty ? nil : np.albumTitle,
                // Paused while hidden behind the video layout.
                isPlaying: np.isPlaying && !np.isVideoMode,
                enabled: settings.canvasEnabled,
                onDominantColorsChange: { canvasDominantColors = $0 }
            )
            if showLikeBurst {
                Image(systemName: isLiked ? "heart.fill" : "heart.slash.fill")
                    .font(.system(size: 84, weight: .bold))
                    .foregroundStyle(isLiked ? Color.pink : Color.white)
                    .shadow(color: .black.opacity(0.35), radius: 16, y: 6)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .onTapGesture(count: 2) {
            guard np.queueSongs.indices.contains(np.queueIndex) else { return }
            let song = np.queueSongs[np.queueIndex]
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            Task { await likeStore.toggle(song: song) }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.6)) {
                showLikeBurst = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(650))
                withAnimation(.easeOut(duration: 0.25)) {
                    showLikeBurst = false
                }
            }
        }
        .onTapGesture {
            // Casting sends audio only, so there is no video to flip to
            guard np.hasVideo, !CastController.shared.isCasting else { return }
            // Animate the whole flip: without it only the content
            // (animated on showQueue) faded.
            withAnimation(.easeInOut(duration: 0.35)) {
                showQueue = true
                player.setVideoMode()
            }
        }
        .offset(x: artworkEntryOffset)
        .gesture(artworkSwipe)
    }

    /// Song artwork (or placeholder), filling its container.
    private var artworkImage: some View {
        ZStack {
            if let uiImage = np.thumbnailUIImage {
                GeometryReader { geo in
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
                .id(np.videoId ?? "")
                .transition(.opacity.combined(with: .scale(scale: 1.03)))
            } else {
                ZStack {
                    Color.white.opacity(0.1)
                    Image(systemName: "music.note")
                        .font(.system(size: 64))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
        }
        .animation(.easeInOut(duration: 0.65), value: np.videoId)
    }

    private func progressSlider(horizontalPadding: CGFloat) -> some View {
        PlayerProgressSection(
            editingProgress: $editingProgress,
            isEditingSlider: $isEditingSlider,
            horizontalPadding: horizontalPadding
        )
    }

}

// MARK: - Time-driven subviews

private struct PlayerProgressSection: View {
    @Binding var editingProgress: Float
    @Binding var isEditingSlider: Bool
    let horizontalPadding: CGFloat

    private let np = NowPlaying.shared
    private let player = PlayerController.shared

    var body: some View {
        VStack(spacing: 6) {
            ProgressBar(
                progress: Binding(
                    get: { isEditingSlider ? editingProgress : np.progress },
                    set: { editingProgress = $0 }
                ),
                accentColor: np.dominantColors.first ?? .white,
                isPlaying: np.isPlaying,
                onEditingChanged: { editing in
                    if editing {
                        editingProgress = np.progress
                    } else {
                        let target = TimeInterval(editingProgress) * np.duration
                        player.seek(to: target)
                        np.currentTime = target
                        player.updateNowPlayingProgress()
                    }
                    isEditingSlider = editing
                }
            )

            HStack {
                Text(DurationFormat.playbackTime(isEditingSlider
                    ? TimeInterval(editingProgress) * np.duration
                    : np.currentTime))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.6))

                Spacer()

                Text(DurationFormat.playbackTime(np.duration))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(.horizontal, horizontalPadding)
    }
}

private struct LyricPreview: Equatable {
    struct Line: Equatable {
        let start: TimeInterval
        let text: String
    }

    var synced: [Line] = []
    var firstPlain: String?

    static let empty = LyricPreview()

    private init() {}

    init(lines: [LyricLine]) {
        let display = lines.filter {
            !$0.text.trimmingCharacters(in: CharacterSet(charactersIn: "♪*· ")).isEmpty
        }
        synced = display.compactMap { line in
            line.startTime.map { Line(start: $0, text: line.text) }
        }
        firstPlain = display.first?.text
    }
}

private struct LyricsEntryRow: View {
    let preview: LyricPreview
    let hasLyrics: Bool
    let horizontalPadding: CGFloat
    let onOpen: () -> Void

    @Environment(SettingsStore.self) private var settings
    private let np = NowPlaying.shared

    private var activeText: String? {
        guard let first = preview.synced.first else { return preview.firstPlain }
        let lyricTime = np.currentTime + settings.lyricsOffsetSeconds
        return preview.synced.last { $0.start <= lyricTime }?.text ?? first.text
    }

    var body: some View {
        Group {
            if let activeText {
                entryButton(text: activeText)
                    .accessibilityLabel("Current lyric: \(activeText). Open lyrics")
            } else if hasLyrics {
                entryButton(text: "View lyrics")
                    .accessibilityLabel("Open lyrics")
            } else {
                Color.clear
            }
        }
    }

    private func entryButton(text: String) -> some View {
        Button(action: onOpen) {
            HStack(spacing: 8) {
                Image(systemName: "quote.bubble.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))

                Text(text)
                    .font(.system(size: 13.5, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .foregroundStyle(.white.opacity(0.88))
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.white.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.white.opacity(0.14), lineWidth: 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, horizontalPadding)
        .padding(.bottom, 6)
    }
}

// MARK: - Queue morph

/// Ids for the player ⇄ queue morph
enum QueueMorphID: Hashable {
    case heroArtwork
    case queueArtwork
    case title
    case actions
}

extension Animation {
    /// Spring between Now Playing and the queue
    static let playerQueueMorph = Animation.spring(response: 0.5, dampingFraction: 0.86)
}

/// Apple Music-style glowing Automix indicator pill shown while two tracks are blending
private struct AutomixIndicatorBadge: View {
    let styleName: String?
    var progress: Double = 0

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "waveform")
                .font(.caption.weight(.bold))
                .symbolEffect(.variableColor.iterative, isActive: true)
            Text(styleName.map { "Automix · \($0)" } ?? "Automix")
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background {
            ZStack(alignment: .leading) {
                Capsule().fill(.ultraThinMaterial)
                GeometryReader { geo in
                    Capsule()
                        .fill(.white.opacity(0.22))
                        .frame(width: max(0, geo.size.width * min(1, max(0, progress))))
                        .animation(.linear(duration: 0.1), value: progress)
                }
            }
            .clipShape(Capsule())
        }
        .overlay(
            Capsule()
                .strokeBorder(.white.opacity(0.28), lineWidth: 0.8)
        )
        .shadow(color: .white.opacity(0.22), radius: 8, y: 2)
    }
}
