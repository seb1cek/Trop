//
//  ListenBrainzService.swift
//  Trop
//

import Foundation

struct RemoteListen: Sendable {
    let listenedAt: Date
    let trackName: String
    let artistName: String
    let releaseName: String?
    let durationMs: Int64
    let videoId: String?
}

enum ListenBrainzError: LocalizedError {
    case invalidServerURL
    case missingToken
    case invalidToken
    case httpError(Int)

    var errorDescription: String? {
        switch self {
        case .invalidServerURL: "Invalid server URL. Must start with http or https."
        case .missingToken: "Enter your ListenBrainz user token."
        case .invalidToken: "Token was rejected by the server."
        case .httpError(let code): "Server returned HTTP \(code)."
        }
    }
}

final class ListenBrainzConfig: @unchecked Sendable {
    static let shared = ListenBrainzConfig()
    static let defaultServerURL = "https://api.listenbrainz.org"

    private let store = SecureStore(service: "com.trop.listenbrainz")
    private let tokenKey = "user_token"
    private let lock = NSLock()
    private var cachedToken: String?
    private var tokenLoaded = false

    private enum Keys {
        static let enabled = "listenBrainzEnabled"
        static let syncRecap = "listenBrainzSyncRecap"
        static let serverURL = "listenBrainzServerURL"
        static let username = "listenBrainzUsername"
    }

    private init() {}

    var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: Keys.enabled) }
        set { UserDefaults.standard.set(newValue, forKey: Keys.enabled) }
    }

    var syncRecap: Bool {
        get { UserDefaults.standard.object(forKey: Keys.syncRecap) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Keys.syncRecap) }
    }

    var serverURL: String {
        get {
            let raw = UserDefaults.standard.string(forKey: Keys.serverURL) ?? Self.defaultServerURL
            return Self.normalizeServerURL(raw)
        }
        set {
            UserDefaults.standard.set(Self.normalizeServerURL(newValue), forKey: Keys.serverURL)
        }
    }

    var username: String? {
        get { UserDefaults.standard.string(forKey: Keys.username) }
        set { UserDefaults.standard.set(newValue, forKey: Keys.username) }
    }

    var token: String? {
        lock.lock()
        defer { lock.unlock() }
        if tokenLoaded { return cachedToken }
        tokenLoaded = true
        if let data = try? store.load(for: tokenKey),
           let value = String(data: data, encoding: .utf8),
           !value.isEmpty {
            cachedToken = value
        }
        return cachedToken
    }

    var hasToken: Bool {
        !(token?.isEmpty ?? true)
    }

    var shouldSyncRecap: Bool {
        isEnabled && syncRecap && hasToken && !(username?.isEmpty ?? true)
    }

    func saveToken(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        lock.lock()
        defer { lock.unlock() }
        cachedToken = trimmed.isEmpty ? nil : trimmed
        tokenLoaded = true
        if trimmed.isEmpty {
            try? store.delete(for: tokenKey)
        } else if let data = trimmed.data(using: .utf8) {
            try? store.save(data, for: tokenKey)
        }
    }

    func disconnect() {
        saveToken("")
        username = nil
        isEnabled = false
    }

    static func normalizeServerURL(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        return trimmed.isEmpty ? defaultServerURL : trimmed
    }

    static func validatedBaseURL(_ raw: String) -> URL? {
        let normalized = normalizeServerURL(raw)
        guard let url = URL(string: normalized),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = url.host, !host.isEmpty else {
            return nil
        }
        return url
    }
}

