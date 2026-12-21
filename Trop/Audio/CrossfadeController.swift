//
//  CrossfadeController.swift
//  Trop
//
//  Created by 686udjie on 08/12/2026.
//

import Combine
import Accelerate
import AVFoundation
import Foundation
import Libmpv
import Observation

/// Crossfades and DJ-automixes songs: a second, audio-only mpv player (the "tail") plays the outgoing song's end
/// while the main player starts the next; neither closes its audio output, as that deactivates the shared session
@MainActor
@Observable
final class CrossfadeController {
    static let shared = CrossfadeController()

    /// Lead time for loading the tail
    private static let primeLead: TimeInterval = 15
    private static let rampInterval: TimeInterval = 0.08
    /// Extra wait for the next song before giving up
    private static let fadeTimeout: TimeInterval = 15

    /// Main player gain (0…1) during a fade-in
    private var mainGain: Double = 1
    /// Multiplier for mpv's cubic `volume`
    var mainVolumeFactor: Double { Self.volumeFactor(forGain: mainGain) }
    /// Temporary mpv audio filter applied to the incoming track during DJ Automix transitions
    private(set) var mainAutomixFilter: String = ""
    /// Published UI state for the Apple Music-style Automix indicator
    private(set) var isMixing: Bool = false
    private(set) var activeMixStyleName: String? = nil
    private(set) var activeMixDetail: String? = nil
    private(set) var mixProgress: Double = 0

    private struct Plan {
        let videoId: String
        let nextVideoId: String
        let url: String
        let fade: TimeInterval
        let fadeStart: TimeInterval
        let end: TimeInterval
        let automixStyle: AutomixStyle?
        let skipSilence: Bool
        let beatMatchRatio: Double?
        let mixDetail: String?
    }

    private struct Prime {
        let videoId: String
        let nextVideoId: String
        let url: String
        let start: TimeInterval
        /// Main player's pitch when loaded, so a change reloads the tail
        let pitch: Double
        let automixStyle: AutomixStyle?
        let token: Int
        var isLoaded = false
        /// Next song resolved, so it loads before the muted original ends
        var isNextReady = false
    }

    private struct Fade {
        let incomingId: String
        let end: TimeInterval
        let fade: TimeInterval
        let startedAt: Date
        let automixStyle: AutomixStyle?
        /// Set on file load; until then a repeat of the same video looks started
        var isIncomingLoaded = false
        var incomingStart: TimeInterval?
        let beatMatchRatio: Double?
        var lastOutFilterParam: Double?
        var lastInFilterParam: Double?
        var lastSpeedParam: Double?
    }

    private enum Phase {
        case idle
        case primed(Prime)
        case fading(Fade)
    }

    private var phase = Phase.idle
    private let tail = CrossfadeTail { event in
        Task { @MainActor in CrossfadeController.shared.handle(event) }
    }
    private var token = 0
    /// Song the fade was given up for (e.g. seeked past its start)
    private var skippedVideoId: String?
    private var triggerTask: Task<Void, Never>?
    private var rampTimer: Timer?
    private var mixProfiles: [String: TrackMixProfile] = [:]
    private var analyzingIds: Set<String> = []

    private init() {}

    // MARK: - Hooks

    /// Called by NowPlaying's playback tick
    func tick(position: TimeInterval, duration: TimeInterval) {
        if case .fading = phase { return }
        guard let plan = plan(duration: duration) else {
            cancelTrigger()
            return
        }
        let targetStart: TimeInterval = {
            if case .primed(let prime) = phase, prime.isLoaded,
               let tailPos = tail.primedPosition(),
               abs(tailPos - plan.fadeStart) < 3.0 {
                return max(0, tailPos - 0.03)
            }
            return plan.fadeStart
        }()
        let lead = targetStart - position
        if lead < -2.5 {
            // Seeked past the fade start: let it end normally
            skippedVideoId = plan.videoId
            cancelTrigger()
            return
        }
        guard lead <= Self.primeLead else { return }
        guard isPrimed(for: plan) else {
            prime(plan)
            return
        }
        guard lead <= 1, triggerTask == nil else { return }
        triggerTask = Task { [weak self] in
            if lead > 0 {
                try? await Task.sleep(for: .seconds(lead))
            }
            guard !Task.isCancelled else { return }
            self?.trigger()
        }
    }

    /// Called when the main player starts loading a song
    func willLoad(videoId: String?) {
        skippedVideoId = nil
        guard case .fading(let fade) = phase, videoId != fade.incomingId else { return }
        cancelFade(reason: "another song started")
    }

    /// Called when the main player has opened a file
    func didLoadFile(videoId: String?) {
        guard case .fading(var fade) = phase, videoId == fade.incomingId else { return }
        fade.isIncomingLoaded = true
        phase = .fading(fade)
    }

    /// Ends a fade at once (pause, seek, another song)
    func cancelFade(reason: String) {
        cancelTrigger()
        guard case .fading = phase else { return }
        Log.crossfade.info("Fade cancelled: \(reason)")
        finish()
    }

    private func cancelTrigger() {
        triggerTask?.cancel()
        triggerTask = nil
    }

    // MARK: - Planning

