import Foundation

/// Why an X broadcast couldn't be played in the app.
nonisolated enum XLiveStreamError: LocalizedError, Sendable {
    /// SpaceX has posted the broadcast but hasn't gone live yet.
    case notStarted(Date?)
    /// X answered in a way the app doesn't understand, or changed how its site works.
    case unavailable

    var errorDescription: String? {
        switch self {
        case .notStarted(let start?):
            "The webcast hasn't started yet. It's due \(start.formatted(.relative(presentation: .named)))."
        case .notStarted(nil):
            "The webcast hasn't started yet. Check back closer to launch."
        case .unavailable:
            "The stream couldn't be loaded in the app."
        }
    }
}

/// Turns an X broadcast or post link into a video URL that AVPlayer can play.
///
/// X offers no public API for live video, so this does what x.com does for a signed-out visitor:
/// it reads the public key from x.com's own scripts, asks for a guest token, and looks up the
/// stream. Nothing here is documented by X, so it can stop working whenever X changes its site.
/// Every caller must fall back to opening the link in the X app.
nonisolated struct XLiveStreamResolver: Sendable {
    var session: URLSession = .shared

    /// Links this can try: x.com or twitter.com broadcasts and posts.
    static func canResolve(_ url: URL) -> Bool {
        broadcastID(in: url) != nil || postID(in: url) != nil
    }

    func streamURL(for url: URL) async throws -> URL {
        let credentials = try await XWebCredentials.shared.current(session: session)
        do {
            return try await streamURL(for: url, credentials: credentials)
        } catch XLiveStreamError.notStarted(let start) {
            throw XLiveStreamError.notStarted(start)
        } catch {
            // A guest token lasts a few hours. A stale one is the likeliest failure, so retry once fresh.
            let fresh = try await XWebCredentials.shared.refreshed(session: session)
            return try await streamURL(for: url, credentials: fresh)
        }
    }

    private func streamURL(for url: URL, credentials: XWebCredentials.Values) async throws -> URL {
        if let broadcastID = Self.broadcastID(in: url) {
            return try await broadcastStream(id: broadcastID, credentials: credentials)
        }
        guard let postID = Self.postID(in: url) else { throw XLiveStreamError.unavailable }
        return try await postStream(id: postID, credentials: credentials)
    }

    // MARK: Links

    /// "…/i/broadcasts/1yNGaZ…".
    static func broadcastID(in url: URL) -> String? {
        guard isXHost(url) else { return nil }
        let parts = url.pathComponents
        guard let index = parts.firstIndex(of: "broadcasts"), parts.indices.contains(index + 1) else { return nil }
        return parts[index + 1]
    }

    /// "…/SpaceX/status/1234567890" (with or without "/video/1").
    static func postID(in url: URL) -> String? {
        guard isXHost(url) else { return nil }
        let parts = url.pathComponents
        guard let index = parts.firstIndex(of: "status"), parts.indices.contains(index + 1) else { return nil }
        let id = parts[index + 1]
        return !id.isEmpty && id.allSatisfy(\.isNumber) ? id : nil
    }

    private static func isXHost(_ url: URL) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        return ["x.com", "twitter.com"].contains { host == $0 || host.hasSuffix(".\($0)") }
    }

    // MARK: Lookups

    private func broadcastStream(id: String, credentials: XWebCredentials.Values) async throws -> URL {
        var components = URLComponents(string: "https://api.x.com/1.1/broadcasts/show.json")!
        components.queryItems = [URLQueryItem(name: "ids", value: id)]
        let json = try await jsonObject(from: components.url!, credentials: credentials)
        guard let broadcast = (json["broadcasts"] as? [String: Any])?[id] as? [String: Any] else {
            throw XLiveStreamError.unavailable
        }
        try Self.checkStarted(state: broadcast["state"] as? String, scheduledStart: broadcast["scheduled_start_ms"])
        guard let mediaKey = broadcast["media_key"] as? String, !mediaKey.isEmpty else {
            throw XLiveStreamError.unavailable
        }
        return try await liveVideo(mediaKey: mediaKey, credentials: credentials)
    }

    /// A post that carries a broadcast card. Its details sit in the card's binding values.
    private func postStream(id: String, credentials: XWebCredentials.Values) async throws -> URL {
        guard let queryID = credentials.tweetQueryID else { throw XLiveStreamError.unavailable }
        let variables: [String: Any] = [
            "tweetId": id,
            "withCommunity": false,
            "includePromotedContent": false,
            "withVoice": false
        ]
        let variablesData = try JSONSerialization.data(withJSONObject: variables)
        var components = URLComponents(string: "https://x.com/i/api/graphql/\(queryID)/TweetResultByRestId")!
        components.queryItems = [URLQueryItem(name: "variables", value: String(decoding: variablesData, as: UTF8.self))]
        let json = try await jsonObject(from: components.url!, credentials: credentials)

        let values = Self.bindingValues(in: json)
        if let broadcastID = values["broadcast_id"], !broadcastID.isEmpty {
            return try await broadcastStream(id: broadcastID, credentials: credentials)
        }
        try Self.checkStarted(state: values["broadcast_state"], scheduledStart: values["broadcast_scheduled_start_time"])
        guard let mediaKey = values["broadcast_media_key"], !mediaKey.isEmpty else {
            throw XLiveStreamError.unavailable
        }
        return try await liveVideo(mediaKey: mediaKey, credentials: credentials)
    }

    private func liveVideo(mediaKey: String, credentials: XWebCredentials.Values) async throws -> URL {
        let url = URL(string: "https://api.x.com/1.1/live_video_stream/status/\(mediaKey)")!
        let json = try await jsonObject(from: url, credentials: credentials)
        guard let source = json["source"] as? [String: Any] else { throw XLiveStreamError.unavailable }
        // The master HLS playlist. AVPlayer picks the quality itself.
        let candidates = [source["noRedirectPlaybackUrl"], source["location"]].compactMap { $0 as? String }
        guard let stream = candidates.compactMap(URL.init(string:)).first(where: { $0.scheme == "https" }) else {
            throw XLiveStreamError.unavailable
        }
        return stream
    }

    private static func checkStarted(state: String?, scheduledStart: Any?) throws {
        guard let state = state?.lowercased(), ["not_started", "pre_published"].contains(state) else { return }
        let milliseconds: Double? = switch scheduledStart {
        case let number as NSNumber: number.doubleValue
        case let text as String: Double(text)
        default: nil
        }
        throw XLiveStreamError.notStarted(milliseconds.map { Date(timeIntervalSince1970: $0 / 1000) })
    }

    /// Every card binding value in the response as text, found wherever X nests the card.
    static func bindingValues(in json: Any) -> [String: String] {
        var found: [String: String] = [:]
        func walk(_ node: Any) {
            if let list = node as? [Any] {
                list.forEach(walk)
            } else if let object = node as? [String: Any] {
                if let bindings = object["binding_values"] as? [[String: Any]] {
                    for binding in bindings {
                        guard let key = binding["key"] as? String,
                              let value = binding["value"] as? [String: Any],
                              let text = value["string_value"] as? String,
                              found[key] == nil else { continue }
                        found[key] = text
                    }
                }
                object.values.forEach(walk)
            }
        }
        walk(json)
        return found
    }

    private func jsonObject(from url: URL, credentials: XWebCredentials.Values) async throws -> [String: Any] {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Bearer \(credentials.bearer)", forHTTPHeaderField: "Authorization")
        request.setValue(credentials.guestToken, forHTTPHeaderField: "x-guest-token")
        request.setValue("en", forHTTPHeaderField: "x-twitter-client-language")
        request.setValue("yes", forHTTPHeaderField: "x-twitter-active-user")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) == true,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw XLiveStreamError.unavailable
        }
        return object
    }
}