actor ListenBrainzService {
    static let shared = ListenBrainzService()

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 20
        return URLSession(configuration: config)
    }()

    private init() {}

    func validateToken(_ rawToken: String, serverURL rawServer: String) async throws -> String {
        let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { throw ListenBrainzError.missingToken }
        guard let base = ListenBrainzConfig.validatedBaseURL(rawServer) else {
            throw ListenBrainzError.invalidServerURL
        }
        let url = base.appendingPathComponent("1/validate-token")
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            if status == 401 || status == 403 { throw ListenBrainzError.invalidToken }
            throw ListenBrainzError.httpError(status)
        }
        struct ValidateResponse: Decodable {
            let valid: Bool
            let userName: String?
            enum CodingKeys: String, CodingKey {
                case valid
                case userName = "user_name"
            }
        }
        let decoded = try JSONDecoder().decode(ValidateResponse.self, from: data)
        guard decoded.valid, let user = decoded.userName, !user.isEmpty else {
            throw ListenBrainzError.invalidToken
        }
        return user
    }

    struct TrackPayload: Sendable {
        let title: String
        let artist: String
        let album: String?
        let durationMs: Int64?
        let videoId: String?
    }

    func submitPlayingNow(_ track: TrackPayload) async {
        await submit(listenType: "playing_now", listenedAt: nil, track: track)
    }

    func submitSingle(_ track: TrackPayload, listenedAt: Date) async {
        await submit(listenType: "single", listenedAt: Int(listenedAt.timeIntervalSince1970), track: track)
    }

    private func submit(listenType: String, listenedAt: Int?, track: TrackPayload) async {
        let cfg = ListenBrainzConfig.shared
        guard cfg.isEnabled,
              let token = cfg.token, !token.isEmpty,
              let base = ListenBrainzConfig.validatedBaseURL(cfg.serverURL) else {
            return
        }
        let cleanTitle = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, !cleanArtist.isEmpty else { return }

        var additional: [String: Any] = [
            "media_player": "Trop",
            "submission_client": "Trop"
        ]
        if let durationMs = track.durationMs, durationMs > 0 {
            additional["duration_ms"] = durationMs
        }
        if let videoId = track.videoId, !videoId.isEmpty {
            additional["youtube_id"] = videoId
            var comps = URLComponents()
            comps.scheme = "https"
            comps.host = "music.youtube.com"
            comps.path = "/watch"
            comps.queryItems = [URLQueryItem(name: "v", value: videoId)]
            if let origin = comps.url?.absoluteString {
                additional["origin_url"] = origin
            }
        }

        var metadata: [String: Any] = [
            "artist_name": cleanArtist,
            "track_name": cleanTitle,
            "additional_info": additional
        ]
        if let album = track.album?.trimmingCharacters(in: .whitespacesAndNewlines), !album.isEmpty {
            metadata["release_name"] = album
        }

        var payloadEntry: [String: Any] = ["track_metadata": metadata]
        if let listenedAt {
            payloadEntry["listened_at"] = listenedAt
        }

        let body: [String: Any] = [
            "listen_type": listenType,
            "payload": [payloadEntry]
        ]

        guard let jsonData = try? JSONSerialization.data(withJSONObject: body) else { return }
        var req = URLRequest(url: base.appendingPathComponent("1/submit-listens"))
        req.httpMethod = "POST"
        req.httpBody = jsonData
        req.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        do {
            let (_, response) = try await session.data(for: req)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if !(200..<300).contains(code) {
                Log.listenBrainz.warning("Submit \(listenType) failed with HTTP \(code)")
            }
        } catch {
            Log.listenBrainz.warning("Submit \(listenType) error: \(error.localizedDescription)")
        }
    }

    func fetchListens(from startDate: Date, to endDate: Date) async -> [RemoteListen] {
        let cfg = ListenBrainzConfig.shared
        guard cfg.shouldSyncRecap,
              let username = cfg.username,
              let encodedUser = username.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let base = ListenBrainzConfig.validatedBaseURL(cfg.serverURL) else {
            return []
        }

        let minTs = max(0, Int(startDate.timeIntervalSince1970))
        var cursorMaxTs = Int(min(endDate, Date()).timeIntervalSince1970) + 1
        var collected: [RemoteListen] = []
        let maxPages = 10 // shortcut: caps remote fetch at 1000 listens per recap query, add cursor cache if needed

        for _ in 0..<maxPages {
            var comps = URLComponents(url: base.appendingPathComponent("1/user/\(encodedUser)/listens"), resolvingAgainstBaseURL: false)
            var items = [
                URLQueryItem(name: "count", value: "100"),
                URLQueryItem(name: "max_ts", value: String(cursorMaxTs))
            ]
            if minTs > 0 {
                items.append(URLQueryItem(name: "min_ts", value: String(minTs)))
            }
            comps?.queryItems = items
            guard let url = comps?.url else { break }

            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            if let token = cfg.token, !token.isEmpty {
                req.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
            }

            do {
                let (data, response) = try await session.data(for: req)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard (200..<300).contains(code) else {
                    Log.listenBrainz.warning("Fetch listens failed with HTTP \(code)")
                    break
                }
                let page = Self.parseListens(from: data)
                if page.isEmpty { break }
                collected.append(contentsOf: page)
                guard page.count >= 100,
                      let oldest = page.map(\.listenedAt).min() else {
                    break
                }
                let nextMax = Int(oldest.timeIntervalSince1970)
                if nextMax <= minTs || nextMax >= cursorMaxTs { break }
                cursorMaxTs = nextMax
            } catch {
                Log.listenBrainz.warning("Fetch listens error: \(error.localizedDescription)")
                break
            }
        }
        return collected.filter { $0.listenedAt >= startDate && $0.listenedAt < endDate }
    }

    private static func parseListens(from data: Data) -> [RemoteListen] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = root["payload"] as? [String: Any],
              let listens = payload["listens"] as? [[String: Any]] else {
            return []
        }
        return listens.compactMap { entry -> RemoteListen? in
            guard let ts = entry["listened_at"] as? Double ?? (entry["listened_at"] as? Int).map(Double.init),
                  let meta = entry["track_metadata"] as? [String: Any],
                  let track = (meta["track_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !track.isEmpty,
                  let artist = (meta["artist_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !artist.isEmpty else {
                return nil
            }
            let release = (meta["release_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let info = meta["additional_info"] as? [String: Any]
            let durationMs: Int64
            if let ms = info?["duration_ms"] as? Int64, ms > 0 {
                durationMs = ms
            } else if let msInt = info?["duration_ms"] as? Int, msInt > 0 {
                durationMs = Int64(msInt)
            } else if let sec = info?["duration"] as? Double, sec > 0 {
                durationMs = Int64(sec * 1000)
            } else if let secInt = info?["duration"] as? Int, secInt > 0 {
                durationMs = Int64(secInt) * 1000
            } else {
                durationMs = 180_000
            }
            let videoId = extractVideoId(from: info)
            return RemoteListen(
                listenedAt: Date(timeIntervalSince1970: ts),
                trackName: track,
                artistName: artist,
                releaseName: release?.isEmpty == true ? nil : release,
                durationMs: durationMs,
                videoId: videoId
            )
        }
    }

    private static func extractVideoId(from info: [String: Any]?) -> String? {
        guard let info else { return nil }
        if let ytId = info["youtube_id"] as? String, !ytId.isEmpty {
            return ytId
        }
        if let origin = info["origin_url"] as? String, let url = URL(string: origin) {
            if let host = url.host?.lowercased(), host.contains("youtu.be") {
                let candidate = url.pathComponents.last ?? ""
                if candidate.count == 11 { return candidate }
            }
            if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let v = comps.queryItems?.first(where: { $0.name == "v" })?.value,
               !v.isEmpty {
                return v
            }
        }
        return nil
    }
}

@MainActor
final class ListenBrainzIntegration {
    static let shared = ListenBrainzIntegration()

    private var trackedVideoId: String?
    private var startedAt = Date()
    private var lastTickTime: Date?
    private var accumulatedPlaySeconds: TimeInterval = 0
    private var sentPlayingNow = false
    private var scrobbled = false

    private init() {}

    /// Called by NowPlaying's timer after it updates playback position.
    func tick() {
        let cfg = ListenBrainzConfig.shared
        guard cfg.isEnabled, cfg.hasToken else { return }

        let nowPlaying = NowPlaying.shared
        guard let id = nowPlaying.videoId, !nowPlaying.isPodcastEpisode else {
            lastTickTime = nil
            return
        }

        let now = Date()
        if id != trackedVideoId {
            trackedVideoId = id
            startedAt = now
            lastTickTime = now
            accumulatedPlaySeconds = 0
            sentPlayingNow = false
            scrobbled = false
            return
        }

        guard nowPlaying.isPlaying else {
            lastTickTime = nil
            return
        }

        let delta: TimeInterval
        if let prev = lastTickTime {
            delta = min(2, max(0, now.timeIntervalSince(prev)))
        } else {
            delta = 0
        }
        lastTickTime = now
        accumulatedPlaySeconds += delta

        let duration = nowPlaying.duration
        let track = ListenBrainzService.TrackPayload(
            title: nowPlaying.title,
            artist: nowPlaying.artist,
            album: nowPlaying.albumTitle.isEmpty ? nil : nowPlaying.albumTitle,
            durationMs: duration > 0 ? Int64(duration * 1000) : nil,
            videoId: id
        )

        if !sentPlayingNow, accumulatedPlaySeconds >= 3 {
            sentPlayingNow = true
            Task.detached(priority: .utility) {
                await ListenBrainzService.shared.submitPlayingNow(track)
            }
        }

        // Standard ListenBrainz rule: 50% of track or 4 minutes, minimum 30s track
        guard !scrobbled else { return }
        if duration > 0 && duration < 30 { return }
        let threshold: TimeInterval = duration > 0 ? max(30, min(duration * 0.5, 240)) : 30
        if accumulatedPlaySeconds >= threshold {
            scrobbled = true
            let listenDate = startedAt
            Task.detached(priority: .utility) {
                await ListenBrainzService.shared.submitSingle(track, listenedAt: listenDate)
            }
        }
    }
}