    private func plan(duration: TimeInterval) -> Plan? {
        let settings = SettingsStore.shared
        let rawAutomixStyle: AutomixStyle? = settings.automixEnabled ? settings.automixStyle : nil
        let fade: TimeInterval = if let style = rawAutomixStyle {
            settings.crossfadeSeconds >= 2 ? settings.crossfadeSeconds : style.defaultDuration
        } else {
            settings.crossfadeSeconds
        }
        guard fade >= 1 else { return nil }
        let nowPlaying = NowPlaying.shared
        let player = PlayerController.shared
        guard let videoId = nowPlaying.videoId,
              videoId != skippedVideoId,
              nowPlaying.isPlaying,
              !nowPlaying.isRepeatOn,
              !nowPlaying.isPodcastEpisode,
              !nowPlaying.isVideoMode,
              !nowPlaying.prefersVideoMode,
              player.currentVideoId == videoId,
              player.pendingVideoId == nil,
              !player.muxedActive,
              player.playbackSpeed == 1,
              let stream = player.currentStream,
              stream.videoId == videoId
        else { return nil }

        // The sleep timer stops at the song's end: nothing to fade into
        let sleepTimer = SleepTimerController.shared
        if sleepTimer.isFading || sleepTimer.finishCurrentSong || sleepTimer.mode == .endOfTrack {
            return nil
        }

        let queue = nowPlaying.queueSongs
        guard queue.indices.contains(nowPlaying.queueIndex),
              queue[nowPlaying.queueIndex].videoId == videoId,
              let nextIndex = nowPlaying.nextPlayableIndex(after: nowPlaying.queueIndex)
        else { return nil }
        if settings.crossfadeKeepAlbumsGapless,
           Self.isSameAlbum(queue[nowPlaying.queueIndex], queue[nextIndex]) {
            return nil
        }

        let nextVideoId = queue[nextIndex].videoId
        scheduleMixAnalysisIfNeeded(videoId: videoId)
        scheduleMixAnalysisIfNeeded(videoId: nextVideoId)

        var end = SponsorBlockIntegration.shared.effectiveEnd(videoId: videoId, duration: duration)
        let outProfile = mixProfiles[videoId]
        let inProfile = mixProfiles[nextVideoId]

        // Smart Outro: trim quiet trailing silence on analyzed tracks so there is no dead air
        if settings.automixEnabled,
           let silenceStart = outProfile?.trailingSilenceStart,
           silenceStart < end - 2.0 {
            end = min(end, max(silenceStart + 1.5, fade * 2 + 10.5))
        }
        guard end >= fade * 2 + 10 else { return nil }

        let ratio = settings.automixEnabled ? Self.beatMatchRatio(from: outProfile?.bpm, to: inProfile?.bpm) : nil
        let resolvedStyle: AutomixStyle? = if rawAutomixStyle == .smart {
            Self.smartStyle(outProfile: outProfile, inProfile: inProfile, beatMatchRatio: ratio, videoId: videoId, nextVideoId: nextVideoId)
        } else {
            rawAutomixStyle?.resolved(for: videoId, nextVideoId: nextVideoId)
        }

        var detail = resolvedStyle?.displayName
        if let ratio, let outBpm = outProfile?.bpm, let inBpm = inProfile?.bpm, abs(ratio - 1.0) >= 0.005 {
            let base = detail ?? "Automix"
            detail = "\(base) · \(Int(outBpm.rounded()))→\(Int(inBpm.rounded())) BPM"
        }

        return Plan(
            videoId: videoId,
            nextVideoId: nextVideoId,
            url: stream.url,
            fade: fade,
            fadeStart: end - fade,
            end: end,
            automixStyle: resolvedStyle,
            skipSilence: settings.automixEnabled && settings.automixSkipSilence,
            beatMatchRatio: ratio,
            mixDetail: detail
        )
    }

    private static func isSameAlbum(_ lhs: SongItem, _ rhs: SongItem) -> Bool {
        if let left = lhs.albumId, let right = rhs.albumId, !left.isEmpty, !right.isEmpty {
            return left == right
        }
        guard let left = lhs.album, let right = rhs.album, !left.isEmpty, !right.isEmpty else { return false }
        return left.caseInsensitiveCompare(right) == .orderedSame
            && lhs.artists.first?.name == rhs.artists.first?.name
    }

    private func isPrimed(for plan: Plan) -> Bool {
        guard case .primed(let prime) = phase else { return false }
        // Reload only if the start moved a lot (SponsorBlock segments arrived)
        return prime.videoId == plan.videoId && prime.nextVideoId == plan.nextVideoId
            && prime.url == plan.url && abs(prime.start - plan.fadeStart) < 3
            && prime.pitch == PlayerController.shared.playbackPitch
            && prime.automixStyle == plan.automixStyle
    }

    private static func tailFilterChain(base: String, automixStyle: AutomixStyle?) -> String {
        var parts: [String] = base.isEmpty ? [] : [base]
        switch automixStyle {
        case .club:
            // 2-stage DJ filter wash on tail: sub-bass duck + smooth high-end lowpass wash
            parts.append("@automix_out:bass=g=0:f=115:w=0.65")
            parts.append("@automix_wash:lowpass=f=18000:p=2")
        case .smooth:
            // Starts open (18 kHz), sweeps down to warm low-pass during fade-out
            parts.append("@automix_out:lowpass=f=18000:p=2")
        case .echoOut:
            // Lighter single-tap DJ echo tail to avoid CPU spikes on iOS during dual-mpv handoff
            parts.append("@automix_out:aecho=0.8:0.7:280:0.25")
        case .tapeStop, .quick, .smart, nil:
            break
        }
        return parts.joined(separator: ",")
    }

