import Foundation

public struct FeedQuery: Hashable, Codable, Sendable {
    public enum Mode: Hashable, Codable, Sendable {
        case main
        case tag(Tag)
        case search(query: String, tags: [Tag], ranges: Ranges?, isAdvanced: Bool)
        case onlineFavorites(query: String)
        case bookmark(Bookmark)
    }

    public var mode: Mode
    public var page: Int
    public var sort: SortType
    public var language: Language

    public init(mode: Mode, page: Int = 1, sort: SortType = .recentAllTime, language: Language = .all) {
        self.mode = mode
        self.page = max(1, page)
        self.sort = sort
        self.language = language
    }

    public var navigationTitle: String {
        switch mode {
        case .main:
            return "NHClient"
        case .tag(let tag):
            return tag.name
        case .search(let query, let tags, _, _):
            if !query.isEmpty { return query }
            if let first = tags.first { return first.name }
            return "Search"
        case .onlineFavorites(let query):
            return query.isEmpty ? "Online Favorites" : query
        case .bookmark(let bookmark):
            return bookmark.displayTitle
        }
    }
}

public enum DeepLinkTarget: Hashable, Sendable {
    case gallery(id: Int, page: Int?)
    case feed(FeedQuery)
    case random
    case tagFilter(initialTab: TagType?)
    case localFavorites
}

public enum QueryBuilder {
    public static func buildURL(
        for feed: FeedQuery,
        host: String = "nhentai.net",
        defaultTags: [Tag] = [],
        onlyTagMode: Bool = true
    ) -> (url: URL, requestType: ApiRequestType, effectiveTags: Set<Tag>) {
        let base = "https://\(host)/api/v2/"
        var effectiveTags = Set<Tag>()
        var requestType: ApiRequestType = .byAll

        switch feed.mode {
        case .bookmark(let bookmark):
            if let existing = URL(string: bookmark.url) {
                var components = URLComponents(url: existing, resolvingAgainstBaseURL: false)
                var items = components?.queryItems ?? []
                items.removeAll { $0.name == "page" }
                items.append(URLQueryItem(name: "page", value: String(feed.page)))
                components?.queryItems = items
                if let rebuilt = components?.url {
                    return (rebuilt, bookmark.type, [])
                }
            }
            return (URL(string: "\(base)galleries?page=\(feed.page)")!, .byAll, [])

        case .onlineFavorites(let query):
            var components = URLComponents(string: "\(base)favorites")!
            var items = [URLQueryItem(name: "page", value: String(feed.page))]
            if !query.isEmpty {
                items.append(URLQueryItem(name: "q", value: query))
            }
            components.queryItems = items
            return (components.url!, .favorite, [])

        case .main:
            effectiveTags = Set(defaultTags)
            if let langTag = languageTag(for: feed.language) {
                effectiveTags.insert(langTag)
            }
            var queryText = ""
            if effectiveTags.isEmpty {
                if feed.sort == .recentAllTime {
                    let url = URL(string: "\(base)galleries?page=\(feed.page)")!
                    return (url, .byAll, effectiveTags)
                } else {
                    queryText = "-nclientv3"
                    requestType = .bySearch
                }
            } else {
                requestType = (effectiveTags.count == 1 && effectiveTags.first?.status != .avoided) ? .byTag : .bySearch
            }
            let url = buildSearchURL(base: base, query: queryText, tags: effectiveTags, ranges: nil, page: feed.page, sort: feed.sort)
            return (url, requestType, effectiveTags)

        case .tag(let tag):
            if !onlyTagMode {
                effectiveTags = Set(defaultTags)
            }
            effectiveTags.insert(tag)
            if let langTag = languageTag(for: feed.language) {
                effectiveTags.insert(langTag)
            }
            requestType = (effectiveTags.count == 1 && tag.status != .avoided) ? .byTag : .bySearch
            let url = buildSearchURL(base: base, query: "", tags: effectiveTags, ranges: nil, page: feed.page, sort: feed.sort)
            return (url, requestType, effectiveTags)

        case .search(let query, let tags, let ranges, let isAdvanced):
            if isAdvanced {
                effectiveTags = Set(tags)
            } else {
                effectiveTags = Set(defaultTags)
                if let langTag = languageTag(for: feed.language) {
                    effectiveTags.insert(langTag)
                }
            }
            requestType = .bySearch
            let url = buildSearchURL(base: base, query: query, tags: effectiveTags, ranges: ranges, page: feed.page, sort: feed.sort)
            return (url, requestType, effectiveTags)
        }
    }

