//
//  RecapView.swift
//  Trop
//
//  Local-only Monthly Stats & Year-End Recap (Spotify Wrapped style).
//

import GRDB
import SwiftUI
import UIKit

enum RecapPeriod: String, CaseIterable, Identifiable, Sendable {
    case thisWeek = "Week"
    case thisMonth = "Month"
    case lastMonth = "Last Mo."
    case year = "Year"
    case allTime = "All Time"
    var id: String { rawValue }
}

struct RecapSongStat: Identifiable, Sendable {
    let song: SongEntity
    let playCount: Int
    let playTimeMs: Int64
    var id: String { song.id }
    var minutes: Int { max(1, Int(playTimeMs / 60_000)) }
}

struct RecapArtistStat: Identifiable, Sendable {
    let name: String
    let playCount: Int
    let playTimeMs: Int64
    let thumbnailUrl: String?
    var id: String { name }
    var minutes: Int { max(1, Int(playTimeMs / 60_000)) }
}

struct RecapSnapshot: Sendable {
    let title: String
    let subtitle: String
    let totalPlayTimeMs: Int64
    let totalPlays: Int
    let uniqueSongs: Int
    let uniqueArtists: Int
    let topSongs: [RecapSongStat]
    let topArtists: [RecapArtistStat]
    let hourBuckets: [Int]
    let peakHour: Int?
    let peakWeekday: String?

    static let empty = RecapSnapshot(
        title: "Recap", subtitle: "No plays yet", totalPlayTimeMs: 0, totalPlays: 0,
        uniqueSongs: 0, uniqueArtists: 0, topSongs: [], topArtists: [],
        hourBuckets: Array(repeating: 0, count: 24), peakHour: nil, peakWeekday: nil
    )

    var totalMinutes: Int { Int(totalPlayTimeMs / 60_000) }
    var totalHoursFormatted: String {
        let mins = totalMinutes
        if mins < 60 { return "\(mins) min" }
        let h = mins / 60; let m = mins % 60
        return m > 0 ? "\(h)h \(m)m" : "\(h)h"
    }
}

@MainActor
@Observable
final class RecapViewModel {
    var period: RecapPeriod = .thisMonth
    var selectedYear: Int = Calendar.current.component(.year, from: Date())
    var availableYears: [Int] = [Calendar.current.component(.year, from: Date())]
    var snapshot: RecapSnapshot = .empty
    var isLoading = true
    private let db = DatabaseService.shared

    func load() async {
        isLoading = true
        let cal = Calendar.current
        let now = Date()
        let (startDate, endDate, title, subtitle) = Self.dateRange(for: period, year: selectedYear, now: now, calendar: cal)
        do {
            let result = try await db.read { db -> (RecapSnapshot, [Int]) in
                let allDates = try Date.fetchAll(db, sql: "SELECT timestamp FROM event")
                let years = Set(allDates.map { cal.component(.year, from: $0) })
                    .union([cal.component(.year, from: now)]).sorted(by: >)
                let events = try Event.filter(Column("timestamp") >= startDate && Column("timestamp") < endDate).fetchAll(db)
                guard !events.isEmpty else {
                    return (RecapSnapshot(title: title, subtitle: subtitle, totalPlayTimeMs: 0, totalPlays: 0,
                                          uniqueSongs: 0, uniqueArtists: 0, topSongs: [], topArtists: [],
                                          hourBuckets: Array(repeating: 0, count: 24), peakHour: nil, peakWeekday: nil), years)
                }
                let songMap = try DatabaseService.fetchSongMapByIds(Array(Set(events.map(\.songId))), db: db)
                var totalPlayMs: Int64 = 0
                var songCounts: [String: Int] = [:]; var songTimes: [String: Int64] = [:]
                var artistCounts: [String: Int] = [:]; var artistTimes: [String: Int64] = [:]
                var artistThumbs: [String: String] = [:]
                var hours = Array(repeating: 0, count: 24); var weekdays: [Int: Int] = [:]
                for event in events {
                    let ms: Int64 = event.playTime > 0 ? event.playTime : Int64(songMap[event.songId]?.duration ?? 0) * 1000
                    totalPlayMs += ms
                    songCounts[event.songId, default: 0] += 1
                    songTimes[event.songId, default: 0] += ms
                    let h = cal.component(.hour, from: event.timestamp)
                    if (0..<24).contains(h) { hours[h] += 1 }
                    weekdays[cal.component(.weekday, from: event.timestamp), default: 0] += 1
                    if let song = songMap[event.songId],
                       let artist = song.artistName?.trimmingCharacters(in: .whitespacesAndNewlines), !artist.isEmpty {
                        artistCounts[artist, default: 0] += 1
                        artistTimes[artist, default: 0] += ms
                        if artistThumbs[artist] == nil, let t = song.thumbnailUrl { artistThumbs[artist] = t }
                    }
                }
                let topSongs = songCounts.keys.compactMap { sid -> RecapSongStat? in
                    guard let song = songMap[sid] else { return nil }
                    return RecapSongStat(song: song, playCount: songCounts[sid, default: 0], playTimeMs: songTimes[sid, default: 0])
                }.sorted { $0.playTimeMs != $1.playTimeMs ? $0.playTimeMs > $1.playTimeMs : $0.playCount > $1.playCount }
                let topArtists = artistCounts.keys.map {
                    RecapArtistStat(name: $0, playCount: artistCounts[$0, default: 0], playTimeMs: artistTimes[$0, default: 0], thumbnailUrl: artistThumbs[$0])
                }.sorted { $0.playTimeMs != $1.playTimeMs ? $0.playTimeMs > $1.playTimeMs : $0.playCount > $1.playCount }
                let peakHour = hours.enumerated().max(by: { $0.element < $1.element }).flatMap { $0.element > 0 ? $0.offset : nil }
                let peakWeekday = weekdays.max(by: { $0.value < $1.value }).flatMap { cal.weekdaySymbols.indices.contains($0.key - 1) ? cal.weekdaySymbols[$0.key - 1] : nil }
                return (RecapSnapshot(title: title, subtitle: subtitle, totalPlayTimeMs: totalPlayMs, totalPlays: events.count,
                                      uniqueSongs: songCounts.count, uniqueArtists: artistCounts.count,
                                      topSongs: Array(topSongs.prefix(10)), topArtists: Array(topArtists.prefix(8)),
                                      hourBuckets: hours, peakHour: peakHour, peakWeekday: peakWeekday), years)
            }
            availableYears = result.1; snapshot = result.0
        } catch {
            Log.historyView.error("Failed to build recap: \(error)")
            snapshot = .empty
        }
        isLoading = false
    }

