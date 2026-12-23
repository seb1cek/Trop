//
//  LyricsView.swift
//  Trop
//
//  Created by 686udjie on 16/07/2026.
//

import SwiftUI
import Translation

struct LyricsView<ProgressSlider: View>: View {
    private let np = NowPlaying.shared
    private let player = PlayerController.shared
    @Environment(SettingsStore.self) private var settings

    @Binding var showLyrics: Bool
    let pendingRoute: Binding<DetailRoute?>
    let morphNamespace: Namespace.ID
    @ViewBuilder var progressSlider: () -> ProgressSlider

    @ObservedObject private var likeStore = LikeStore.shared
    @State private var lines: [LyricLine] = []
    @State private var activeIndex: Int = 0
    @State private var showSongMenu = false
    @State private var showShareCard = false
    @State private var shareCardInitialIndex = 0
    @State private var ringGaps: [Int: InstrumentalGap] = [:]
    @State private var activeGapAfterIndex: Int?
    @State private var romanizedLines: [String?] = []
    @State private var translatedLines: [String?] = []
    @State private var translationConfig: TranslationSession.Configuration?
    @State private var translationTask: Task<Void, Never>?
    @State private var translationError: String?
    @State private var loadedVideoId: String?
    @State private var loadedLineIDs: [UUID] = []

    struct InstrumentalGap {
        let afterIndex: Int
        let start: TimeInterval
        let end: TimeInterval
    }

    // MARK: - Auto-scroll & Re-sync

    @State private var isAutoScrollEnabled = true
    @State private var userHasScrolled = false
    @State private var hasPositionedInitialLyrics = false
    @State private var scrollProxy: ScrollViewProxy?