    private static func buildSearchURL(
        base: String,
        query: String,
        tags: Set<Tag>,
        ranges: Ranges?,
        page: Int,
        sort: SortType
    ) -> URL {
        var terms: [String] = []
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            terms.append(trimmed)
        }
        let sortedTags = tags.sorted { $0.id < $1.id }
        for tag in sortedTags {
            let token = tag.toQueryTag()
            if !terms.contains(token) {
                terms.append(token)
            }
        }
        if let ranges, !ranges.isDefault {
            let rangeQuery = ranges.toQueryString()
            if !rangeQuery.isEmpty {
                terms.append(rangeQuery)
            }
        }
        let combined = terms.isEmpty ? "-nclientv3" : terms.joined(separator: " ")

        var components = URLComponents(string: "\(base)search")!
        var items: [URLQueryItem] = [
            URLQueryItem(name: "query", value: combined),
            URLQueryItem(name: "page", value: String(page))
        ]
        if let sortParam = sort.apiParameter {
            items.append(URLQueryItem(name: "sort", value: sortParam))
        }
        components.queryItems = items
        return components.url!
    }

    public static func languageTag(for language: Language) -> Tag? {
        switch language {
        case .english:
            return Tag(id: SpecialTagIds.languageEnglish, name: "english", type: .language, status: .accepted)
        case .japanese:
            return Tag(id: SpecialTagIds.languageJapanese, name: "japanese", type: .language, status: .accepted)
        case .chinese:
            return Tag(id: SpecialTagIds.languageChinese, name: "chinese", type: .language, status: .accepted)
        case .all, .unknown:
            return nil
        }
    }

    public static func parseDeepLink(_ url: URL, hasValidApiKey: Bool) -> DeepLinkTarget? {
        // Supports nhclient://g/177013, nhclient://search?q=..., or https://nhentai.net/...
        let segments: [String]
        if url.scheme?.lowercased() == "nhclient" {
            var parts: [String] = []
            if let host = url.host, !host.isEmpty { parts.append(host) }
            parts.append(contentsOf: url.pathComponents.filter { $0 != "/" && !$0.isEmpty })
            segments = parts
        } else {
            segments = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        }

        guard let first = segments.first?.lowercased() else {
            return .feed(FeedQuery(mode: .main))
        }

        switch first {
        case "g":
            if segments.count >= 2, let id = Int(segments[1]) {
                let page = segments.count >= 3 ? Int(segments[2]) : nil
                return .gallery(id: id, page: page)
            }
            return nil
        case "random":
            return .random
        case "favorites":
            if hasValidApiKey {
                let page = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "page" })?.value.flatMap(Int.init) ?? 1
                let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "q" })?.value ?? ""
                return .feed(FeedQuery(mode: .onlineFavorites(query: q), page: page))
            }
            return .localFavorites
        case "search":
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let q = comps?.queryItems?.first(where: { $0.name == "q" || $0.name == "query" })?.value ?? ""
            let page = comps?.queryItems?.first(where: { $0.name == "page" })?.value.flatMap(Int.init) ?? 1
            let sort = SortType.from(apiParameter: comps?.queryItems?.first(where: { $0.name == "sort" })?.value)
            return .feed(FeedQuery(mode: .search(query: q, tags: [], ranges: nil, isAdvanced: false), page: page, sort: sort))
        case "tags", "artists", "characters", "parodies", "groups":
            return .tagFilter(initialTab: TagType.from(name: first))
        default:
            let tagType = TagType.from(name: first)
            if tagType != .unknown, segments.count >= 2 {
                let tagName = segments[1].replacingOccurrences(of: "-", with: " ")
                let sort = segments.count >= 3 ? SortType.from(apiParameter: segments[2]) : .recentAllTime
                let tag = Tag(id: SpecialTagIds.invalidId, name: tagName, type: tagType, status: .accepted)
                return .feed(FeedQuery(mode: .tag(tag), page: 1, sort: sort))
            }
            return nil
        }
    }
}