    private static func incomingFilterChain(automixStyle: AutomixStyle?, skipSilence: Bool) -> String {
        var parts: [String] = []
        if skipSilence {
            parts.append("silenceremove=start_periods=1:start_duration=0.05:start_threshold=-40dB")
        }
        if automixStyle == .club {
            // Starts with tucked sub-bass (-9 dB) and rises cleanly to 0 dB at the midpoint swap
            parts.append("@automix_in:bass=g=-9:f=115:w=0.65")
        }
        return parts.joined(separator: ",")
    }

    private func prime(_ plan: Plan) {
        token += 1
        let token = token
        let pitch = PlayerController.shared.playbackPitch
        phase = .primed(Prime(
            videoId: plan.videoId,
            nextVideoId: plan.nextVideoId,
            url: plan.url,
            start: plan.fadeStart,
            pitch: pitch,
            automixStyle: plan.automixStyle,
            token: token
        ))
        let modeLabel = plan.automixStyle?.rawValue ?? "crossfade"
        Log.crossfade.info("Priming tail (\(modeLabel)) for \(plan.videoId) at \(Int(plan.fadeStart))s, fade \(Int(plan.fade))s")
        // Strip heavy normalization/limiter DSP on the tail during overlap so dual-mpv stays smooth
        let lightBase = PlayerController.shared.audioFilterChain
            .split(separator: ",")
            .map(String.init)
            .filter { !$0.hasPrefix("alimiter=") && !$0.hasPrefix("dynaudnorm=") }
            .joined(separator: ",")
        let tailFilters = Self.tailFilterChain(
            base: lightBase,
            automixStyle: plan.automixStyle
        )
        let staticBeatSpeed: Double = {
            guard plan.automixStyle != .tapeStop, let r = plan.beatMatchRatio else { return 1.0 }
            return min(1.05, max(0.95, r))
        }()
        tail.load(
            url: plan.url,
            start: plan.fadeStart,
            sound: TailSound(filters: tailFilters, pitch: pitch, speed: staticBeatSpeed),
            volume: Self.mpvVolume(gain: 1),
            token: token
        )
        let nextId = plan.nextVideoId
        SponsorBlockIntegration.shared.warm(for: nextId)
        Task { [weak self] in
            do {
                _ = try await PlaybackManager.shared.resolve(videoId: nextId)
            } catch {
                Log.crossfade.notice("Resolving \(nextId) ahead of the fade failed: \(error.localizedDescription)")
                return
            }
            guard let self, case .primed(var prime) = self.phase, prime.token == token else { return }
            prime.isNextReady = true
            self.phase = .primed(prime)
        }
    }

    // MARK: - Fading

    private func trigger() {
        triggerTask = nil
        guard case .primed(let prime) = phase else { return }
        let player = PlayerController.shared
        let sample = player.playbackPosition()
        guard let plan = plan(duration: sample.dur), plan.videoId == prime.videoId else { return }
        guard prime.isLoaded, prime.isNextReady, plan.nextVideoId == prime.nextVideoId else {
            if sample.pos >= plan.end - 2 {
                Log.crossfade.notice("Tail or next song not ready in time for \(plan.videoId); song ends without a fade")
                skippedVideoId = plan.videoId
            }
            return
        }
        let position = sample.pos
        guard position < plan.end - 2 else {
            skippedVideoId = plan.videoId
            return
        }
        let fade = min(plan.fade, plan.end - position)

        // Start the primed tail MUTED first so it never doubles main while waking up
        let startSeq = tail.start(at: position, volume: 0)
        let handoffToken = prime.token
        triggerTask = Task { [weak self] in
            for _ in 0..<100 {
                try? await Task.sleep(for: .milliseconds(15))
                guard !Task.isCancelled, let self else { return }
                guard case .primed(let currentPrime) = self.phase, currentPrime.token == handoffToken else { return }
                if self.tail.hasAudioAdvanced(since: startSeq) {
                    self.completeTriggerHandoff(plan: plan, fade: fade)
                    return
                }
            }
            guard !Task.isCancelled, let self else { return }
            guard case .primed(let currentPrime) = self.phase, currentPrime.token == handoffToken else { return }
            Log.crossfade.notice("Tail did not advance audio within 1.5s for \(plan.videoId); keeping main active without mute")
            self.tail.pause()
            self.skippedVideoId = plan.videoId
            self.phase = .idle
            self.triggerTask = nil
        }
    }