    private var isLiked: Bool {
        guard let song = np.queueSongs.indices.contains(np.queueIndex) ? np.queueSongs[np.queueIndex] : nil else { return false }
        return likeStore.isLiked(videoId: song.videoId)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            songInfoRow

            if settings.translateLyrics, let translationError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption2)
                    Text(translationError)
                        .font(.caption2)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(.ultraThinMaterial))
                .padding(.top, 4)
            }

            lyricsBody
                .layoutPriority(1)

            playbackControls
        }
        .ignoresSafeArea(edges: .bottom)
        .simultaneousGesture(swipeBackGesture)
        .sheet(isPresented: $showSongMenu) {
            LyricsMenuSheet(onShareCard: {
                shareCardInitialIndex = activeIndex
                showShareCard = true
            })
        }
        .sheet(isPresented: $showShareCard) {
            LyricsShareCardSheet(lines: lines, initialIndex: shareCardInitialIndex)
        }
        .task(id: np.videoId) { await loadLyrics() }
        // The playback-time read lives in this zero-size child, so only it
        // re-renders on each tick; the lyric list re-renders only when the
        // active line or interval ring actually changes.
        .background(LyricsTimeTracker { updateActiveLine(at: $0) })
        .onChange(of: settings.lyricsOffsetSeconds) { _, _ in updateActiveLine() }
        .onChange(of: settings.romanizeCurrentTrack) { _, _ in
            Task { await rebuildRomanization() }
        }
        .onChange(of: settings.translateLyrics) { _, _ in
            refreshTranslationConfig()
        }
        .onChange(of: settings.lyricsTranslationLanguage) { _, _ in
            translatedLines = []
            refreshTranslationConfig()
        }
        .translationTask(translationConfig) { session in
            await runTranslation(using: session)
        }
        .task(id: "\(loadedVideoId ?? "")|\(settings.translateLyrics)|\(settings.lyricsTranslationLanguage)|\(lines.count)") {
            guard settings.translateLyrics, !lines.isEmpty else { return }
            let targetCode = settings.lyricsTranslationLanguage
            if let vid = loadedVideoId,
               let cached = LyricsOnlineTranslator.cached(videoId: vid, target: targetCode, count: lines.count) {
                self.translatedLines = cached
                self.translationError = nil
                return
            }
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            let shouldFallback = await MainActor.run {
                settings.translateLyrics
                    && !lines.isEmpty
                    && !translatedLines.contains(where: { $0 != nil })
                    && translationTask == nil
            }
            guard shouldFallback else { return }
            let snapshotLines = lines
            let snapshotVideoId = loadedVideoId
            translationTask = Task {
                await runOnlineFallback(lines: snapshotLines, videoId: snapshotVideoId, target: targetCode)
            }
        }
        .onChange(of: LyricsState.shared.refreshToken) { _, _ in
            Task { await loadLyrics() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tropLyricsDidUpdate)) { notification in
            guard let updatedVideoId = notification.object as? String,
                  updatedVideoId == np.videoId else { return }
            Task { await loadLyrics() }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        Color.clear
            .padding(.top, 16)
    }

    private var swipeBackGesture: some Gesture {
        DragGesture(minimumDistance: 16)
            .onEnded { value in
                let isHorizontal = abs(value.translation.width) > abs(value.translation.height)
                guard value.startLocation.x <= 28,
                      isHorizontal,
                      value.translation.width > 80 else { return }
                withAnimation(.easeInOut(duration: 0.3)) {
                    showLyrics = false
                }
            }
    }

    // MARK: - Lyrics Body

    private var lyricsBody: some View {
        Group {
            if lines.isEmpty {
                EmptyView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                lyricsContentView
            }
        }
    }

    // MARK: - Lyrics Content

    private var lyricsContentView: some View {
        ZStack(alignment: .bottom) {
            GeometryReader { geo in
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: settings.lyricsAlignment.textAlignment.horizontal, spacing: 24) {
                            Spacer().frame(height: 20)

                            HStack(spacing: 8) {
                                if let provider = LyricsState.shared.providerName {
                                    Text("Lyrics from \(provider)")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.white.opacity(0.6))
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 8)

                                Menu {
                                    Button {
                                        settings.translateLyrics.toggle()
                                    } label: {
                                        Label(
                                            settings.translateLyrics ? "Hide Translation" : "Translate Lyrics",
                                            systemImage: settings.translateLyrics ? "eye.slash" : "translate"
                                        )
                                    }
                                    Divider()
                                    ForEach([
                                        ("cs", "Czech"), ("en", "English"), ("sk", "Slovak"),
                                        ("de", "German"), ("es", "Spanish"), ("fr", "French"),
                                        ("pl", "Polish"), ("ja", "Japanese")
                                    ], id: \.0) { code, label in
                                        Button {
                                            settings.lyricsTranslationLanguage = code
                                            if !settings.translateLyrics {
                                                settings.translateLyrics = true
                                            }
                                        } label: {
                                            HStack {
                                                Text(label)
                                                if settings.lyricsTranslationLanguage == code {
                                                    Image(systemName: "checkmark")
                                                }
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "translate")
                                            .font(.system(size: 11, weight: .semibold))
                                        Text(settings.translateLyrics ? settings.lyricsTranslationLanguage.uppercased() : "Translate")
                                            .font(.caption2.weight(.semibold))
                                    }
                                    .foregroundStyle(settings.translateLyrics ? .white : .white.opacity(0.75))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        settings.translateLyrics ? Color.white.opacity(0.24) : Color.white.opacity(0.11),
                                        in: Capsule()
                                    )
                                }
                            }
                            .padding(.horizontal, 24)

                            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                                lyricsLineRow(index: index, line: line)
                                    .id(line.id)
                            }

                            Spacer().frame(height: geo.size.height * 0.38)
                        }
                        .padding(.vertical, 8)
                    }
                    .scrollIndicators(.hidden)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.08),
                                .init(color: .black, location: 0.88),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .onScrollPhaseChange { _, newPhase in
                        if newPhase == .tracking || newPhase == .interacting {
                            pauseAutoScroll()
                        }
                    }
                    .onAppear {
                        if settings.keepScreenAwakeOnLyrics {
                            UIApplication.shared.isIdleTimerDisabled = true
                        }
                        scrollProxy = proxy
                        // `activeIndex` may already be past 0 when the view
                        // appears (opening lyrics mid-song), so center it once
                        // the scroll view has laid out.
                        Task { @MainActor in
                            await Task.yield()
                            guard !hasPositionedInitialLyrics else { return }
                            hasPositionedInitialLyrics = true
                            scrollToActive()
                        }
                    }
                    .onChange(of: activeIndex) { _, newIndex in
                        guard lines.indices.contains(newIndex) else { return }
                        guard isAutoScrollEnabled && !userHasScrolled else { return }
                        hasPositionedInitialLyrics = true
                        scrollToActive()
                    }
                }
            }

            if userHasScrolled && !lines.isEmpty {
                resyncButton
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: settings.keepScreenAwakeOnLyrics) { _, keepAwake in
            UIApplication.shared.isIdleTimerDisabled = keepAwake
        }
    }

    // MARK: - Re-sync Button

    private var resyncButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.3)) {
                userHasScrolled = false
                isAutoScrollEnabled = true
            }
            scrollToActive()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 14, weight: .semibold))
                Text("Re-sync")
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(.white.opacity(0.15)))
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .padding(.bottom, 16)
    }

    // MARK: - Scrolling

    private func pauseAutoScroll() {
        withAnimation(.easeInOut(duration: 0.3)) {
            isAutoScrollEnabled = false
            userHasScrolled = true
        }
    }

    private func resumeAutoScroll() {
        isAutoScrollEnabled = true
        userHasScrolled = false
        scrollToActive()
    }

    /// Centers the active line via the proxy only — writing the
    /// scrollPosition binding here would top-align the line and fight the
    /// center anchor.
    private func scrollToActive() {
        guard lines.indices.contains(activeIndex) else { return }
        let targetID = lines[activeIndex].id
        withAnimation(.easeInOut(duration: 0.4)) {
            scrollProxy?.scrollTo(targetID, anchor: .center)
        }
    }

    // MARK: - Distance-based Opacity & Scale

    private func opacityForDistance(_ distance: Int) -> Double {
        if userHasScrolled { return distance == 0 ? 1 : 0.80 }
        switch distance {
        case 0: return 1
        case 1: return 0.60
        case 2: return 0.38
        default: return 0.25
        }
    }

    private func scaleForDistance(_ distance: Int) -> CGFloat {
        if userHasScrolled { return 1 }
        switch distance {
        case 0: return 1.06
        case 1: return 0.96
        default: return 0.92
        }
    }

    private func blurForDistance(_ distance: Int) -> CGFloat {
        if userHasScrolled { return 0 }
        switch distance {
        case 0: return 0
        case 1: return 0.6
        case 2: return 1.4
        default: return 2.4
        }
    }

    // MARK: - Interval Indicator (instrumental gaps)

    /// A lyric line plus its interval ring, which only exists in the hierarchy
    /// while playback is actually inside the gap.
    private func lyricsLineRow(index: Int, line: LyricLine) -> some View {
        let gap = ringGaps[index]
        let showRing = settings.showIntervalIndicator && gap != nil && activeGapAfterIndex == index
        let romanized = romanization(for: index)
        let translated = translation(for: index)

        return VStack(spacing: 0) {
            let nextStart: TimeInterval? = (index + 1 < lines.count) ? lines[index + 1].startTime : (np.duration > 0 ? np.duration : nil)
            LyricsLineView(
                text: line.text,
                isActive: index == activeIndex,
                alignment: settings.lyricsAlignment,
                fontSize: settings.lyricsFontSize,
                lineOpacity: opacityForDistance(abs(index - activeIndex)),
                lineScale: scaleForDistance(abs(index - activeIndex)),
                lineBlur: blurForDistance(abs(index - activeIndex)),
                startTime: line.startTime,
                endTime: nextStart,
                words: line.words,
                romanizedText: romanized,
                translatedText: translated,
                onTap: {
                    if let t = line.startTime {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        player.seek(to: t)
                        np.currentTime = t
                        resumeAutoScroll()
                    }
                }
            )

            if showRing, let gap {
                IntervalIndicatorHost(
                    start: gap.start,
                    end: gap.end - 0.65,
                    color: intervalIndicatorColor
                )
                .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .contextMenu {
            Button {
                shareCardInitialIndex = index
                showShareCard = true
            } label: {
                Label("Share Lyric Card", systemImage: "square.and.arrow.up")
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showRing)
    }

    /// Expressive accent: white on dynamic (album art) backgrounds,
    /// the accent color on solid ones.
    private var intervalIndicatorColor: Color {
        switch settings.playerBackgroundStyle {
        case .solid: return settings.accentColor
        case .dynamic: return .white
        }
    }

    /// The romanized variant for a line, when the toggle is on and one exists.
    private func romanization(for index: Int) -> String? {
        guard settings.romanizeCurrentTrack,
              romanizedLines.indices.contains(index) else { return nil }
        return romanizedLines[index]
    }

    private func translation(for index: Int) -> String? {
        guard settings.translateLyrics,
              translatedLines.indices.contains(index) else { return nil }
        return translatedLines[index]
    }

    private func refreshTranslationConfig() {
        translationTask?.cancel()
        translationTask = nil
        translationError = nil

        guard settings.translateLyrics, !lines.isEmpty else {
            translatedLines = []
            translationConfig = nil
            return
        }

        let targetCode = settings.lyricsTranslationLanguage
        if let videoId = loadedVideoId,
           let cached = LyricsOnlineTranslator.cached(videoId: videoId, target: targetCode, count: lines.count) {
            translatedLines = cached
            translationConfig = nil
            return
        }

        // Apple's on-device Translation framework doesn't support Czech/Slovak;
        // go directly to the online fallback for those languages.
        guard LyricsOnlineTranslator.isAppleSupported(targetCode) else {
            translationConfig = nil
            let snapshotLines = lines
            let snapshotVideoId = loadedVideoId
            translationTask = Task {
                await runOnlineFallback(lines: snapshotLines, videoId: snapshotVideoId, target: targetCode)
            }
            return
        }

        let target = Locale.Language(identifier: targetCode)
        if translationConfig?.target == target {
            translationConfig?.invalidate()
        } else {
            translationConfig = TranslationSession.Configuration(source: nil, target: target)
        }
    }

    private func runTranslation(using session: TranslationSession) async {
        let snapshot = await MainActor.run { () -> (Bool, [LyricLine], String?, String) in
            (settings.translateLyrics, lines, loadedVideoId, settings.lyricsTranslationLanguage)
        }
        guard snapshot.0, !snapshot.1.isEmpty else {
            await MainActor.run { translatedLines = [] }
            return
        }
        let requests: [TranslationSession.Request] = snapshot.1.enumerated().compactMap { index, line in
            let trimmed = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != "♪" else { return nil }
            return TranslationSession.Request(sourceText: trimmed, clientIdentifier: String(index))
        }
        guard !requests.isEmpty else {
            await MainActor.run { translatedLines = [] }
            return
        }
        do {
            let responses = try await session.translations(from: requests)
            var output = Array<String?>(repeating: nil, count: snapshot.1.count)
            for response in responses {
                guard let idStr = response.clientIdentifier, let idx = Int(idStr),
                      snapshot.1.indices.contains(idx) else { continue }
                let original = snapshot.1[idx].text.trimmingCharacters(in: .whitespacesAndNewlines)
                let target = response.targetText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !target.isEmpty, target.caseInsensitiveCompare(original) != .orderedSame {
                    output[idx] = target
                }
            }
            let appleCount = output.compactMap({ $0 }).count
            if appleCount > 0 {
                if let videoId = snapshot.2 {
                    await LyricsOnlineTranslator.store(output, videoId: videoId, target: snapshot.3)
                }
                await MainActor.run {
                    guard self.loadedVideoId == snapshot.2,
                          self.settings.translateLyrics,
                          self.settings.lyricsTranslationLanguage == snapshot.3 else { return }
                    self.translationError = nil
                    self.translatedLines = output
                }
            } else {
                await runOnlineFallback(lines: snapshot.1, videoId: snapshot.2, target: snapshot.3)
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            await runOnlineFallback(lines: snapshot.1, videoId: snapshot.2, target: snapshot.3)
        }
    }

    private func runOnlineFallback(lines snapshotLines: [LyricLine], videoId: String?, target: String) async {
        defer {
            if !Task.isCancelled,
               self.loadedVideoId == videoId,
               self.settings.lyricsTranslationLanguage == target {
                self.translationTask = nil
            }
        }
        do {
            let output = try await LyricsOnlineTranslator.translate(lines: snapshotLines, target: target)
            guard !Task.isCancelled else { return }
            let filled = output.compactMap({ $0 }).count
            if filled > 0, let videoId {
                await LyricsOnlineTranslator.store(output, videoId: videoId, target: target)
            }
            await MainActor.run {
                guard self.loadedVideoId == videoId,
                      self.settings.translateLyrics,
                      self.settings.lyricsTranslationLanguage == target else { return }
                if filled > 0 {
                    self.translationError = nil
                    self.translatedLines = output
                } else {
                    self.translationError = "Translation unavailable"
                }
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard self.loadedVideoId == videoId,
                      self.settings.translateLyrics else { return }
                self.translationError = "Translation unavailable"
            }
        }
    }

    /// Blank / ♪-only timestamped lines declare instrumental spans.
    private static func isInstrumentalMarker(_ line: LyricLine) -> Bool {
        line.text.trimmingCharacters(in: CharacterSet(charactersIn: "♪*· "))
            .isEmpty
    }

    /// An interval ring is created only
    /// from positive evidence — a blank interlude marker whose timestamp says
    /// the words already ended. Nothing is estimated, so the ring never shows
    /// over actual singing.
    private func detectGaps(in all: [LyricLine]) -> [InstrumentalGap] {
        var displayIndices = [Int?](repeating: nil, count: all.count)
        var displayCount = 0
        for (i, line) in all.enumerated() where !Self.isInstrumentalMarker(line) {
            displayIndices[i] = displayCount
            displayCount += 1
        }

        var gaps: [InstrumentalGap] = []
        for (i, marker) in all.enumerated() {
            guard Self.isInstrumentalMarker(marker), let gapStart = marker.startTime else { continue }

            // Attach to the nearest preceding vocal line; intro markers have none.
            var afterIndex: Int?
            var j = i - 1
            while j >= 0, afterIndex == nil {
                afterIndex = displayIndices[j]
                j -= 1
            }
            guard let afterIndex else { continue }

            // The break ends when the next lyrics start.
            var nextStart: TimeInterval?
            var k = i + 1
            while k < all.count, nextStart == nil {
                nextStart = all[k].startTime
                k += 1
            }
            guard let gapEnd = nextStart, gapEnd - gapStart > 4 else { continue }

            gaps.append(InstrumentalGap(afterIndex: afterIndex, start: gapStart, end: gapEnd))
        }
        return gaps
    }

    /// The ring disappears slightly before vocals resume, 650 ms early.
    private static func isVisibleInGap(_ gap: InstrumentalGap, at t: TimeInterval) -> Bool {
        t >= gap.start && t <= gap.end - 0.65
    }

    private static func ringGapsByLine(_ gaps: [InstrumentalGap]) -> [Int: InstrumentalGap] {
        var map: [Int: InstrumentalGap] = [:]
        for gap in gaps { map[gap.afterIndex] = gap }
        return map
    }

    // MARK: - Romanization

    /// Transliterates lines off the main actor when the toggle is on.
    private func rebuildRomanization() async {
        guard settings.romanizeCurrentTrack, !lines.isEmpty else {
            romanizedLines = []
            return
        }
        let texts = lines.map(\.text)
        romanizedLines = await Task.detached(priority: .userInitiated) {
            texts.map { LyricsRomanizer.romanize($0) }
        }.value
    }

    // MARK: - Shared Song Info Row

    private var songInfoRow: some View {
        HStack(spacing: 12) {
            Button {
                if settings.hapticsEnabled {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                withAnimation(.spring(response: 0.46, dampingFraction: 0.86)) {
                    showLyrics = false
                }
            } label: {
                if let uiImage = np.thumbnailUIImage {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    Image(systemName: "music.note")
                        .font(.title2)
                        .foregroundStyle(.white.opacity(0.4))
                        .frame(width: 64, height: 64)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(.white.opacity(0.08))
                        )
                }
            }
            .buttonStyle(.plain)
            .matchedGeometryEffect(id: QueueMorphID.lyricsArtwork, in: morphNamespace)
            .accessibilityLabel("Return to main player")

            PlayerTitleBlock(title: np.title, artist: np.displayArtist)

            Spacer()

            PlayerLikeButton(
                isLiked: isLiked,
                fontSize: 18
            ) {
                guard let song = np.queueSongs.indices.contains(np.queueIndex) ? np.queueSongs[np.queueIndex] : nil else { return }
                Task { await likeStore.toggle(song: song) }
            }

            if np.queueSongs.indices.contains(np.queueIndex) {
                PlayerOptionsButton(color: .white.opacity(0.6)) {
                    showSongMenu = true
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }

    private var playbackControls: some View {
        VStack(spacing: 6) {
            progressSlider()

            PlayerPlayPauseButton(isPlaying: np.isPlaying) {
                player.togglePlayPause()
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: np.isPlaying)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
        .padding(.bottom, 20)
    }

    // MARK: - Data

    private func resetForNewLyrics() {
        lines = []
        ringGaps = [:]
        activeGapAfterIndex = nil
        activeIndex = 0
        hasPositionedInitialLyrics = false
        isAutoScrollEnabled = true
        userHasScrolled = false
        loadedVideoId = nil
        loadedLineIDs = []
    }

    private func loadLyrics() async {
        guard let videoId = np.videoId else {
            resetForNewLyrics()
            return
        }
        let reloadingSameTrack = loadedVideoId == videoId && !lines.isEmpty
        if !reloadingSameTrack {
            resetForNewLyrics()
            LyricsState.shared.providerName = nil
        }

        guard !Task.isCancelled else { return }
        do {
            let result = try await LyricsService.shared.fetchLyrics(videoId: videoId)
            // A newer load may have started while this one was awaiting.
            guard !Task.isCancelled, np.videoId == videoId else { return }
            guard !result.isEmpty else {
                if reloadingSameTrack { resetForNewLyrics() }
                return
            }
            let resultIDs = result.map(\.id)
            if reloadingSameTrack, resultIDs == loadedLineIDs { return }
            if reloadingSameTrack { resetForNewLyrics() }
            let withoutMarkers = result.filter { !Self.isInstrumentalMarker($0) }
            lines = withoutMarkers.isEmpty ? result : withoutMarkers
            ringGaps = Self.ringGapsByLine(detectGaps(in: result))
            loadedVideoId = videoId
            loadedLineIDs = resultIDs
            updateActiveLine()
            await rebuildRomanization()
            translatedLines = []
            refreshTranslationConfig()
        } catch {}
    }

    private func updateActiveLine() {
        updateActiveLine(at: np.currentTime)
    }

    private func updateActiveLine(at playbackTime: TimeInterval) {
        guard !lines.isEmpty else { return }
        let t = playbackTime + settings.lyricsOffsetSeconds
        var idx = 0
        for (i, line) in lines.enumerated() {
            guard let start = line.startTime else { continue }
            if start <= t {
                idx = i
            } else {
                break
            }
        }
        if idx != activeIndex {
            activeIndex = idx
        }
        let gapRow = ringGaps.first { Self.isVisibleInGap($0.value, at: t) }?.key
        if gapRow != activeGapAfterIndex {
            activeGapAfterIndex = gapRow
        }
    }
}

// MARK: - Time tracking

private struct LyricsTimeTracker: View {
    let onTick: (TimeInterval) -> Void
    private let np = NowPlaying.shared

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: np.currentTime, initial: true) { _, newValue in
                onTick(newValue)
            }
    }
}

/// Feeds the live position to the ring; only exists while a gap is showing.
private struct IntervalIndicatorHost: View {
    let start: TimeInterval
    let end: TimeInterval
    let color: Color

    @Environment(SettingsStore.self) private var settings
    private let np = NowPlaying.shared

    var body: some View {
        IntervalIndicatorView(
            start: start,
            end: end,
            now: np.currentTime + settings.lyricsOffsetSeconds,
            color: color
        )
    }
}

// MARK: - Interval Indicator Ring

/// Circular progress ring shown during instrumental gaps — SwiftUI take on
/// Wavy ring: colored stroke over a 20% track.
///
/// Instead of stepping with playback-position updates (which arrive in coarse
/// chunks), the sweep is one continuous linear animation timed to finish
/// exactly when the gap ends; playback seeks re-anchor it.
private struct IntervalIndicatorView: View {
    let start: TimeInterval
    let end: TimeInterval
    let now: TimeInterval
    let color: Color

    @State private var displayedProgress: Double
    @State private var anchorNow: TimeInterval

    init(start: TimeInterval, end: TimeInterval, now: TimeInterval, color: Color) {
        self.start = start
        self.end = end
        self.now = now
        self.color = color
        _displayedProgress = State(initialValue: Self.fraction(at: now, start: start, end: end))
        _anchorNow = State(initialValue: now)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.2), lineWidth: 3.5)
            Circle()
                .trim(from: 0, to: CGFloat(max(0.02, min(1, displayedProgress))))
                .stroke(color, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 36, height: 36)
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.bottom, 4)
        .onAppear { animateToCompletion() }
        .onChange(of: now) { _, newNow in
            // Position ticks are small; anything larger is a seek — re-anchor
            // the sweep so it still completes exactly on time.
            if abs(newNow - anchorNow) > 0.75 {
                anchorNow = newNow
                displayedProgress = Self.fraction(at: newNow, start: start, end: end)
                animateToCompletion(at: newNow)
            } else {
                anchorNow = newNow
            }
        }
    }

    private static func fraction(at t: TimeInterval, start: TimeInterval, end: TimeInterval) -> Double {
        guard end > start else { return 1 }
        return min(1, max(0, (t - start) / (end - start)))
    }

    private func animateToCompletion(at reference: TimeInterval? = nil) {
        let remaining = max(0.15, end - (reference ?? now))
        displayedProgress = min(displayedProgress, 0.999)
        withAnimation(.linear(duration: remaining).delay(0)) {
            displayedProgress = 1
        }
    }
}

// MARK: - Lyrics Line View

private struct LyricsLineView: View {
    let text: String
    let isActive: Bool
    let alignment: LyricsAlignment
    let fontSize: Double
    var lineOpacity: Double = 1
    var lineScale: CGFloat = 1
    var lineBlur: CGFloat = 0
    var startTime: TimeInterval?
    var endTime: TimeInterval?
    var words: [LyricWord] = []
    /// Romanized variant rendered under the main line.
    var romanizedText: String?
    /// Translated variant rendered under the main line.
    var translatedText: String?
    let onTap: () -> Void

    @State private var anchorTime: TimeInterval = NowPlaying.shared.currentTime
    @State private var anchorDate: Date = Date()

    private func interpolatedTime(at date: Date) -> TimeInterval {
        let elapsed = NowPlaying.shared.isPlaying ? max(0, date.timeIntervalSince(anchorDate)) : 0
        return anchorTime + elapsed + SettingsStore.shared.effectiveLyricsOffset(for: NowPlaying.shared.videoId)
    }

    var body: some View {
        let textToDisplay = text.isEmpty ? "\u{266A}" : text

        Button(action: onTap) {
            VStack(alignment: alignment.textAlignment.horizontal, spacing: 5) {
                Group {
                    if isActive, !words.isEmpty {
                        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                            wordSyncedText(words: words, at: interpolatedTime(at: context.date))
                        }
                    } else if isActive, let startTime {
                        let duration = max(1.2, min(8.0, (endTime ?? (startTime + 4.0)) - startTime))
                        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                            let current = interpolatedTime(at: context.date)
                            let progress = max(0, min(1, (current - startTime) / duration))
                            progressiveText(textToDisplay, progress: progress)
                        }
                    } else {
                        Text(textToDisplay)
                            .font(.system(size: fontSize, weight: .bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(alignment.multilineTextAlignment)
                    }
                }
                .transaction { $0.animation = nil }

                if let romanizedText, !romanizedText.isEmpty {
                    Text(romanizedText)
                        .font(.system(size: max(12, fontSize * 0.55), weight: .medium))
                        .foregroundStyle(Color.white.opacity(isActive ? 0.8 : 0.55))
                        .multilineTextAlignment(alignment.multilineTextAlignment)
                }

                if let translatedText, !translatedText.isEmpty {
                    Text(translatedText)
                        .font(.system(size: max(12, fontSize * 0.52), weight: .regular))
                        .italic()
                        .foregroundStyle(Color.white.opacity(isActive ? 0.78 : 0.45))
                        .multilineTextAlignment(alignment.multilineTextAlignment)
                }
            }
            .frame(maxWidth: .infinity, alignment: alignment.textAlignment)
            .padding(.horizontal, 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(lineOpacity)
        .blur(radius: lineBlur > 0.1 ? lineBlur : 0)
        .scaleEffect(lineScale, anchor: alignment.textAlignment == .leading ? .leading : alignment.textAlignment == .trailing ? .trailing : .center)
        .animation(.spring(response: 0.34, dampingFraction: 0.88), value: isActive)
        .animation(.easeInOut(duration: 0.25), value: lineBlur)
        .onAppear {
            anchorTime = NowPlaying.shared.currentTime
            anchorDate = Date()
        }
        .onChange(of: NowPlaying.shared.currentTime) { _, newValue in
            let projected = anchorTime + (NowPlaying.shared.isPlaying ? max(0, Date().timeIntervalSince(anchorDate)) : 0)
            // Only snap backwards on a real seek (> 0.35s) so coarse mpv ticks never make text jump backwards
            if newValue >= projected - 0.05 || abs(newValue - projected) > 0.35 {
                anchorTime = newValue
                anchorDate = Date()
            }
        }
        .onChange(of: NowPlaying.shared.isPlaying) { _, _ in
            anchorTime = NowPlaying.shared.currentTime
            anchorDate = Date()
        }
    }

    private func wordSyncedText(words: [LyricWord], at current: TimeInterval) -> some View {
        let baseFont = Font.system(size: fontSize, weight: .bold)
        let combined = words.enumerated().reduce(Text("")) { partial, entry in
            let (idx, word) = entry
            let prefix = idx == 0 ? "" : " "
            let opacity: Double
            if current >= word.endTime {
                opacity = 1.0
            } else if current <= word.startTime {
                opacity = 0.30
            } else {
                let p = (current - word.startTime) / max(0.05, word.endTime - word.startTime)
                opacity = 0.30 + 0.70 * max(0, min(1, p))
            }
            return Text("\(partial)\(Text(prefix + word.text).font(baseFont).foregroundColor(.white.opacity(opacity)))")
        }
        return combined
            .shadow(color: .white.opacity(0.28), radius: 10)
            .multilineTextAlignment(alignment.multilineTextAlignment)
    }

    private func progressiveText(_ content: String, progress: Double) -> some View {
        let edge = 0.14
        let lead = max(0, min(1, progress))
        let tail = max(0, lead - edge)
        let baseFont = Font.system(size: fontSize, weight: .bold)
        return Text(content)
            .font(baseFont)
            .foregroundStyle(.white.opacity(0.32))
            .multilineTextAlignment(alignment.multilineTextAlignment)
            .overlay {
                Text(content)
                    .font(baseFont)
                    .foregroundStyle(.white)
                    .shadow(color: .white.opacity(0.38), radius: 14)
                    .multilineTextAlignment(alignment.multilineTextAlignment)
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: tail),
                                .init(color: .black.opacity(lead >= 0.99 ? 1 : 0.0), location: min(1, lead + 0.02)),
                                .init(color: .clear, location: 1)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            }
    }
}


// MARK: - Online translation fallback

@MainActor
private enum LyricsOnlineTranslator {
    private static var cache: [String: [String?]] = [:]

    /// Languages known to be unsupported by Apple's on-device Translation framework.
    private static let appleUnsupported: Set<String> = ["cs", "sk"]

    static func isAppleSupported(_ languageCode: String) -> Bool {
        let base = languageCode.lowercased().split(separator: "-").first.map(String.init) ?? languageCode.lowercased()
        return !appleUnsupported.contains(base)
    }

    static func cached(videoId: String, target: String, count: Int) -> [String?]? {
        let key = "\(videoId)|\(target)|\(count)"
        if let hit = cache[key] { return hit }
        if let disk = loadCachedTranslation(videoId: videoId, target: target, expectedCount: count) {
            if cache.count > 60 { cache.removeAll() }
            cache[key] = disk
            return disk
        }
        return nil
    }

    static func store(_ lines: [String?], videoId: String, target: String) {
        if cache.count > 60 {
            cache.removeAll()
        }
        cache["\(videoId)|\(target)|\(lines.count)"] = lines
        saveCachedTranslation(lines, videoId: videoId, target: target)
    }

    private static func translationCacheURL(videoId: String, target: String) -> URL? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = caches.appendingPathComponent("trop_lyrics_translations", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let safeId = videoId.components(separatedBy: allowed.inverted).joined(separator: "_")
        let safeTarget = target.components(separatedBy: allowed.inverted).joined(separator: "_")
        return dir.appendingPathComponent("\(safeId)_\(safeTarget).json")
    }

    private static func pruneTranslationCacheIfNeeded(in dir: URL, maxFiles: Int = 400) {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: .skipsHiddenFiles
        ), urls.count > maxFiles else { return }
        let sorted = urls.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da < db
        }
        for old in sorted.prefix(urls.count - maxFiles) {
            try? fm.removeItem(at: old)
        }
    }

    private static func loadCachedTranslation(videoId: String, target: String, expectedCount: Int) -> [String?]? {
        guard let url = translationCacheURL(videoId: videoId, target: target),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String?].self, from: data),
              decoded.count == expectedCount,
              decoded.contains(where: { $0 != nil }) else { return nil }
        return decoded
    }

    private static func saveCachedTranslation(_ lines: [String?], videoId: String, target: String) {
        guard lines.contains(where: { $0 != nil }),
              let url = translationCacheURL(videoId: videoId, target: target),
              let data = try? JSONEncoder().encode(lines) else { return }
        try? data.write(to: url, options: .atomic)
        pruneTranslationCacheIfNeeded(in: url.deletingLastPathComponent())
    }

    nonisolated static func translate(lines: [LyricLine], target: String) async throws -> [String?] {
        var output = Array<String?>(repeating: nil, count: lines.count)
        let indexed: [(index: Int, text: String)] = lines.enumerated().compactMap { index, line in
            let trimmed = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != "♪" else { return nil }
            return (index, trimmed.replacingOccurrences(of: "\n", with: " "))
        }
        guard !indexed.isEmpty else { return output }

        // Batch lines up to 3000 characters so requests stay compact and fast.
        var batches: [[(index: Int, text: String)]] = []
        var currentBatch: [(index: Int, text: String)] = []
        var currentLen = 0
        for item in indexed {
            let added = item.text.count + (currentBatch.isEmpty ? 0 : 1)
            if !currentBatch.isEmpty, currentLen + added > 3000 {
                batches.append(currentBatch)
                currentBatch = [item]
                currentLen = item.text.count
            } else {
                currentBatch.append(item)
                currentLen += added
            }
        }
        if !currentBatch.isEmpty {
            batches.append(currentBatch)
        }

        for batch in batches {
            try Task.checkCancellation()
            let joined = batch.map(\.text).joined(separator: "\n")
            let translatedText = try await fetchTranslatedText(joined, target: target)
            let splitLines = translatedText.components(separatedBy: "\n")

            for (offset, entry) in batch.enumerated() where offset < splitLines.count {
                let cleaned = splitLines[offset].trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty, cleaned.caseInsensitiveCompare(entry.text) != .orderedSame {
                    output[entry.index] = cleaned
                }
            }
        }
        return output
    }

    nonisolated private static func fetchTranslatedText(_ text: String, target: String) async throws -> String {
        var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single")
        components?.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: target),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: text),
        ]
        guard let url = components?.url else { throw URLError(.badURL) }

        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [Any],
              let sentences = root.first as? [Any] else {
            throw URLError(.cannotParseResponse)
        }
        var result = ""
        for item in sentences {
            if let pair = item as? [Any], let segment = pair.first as? String {
                result += segment
            }
        }
        guard !result.isEmpty else { throw URLError(.cannotParseResponse) }
        return result
    }
}
