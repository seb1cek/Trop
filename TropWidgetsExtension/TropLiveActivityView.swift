//
//  TropLiveActivityView.swift
//  TropWidgetsExtension
//

import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

struct TropLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TropLiveActivityAttributes.self) { context in
            TropLockScreenLiveView(state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.84))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "trop://player"))
        } dynamicIsland: { context in
            let accent = Color(widgetHex: context.state.accentHex)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    LiveActivityArtwork(
                        filename: context.state.artworkFilename,
                        size: 48,
                        cornerRadius: 11,
                        artworkData: context.state.artworkData
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(.white.opacity(0.14), lineWidth: 0.75)
                    )
                    .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.isAutomixActive {
                        Label("MIX", systemImage: "waveform.path.ecg")
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(accent.opacity(0.22), in: Capsule())
                            .overlay(Capsule().strokeBorder(accent.opacity(0.45), lineWidth: 0.75))
                    } else {
                        Image(systemName: context.state.isPlaying ? "waveform" : "pause.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(accent)
                            .frame(width: 28, height: 28)
                            .background(.white.opacity(0.08), in: Circle())
                    }
                }

                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(context.state.artist)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.74))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 10) {
                        if !context.state.lyricLine.isEmpty {
                            LiveActivityLyricsCard(
                                line: context.state.lyricLine,
                                translatedLine: context.state.translatedLine,
                                accent: accent,
                                compact: true
                            )
                        }

                        LiveActivityProgressBar(state: context.state, accent: accent, showTimes: true)

                        HStack(spacing: 20) {
                            TropWidgetControlButton(intent: TropWidgetPreviousIntent(), actionHost: "previous") {
                                Image(systemName: "backward.fill")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 34, height: 34)
                                    .background(.white.opacity(0.12), in: Circle())
                                    .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.75))
                            }

                            TropWidgetControlButton(intent: TropWidgetPlayPauseIntent(), actionHost: "playpause") {
                                Image(systemName: context.state.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.body.weight(.bold))
                                    .foregroundStyle(.black)
                                    .frame(width: 40, height: 40)
                                    .background(.white, in: Circle())
                                    .shadow(color: accent.opacity(context.state.isPlaying ? 0.35 : 0), radius: 8, y: 2)
                            }

                            TropWidgetControlButton(intent: TropWidgetNextIntent(), actionHost: "next") {
                                Image(systemName: "forward.fill")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 34, height: 34)
                                    .background(.white.opacity(0.12), in: Circle())
                                    .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.75))
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                LiveActivityArtwork(
                    filename: context.state.artworkFilename,
                    size: 22,
                    cornerRadius: 6,
                    artworkData: context.state.artworkData
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(accent.opacity(context.state.isPlaying ? 0.75 : 0.2), lineWidth: 1)
                )
            } compactTrailing: {
                if context.state.isAutomixActive && context.state.isPlaying {
                    Text("MIX")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(accent)
                } else {
                    Image(systemName: context.state.isPlaying ? "waveform" : "pause.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(accent)
                }
            } minimal: {
                LiveActivityArtwork(
                    filename: context.state.artworkFilename,
                    size: 22,
                    cornerRadius: 11,
                    artworkData: context.state.artworkData
                )
                .overlay(
                    Circle().strokeBorder(accent.opacity(context.state.isPlaying ? 0.75 : 0.2), lineWidth: 1)
                )
            }
            .keylineTint(accent)
            .widgetURL(URL(string: "trop://player"))
        }
    }
}

private struct TropLockScreenLiveView: View {
    let state: TropLiveActivityAttributes.ContentState

