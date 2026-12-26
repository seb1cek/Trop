//
//  MusicLinkHandler.swift
//  Trop
//

import Foundation
import SwiftUI

enum ParsedMusicLink: Equatable {
    case song(videoId: String)
    case playlist(id: String)
    case album(browseId: String)
    case artist(browseId: String)
    case podcast(browseId: String)
}

@MainActor
final class MusicLinkHandler {
    static let shared = MusicLinkHandler()
    private init() {}

    func handle(_ incomingURL: URL) async {
        // Ignore Discord OAuth callback
        if incomingURL.scheme?.lowercased() == "tropdiscord" { return }

        let targetURL: URL
        if incomingURL.scheme?.lowercased() == "trop" {
            if Self.handleActionScheme(incomingURL) {
                return
            }
            if let wrapped = Self.wrappedURL(from: incomingURL) {
                targetURL = wrapped
            } else if let direct = Self.parseTropScheme(incomingURL) {
                await open(direct)
                return
            } else {
                return
            }
        } else {
            targetURL = incomingURL
        }

        if let parsed = Self.parseYouTubeURL(targetURL) {
            await open(parsed)
            return
        }

        if Self.isConvertiblePlatformURL(targetURL),
           let converted = await Self.resolveViaOdesli(targetURL) {
            await open(converted)
        }
    }

    private func open(_ link: ParsedMusicLink) async {
        switch link {
        case .song(let videoId):
            do {
                _ = try await PlaybackManager.shared.resolveAndPlay(videoId: videoId)
                AppRouter.shared.expandPlayer()
            } catch {
                Log.player.error("MusicLinkHandler failed to play \(videoId): \(error.localizedDescription)")
            }
        case .playlist(let id):
            AppRouter.shared.open(.playlist(playlistId: id))
        case .album(let browseId):
            AppRouter.shared.open(.album(browseId: browseId))
        case .artist(let browseId):
            AppRouter.shared.open(.artist(browseId: browseId))
        case .podcast(let browseId):
            AppRouter.shared.open(.podcast(browseId: browseId))
        }
    }