    private func completeTriggerHandoff(plan: Plan, fade: TimeInterval) {
        triggerTask = nil
        let player = PlayerController.shared
        mainGain = 0
        player.applyPlayerVolume()
        tail.setVolume(Self.mpvVolume(gain: 1))

        // Do NOT rebuild the main player's `af` graph during handoff (causes an audible freeze/dropout).
        // Outgoing DJ EQ/echo/tape-stop filters already live on the primed tail player.

        guard NowPlaying.shared.advanceForCrossfade(), let incomingId = NowPlaying.shared.videoId else {
            Log.crossfade.notice("Could not advance for \(plan.videoId); fade skipped")
            tail.pause()
                mainGain = 1
            player.applyPlayerVolume()
            skippedVideoId = plan.videoId
            phase = .idle
            return
        }
        let modeLabel = plan.automixStyle?.rawValue ?? "crossfade"
        Log.crossfade.info("Mixing (\(modeLabel)) \(plan.videoId) → \(incomingId) over \(String(format: "%.1f", fade))s")
        isMixing = true
        activeMixStyleName = plan.automixStyle?.displayName
        activeMixDetail = plan.mixDetail ?? plan.automixStyle?.displayName
        mixProgress = 0
        phase = .fading(Fade(
            incomingId: incomingId,
            end: plan.end,
            fade: fade,
            startedAt: Date(),
            automixStyle: plan.automixStyle,
            beatMatchRatio: plan.beatMatchRatio
        ))
        startRamp()
    }

