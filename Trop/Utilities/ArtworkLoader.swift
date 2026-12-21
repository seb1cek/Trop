//
//  ArtworkLoader.swift
//  Trop
//
// Created by 686udjie on 12/09/2026.
//

import Foundation
import Nuke
import UIKit

/// Shared Nuke access for imperative (non-view) artwork loads. Consolidates
/// the copy-pasted cache-check-then-fetch pairs in NowPlaying,
/// MiniPlayerBarView, DownloadManager and ArtistDetailView.
///
/// Note: `image(for:)` already consults the memory + disk caches before
/// hitting the network, so callers must not pre-check the cache themselves.
enum ArtworkLoader {
    /// Cached image without hitting the network (nil on cache miss).
    static func cachedImage(for url: URL) -> UIImage? {
        ImagePipeline.shared.cache.cachedImage(for: ImageRequest(url: url), caches: .all)?.image
    }

    /// Cached image when present, otherwise fetches (and caches) it.
    static func image(for url: URL) async throws -> UIImage {
        try await ImagePipeline.shared.image(for: url)
    }

    /// Best-effort cache warm, never throws.
    static func warm(_ url: URL) {
        Task { _ = try? await ImagePipeline.shared.image(for: url) }
    }
}

/// App-side artwork helpers. CDN size rewriting lives in SwiftyTube's
/// `ArtworkURLs`; this is only what the app adds on top.
enum ArtworkURLs {
    /// i.ytimg fallback artwork for a video id.
    static func fallback(for videoId: String) -> String {
        SwiftyTube.ArtworkURLs.fallback(for: videoId)
    }

    /// Rewrites a `w<N>-h<N>` thumbnail URL to the requested square size.
    static func sized(_ url: String?, width: Int, height: Int) -> String? {
        SwiftyTube.ArtworkURLs.sized(url, width: width, height: height)
    }

    // MARK: - Size ladder

    /// Smallest ladder rung covering `pixels` (never below the row rung).
    static func rung(for pixels: CGFloat) -> Int {
        SwiftyTube.ArtworkURLs.rung(for: pixels)
    }

    // MARK: - CDN upgrade

    /// Convenience: artwork at the player rung.
    static func highRes(_ url: String?) -> String? {
        SwiftyTube.ArtworkURLs.highRes(url)
    }

    /// 1280px variant of a ytimg thumbnail URL.
    static func maxResVariant(_ url: String?) -> String? {
        SwiftyTube.ArtworkURLs.maxResVariant(url)
    }

    /// 640px variant. Exists far more often than maxres, beats hqdefault.
    static func sdVariant(_ url: String?) -> String? {
        SwiftyTube.ArtworkURLs.sdVariant(url)
    }
}

// MARK: - HD Square Artwork Fallback (iTunes Search API)

/// Looks up a square 1000x1000 album cover from Apple's public iTunes Search API
/// when a YouTube track only provides a low-resolution or 16:9 video thumbnail.
actor iTunesArtworkFallback {
    static let shared = iTunesArtworkFallback()

    private var cache: [String: URL?] = [:]

    func squareArtwork(title: String, artist: String) async -> URL? {
        let rawTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTitle = rawTitle
            .replacingOccurrences(
                of: #"\s*[\(\[](official\s*(music\s*)?video|official\s*audio|lyric(s)?|visualizer|audio|video|hd|4k|hq)[\)\]]"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return nil }

        let key = "\(trimmedArtist.lowercased())|\(trimmedTitle.lowercased())"
        if let cached = cache[key] {
            return cached
        }

        let term = trimmedArtist.isEmpty ? trimmedTitle : "\(trimmedArtist) \(trimmedTitle)"
        var countries: [String] = []
        if let region = Locale.current.region?.identifier.uppercased(), region.count == 2 {
            countries.append(region)
        }
        for fallbackCountry in ["CZ", "US"] where !countries.contains(fallbackCountry) {
            countries.append(fallbackCountry)
        }

        for country in countries {
            var components = URLComponents()
            components.scheme = "https"
            components.host = "itunes.apple.com"
            components.path = "/search"
            components.queryItems = [
                URLQueryItem(name: "term", value: term),
                URLQueryItem(name: "entity", value: "song"),
                URLQueryItem(name: "country", value: country),
                URLQueryItem(name: "limit", value: "3"),
            ]
            guard let url = components.url else { continue }
            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 4
                let (data, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
                let decoded = try JSONDecoder().decode(Response.self, from: data)
                if let raw = decoded.results.compactMap(\.artworkUrl100).first {
                    let hd = raw.replacingOccurrences(of: "100x100bb", with: "1000x1000bb")
                    let resolved = URL(string: hd)
                    cache[key] = .some(resolved)
                    return resolved
                }
            } catch {
                continue
            }
        }
        cache[key] = .some(nil)
        return nil
    }

    private struct Response: Decodable {
        let results: [Track]
    }

    private struct Track: Decodable {
        let artworkUrl100: String?
    }
}