    private static func dateRange(for period: RecapPeriod, year: Int, now: Date, calendar cal: Calendar) -> (Date, Date, String, String) {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "LLLL yyyy"
        switch period {
        case .thisWeek:
            let start = cal.date(byAdding: .day, value: -7, to: now) ?? now
            return (start, cal.date(byAdding: .day, value: 1, to: now) ?? now, "Weekly Recap", "Last 7 Days")
        case .thisMonth:
            let start = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
            return (start, cal.date(byAdding: .month, value: 1, to: start) ?? now, "Monthly Recap", fmt.string(from: start))
        case .lastMonth:
            let thisStart = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
            let start = cal.date(byAdding: .month, value: -1, to: thisStart) ?? now
            return (start, thisStart, "Monthly Recap", fmt.string(from: start))
        case .year:
            let start = cal.date(from: DateComponents(year: year, month: 1, day: 1)) ?? now
            return (start, cal.date(byAdding: .year, value: 1, to: start) ?? now, "\(year) Wrapped", "Your Year in Music")
        case .allTime:
            return (Date.distantPast, Date.distantFuture, "All-Time Recap", "Everything You've Played")
        }
    }
}

struct RecapView: View {
    @State private var vm = RecapViewModel()
    @State private var showStorySheet = false
    @State private var shareCardImage: UIImage?
    @State private var showShareCardSheet = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Picker("Period", selection: $vm.period) {
                    ForEach(RecapPeriod.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                if vm.period == .year && vm.availableYears.count > 1 {
                    HStack {
                        Text("Year").font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                        Picker("Year", selection: $vm.selectedYear) {
                            ForEach(vm.availableYears, id: \.self) { Text(String($0)).tag($0) }
                        }.pickerStyle(.menu)
                    }
                }
                if vm.isLoading {
                    ProgressView("Crunching your stats...").padding(.vertical, 60)
                } else if vm.snapshot.totalPlays == 0 {
                    ContentUnavailableView("No Listening Data", systemImage: "chart.bar.xaxis",
                        description: Text("Listen to a few tracks in \(vm.snapshot.subtitle) to unlock your recap."))
                        .padding(.vertical, 40)
                } else {
                    heroCard
                    HStack(spacing: 12) {
                        metricTile("Tracks", "\(vm.snapshot.uniqueSongs)", "music.note")
                        metricTile("Artists", "\(vm.snapshot.uniqueArtists)", "person.2.fill")
                        metricTile("Peak Hour", vm.snapshot.peakHour.map { String(format: "%02d:00", $0) } ?? "--", "clock.fill")
                    }
                    if !vm.snapshot.topSongs.isEmpty { topSongsSection }
                    if !vm.snapshot.topArtists.isEmpty { topArtistsSection }
                    rhythmSection
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12).padding(.bottom, 100)
        }
        .navigationTitle("Recap")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showStorySheet) { RecapStorySheet(snapshot: vm.snapshot) }
        .sheet(isPresented: $showShareCardSheet) {
            if let img = shareCardImage {
                ActivityShareSheet(items: [img])
            }
        }
        .onChange(of: vm.period) { _, _ in Task { await vm.load() } }
        .onChange(of: vm.selectedYear) { _, _ in if vm.period == .year { Task { await vm.load() } } }
        .task { await vm.load() }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(vm.snapshot.title.uppercased()).font(.caption.weight(.bold)).tracking(1.2).foregroundStyle(.white.opacity(0.85))
                    Text(vm.snapshot.subtitle).font(.title2.weight(.bold)).foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: vm.period == .year ? "sparkles" : "waveform").font(.title2).foregroundStyle(.white.opacity(0.9))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(vm.snapshot.totalHoursFormatted).font(.system(size: 40, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                Text("listened across \(vm.snapshot.totalPlays) plays (stored locally)").font(.subheadline).foregroundStyle(.white.opacity(0.85))
            }
            HStack(spacing: 10) {
                Button { showStorySheet = true } label: {
                    Label("Play Story", systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.black)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color.white, in: Capsule())
                }
                Button { renderAndShareRecapCard() } label: {
                    Label("Share Card", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color.white.opacity(0.22), in: Capsule())
                }
            }
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(
            colors: vm.period == .year ? [.purple, .pink, .orange] : [.indigo, .blue, .teal],
            startPoint: .topLeading, endPoint: .bottomTrailing
        ), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func metricTile(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.bold)).lineLimit(1).minimumScaleFactor(0.75)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var topSongsSection: some View {
        let songsList = vm.snapshot.topSongs.map { SongItem(entity: $0.song) }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Top Songs").font(.title3.weight(.bold))
            ForEach(Array(vm.snapshot.topSongs.enumerated()), id: \.element.id) { idx, stat in
                let item = SongItem(entity: stat.song)
                Button {
                    PlaybackQueue.play(item, in: songsList, log: Log.historyView, context: "Recap play")
                } label: {
                    HStack(spacing: 12) {
                        Text("\(idx + 1)").font(.headline.monospacedDigit())
                            .foregroundStyle(idx < 3 ? Color.accentColor : .secondary).frame(width: 24)
                        artwork(stat.song.thumbnailUrl, size: 46, radius: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(stat.song.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                            Text(stat.song.artistName ?? "Unknown Artist").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(stat.playCount)x").font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(.primary)
                            Text("\(stat.minutes) min").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }.buttonStyle(.plain)
            }
        }
    }

    private var topArtistsSection: some View {
        let maxTime = max(1, vm.snapshot.topArtists.first?.playTimeMs ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Top Artists").font(.title3.weight(.bold))
            ForEach(Array(vm.snapshot.topArtists.enumerated()), id: \.element.id) { idx, artist in
                VStack(spacing: 6) {
                    HStack(spacing: 12) {
                        Text("\(idx + 1)").font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(.secondary).frame(width: 20)
                        artwork(artist.thumbnailUrl, size: 36, radius: 18)
                        Text(artist.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Spacer()
                        Text("\(artist.minutes) min").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.08))
                            Capsule().fill(Color.accentColor)
                                .frame(width: max(6, geo.size.width * CGFloat(artist.playTimeMs) / CGFloat(maxTime)))
                        }
                    }.frame(height: 6)
                }
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private var rhythmSection: some View {
        let maxBucket = max(1, vm.snapshot.hourBuckets.max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Listening Rhythm").font(.title3.weight(.bold))
                Spacer()
                if let wd = vm.snapshot.peakWeekday {
                    Text("Top day: \(wd)").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
            }
            VStack(spacing: 8) {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<24, id: \.self) { h in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(h == vm.snapshot.peakHour ? Color.accentColor : Color.accentColor.opacity(0.35))
                            .frame(maxWidth: .infinity)
                            .frame(height: max(4, CGFloat(vm.snapshot.hourBuckets[h]) / CGFloat(maxBucket) * 72))
                    }
                }.frame(height: 76, alignment: .bottom)
                HStack { Text("00:00"); Spacer(); Text("06:00"); Spacer(); Text("12:00"); Spacer(); Text("18:00"); Spacer(); Text("23:00") }
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(14)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    @ViewBuilder
    private func artwork(_ urlString: String?, size: CGFloat, radius: CGFloat) -> some View {
        if let urlString, let url = URL(string: urlString) {
            AsyncImage(url: url) { phase in
                if let img = phase.image { img.resizable().scaledToFill() } else { Color.gray.opacity(0.25) }
            }.frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.gray.opacity(0.25))
                .frame(width: size, height: size).overlay(Image(systemName: "music.note").foregroundStyle(.secondary))
        }
    }

    @MainActor
    private func renderAndShareRecapCard() {
        let card = RecapShareCardCanvas(snapshot: vm.snapshot, isWrapped: vm.period == .year || vm.period == .allTime)
            .frame(width: 380)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3.0
        if let image = renderer.uiImage {
            shareCardImage = image
            showShareCardSheet = true
        }
    }
}

private struct RecapShareCardCanvas: View {
    let snapshot: RecapSnapshot
    let isWrapped: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(snapshot.title.uppercased())
                        .font(.caption.weight(.bold))
                        .tracking(1.4)
                        .foregroundStyle(.white.opacity(0.8))
                    Text(snapshot.subtitle)
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: isWrapped ? "sparkles" : "waveform")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.9))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(snapshot.totalHoursFormatted)
                    .font(.system(size: 46, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("\(snapshot.totalPlays) plays · \(snapshot.uniqueSongs) tracks · \(snapshot.uniqueArtists) artists")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
            }

            if !snapshot.topSongs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("TOP TRACKS")
                        .font(.caption2.weight(.bold))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.75))
                    ForEach(Array(snapshot.topSongs.prefix(3).enumerated()), id: \.element.id) { idx, stat in
                        HStack(spacing: 10) {
                            Text("#\(idx + 1)")
                                .font(.subheadline.weight(.heavy).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.8))
                                .frame(width: 26, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(stat.song.title)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(stat.song.artistName ?? "Unknown Artist")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.75))
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text("\(stat.playCount)x")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
                .padding(14)
                .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            if let topArtist = snapshot.topArtists.first {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("TOP ARTIST")
                            .font(.caption2.weight(.bold))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.75))
                        Text(topArtist.name)
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    if let peak = snapshot.peakHour {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("PEAK HOUR")
                                .font(.caption2.weight(.bold))
                                .tracking(1.2)
                                .foregroundStyle(.white.opacity(0.75))
                            Text(String(format: "%02d:00", peak))
                                .font(.headline.weight(.heavy).monospacedDigit())
                                .foregroundStyle(.white)
                        }
                    }
                }
            }

            HStack {
                Image(systemName: "waveform")
                    .font(.caption.weight(.bold))
                Text("Trop")
                    .font(.caption.weight(.bold))
                    .tracking(1)
                Spacer()
            }
            .foregroundStyle(.white.opacity(0.6))
        }
        .padding(24)
        .background(
            LinearGradient(
                colors: isWrapped ? [.purple, .pink, .orange] : [.indigo, .blue, .teal],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
    }
}