/// The public key and guest token x.com uses for signed-out visitors, kept for the session.
actor XWebCredentials {
    nonisolated static let shared = XWebCredentials()

    nonisolated struct Values: Sendable {
        let bearer: String
        let guestToken: String
        /// Needed only for post links. X renames it when it ships a new site build.
        let tweetQueryID: String?
    }

    private var cached: (values: Values, fetched: Date)?

    func current(session: URLSession) async throws -> Values {
        // Guest tokens last about three hours. Renew well before that.
        if let cached, Date.now.timeIntervalSince(cached.fetched) < 60 * 60 { return cached.values }
        return try await refreshed(session: session)
    }

    func refreshed(session: URLSession) async throws -> Values {
        let values = try await Self.fetch(session: session)
        cached = (values, .now)
        return values
    }

    nonisolated private static func fetch(session: URLSession) async throws -> Values {
        let home = try await text(from: URL(string: "https://x.com/")!, session: session)
        var bearer = firstMatch(of: bearerPatterns, in: home)
        var queryID = firstMatch(of: queryIDPatterns, in: home)

        // The key and query ID live in x.com's script bundles. Read the likeliest ones first.
        var queue = scriptURLs(in: home)
        var visited = Set<URL>()
        while bearer == nil || queryID == nil, !queue.isEmpty, visited.count < 15 {
            let script = queue.removeFirst()
            guard visited.insert(script).inserted,
                  let body = try? await text(from: script, session: session) else { continue }
            bearer = bearer ?? firstMatch(of: bearerPatterns, in: body)
            queryID = queryID ?? firstMatch(of: queryIDPatterns, in: body)
            let found = scriptURLs(in: body, relativeTo: script).filter { !visited.contains($0) && !queue.contains($0) }
            queue = (queue + found).sorted { priority(of: $0) < priority(of: $1) }
        }
        guard let bearer else { throw XLiveStreamError.unavailable }

        var request = URLRequest(url: URL(string: "https://api.x.com/1.1/guest/activate.json")!, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await session.data(for: request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let guestToken = json["guest_token"] as? String else {
            throw XLiveStreamError.unavailable
        }
        return Values(bearer: bearer, guestToken: guestToken, tweetQueryID: queryID)
    }

    nonisolated private static let bearerPatterns = [
        #"Bearer ([A-Za-z0-9%._-]{40,})"#,
        #"["'`](AAAAAAAAAAAAAAAAAAAAA[A-Za-z0-9%._-]+)["'`]"#
    ]

    nonisolated private static let queryIDPatterns = [
        #"queryId:"([^"]+)",operationName:"TweetResultByRestId""#,
        #"operationName:"TweetResultByRestId",queryId:"([^"]+)""#
    ]

    nonisolated private static func firstMatch(of patterns: [String], in body: String) -> String? {
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(body.startIndex..., in: body)
            if let match = regex.firstMatch(in: body, range: range),
               let captured = Range(match.range(at: 1), in: body) {
                return String(body[captured])
            }
        }
        return nil
    }

    /// Script bundles on X's CDN, plus relative module imports when `base` is the script that named them.
    nonisolated private static func scriptURLs(in body: String, relativeTo base: URL? = nil) -> [URL] {
        var patterns = [#"(https://abs\.twimg\.com/[^"'`\s<>]+\.js)\b"#]
        if base != nil { patterns.append(#"["'`]((?:\./|\.\./)[^"'`\s<>]+\.js)["'`]"#) }
        var urls: [URL] = []
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for match in regex.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
                guard let range = Range(match.range(at: 1), in: body),
                      let url = URL(string: String(body[range]), relativeTo: base)?.absoluteURL,
                      !urls.contains(url) else { continue }
                urls.append(url)
            }
        }
        return urls.sorted { priority(of: $0) < priority(of: $1) }
    }

    nonisolated private static func priority(of url: URL) -> Int {
        let name = url.lastPathComponent
        if name.hasPrefix("guest-token") { return 0 }
        if name.hasPrefix("main.") { return 1 }
        if name.hasPrefix("startup-"), !name.hasPrefix("startup-vendor") { return 2 }
        if name.contains("TweetResultByRestId") || name.contains("tweet-result") { return 3 }
        if name.hasPrefix("entry") { return 4 }
        return 9
    }

    nonisolated private static func text(from url: URL, session: URLSession) async throws -> String {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) == true else {
            throw XLiveStreamError.unavailable
        }
        return String(decoding: data, as: UTF8.self)
    }
}
