//
//  TropWidgetsViews.swift
//  TropWidgetsExtension
//

import AppIntents
import SwiftUI
import WidgetKit

struct TropWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetNowPlayingSnapshot
}

struct TropWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> TropWidgetEntry {
        TropWidgetEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (TropWidgetEntry) -> Void) {
        let entry = TropWidgetEntry(date: Date(), snapshot: WidgetSharedStore.loadSnapshot())
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TropWidgetEntry>) -> Void) {
        let now = Date()
        let entry = TropWidgetEntry(date: now, snapshot: WidgetSharedStore.loadSnapshot())
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: now) ?? now.addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

// MARK: - Now Playing Widget (Small, Medium, Large + Lock Screen Accessory)

struct TropNowPlayingWidget: Widget {
    let kind = "TropNowPlayingWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TropWidgetProvider()) { entry in
            TropNowPlayingWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Now Playing")
        .description("Control playback, see live lyrics and Up Next, or jump back into recent tracks.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular
        ])
        .contentMarginsDisabled()
    }
}

private struct TropNowPlayingWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TropWidgetEntry

    var body: some View {
        switch family {
        case .systemSmall:
            SmallNowPlayingView(snapshot: entry.snapshot)
        case .systemMedium:
            MediumNowPlayingView(snapshot: entry.snapshot)
        case .systemLarge:
            LargeNowPlayingView(snapshot: entry.snapshot)
        case .accessoryCircular:
            CircularAccessoryView(snapshot: entry.snapshot)
        case .accessoryRectangular:
            RectangularAccessoryView(snapshot: entry.snapshot)
        default:
            SmallNowPlayingView(snapshot: entry.snapshot)
        }
    }
}

private struct SmallNowPlayingView: View {
    let snapshot: WidgetNowPlayingSnapshot

    var body: some View {
        let accent = Color(widgetHex: snapshot.accentHex)
        ZStack(alignment: .bottomLeading) {
            if let img = WidgetSharedStore.loadArtwork(named: snapshot.artworkFilename) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [accent.opacity(0.65), Color.black],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            LinearGradient(
                colors: [.clear, .black.opacity(0.35), .black.opacity(0.88)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    if snapshot.isAutomixActive {
                        Text("MIX")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.85), in: Capsule())
                    }
                    Spacer()
                    TropWidgetControlButton(intent: TropWidgetPlayPauseIntent(), actionHost: "playpause") {
                        Image(systemName: snapshot.isPlaying ? "pause.fill" : "play.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                }

                Spacer()

                Text(snapshot.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                Text(snapshot.artist)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(1)
            }
            .padding(14)
        }
        .widgetURL(URL(string: "trop://player"))
        .containerBackground(for: .widget) { Color.black }
    }
}

private struct MediumNowPlayingView: View {
    let snapshot: WidgetNowPlayingSnapshot

    var body: some View {
        let accent = Color(widgetHex: snapshot.accentHex)
        ZStack {
            LinearGradient(
                colors: [accent.opacity(0.45), Color(red: 0.08, green: 0.08, blue: 0.11)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    LiveActivityArtwork(filename: snapshot.artworkFilename, size: 76, cornerRadius: 14)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(snapshot.title)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            TropWidgetControlButton(intent: TropWidgetToggleAutomixIntent(), actionHost: "automix") {
                                Label("MIX", systemImage: "waveform.path.ecg")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(snapshot.isAutomixActive ? accent : .white.opacity(0.55))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(
                                        snapshot.isAutomixActive ? accent.opacity(0.22) : Color.white.opacity(0.1),
                                        in: Capsule()
                                    )
                            }
                        }

                        Text(snapshot.artist)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.76))
                            .lineLimit(1)

                        Spacer(minLength: 2)

                        HStack(spacing: 18) {
                            TropWidgetControlButton(intent: TropWidgetPreviousIntent(), actionHost: "previous") {
                                Image(systemName: "backward.fill")
                                    .font(.callout.weight(.semibold))
                            }

                            TropWidgetControlButton(intent: TropWidgetPlayPauseIntent(), actionHost: "playpause") {
                                Image(systemName: snapshot.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.title.weight(.bold))
                            }

                            TropWidgetControlButton(intent: TropWidgetNextIntent(), actionHost: "next") {
                                Image(systemName: "forward.fill")
                                    .font(.callout.weight(.semibold))
                            }
                        }
                        .foregroundStyle(.white)
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: snapshot.nextTrackTitle.isEmpty ? "music.note" : "text.line.first.and.arrowtriangle.forward")
                        .font(.caption2)
                        .foregroundStyle(accent)
                    if !snapshot.nextTrackTitle.isEmpty {
                        Text("Up Next: \(snapshot.nextTrackTitle)")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                    } else if !snapshot.currentLyricLine.isEmpty {
                        Text(snapshot.currentLyricLine)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                    } else {
                        Text("Trop Music")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .padding(14)
        }
        .widgetURL(URL(string: "trop://player"))
        .containerBackground(for: .widget) { Color.black }
    }
}

private struct LargeNowPlayingView: View {
    let snapshot: WidgetNowPlayingSnapshot