    private static func wrappedURL(from url: URL) -> URL? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first(where: { $0.name == "url" })?
            .value
            .flatMap(URL.init(string:))
    }

    private static func handleActionScheme(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        switch host {
        case "player", "nowplaying":
            AppRouter.shared.expandPlayer()
            return true
        case "liked":
            AppRouter.shared.selectedTabIndex = 1
            AppRouter.shared.libraryPath.append(DetailRoute.autoPlaylist(.likedSongs))
            return true
        case "search":
            AppRouter.shared.selectedTabIndex = 3
            return true
        case "shazam", "recognize":
            AppRouter.shared.openSongRecognizer()
            return true
        case "playpause", "toggle":
            PlayerController.shared.togglePlayPause()
            LiveActivityManager.shared.syncNowPlaying(force: true)
            return true
        case "next":
            NowPlaying.shared.playNext()
            LiveActivityManager.shared.syncNowPlaying(force: true)
            return true
        case "previous", "prev":
            NowPlaying.shared.playPrevious()
            LiveActivityManager.shared.syncNowPlaying(force: true)
            return true
        case "shuffle":
            NowPlaying.shared.shuffleQueue()
            LiveActivityManager.shared.syncNowPlaying(force: true)
            return true
        case "automix":
            SettingsStore.shared.automixEnabled.toggle()
            PlayerController.shared.applyPlaybackSettings()
            LiveActivityManager.shared.syncNowPlaying(force: true)
            return true
        case "sleep":
            let minutes = items.first(where: { $0.name == "minutes" })?.value.flatMap(Int.init) ?? 30
            if minutes <= 0 {
                SleepTimerController.shared.turnOff()
            } else {
                SleepTimerController.shared.start(minutes: minutes)
            }
            return true
        default:
            return false
        }
    }

    private static func parseTropScheme(_ url: URL) -> ParsedMusicLink? {
        let host = url.host?.lowercased()
        let pathParts = url.path.split(separator: "/").map(String.init)
        guard let id = pathParts.first, !id.isEmpty else { return nil }
        switch host {
        case "watch", "song": return .song(videoId: id)
        case "playlist": return .playlist(id: id)
        case "album": return .album(browseId: id)
        case "artist", "channel": return .artist(browseId: id)
        case "podcast": return .podcast(browseId: id)
        default: return nil
        }
    }

    private static let youTubeHosts: Set<String> = [
        "youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com"
    ]

    static func parseYouTubeURL(_ url: URL) -> ParsedMusicLink? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = parts.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = parts.host?.lowercased()
        else { return nil }

        let path = parts.path.split(separator: "/").map(String.init)
        if host == "youtu.be" {
            return path.first.map { .song(videoId: $0) }
        }
        guard youTubeHosts.contains(host) else { return nil }

        func query(_ name: String) -> String? {
            parts.queryItems?.first(where: { $0.name == name })?.value
        }

        switch path.first {
        case "watch":
            if let v = query("v"), !v.isEmpty { return .song(videoId: v) }
            if let list = query("list"), !list.isEmpty { return .playlist(id: list) }
            return nil
        case "playlist":
            return query("list").flatMap { $0.isEmpty ? nil : .playlist(id: $0) }
        case "shorts", "embed", "live":
            return path.count >= 2 ? .song(videoId: path[1]) : nil
        case "channel":
            return path.count >= 2 ? .artist(browseId: path[1]) : nil
        case "podcast":
            return path.count >= 2 ? .podcast(browseId: path[1]) : nil
        case "browse":
            guard path.count >= 2 else { return nil }
            let id = path[1]
            if id.hasPrefix("MPREb_") || id.hasPrefix("OLAK5uy_") { return .album(browseId: id) }
            if id.hasPrefix("VL") { return .playlist(id: String(id.dropFirst(2))) }
            if id.hasPrefix("MPSPP") { return .podcast(browseId: id) }
            return .artist(browseId: id)
        default:
            return nil
        }
    }

    private static func isConvertiblePlatformURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "open.spotify.com"
            || host == "music.apple.com"
            || host == "geo.music.apple.com"
            || host == "www.shazam.com"
            || host == "shazam.com"
    }

    private struct OdesliPayload: Decodable {
        struct PlatformEntry: Decodable { let url: String }
        let pageUrl: String?
        let linksByPlatform: [String: PlatformEntry]
    }

    /// Returns a universal song.link URL (opens in Spotify, Apple Music, YT Music, etc.)
    /// Uses Odesli API when available and falls back to the direct song.link/y/<videoId> short URL.
    static func fetchUniversalLink(for urlString: String) async -> URL? {
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "api.song.link"
        comps.path = "/v1-alpha.1/links"
        comps.queryItems = [URLQueryItem(name: "url", value: urlString)]
        if let apiURL = comps.url {
            var req = URLRequest(url: apiURL)
            req.timeoutInterval = 6
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               let decoded = try? JSONDecoder().decode(OdesliPayload.self, from: data),
               let pageUrl = decoded.pageUrl,
               let parsed = URL(string: pageUrl) {
                return parsed
            }
        }
        if let url = URL(string: urlString),
           case .song(let videoId) = parseYouTubeURL(url) {
            var fallback = URLComponents()
            fallback.scheme = "https"
            fallback.host = "song.link"
            fallback.path = "/y/\(videoId)"
            return fallback.url
        }
        return nil
    }

    private static func resolveViaOdesli(_ url: URL) async -> ParsedMusicLink? {
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "api.song.link"
        comps.path = "/v1-alpha.1/links"
        comps.queryItems = [URLQueryItem(name: "url", value: url.absoluteString)]
        guard let apiURL = comps.url else { return nil }
        var req = URLRequest(url: apiURL)
        req.timeoutInterval = 10
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(OdesliPayload.self, from: data)
        else { return nil }

        for key in ["youtubeMusic", "youtube"] {
            if let str = decoded.linksByPlatform[key]?.url,
               let ytURL = URL(string: str),
               let parsed = parseYouTubeURL(ytURL) {
                return parsed
            }
        }
        return nil
    }
}