    var body: some View {
        let accent = Color(widgetHex: state.accentHex)
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: accent.opacity(0.38), location: 0),
                    .init(color: accent.opacity(0.14), location: 0.45),
                    .init(color: Color.black.opacity(0.92), location: 1)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 12) {
                    LiveActivityArtwork(
                        filename: state.artworkFilename,
                        size: 56,
                        cornerRadius: 13,
                        artworkData: state.artworkData
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(.white.opacity(0.14), lineWidth: 0.75)
                    )
                    .shadow(color: .black.opacity(0.38), radius: 8, y: 4)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(state.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(state.artist)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.76))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    TropWidgetControlButton(intent: TropWidgetToggleAutomixIntent(), actionHost: "automix") {
                        Label(
                            state.isAutomixActive ? "MIX" : "OFF",
                            systemImage: "waveform.path.ecg"
                        )
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(state.isAutomixActive ? accent : .white.opacity(0.6))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            state.isAutomixActive ? accent.opacity(0.24) : Color.white.opacity(0.1),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                state.isAutomixActive ? accent.opacity(0.5) : Color.white.opacity(0.12),
                                lineWidth: 0.75
                            )
                        )
                        .shadow(color: state.isAutomixActive ? accent.opacity(0.28) : .clear, radius: 6, y: 2)
                    }
                }

                if !state.lyricLine.isEmpty {
                    LiveActivityLyricsCard(
                        line: state.lyricLine,
                        translatedLine: state.translatedLine,
                        accent: accent,
                        compact: false
                    )
                }

                LiveActivityProgressBar(state: state, accent: accent, showTimes: true)

                HStack(spacing: 10) {
                    if !state.nextTrackTitle.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "text.line.first.and.arrowtriangle.forward")
                                .font(.caption2)
                                .foregroundStyle(accent.opacity(0.9))
                            Text("Next: \(state.nextTrackTitle)")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.white.opacity(0.68))
                                .lineLimit(1)
                        }
                    } else {
                        Label("Trop", systemImage: "music.note")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.62))
                    }

                    Spacer(minLength: 6)

                    HStack(spacing: 10) {
                        TropWidgetControlButton(intent: TropWidgetPreviousIntent(), actionHost: "previous") {
                            Image(systemName: "backward.fill")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .background(.white.opacity(0.12), in: Circle())
                                .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.75))
                        }

                        TropWidgetControlButton(intent: TropWidgetPlayPauseIntent(), actionHost: "playpause") {
                            Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                                .font(.body.weight(.bold))
                                .foregroundStyle(.black)
                                .frame(width: 42, height: 42)
                                .background(.white, in: Circle())
                                .shadow(color: accent.opacity(state.isPlaying ? 0.35 : 0), radius: 8, y: 2)
                        }

                        TropWidgetControlButton(intent: TropWidgetNextIntent(), actionHost: "next") {
                            Image(systemName: "forward.fill")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .background(.white.opacity(0.12), in: Circle())
                                .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.75))
                        }
                    }
                }
            }
            .padding(14)
        }
        .overlay(alignment: .top) {
            LinearGradient(
                colors: [.white.opacity(0.22), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 1)
        }
    }
}

private struct LiveActivityLyricsCard: View {
    let line: String
    let translatedLine: String
    let accent: Color
    let compact: Bool

    var body: some View {
        HStack(spacing: 8) {
            Capsule()
                .fill(accent)
                .frame(width: 2.5)
                .padding(.vertical, 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(line)
                    .font(compact ? .caption.weight(.semibold) : .footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(compact ? 1 : 2)
                if !translatedLine.isEmpty {
                    Text(translatedLine)
                        .font(compact ? .caption2 : .caption)
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, compact ? 6 : 7)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: compact ? 10 : 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: compact ? 10 : 12, style: .continuous)
                .strokeBorder(.white.opacity(0.1), lineWidth: 0.75)
        )
    }
}

private struct LiveActivityProgressBar: View {
    let state: TropLiveActivityAttributes.ContentState
    let accent: Color
    var showTimes = false

    var body: some View {
        VStack(spacing: 4) {
            if state.isPlaying, let start = state.playbackStartDate, state.duration > 1 {
                let end = start.addingTimeInterval(state.duration)
                if end > start {
                    ProgressView(timerInterval: start...end, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .progressViewStyle(.linear)
                    .tint(accent)

                    if showTimes {
                        HStack {
                            Text(timerInterval: start...end, countsDown: false)
                                .monospacedDigit()
                            Spacer()
                            Text(Self.formatTime(state.duration))
                                .monospacedDigit()
                        }
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.58))
                    }
                } else {
                    staticBar
                }
            } else {
                staticBar
            }
        }
    }

    private var staticBar: some View {
        VStack(spacing: 4) {
            ProgressView(value: min(1, max(0, state.progress)))
                .progressViewStyle(.linear)
                .tint(accent)

            if showTimes, state.duration > 1 {
                let elapsed = min(state.duration, max(0, state.progress * state.duration))
                HStack {
                    Text(Self.formatTime(elapsed))
                        .monospacedDigit()
                    Spacer()
                    Text(Self.formatTime(state.duration))
                        .monospacedDigit()
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.58))
            }
        }
    }

    private static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

struct TropWidgetControlButton<Intent: AudioPlaybackIntent, Label: View>: View {
    let intent: Intent
    let actionHost: String
    @ViewBuilder let label: () -> Label

    var body: some View {
        #if XTOOL_LINUX
        if let url = URL(string: "trop://\(actionHost)") {
            Link(destination: url) {
                label()
            }
        }
        #else
        Button(intent: intent) {
            label()
        }
        .buttonStyle(.plain)
        #endif
    }
}

struct LiveActivityArtwork: View {
    let filename: String?
    let size: CGFloat
    let cornerRadius: CGFloat
    let artworkData: Data?

    init(filename: String?, size: CGFloat, cornerRadius: CGFloat, artworkData: Data? = nil) {
        self.filename = filename
        self.size = size
        self.cornerRadius = cornerRadius
        self.artworkData = artworkData
    }

    var body: some View {
        Group {
            if let uiImage = WidgetSharedStore.loadArtwork(named: filename)
                ?? artworkData.flatMap(UIImage.init(data:)) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(
                        colors: [Color(red: 0.25, green: 0.22, blue: 0.32), Color(red: 0.1, green: 0.1, blue: 0.14)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