    var body: some View {
        let accent = Color(widgetHex: snapshot.accentHex)
        ZStack {
            LinearGradient(
                colors: [accent.opacity(0.42), Color(red: 0.06, green: 0.06, blue: 0.09)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    LiveActivityArtwork(filename: snapshot.artworkFilename, size: 72, cornerRadius: 14)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(snapshot.title)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(snapshot.artist)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.76))
                            .lineLimit(1)

                        HStack(spacing: 18) {
                            TropWidgetControlButton(intent: TropWidgetPreviousIntent(), actionHost: "previous") {
                                Image(systemName: "backward.fill")
                                    .font(.callout.weight(.semibold))
                            }

                            TropWidgetControlButton(intent: TropWidgetPlayPauseIntent(), actionHost: "playpause") {
                                Image(systemName: snapshot.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.title2.weight(.bold))
                            }

                            TropWidgetControlButton(intent: TropWidgetNextIntent(), actionHost: "next") {
                                Image(systemName: "forward.fill")
                                    .font(.callout.weight(.semibold))
                            }

                            Spacer()

                            TropWidgetControlButton(intent: TropWidgetToggleAutomixIntent(), actionHost: "automix") {
                                Image(systemName: "waveform.path.ecg")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(snapshot.isAutomixActive ? accent : .white.opacity(0.55))
                                    .padding(6)
                                    .background(
                                        snapshot.isAutomixActive ? accent.opacity(0.22) : Color.white.opacity(0.1),
                                        in: Circle()
                                    )
                            }
                        }
                        .foregroundStyle(.white)
                        .padding(.top, 2)
                    }
                }

                Divider().overlay(.white.opacity(0.14))

                Text("Recently Played")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.68))

                if snapshot.recentTracks.isEmpty {
                    Spacer()
                    HStack {
                        Spacer()
                        VStack(spacing: 6) {
                            Image(systemName: "music.note.list")
                                .font(.title2)
                                .foregroundStyle(.white.opacity(0.4))
                            Text("Play songs in Trop to see Quick Picks here")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.55))
                                .multilineTextAlignment(.center)
                        }
                        Spacer()
                    }
                    Spacer()
                } else {
                    let tracks = Array(snapshot.recentTracks.prefix(4))
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(tracks) { track in
                            if let url = URL(string: "trop://watch/\(track.videoId)") {
                                Link(destination: url) {
                                    HStack(spacing: 8) {
                                        LiveActivityArtwork(filename: track.artworkFilename, size: 42, cornerRadius: 8)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(track.title)
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                            Text(track.artist)
                                                .font(.caption2)
                                                .foregroundStyle(.white.opacity(0.68))
                                                .lineLimit(1)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(8)
                                    .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(14)
        }
        .widgetURL(URL(string: "trop://player"))
        .containerBackground(for: .widget) { Color.black }
    }
}

private struct CircularAccessoryView: View {
    let snapshot: WidgetNowPlayingSnapshot

    var body: some View {
        TropWidgetControlButton(intent: TropWidgetPlayPauseIntent(), actionHost: "playpause") {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: snapshot.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3.weight(.bold))
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}

private struct RectangularAccessoryView: View {
    let snapshot: WidgetNowPlayingSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: snapshot.isPlaying ? "waveform" : "music.note")
                    .font(.caption2.weight(.bold))
                Text(snapshot.title)
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
            }
            if !snapshot.currentLyricLine.isEmpty {
                Text(snapshot.currentLyricLine)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            } else {
                Text(snapshot.artist)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(URL(string: "trop://player"))
        .containerBackground(for: .widget) { Color.clear }
    }
}

// MARK: - Quick Actions Hub Widget (Medium 4x2)

struct TropQuickActionsWidget: Widget {
    let kind = "TropQuickActionsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TropWidgetProvider()) { entry in
            QuickActionsWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("Trop Quick Actions")
        .description("One-tap Resume, Shazam Song Recognition, Liked Songs, and Smart Shuffle.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

private struct QuickActionsWidgetView: View {
    let snapshot: WidgetNowPlayingSnapshot

    var body: some View {
        let accent = Color(widgetHex: snapshot.accentHex)
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.12, green: 0.12, blue: 0.16), Color(red: 0.05, green: 0.05, blue: 0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                TropWidgetControlButton(intent: TropWidgetPlayPauseIntent(), actionHost: "playpause") {
                    QuickTile(
                        title: snapshot.isPlaying ? "Pause" : "Resume",
                        subtitle: snapshot.title,
                        icon: snapshot.isPlaying ? "pause.fill" : "play.fill",
                        tint: accent
                    )
                }

                if let shazamURL = URL(string: "trop://shazam") {
                    Link(destination: shazamURL) {
                        QuickTile(
                            title: "Recognize",
                            subtitle: "ShazamKit",
                            icon: "waveform",
                            tint: .cyan
                        )
                    }
                }

                if let likedURL = URL(string: "trop://liked") {
                    Link(destination: likedURL) {
                        QuickTile(
                            title: "Liked Songs",
                            subtitle: "Library",
                            icon: "heart.fill",
                            tint: .pink
                        )
                    }
                }

                TropWidgetControlButton(intent: TropWidgetSmartShuffleIntent(), actionHost: "shuffle") {
                    QuickTile(
                        title: "Smart Shuffle",
                        subtitle: "Queue",
                        icon: "shuffle",
                        tint: .purple
                    )
                }
            }
            .padding(12)
        }
        .containerBackground(for: .widget) { Color.black }
    }
}

private struct QuickTile: View {
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.callout.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(0.2), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
