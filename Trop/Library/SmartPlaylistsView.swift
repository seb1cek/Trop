//
//  SmartPlaylistsView.swift
//  Trop
//
//  Local dynamic smart playlists powered directly by the GRDB history & library database.
//

import GRDB
import SwiftUI

enum SmartPlaylistKind: String, CaseIterable, Identifiable, Sendable {
    case heavyRotation
    case topThisMonth
    case forgottenLiked
    case recentlyLiked
    case quickHits
    case longSessions

    var id: String { rawValue }

    var title: String {
        switch self {
        case .heavyRotation: return "Heavy Rotation"
        case .topThisMonth: return "Top This Month"
        case .forgottenLiked: return "Forgotten Liked"
        case .recentlyLiked: return "Recently Liked"
        case .quickHits: return "Quick Hits"
        case .longSessions: return "Long Sessions"
        }
    }

    var subtitle: String {
        switch self {
        case .heavyRotation: return "Played 3+ times"
        case .topThisMonth: return "Most played this month"
        case .forgottenLiked: return "Liked, unplayed 30+ days"
        case .recentlyLiked: return "Latest liked tracks"
        case .quickHits: return "Under 3 minutes"
        case .longSessions: return "5 minutes or longer"
        }
    }

    var icon: String {
        switch self {
        case .heavyRotation: return "flame.fill"
        case .topThisMonth: return "calendar"
        case .forgottenLiked: return "clock.arrow.circlepath"
        case .recentlyLiked: return "heart.fill"
        case .quickHits: return "bolt.fill"
        case .longSessions: return "hourglass"
        }
    }

    var gradient: [Color] {
        switch self {
        case .heavyRotation: return [.orange, .red]
        case .topThisMonth: return [.indigo, .purple]
        case .forgottenLiked: return [.teal, .blue]
        case .recentlyLiked: return [.pink, .red]
        case .quickHits: return [.yellow, .orange]
        case .longSessions: return [.blue, .cyan]
        }
    }
}

struct SmartPlaylistsView: View {
    @State private var songsByKind: [SmartPlaylistKind: [SongEntity]] = [:]
    @State private var isLoading = true

    var body: some View {
        ScrollView {
            if isLoading {
                ProgressView("Building smart playlists...")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(SmartPlaylistKind.allCases) { kind in
                        let tracks = songsByKind[kind] ?? []
                        NavigationLink(destination: SmartPlaylistDetailView(kind: kind, songs: tracks)) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Image(systemName: kind.icon)
                                        .font(.title3.weight(.bold))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Text("\(tracks.count)")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(.white.opacity(0.9))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(.white.opacity(0.2), in: Capsule())
                                }
                                Spacer(minLength: 10)
                                Text(kind.title)
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(kind.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.85))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
                            .background(
                                LinearGradient(colors: kind.gradient, startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .padding(.bottom, 100)
            }
        }
        .navigationTitle("Smart Playlists")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadAll() }
    }

    private func loadAll() async {
        isLoading = true
        do {
            let loaded = try await DatabaseService.shared.read { db -> [SmartPlaylistKind: [SongEntity]] in
                var map: [SmartPlaylistKind: [SongEntity]] = [:]
                let cal = Calendar.current
                let now = Date()
                let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
                let thirtyDaysAgo = cal.date(byAdding: .day, value: -30, to: now) ?? now

                map[.heavyRotation] = try SongEntity.fetchAll(db, sql: """
                    SELECT song.* FROM song
                    JOIN (
                        SELECT song_id, COUNT(*) AS cnt, SUM(play_time) AS ms
                        FROM event
                        GROUP BY song_id
                        HAVING cnt >= 3
                        ORDER BY cnt DESC, ms DESC
                        LIMIT 50
                    ) AS hr ON song.id = hr.song_id
                    ORDER BY hr.cnt DESC, hr.ms DESC
                """)

                map[.topThisMonth] = try SongEntity.fetchAll(db, sql: """
                    SELECT song.* FROM song
                    JOIN (
                        SELECT song_id, SUM(play_time) AS ms
                        FROM event
                        WHERE timestamp >= ?
                        GROUP BY song_id
                        ORDER BY ms DESC
                        LIMIT 50
                    ) AS tm ON song.id = tm.song_id
                    ORDER BY tm.ms DESC
                """, arguments: [monthStart])

                map[.forgottenLiked] = try SongEntity.fetchAll(db, sql: """
                    SELECT * FROM song
                    WHERE liked = 1
                      AND id NOT IN (SELECT DISTINCT song_id FROM event WHERE timestamp >= ?)
                    ORDER BY total_play_time DESC
                    LIMIT 50
                """, arguments: [thirtyDaysAgo])

                map[.recentlyLiked] = try SongEntity.fetchAll(db, sql: """
                    SELECT * FROM song
                    WHERE liked = 1
                    ORDER BY modify_date DESC
                    LIMIT 50
                """)

                map[.quickHits] = try SongEntity.fetchAll(db, sql: """
                    SELECT * FROM song
                    WHERE (liked = 1 OR total_play_time > 0) AND duration > 0 AND duration < 180
                    ORDER BY total_play_time DESC
                    LIMIT 50
                """)

                map[.longSessions] = try SongEntity.fetchAll(db, sql: """
                    SELECT * FROM song
                    WHERE (liked = 1 OR total_play_time > 0) AND duration >= 300
                    ORDER BY total_play_time DESC
                    LIMIT 50
                """)
                return map
            }
            songsByKind = loaded
        } catch {
            Log.historyView.error("SmartPlaylists load failed: \(error)")
        }
        isLoading = false
    }
}

private struct SmartPlaylistDetailView: View {
    let kind: SmartPlaylistKind
    let songs: [SongEntity]

    private var songItems: [SongItem] {
        songs.map { SongItem(entity: $0) }
    }

    var body: some View {
        List {
            if !songItems.isEmpty {
                Section {
                    HStack(spacing: 12) {
                        Button {
                            if let first = songItems.first {
                                PlaybackQueue.play(first, in: songItems, log: Log.historyView, context: "Smart Playlist play")
                            }
                        } label: {
                            Label("Play All", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)

                        Button {
                            let shuffled = songItems.shuffled()
                            if let first = shuffled.first {
                                PlaybackQueue.play(first, in: shuffled, log: Log.historyView, context: "Smart Playlist shuffle")
                            }
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(.primary)
                        }
                        .buttonStyle(.plain)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }

                ForEach(songItems, id: \.videoId) { song in
                    SongRowView(song: song, onTap: {
                        PlaybackQueue.play(song, in: songItems, log: Log.historyView, context: "Smart Playlist row")
                    })
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if songItems.isEmpty {
                ContentUnavailableView("Empty Smart Playlist", systemImage: kind.icon,
                    description: Text("Keep listening and liking tracks to populate \(kind.title)."))
            }
        }
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .miniPlayerTracksScroll()
    }
}