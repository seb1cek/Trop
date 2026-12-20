//
//  SongRecognizerView.swift
//  Trop
//
//  Recognizes music playing nearby using Apple ShazamKit and plays it on YouTube Music.
//

import AVFoundation
import ShazamKit
import SwiftUI

@MainActor
@Observable
final class SongRecognizerModel: NSObject, SHSessionDelegate {
    enum State: Equatable {
        case idle
        case listening
        case searchingYouTube(title: String, artist: String)
        case matched(title: String, artist: String, artworkURL: URL?, song: SongItem?)
        case failed(String)
    }

    var state: State = .idle
    private var session: SHSession?
    private var audioEngine: AVAudioEngine?
    private var timeoutTask: Task<Void, Never>?

    func start() async {
        stop()
        let allowed = await AVAudioApplication.requestRecordPermission()
        guard allowed else {
            state = .failed("Microphone access is required. Enable it in iOS Settings.")
            return
        }

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

            let engine = AVAudioEngine()
            let inputNode = engine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            let shSession = SHSession()
            shSession.delegate = self

            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak shSession] buffer, _ in
                shSession?.matchStreamingBuffer(buffer, at: nil)
            }

            engine.prepare()
            try engine.start()

            self.audioEngine = engine
            self.session = shSession
            state = .listening

            timeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(15))
                guard let self, case .listening = self.state else { return }
                self.stop()
                self.state = .failed("No matching song found. Try getting closer to the speaker.")
            }
        } catch {
            stop()
            state = .failed(error.localizedDescription)
        }
    }

    func stop() {
        timeoutTask?.cancel()
        timeoutTask = nil
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        audioEngine = nil
        session = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        PlayerController.shared.assertAudioSession()
    }

    nonisolated func session(_ session: SHSession, didFind match: SHMatch) {
        guard let item = match.mediaItems.first else { return }
        let title = item.title ?? "Unknown Title"
        let artist = item.artist ?? "Unknown Artist"
        let artworkURL = item.artworkURL
        Task { @MainActor in
            self.stop()
            self.state = .searchingYouTube(title: title, artist: artist)
            let song = await self.findOnYouTubeMusic(title: title, artist: artist)
            self.state = .matched(title: title, artist: artist, artworkURL: artworkURL, song: song)
        }
    }

    nonisolated func session(_ session: SHSession, didNotFindMatchFor signature: SHSignature, error: Error?) {
        let message = error?.localizedDescription
        Task { @MainActor in
            guard case .listening = self.state else { return }
            if let message {
                self.stop()
                self.state = .failed(message)
            }
        }
    }

    private func findOnYouTubeMusic(title: String, artist: String) async -> SongItem? {
        do {
            let json = try await SearchService.shared.search(query: "\(title) \(artist)")
            let items = SearchParser.parseSearchResults(from: json).flatMap(\.items)
            for item in items {
                if case .song(let song) = item { return song }
            }
        } catch {
            Log.search.error("Shazam YT lookup failed: \(error.localizedDescription)")
        }
        return nil
    }
}

struct SongRecognizerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = SongRecognizerModel()
    @State private var pulse = false
    var onUseQuery: (String) -> Void = { _ in }

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Spacer()

                switch model.state {
                case .idle, .listening:
                    ZStack {
                        Circle()
                            .fill(Color.accentColor.opacity(0.18))
                            .frame(width: 210, height: 210)
                            .scaleEffect(pulse ? 1.18 : 0.9)
                            .opacity(pulse ? 0.25 : 0.7)
                            .animation(
                                model.state == .listening
                                    ? .easeInOut(duration: 1.1).repeatForever(autoreverses: true)
                                    : .default,
                                value: pulse
                            )
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 132, height: 132)
                            .overlay(
                                Image(systemName: "waveform")
                                    .font(.system(size: 52, weight: .bold))
                                    .foregroundStyle(.white)
                                    .symbolEffect(.variableColor.iterative, isActive: model.state == .listening)
                            )
                    }
                    Text(model.state == .listening ? "Listening for music..." : "Tap to listen")
                        .font(.title3.weight(.semibold))
                    Text("Uses Apple ShazamKit to identify the song around you.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)

                case .searchingYouTube(let title, let artist):
                    ProgressView()
                        .scaleEffect(1.3)
                    VStack(spacing: 6) {
                        Text(title).font(.title3.weight(.bold)).multilineTextAlignment(.center)
                        Text(artist).font(.subheadline).foregroundStyle(.secondary)
                        Text("Finding on YouTube Music...").font(.caption).foregroundStyle(.secondary)
                    }

                case .matched(let title, let artist, let artworkURL, let song):
                    if let artworkURL {
                        AsyncImage(url: artworkURL) { phase in
                            if let img = phase.image { img.resizable().scaledToFill() }
                            else { Color.gray.opacity(0.25) }
                        }
                        .frame(width: 180, height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                    }
                    VStack(spacing: 6) {
                        Text(title).font(.title2.weight(.bold)).multilineTextAlignment(.center).padding(.horizontal, 24)
                        Text(artist).font(.headline).foregroundStyle(.secondary)
                    }
                    VStack(spacing: 10) {
                        if let song {
                            Button {
                                PlaybackQueue.playSingleWithRadio(song, log: Log.search)
                                AppRouter.shared.expandPlayer()
                                dismiss()
                            } label: {
                                Label("Play Now", systemImage: "play.fill")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                        }
                        Button {
                            onUseQuery("\(title) \(artist)")
                            dismiss()
                        } label: {
                            Label("Search in Trop", systemImage: "magnifyingglass")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 32)

                case .failed(let message):
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(.orange)
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Button("Try Again") {
                        Task { await model.start() }
                    }
                    .buttonStyle(.borderedProminent)
                }

                Spacer()
            }
            .navigationTitle("Recognize Song")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        model.stop()
                        dismiss()
                    }
                }
            }
        }
        .task {
            pulse = true
            await model.start()
        }
        .onDisappear {
            model.stop()
        }
    }
}