private struct RecapStorySheet: View {
    let snapshot: RecapSnapshot
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            TabView(selection: $page) {
                slide([.indigo, .purple, .black], snapshot.subtitle, snapshot.totalHoursFormatted,
                      "You played \(snapshot.totalPlays) tracks from \(snapshot.uniqueArtists) artists.", "headphones", nil).tag(0)
                if let s = snapshot.topSongs.first {
                    slide([.pink, .red, .black], "#1 Track", s.song.title,
                          "\(s.song.artistName ?? "Unknown Artist") • \(s.playCount) plays (\(s.minutes) min)", "music.note", s.song.thumbnailUrl).tag(1)
                }
                if let a = snapshot.topArtists.first {
                    slide([.orange, .pink, .black], "#1 Artist", a.name,
                          "\(a.minutes) minutes listened across \(a.playCount) plays.", "star.fill", a.thumbnailUrl).tag(2)
                }
                slide([.teal, .blue, .black], "Peak Listening Time",
                      snapshot.peakHour.map { String(format: "%02d:00", $0) } ?? "Anytime",
                      snapshot.peakWeekday.map { "Your busiest day was \($0)." } ?? "Music fits every day.", "clock.fill", nil).tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .always)).ignoresSafeArea()
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill").font(.title).foregroundStyle(.white.opacity(0.85)).padding(20)
            }
        }.background(Color.black)
    }

    private func slide(_ colors: [Color], _ eyebrow: String, _ title: String, _ caption: String, _ icon: String, _ art: String?) -> some View {
        VStack(spacing: 24) {
            Spacer()
            if let art, let url = URL(string: art) {
                AsyncImage(url: url) { p in
                    if let img = p.image { img.resizable().scaledToFill() }
                    else { Image(systemName: icon).font(.system(size: 64)).foregroundStyle(.white.opacity(0.7)) }
                }.frame(width: 220, height: 220).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            } else {
                Image(systemName: icon).font(.system(size: 72, weight: .bold)).foregroundStyle(.white)
            }
            VStack(spacing: 12) {
                Text(eyebrow.uppercased()).font(.caption.weight(.bold)).tracking(1.5).foregroundStyle(.white.opacity(0.8))
                Text(title).font(.system(size: 34, weight: .heavy, design: .rounded)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.horizontal, 24)
                Text(caption).font(.headline.weight(.medium)).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center).padding(.horizontal, 32)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
    }
}