    private func startRamp() {
        rampTimer?.invalidate()
        let timer = Timer(timeInterval: Self.rampInterval, repeats: true) { _ in
            MainActor.assumeIsolated {
                CrossfadeController.shared.rampStep()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        rampTimer = timer
    }

    private func rampStep() {
        guard case .fading(var fade) = phase else {
            rampTimer?.invalidate()
            rampTimer = nil
            return
        }
        // A sleep-timer fade owns the main volume now
        if SleepTimerController.shared.isFading {
            mainGain = 1
            finish()
            return
        }

        // Outgoing volume follows the time left, so a slow next song doesn't cut the end short
        let tailState = tail.playbackState()
        let remaining = max(0, fade.end - (tailState.position ?? fade.end))
        let tailDone = remaining <= 0.05 || tailState.isAtEnd
        let outRatio = min(1, max(0, remaining / fade.fade))
        let outProgress = 1 - outRatio
        if abs(outProgress - mixProgress) >= 0.04 || tailDone {
            mixProgress = outProgress
        }

        let outGain: Double = if tailDone {
            0
        } else {
            switch fade.automixStyle {
            case .club:
                // Holds energy slightly longer into the mix, then exits cleanly after bass swap
                sin(pow(outRatio, 0.85) * .pi / 2)
            case .quick:
                // Tight punchy drop for short DJ cuts
                sin(pow(outRatio, 1.35) * .pi / 2)
            case .tapeStop:
                sin(pow(outRatio, 1.15) * .pi / 2)
            case .smooth, .echoOut, .smart, nil:
                sin(outRatio * .pi / 2)
            }
        }
        tail.setVolume(Self.mpvVolume(gain: outGain))

        // Real-time outgoing DJ EQ / filter automation (zero-click via af-command)
        if !tailDone {
            switch fade.automixStyle {
            case .club:
                // Stage 1: sub-bass swap (0 -> -18 dB), throttled to avoid filter command bursts
                let swapT = min(1, max(0, (outProgress - 0.10) / 0.55))
                let targetDb = -18.0 * swapT
                if fade.lastOutFilterParam.map({ abs($0 - targetDb) >= 1.2 }) ?? true {
                    tail.sendFilterCommand(label: "automix_out", command: "g", arg: String(format: "%.1f", targetDb))
                    fade.lastOutFilterParam = targetDb
                }
                // Stage 2: smooth high-end DJ wash (18 kHz -> 2.2 kHz) in the second half
                if outProgress >= 0.45 {
                    let washT = min(1, max(0, (outProgress - 0.45) / 0.55))
                    let washHz = 18000.0 * pow(2200.0 / 18000.0, washT)
                    if fade.lastInFilterParam.map({ abs($0 - washHz) >= 450 }) ?? true {
                        tail.sendFilterCommand(label: "automix_wash", command: "f", arg: String(format: "%.0f", washHz))
                        fade.lastInFilterParam = washHz
                    }
                }
            case .smooth:
                let targetHz = 18000.0 * pow(1200.0 / 18000.0, outProgress)
                if fade.lastOutFilterParam.map({ abs($0 - targetHz) >= 400 }) ?? true {
                    tail.sendFilterCommand(label: "automix_out", command: "f", arg: String(format: "%.0f", targetHz))
                    fade.lastOutFilterParam = targetHz
                }
            case .tapeStop:
                // Classic turntable brake slowdown in the final 45% of the outgoing tail
                if outProgress >= 0.55 {
                    let brakeT = min(1, max(0, (outProgress - 0.55) / 0.45))
                    let targetSpeed = max(0.35, 1.0 - 0.65 * brakeT)
                    if fade.lastOutFilterParam.map({ abs($0 - targetSpeed) >= 0.06 }) ?? true {
                        tail.setTapeSpeed(targetSpeed)
                        fade.lastOutFilterParam = targetSpeed
                    }
                }
            case .echoOut, .quick, .smart, nil:
                break
            }
        }

        // Incoming fades in from when it actually starts
        let player = PlayerController.shared
        var incomingDone = false
        if fade.incomingStart == nil,
           fade.isIncomingLoaded,
           player.currentVideoId == fade.incomingId,
           player.playState.value == .playing {
            fade.incomingStart = player.currentTime
        }
        if let start = fade.incomingStart {
            let progress = min(1, max(0, (player.currentTime - start) / fade.fade))
            switch fade.automixStyle {
            case .club:
                mainGain = sin(pow(progress, 0.82) * .pi / 2)
            case .quick:
                mainGain = sin(pow(progress, 0.68) * .pi / 2)
            case .tapeStop:
                mainGain = sin(pow(progress, 0.72) * .pi / 2)
            case .smooth, .echoOut, .smart, nil:
                mainGain = sin(progress * .pi / 2)
            }
            player.applyPlayerVolume()
            incomingDone = progress >= 1
        }
        phase = .fading(fade)

        // Never leave dead air after the outgoing tail ends if the next track is already active
        if tailDone && !incomingDone && fade.incomingStart == nil && player.currentVideoId == fade.incomingId {
            finish()
            return
        }
        let elapsed = Date().timeIntervalSince(fade.startedAt)
        if (tailDone && incomingDone) || elapsed > fade.fade + Self.fadeTimeout {
            finish()
        }
    }

    private func clearAutomixFilterIfNeeded() {
        guard !mainAutomixFilter.isEmpty else { return }
        mainAutomixFilter = ""
        PlayerController.shared.applyPlaybackSettings()
    }

    private func scheduleMixAnalysisIfNeeded(videoId: String) {
        guard mixProfiles[videoId] == nil, !analyzingIds.contains(videoId) else { return }
        analyzingIds.insert(videoId)
        Task.detached(priority: .utility) {
            guard let localURL = await DownloadManager.shared.localURL(for: videoId) else {
                await MainActor.run { CrossfadeController.shared.analyzingIds.remove(videoId) }
                return
            }
            let profile = AudioMixAnalyzer.analyze(url: localURL)
            await MainActor.run {
                let ctrl = CrossfadeController.shared
                ctrl.analyzingIds.remove(videoId)
                if let profile {
                    if ctrl.mixProfiles.count >= 200 { ctrl.mixProfiles.removeAll() }
                    ctrl.mixProfiles[videoId] = profile
                }
            }
        }
    }

    private static func beatMatchRatio(from outBpm: Double?, to inBpm: Double?) -> Double? {
        guard let outBpm, let inBpm, outBpm > 40, inBpm > 40 else { return nil }
        let candidates = [inBpm / outBpm, (inBpm * 2) / outBpm, (inBpm * 0.5) / outBpm]
        guard let best = candidates.min(by: { abs($0 - 1.0) < abs($1 - 1.0) }) else { return nil }
        return (0.90...1.10).contains(best) ? best : nil
    }

    private static func smartStyle(
        outProfile: TrackMixProfile?,
        inProfile: TrackMixProfile?,
        beatMatchRatio: Double?,
        videoId: String,
        nextVideoId: String
    ) -> AutomixStyle {
        if let outProfile {
            if beatMatchRatio != nil, outProfile.energy >= 0.08 {
                return .club
            }
            if let a = outProfile.bpm, let b = inProfile?.bpm, a > 40, b > 40 {
                let diff = abs(b - a) / a
                if diff > 0.12 {
                    return .echoOut
                }
            }
            if outProfile.energy < 0.06 {
                return .smooth
            }
        }
        return AutomixStyle.smart.resolved(for: videoId, nextVideoId: nextVideoId)
    }

    private func finish() {
        rampTimer?.invalidate()
        rampTimer = nil
        tail.pause()
        isMixing = false
        activeMixStyleName = nil
        activeMixDetail = nil
        mixProgress = 0
        phase = .idle
        clearAutomixFilterIfNeeded()
        if mainGain != 1 {
            mainGain = 1
            PlayerController.shared.applyPlayerVolume()
        }
    }

    // MARK: - Tail events

    private func handle(_ event: TailEvent) {
        switch event {
        case .loaded(let token):
            guard case .primed(var prime) = phase, prime.token == token else { return }
            prime.isLoaded = true
            phase = .primed(prime)
        case .failed(let token):
            guard case .primed(let prime) = phase, prime.token == token else { return }
            Log.crossfade.error("Tail failed to open \(prime.videoId); song ends without a fade")
            skippedVideoId = prime.videoId
            phase = .idle
        case .audioReconfigured:
            // Skip mid-fade setActive(true) calls so CoreAudio doesn't stutter while both players overlap
            if case .fading = phase { return }
            PlayerController.shared.assertAudioSession()
        case .wentIdle:
            // End the fade cleanly without tearing down main's live audio output with ao-reload
            Log.crossfade.notice("Tail went idle; cleaning up fade state")
            if case .fading = phase { finish() }
            phase = .idle
        }
    }

    // MARK: - Volume

    private static func mpvVolume(gain: Double) -> Double {
        100 * SettingsStore.shared.playerVolume.clamped01 * volumeFactor(forGain: gain)
    }

    /// mpv's volume is cubic: gain = (volume / 100)³
    private static func volumeFactor(forGain gain: Double) -> Double {
        cbrt(min(1, max(0, gain)))
    }
}

// MARK: - Tail player

private enum TailEvent: Sendable {
    case loaded(token: Int)
    case failed(token: Int)
    case audioReconfigured
    case wentIdle
}

/// The main player's filters and pitch, so the tail sounds the same (fades only run at 1×)
private struct TailSound: Sendable {
    let filters: String
    let pitch: Double
    let speed: Double
}

/// The second mpv instance; mpv calls go through a serial queue, observed state is cached behind a lock so the main thread never blocks
private final class CrossfadeTail: @unchecked Sendable {
    private struct CachedState {
        var position: TimeInterval?
        var isAtEnd = false
        var isPaused = true
        var startSeq = 0
        var lastStartedSeq = -1
        var startBaselinePos: TimeInterval?
        var audioAdvancedSeq = -1
        var lastSentVolume: Double?
        var pendingToken = 0
        var hasLoadedFile = false
    }

    private let queue = DispatchQueue(label: "com.686udjie.Trop.crossfadeTail")
    private let stateLock = NSLock()
    private var state = CachedState()
    private let onEvent: @Sendable (TailEvent) -> Void
    /// Written once on `queue`; the mpv client API is thread-safe
    private var handle: OpaquePointer?

    init(onEvent: @escaping @Sendable (TailEvent) -> Void) {
        self.onEvent = onEvent
    }

    private func withState<T>(_ body: (inout CachedState) -> T) -> T {
        stateLock.lock()
        defer { stateLock.unlock() }
        return body(&state)
    }

    /// Loads `url` paused at `start`
    func load(url: String, start: TimeInterval, sound: TailSound, volume: Double, token: Int) {
        withState {
            $0.position = start
            $0.isAtEnd = false
            $0.isPaused = true
            $0.lastSentVolume = volume
            $0.pendingToken = token
        }
        queue.async { [weak self] in
            guard let self, let mpv = self.ensureHandle() else { return }
            mpv_set_property_string(mpv, "pause", "yes")
            mpv_set_property_string(mpv, "af", sound.filters)
            var tailSpeed = sound.speed
            mpv_set_property(mpv, "speed", MPV_FORMAT_DOUBLE, &tailSpeed)
            mpv_set_property_string(mpv, "audio-pitch-correction", "yes")
            var pitchValue = sound.pitch
            mpv_set_property(mpv, "pitch", MPV_FORMAT_DOUBLE, &pitchValue)
            var vol = volume
            mpv_set_property(mpv, "volume", MPV_FORMAT_DOUBLE, &vol)
            let args = ["loadfile", url, "replace", "-1", "start=\(String(format: "%.3f", start))"]
            let result = args.withUnsafeCArg { mpv_command(mpv, $0) }
            if result < 0 {
                Log.crossfade.error("Tail loadfile failed: mpv error \(result)")
                self.onEvent(.failed(token: token))
            }
        }
    }

    /// Plays from `position`, avoiding slow exact seeks over HTTPS when already close
    @discardableResult
    func start(at position: TimeInterval, volume: Double) -> Int {
        let seq = withState { s -> Int in
            s.startSeq += 1
            s.isAtEnd = false
            s.lastSentVolume = volume
            s.startBaselinePos = s.position
            return s.startSeq
        }
        queue.async { [weak self] in
            guard let self, let mpv = self.handle else { return }
            var vol = volume
            mpv_set_property(mpv, "volume", MPV_FORMAT_DOUBLE, &vol)
            var current = Double(0)
            let gotPos = mpv_get_property(mpv, "time-pos", MPV_FORMAT_DOUBLE, &current) >= 0
            // Avoid expensive blocking seeks on HTTPS streams unless drift is large (> 3.0s)
            if gotPos && abs(current - position) > 3.0 {
                let args = ["seek", String(format: "%.3f", position), "absolute"]
                _ = args.withUnsafeCArg { mpv_command(mpv, $0) }
                current = position
            }
            self.withState {
                $0.startBaselinePos = gotPos ? current : position
            }
            mpv_set_property_string(mpv, "pause", "no")
            self.withState {
                $0.isPaused = false
                $0.lastStartedSeq = seq
            }
        }
        return seq
    }

    func hasAudioAdvanced(since seq: Int) -> Bool {
        withState { $0.audioAdvancedSeq >= seq }
    }

    func primedPosition() -> TimeInterval? {
        withState { $0.hasLoadedFile ? $0.position : nil }
    }

    func setVolume(_ volume: Double) {
        let shouldSend = withState { s -> Bool in
            if let last = s.lastSentVolume, abs(last - volume) < 1.5 {
                return false
            }
            s.lastSentVolume = volume
            return true
        }
        guard shouldSend else { return }
        queue.async { [weak self] in
            guard let mpv = self?.handle else { return }
            var vol = volume
            mpv_set_property(mpv, "volume", MPV_FORMAT_DOUBLE, &vol)
        }
    }

    func sendFilterCommand(label: String, command: String, arg: String) {
        queue.async { [weak self] in
            guard let mpv = self?.handle else { return }
            _ = ["af-command", label, command, arg].withUnsafeCArg { mpv_command(mpv, $0) }
        }
    }

    func setTapeSpeed(_ speed: Double) {
        queue.async { [weak self] in
            guard let mpv = self?.handle else { return }
            mpv_set_property_string(mpv, "audio-pitch-correction", "no")
            var s = max(0.25, min(1.0, speed))
            mpv_set_property(mpv, "speed", MPV_FORMAT_DOUBLE, &s)
        }
    }

    func setBeatMatchSpeed(_ speed: Double) {
        queue.async { [weak self] in
            guard let mpv = self?.handle else { return }
            mpv_set_property_string(mpv, "audio-pitch-correction", "yes")
            var s = max(0.88, min(1.12, speed))
            mpv_set_property(mpv, "speed", MPV_FORMAT_DOUBLE, &s)
        }
    }

    /// Pauses with the file loaded so the output stays open
    func pause() {
        withState { $0.isPaused = true }
        queue.async { [weak self] in
            guard let mpv = self?.handle else { return }
            mpv_set_property_string(mpv, "pause", "yes")
        }
    }

    /// Non-blocking snapshot from observed mpv properties (never calls queue.sync on the main thread)
    func playbackState() -> (position: TimeInterval?, isAtEnd: Bool) {
        guard handle != nil else { return (nil, true) }
        return withState { ($0.position, $0.isAtEnd) }
    }

    // MARK: Setup

    /// Runs on `queue`
    private func ensureHandle() -> OpaquePointer? {
        if let handle { return handle }
        guard let mpv = mpv_create() else {
            Log.crossfade.error("Tail mpv_create failed")
            return nil
        }
        mpv_set_option_string(mpv, "vo", "null")
        mpv_set_option_string(mpv, "vid", "no")
        mpv_set_option_string(mpv, "audio-display", "no")
        mpv_set_option_string(mpv, "force-window", "no")
        mpv_set_option_string(mpv, "msg-level", "all=error")
        mpv_set_option_string(mpv, "hwdec", "no")
        // Never request exclusive audio on the tail: sharing the iOS audio session prevents CoreAudio stalls
        mpv_set_option_string(mpv, "audio-exclusive", "no")
        mpv_set_option_string(mpv, "audio-buffer", "0.35")
        // Never close the audio output (see CrossfadeController)
        mpv_set_option_string(mpv, "idle", "yes")
        mpv_set_option_string(mpv, "keep-open", "always")
        mpv_set_option_string(mpv, "gapless-audio", "yes")
        // Avoid heavy exact-frame seeking stalls on streamed HTTPS audio during transitions
        mpv_set_option_string(mpv, "hr-seek", "no")
        mpv_set_option_string(mpv, "cache", "yes")
        mpv_set_option_string(mpv, "cache-secs", "30")
        mpv_set_option_string(mpv, "demuxer-max-bytes", "16MiB")
        mpv_set_option_string(mpv, "demuxer-max-back-bytes", "4MiB")
        let initResult = mpv_initialize(mpv)
        guard initResult >= 0 else {
            Log.crossfade.error("Tail mpv_initialize failed: \(initResult)")
            mpv_destroy(mpv)
            return nil
        }
        PlayerController.applyPostInitProperties(mpv)
        mpv_observe_property(mpv, 0, "idle-active", MPV_FORMAT_FLAG)
        mpv_observe_property(mpv, 0, "time-pos", MPV_FORMAT_DOUBLE)
        mpv_observe_property(mpv, 0, "eof-reached", MPV_FORMAT_FLAG)
        mpv_observe_property(mpv, 0, "pause", MPV_FORMAT_FLAG)
        handle = mpv

        let thread = Thread { [weak self] in
            self?.eventLoop(mpv)
        }
        thread.name = "com.686udjie.Trop.crossfadeTail.events"
        thread.start()
        Log.crossfade.info("Tail player ready")
        return mpv
    }

    private func eventLoop(_ mpv: OpaquePointer) {
        while true {
            guard let event = mpv_wait_event(mpv, 1) else { continue }
            switch event.pointee.event_id {
            case MPV_EVENT_FILE_LOADED:
                var loadedPos = Double(0)
                let gotLoadedPos = mpv_get_property(mpv, "time-pos", MPV_FORMAT_DOUBLE, &loadedPos) >= 0
                let token = withState { s -> Int in
                    s.hasLoadedFile = true
                    if gotLoadedPos { s.position = loadedPos }
                    return s.pendingToken
                }
                onEvent(.loaded(token: token))
            case MPV_EVENT_AUDIO_RECONFIG:
                onEvent(.audioReconfigured)
            case MPV_EVENT_END_FILE:
                guard let data = event.pointee.data else { break }
                let endFile = data.load(as: mpv_event_end_file.self)
                if endFile.reason == MPV_END_FILE_REASON_ERROR {
                    onEvent(.failed(token: withState { $0.pendingToken }))
                }
            case MPV_EVENT_PROPERTY_CHANGE:
                guard let prop = event.pointee.data?.load(as: mpv_event_property.self),
                      let name = prop.name
                else { break }
                let propName = String(cString: name)
                switch propName {
                case "time-pos":
                    if prop.format == MPV_FORMAT_DOUBLE, let pos = prop.data?.load(as: Double.self) {
                        withState { s in
                            s.position = pos
                            if !s.isPaused, s.lastStartedSeq == s.startSeq,
                               let base = s.startBaselinePos, pos > base + 0.02 {
                                s.audioAdvancedSeq = s.startSeq
                            }
                        }
                    }
                case "eof-reached":
                    if prop.format == MPV_FORMAT_FLAG, let eof = prop.data?.load(as: Int32.self) {
                        withState { $0.isAtEnd = eof != 0 }
                    }
                case "pause":
                    if prop.format == MPV_FORMAT_FLAG, let paused = prop.data?.load(as: Int32.self) {
                        withState { $0.isPaused = paused != 0 }
                    }
                case "idle-active":
                    guard prop.format == MPV_FORMAT_FLAG,
                          prop.data?.load(as: Int32.self) == 1
                    else { break }
                    let hadFile = withState { s -> Bool in
                        let had = s.hasLoadedFile
                        s.hasLoadedFile = false
                        return had
                    }
                    if hadFile { onEvent(.wentIdle) }
                default:
                    break
                }
            case MPV_EVENT_SHUTDOWN:
                return
            default:
                break
            }
        }
    }
}

// MARK: - Lightweight Local Audio Mix Analyzer (Smart Outro + BPM + Energy)

private struct TrackMixProfile: Sendable {
    let bpm: Double?
    let trailingSilenceStart: TimeInterval?
    let energy: Double
}

private enum AudioMixAnalyzer {
    /// Analyzes the final ~22 seconds of a local audio file for trailing silence,
    /// RMS energy, and tempo (BPM via onset-envelope autocorrelation).
    static func analyze(url: URL) -> TrackMixProfile? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let sampleRate = file.processingFormat.sampleRate
        guard sampleRate > 0, file.length > 0 else { return nil }
        let totalDuration = Double(file.length) / sampleRate
        guard totalDuration > 20 else { return nil }

        let windowSec = min(22.0, totalDuration * 0.4)
        let framesToRead = AVAudioFrameCount(windowSec * sampleRate)
        let startFrame = max(0, file.length - AVAudioFramePosition(framesToRead))
        file.framePosition = startFrame

        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: framesToRead) else {
            return nil
        }
        do {
            try file.read(into: buffer, frameCount: framesToRead)
        } catch {
            return nil
        }
        guard let channelData = buffer.floatChannelData?[0], buffer.frameLength > 0 else {
            return nil
        }
        let count = Int(buffer.frameLength)
        let hop = max(1, Int(sampleRate * 0.02)) // 20 ms frames (50 Hz envelope)
        let frameCount = count / hop
        guard frameCount > 100 else { return nil }

        var rmsEnv = [Float](repeating: 0, count: frameCount)
        for i in 0..<frameCount {
            var val: Float = 0
            vDSP_rmsqv(channelData.advanced(by: i * hop), 1, &val, vDSP_Length(hop))
            rmsEnv[i] = val
        }

        var meanEnergy: Float = 0
        vDSP_meanv(rmsEnv, 1, &meanEnergy, vDSP_Length(frameCount))

        // Trailing silence detection: walk backwards while RMS < -38 dB (~0.0125)
        let silenceThreshold: Float = 0.0125
        var lastAudible = frameCount - 1
        while lastAudible > 0 && rmsEnv[lastAudible] < silenceThreshold {
            lastAudible -= 1
        }
        let trailingSilentSec = Double(frameCount - 1 - lastAudible) * 0.02
        let trailingSilenceStart: TimeInterval? = trailingSilentSec >= 2.5
            ? totalDuration - trailingSilentSec
            : nil

        // Onset flux (half-wave rectified first difference of RMS envelope)
        var flux = [Float](repeating: 0, count: frameCount - 1)
        for i in 0..<(frameCount - 1) {
            let diff = rmsEnv[i + 1] - rmsEnv[i]
            flux[i] = diff > 0 ? diff : 0
        }

        // Autocorrelation over lags corresponding to 70...175 BPM (50 Hz envelope)
        let minLag = Int((60.0 / 175.0) * 50.0) // ~17 frames
        let maxLag = min(flux.count / 2, Int((60.0 / 70.0) * 50.0)) // ~42 frames
        var bestLag = 0
        var bestScore: Float = 0
        var zeroLag: Float = 0
        vDSP_dotpr(flux, 1, flux, 1, &zeroLag, vDSP_Length(flux.count))

        if zeroLag > 1e-6, maxLag > minLag {
            for lag in minLag...maxLag {
                let len = flux.count - lag
                var score: Float = 0
                flux.withUnsafeBufferPointer { ptr in
                    guard let base = ptr.baseAddress else { return }
                    vDSP_dotpr(base, 1, base.advanced(by: lag), 1, &score, vDSP_Length(len))
                }
                let normalized = score / Float(len)
                if normalized > bestScore {
                    bestScore = normalized
                    bestLag = lag
                }
            }
        }

        let bpm: Double?
        if bestLag > 0, zeroLag > 0, (bestScore / (zeroLag / Float(flux.count))) > 0.14 {
            bpm = (60.0 * 50.0) / Double(bestLag)
        } else {
            bpm = nil
        }

        return TrackMixProfile(
            bpm: bpm,
            trailingSilenceStart: trailingSilenceStart,
            energy: Double(meanEnergy)
        )
    }
}
