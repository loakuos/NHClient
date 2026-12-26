import Foundation

public enum NHentaiAPIError: LocalizedError, Sendable {
    case invalidResponse
    case httpStatus(Int)
    case unauthorized
    case cloudflareBlocked
    case galleryNotFound
    case decodingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse: return "Invalid server response."
        case .httpStatus(let code): return "Server returned HTTP \(code)."
        case .unauthorized: return "API key was rejected (401/403). Please update your API key in Settings."
        case .cloudflareBlocked: return "Cloudflare verification was cancelled or failed."
        case .galleryNotFound: return "Gallery not found."
        case .decodingFailed(let detail): return "Failed to parse response: \(detail)"
        }
    }
}

public struct FeedResponse: Sendable {
    public let galleries: [SimpleGallery]
    public let pageCount: Int
    public let currentPage: Int
    public let requestURL: URL
    public let requestType: ApiRequestType
}

public actor NHentaiAPI {
    private let session: URLSession
    private let database: AppDatabase
    private let keychain: KeychainStore
    private let cloudflare: CloudflareManager

    public init(
        database: AppDatabase,
        keychain: KeychainStore = .shared,
        cloudflare: CloudflareManager,
        session: URLSession = .shared
    ) {
        self.database = database
        self.keychain = keychain
        self.cloudflare = cloudflare
        self.session = session
    }

    // MARK: - Feed & Search

    public func fetchFeed(
        query: FeedQuery,
        host: String,
        onlyTagMode: Bool,
        removeAvoided: Bool,
        exactTagMatch: Bool
    ) async throws -> FeedResponse {
        var defaultTags = try await database.fetchTags(status: .accepted)
        if removeAvoided {
            defaultTags.append(contentsOf: try await database.fetchTags(status: .avoided))
        }
        defaultTags.append(contentsOf: try await database.fetchOnlineBlacklistedTags())

        let built = QueryBuilder.buildURL(
            for: query,
            host: host,
            defaultTags: defaultTags,
            onlyTagMode: onlyTagMode
        )

        let data = try await performGET(url: built.url, host: host)
        let parsed = try await decodeFeedJSON(data: data, host: host, currentPage: query.page)

        var galleries = parsed.galleries
        if exactTagMatch && !built.effectiveTags.isEmpty {
            galleries = galleries.filter { $0.tags.matchesExactFilter(built.effectiveTags) }
        }

        return FeedResponse(
            galleries: galleries,
            pageCount: parsed.pageCount,
            currentPage: query.page,
            requestURL: built.url,
            requestType: built.requestType
        )
    }

    // MARK: - Single Gallery & Random

    public func fetchGallery(id: Int, host: String) async throws -> Gallery {
        guard let url = URL(string: "https://\(host)/api/v2/galleries/\(id)?include=related,favorite") else {
            throw NHentaiAPIError.invalidResponse
        }
        let data = try await performGET(url: url, host: host)
        return try await decodeGalleryDetailJSON(data: data, host: host)
    }

    public func fetchRandom(favorite: Bool, host: String) async throws -> Gallery {
        let path = favorite ? "favorites/random" : "galleries/random"
        guard let url = URL(string: "https://\(host)/api/v2/\(path)") else {
            throw NHentaiAPIError.invalidResponse
        }
        let data = try await performGET(url: url, host: host)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NHentaiAPIError.invalidResponse
        }
        if obj["error"] != nil {
            throw NHentaiAPIError.galleryNotFound
        }
        if obj["title"] != nil {
            return try await decodeGalleryDetailJSON(data: data, host: host)
        }
        guard let id = Self.intValue(obj["id"]) else {
            throw NHentaiAPIError.galleryNotFound
        }
        return try await fetchGallery(id: id, host: host)
    }

    // MARK: - Online Favorites & API Key

    public func toggleOnlineFavorite(galleryId: Int, currentlyFavorite: Bool, host: String) async throws -> Bool {
        guard let url = URL(string: "https://\(host)/api/v2/galleries/\(galleryId)/favorite") else {
            throw NHentaiAPIError.invalidResponse
        }
        let method = currentlyFavorite ? "DELETE" : "POST"
        let data = try await performRequest(url: url, method: method, host: host)
        let text = String(data: data, encoding: .utf8) ?? ""
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let fav = json["favorited"] as? Bool {
            return fav
        }
        return text.contains("true")
    }

    public func validateApiKey(_ apiKey: String, host: String) async throws -> Bool {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: "https://\(host)/api/v2/favorites") else {
            return false
        }
        var request = URLRequest(url: url)
        request.setValue("Key \(trimmed)", forHTTPHeaderField: "Authorization")
        request.setValue(userAgentString, forHTTPHeaderField: "User-Agent")

        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NHentaiAPIError.invalidResponse
        }
        if (200...299).contains(http.statusCode) {
            await keychain.saveApiKey(trimmed, validated: true)
            return true
        }
        return false
    }

    // MARK: - Comments

    public func fetchComments(galleryId: Int, host: String) async throws -> [Comment] {
        guard let url = URL(string: "https://\(host)/api/v2/galleries/\(galleryId)/comments") else {
            throw NHentaiAPIError.invalidResponse
        }
        let data = try await performGET(url: url, host: host)
        guard let array = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return array.compactMap { item -> Comment? in
            guard let id = Self.intValue(item["id"]),
                  let body = item["body"] as? String else { return nil }
            let postDateTs = Self.doubleValue(item["post_date"]) ?? 0
            let posterObj = item["poster"] as? [String: Any] ?? [:]
            let posterId = Self.intValue(posterObj["id"]) ?? 0
            let username = posterObj["username"] as? String ?? "Anonymous"
            var avatarURL: URL?
            if let avatar = posterObj["avatar_url"] as? String, !avatar.isEmpty {
                if avatar.hasPrefix("http") {
                    avatarURL = URL(string: avatar)
                } else {
                    let clean = avatar.hasPrefix("/") ? String(avatar.dropFirst()) : avatar
                    avatarURL = URL(string: "https://i1.\(host)/\(clean)")
                }
            }
            return Comment(
                id: id,
                poster: CommentUser(id: posterId, username: username, avatarURL: avatarURL),
                postDate: Date(timeIntervalSince1970: postDateTs),
                body: body
            )
        }
    }

    // MARK: - Core HTTP with Auth & Cloudflare Retry

    private var userAgentString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        return "NClient/\(version) (https://github.com/maxwai/NClientV3)"
    }

    private func performGET(url: URL, host: String) async throws -> Data {
        try await performRequest(url: url, method: "GET", host: host)
    }

    private func performRequest(url: URL, method: String, host: String, allowCloudflareRetry: Bool = true) async throws -> Data {
        await AppLogger.shared.debug("\(method) \(url.absoluteString)")
        var request = URLRequest(url: url)
        request.httpMethod = method

        let cfUA = await cloudflare.resolvedUserAgent
        request.setValue(cfUA ?? userAgentString, forHTTPHeaderField: "User-Agent")

        if url.path.hasPrefix("/api/v2/"), let auth = await keychain.authorizationHeader() {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NHentaiAPIError.invalidResponse
        }

        let isCloudflareChallenge =
            (http.statusCode == 403 || http.statusCode == 503) &&
            (http.value(forHTTPHeaderField: "cf-mitigated") != nil ||
             (String(data: data.prefix(512), encoding: .utf8)?.contains("Just a moment") == true))

        if isCloudflareChallenge && allowCloudflareRetry {
            await AppLogger.shared.warning("Cloudflare challenge detected for \(url.host ?? host)")
            let verified = await cloudflare.requestVerification(for: host)
            if verified {
                return try await performRequest(url: url, method: method, host: host, allowCloudflareRetry: false)
            }
            throw NHentaiAPIError.cloudflareBlocked
        }

        if url.path.hasPrefix("/api/v2/") {
            if http.statusCode == 401 || (http.statusCode == 403 && !isCloudflareChallenge) {
                if await keychain.hasApiKey() {
                    await keychain.setApiKeyValid(false)
                    throw NHentaiAPIError.unauthorized
                }
            } else if (200...299).contains(http.statusCode), await keychain.hasApiKey() {
                await keychain.setApiKeyValid(true)
            }
        }

        if http.statusCode == 404 {
            throw NHentaiAPIError.galleryNotFound
        }
        guard (200...299).contains(http.statusCode) else {
            throw NHentaiAPIError.httpStatus(http.statusCode)
        }
        return data
    }

    // MARK: - API v2 JSON Decoders (Public static for unit testing)

    public func decodeFeedJSON(data: Data, host: String, currentPage: Int) async throws -> (galleries: [SimpleGallery], pageCount: Int) {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["result"] as? [[String: Any]] else {
            throw NHentaiAPIError.decodingFailed("Missing 'result' array")
        }
        let pageCount = Self.intValue(root["num_pages"]) ?? max(1, currentPage)
        var items: [SimpleGallery] = []
        items.reserveCapacity(results.count)
        for obj in results {
            if let gallery = try await decodeSimpleGallery(obj, host: host) {
                items.append(gallery)
            }
        }
        return (items, pageCount)
    }

    public func decodeGalleryDetailJSON(data: Data, host: String) async throws -> Gallery {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NHentaiAPIError.invalidResponse
        }
        if root["error"] != nil {
            throw NHentaiAPIError.galleryNotFound
        }
        guard let id = Self.intValue(root["id"]) else {
            throw NHentaiAPIError.decodingFailed("Missing gallery id")
        }
        let mediaId = Self.intValue(root["media_id"]) ?? 0
        let uploadTs = Self.doubleValue(root["upload_date"]) ?? 0
        let favoriteCount = Self.intValue(root["num_favorites"]) ?? 0
        let pageCount = Self.intValue(root["num_pages"]) ?? 0
        let isFavorite = root["is_favorited"] as? Bool ?? false

        let titleObj = root["title"] as? [String: Any] ?? [:]
        let titleEng = titleObj["english"] as? String ?? ""
        let titleJp = titleObj["japanese"] as? String ?? ""
        let titlePretty = titleObj["pretty"] as? String ?? ""

        let cover = (root["cover"] as? [String: Any]).flatMap { Self.decodePage($0, kind: .cover, index: 0, host: host) }
        let thumbnail = (root["thumbnail"] as? [String: Any]).flatMap { Self.decodePage($0, kind: .thumbnail, index: 0, host: host) }

        let pagesArray = root["pages"] as? [[String: Any]] ?? []
        let pages: [Page] = pagesArray.enumerated().compactMap { idx, item in
            Self.decodePage(item, kind: .page, index: idx, host: host)
        }

        let tagsArray = root["tags"] as? [[String: Any]] ?? []
        let parsedTags: [Tag] = tagsArray.compactMap { Self.decodeTagObject($0) }
        if !parsedTags.isEmpty {
            try? await database.upsertTags(parsedTags)
        }
        let resolvedTags = (try? await database.fetchTags(byIds: parsedTags.map(\.id))) ?? parsedTags

        let relatedArray = root["related"] as? [[String: Any]] ?? []
        var related: [SimpleGallery] = []
        for item in relatedArray {
            if let simple = try await decodeSimpleGallery(item, host: host) {
                related.append(simple)
            }
        }

        let galleryData = GalleryData(
            id: id,
            mediaId: mediaId,
            titleEnglish: titleEng,
            titleJapanese: titleJp,
            titlePretty: titlePretty,
            uploadDate: Date(timeIntervalSince1970: uploadTs),
            favoriteCount: favoriteCount,
            pageCount: max(pageCount, pages.count),
            tags: TagList(resolvedTags),
            cover: cover,
            thumbnail: thumbnail,
            pages: pages
        )
        return Gallery(data: galleryData, related: related, isOnlineFavorite: isFavorite)
    }

    private func decodeSimpleGallery(_ obj: [String: Any], host: String) async throws -> SimpleGallery? {
        guard let id = Self.intValue(obj["id"]) else { return nil }
        let mediaId = Self.intValue(obj["media_id"]) ?? 0
        let pageCount = Self.intValue(obj["num_pages"]) ?? 0

        let title: String
        if let titleObj = obj["title"] as? [String: Any] {
            let pretty = titleObj["pretty"] as? String ?? ""
            let eng = titleObj["english"] as? String ?? ""
            let jp = titleObj["japanese"] as? String ?? ""
            title = !pretty.isEmpty ? pretty : (!eng.isEmpty ? eng : jp)
        } else {
            let eng = obj["english_title"] as? String ?? ""
            let jp = obj["japanese_title"] as? String ?? ""
            title = !eng.isEmpty ? eng : jp
        }

        var thumbURL: URL?
        if let thumbStr = obj["thumbnail"] as? String, !thumbStr.isEmpty {
            if thumbStr.hasPrefix("http") {
                thumbURL = URL(string: thumbStr)
            } else {
                let clean = thumbStr.hasPrefix("/") ? String(thumbStr.dropFirst()) : thumbStr
                thumbURL = URL(string: "https://t1.\(host)/\(clean)")
            }
        } else if let thumbObj = obj["thumbnail"] as? [String: Any],
                  let path = thumbObj["path"] as? String, !path.isEmpty {
            let clean = path.hasPrefix("/") ? String(path.dropFirst()) : path
            thumbURL = URL(string: "https://t1.\(host)/\(clean)")
        }

        var tags: [Tag] = []
        if let tagIds = obj["tag_ids"] as? [Any] {
            let ids = tagIds.compactMap { Self.intValue($0) }
            if !ids.isEmpty {
                tags = (try? await database.fetchTags(byIds: ids)) ?? []
            }
        } else if let tagObjs = obj["tags"] as? [[String: Any]] {
            let decoded = tagObjs.compactMap { Self.decodeTagObject($0) }
            if !decoded.isEmpty {
                try? await database.upsertTags(decoded)
                tags = (try? await database.fetchTags(byIds: decoded.map(\.id))) ?? decoded
            }
        }

        let tagList = TagList(tags)
        return SimpleGallery(
            id: id,
            mediaId: mediaId,
            title: title.isEmpty ? "Gallery #\(id)" : title,
            thumbnailURL: thumbURL,
            language: tagList.detectedLanguage,
            pageCount: pageCount,
            tags: tagList
        )
    }

    private static func decodePage(_ obj: [String: Any], kind: Page.Kind, index: Int, host: String) -> Page? {
        guard let rawPath = obj["path"] as? String, !rawPath.isEmpty else { return nil }
        let prefix = kind == .page ? "i1" : "t1"
        let cleanPath = rawPath.hasPrefix("/") ? String(rawPath.dropFirst()) : rawPath
        let imageURL: URL?
        if rawPath.hasPrefix("http") {
            imageURL = URL(string: rawPath)
        } else {
            imageURL = URL(string: "https://\(prefix).\(host)/\(cleanPath)")
        }
        guard let finalURL = imageURL else { return nil }

        var thumbURL: URL?
        if let rawThumb = obj["thumbnail"] as? String, !rawThumb.isEmpty {
            let cleanThumb = rawThumb.hasPrefix("/") ? String(rawThumb.dropFirst()) : rawThumb
            thumbURL = rawThumb.hasPrefix("http") ? URL(string: rawThumb) : URL(string: "https://t1.\(host)/\(cleanThumb)")
        }

        let size = GallerySize(
            width: intValue(obj["width"]) ?? 0,
            height: intValue(obj["height"]) ?? 0
        )
        return Page(index: index, kind: kind, imageURL: finalURL, thumbnailURL: thumbURL, size: size)
    }

    private static func decodeTagObject(_ obj: [String: Any]) -> Tag? {
        guard let id = intValue(obj["id"]),
              let name = obj["name"] as? String else { return nil }
        let count = intValue(obj["count"]) ?? 0
        let typeStr = obj["type"] as? String ?? "tag"
        return Tag(id: id, name: name, type: TagType.from(name: typeStr), count: count)
    }

    private static func intValue(_ raw: Any?) -> Int? {
        if let v = raw as? Int { return v }
        if let v = raw as? NSNumber { return v.intValue }
        if let s = raw as? String { return Int(s) }
        return nil
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let v = raw as? Double { return v }
        if let v = raw as? NSNumber { return v.doubleValue }
        if let s = raw as? String { return Double(s) }
        return nil
    }
}
