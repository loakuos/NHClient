import Foundation

public struct GallerySize: Codable, Hashable, Sendable {
    public var width: Int
    public var height: Int

    public init(width: Int = 0, height: Int = 0) {
        self.width = width
        self.height = height
    }

    public var aspectRatio: Double {
        guard width > 0, height > 0 else { return 0.7 }
        return Double(width) / Double(height)
    }
}

public struct Page: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: Int, Codable, Sendable {
        case cover = 0
        case thumbnail = 1
        case page = 2
    }

    public var id: Int { index }
    public var index: Int
    public var kind: Kind
    public var imageURL: URL
    public var thumbnailURL: URL?
    public var size: GallerySize

    public init(index: Int, kind: Kind, imageURL: URL, thumbnailURL: URL? = nil, size: GallerySize = GallerySize()) {
        self.index = index
        self.kind = kind
        self.imageURL = imageURL
        self.thumbnailURL = thumbnailURL
        self.size = size
    }

    public var effectiveThumbnailURL: URL {
        thumbnailURL ?? imageURL
    }
}

public struct GalleryData: Codable, Hashable, Sendable {
    public var id: Int
    public var mediaId: Int
    public var titleEnglish: String
    public var titleJapanese: String
    public var titlePretty: String
    public var uploadDate: Date
    public var favoriteCount: Int
    public var pageCount: Int
    public var tags: TagList
    public var cover: Page?
    public var thumbnail: Page?
    public var pages: [Page]

    public init(
        id: Int,
        mediaId: Int,
        titleEnglish: String = "",
        titleJapanese: String = "",
        titlePretty: String = "",
        uploadDate: Date = Date(timeIntervalSince1970: 0),
        favoriteCount: Int = 0,
        pageCount: Int = 0,
        tags: TagList = TagList(),
        cover: Page? = nil,
        thumbnail: Page? = nil,
        pages: [Page] = []
    ) {
        self.id = id
        self.mediaId = mediaId
        self.titleEnglish = titleEnglish
        self.titleJapanese = titleJapanese
        self.titlePretty = titlePretty
        self.uploadDate = uploadDate
        self.favoriteCount = favoriteCount
        self.pageCount = pageCount > 0 ? pageCount : pages.count
        self.tags = tags
        self.cover = cover
        self.thumbnail = thumbnail
        self.pages = pages
    }

    public func preferredTitle(for preference: TitleType) -> String {
        let primary: String
        switch preference {
        case .pretty: primary = titlePretty
        case .english: primary = titleEnglish
        case .japanese: primary = titleJapanese
        }
        if primary.count > 2 { return primary }
        if titlePretty.count > 2 { return titlePretty }
        if titleEnglish.count > 2 { return titleEnglish }
        if titleJapanese.count > 2 { return titleJapanese }
        return "Gallery #\(id)"
    }

    public static func sanitizedPathTitle(_ raw: String, fallback: String = "Gallery") -> String {
        let invalid = CharacterSet(charactersIn: "/|\\*\"'?:<>")
        let replaced = raw.components(separatedBy: invalid).joined(separator: " ")
        let squashed = replaced.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return squashed.isEmpty ? fallback : squashed
    }

    /// Encodes cover, thumbnail, and pages in NClientV3's `pages` SQLite column format.
    public func serializePagePaths() -> String {
        func truncate(_ url: URL?) -> String {
            guard let url else { return "" }
            return "/" + url.lastPathComponent
        }
        var parts: [String] = [
            String(pages.count),
            truncate(cover?.effectiveThumbnailURL),
            truncate(thumbnail?.effectiveThumbnailURL)
        ]
        parts.append(contentsOf: pages.map { truncate($0.imageURL) })
        return parts.joined(separator: ";") + ";"
    }

    /// Parses NClientV3's `pages` SQLite column format back into `cover`, `thumbnail`, and `pages`.
    public static func deserializePagePaths(
        _ raw: String,
        mediaId: Int,
        host: String = "nhentai.net"
    ) -> (cover: Page?, thumbnail: Page?, pages: [Page]) {
        let parts = raw.split(separator: ";", omittingEmptySubsequences: true).map(String.init)
        guard parts.count >= 3 else { return (nil, nil, []) }

        func makeURL(_ token: String, prefix: String) -> URL? {
            if token.hasPrefix("http://") || token.hasPrefix("https://") {
                return URL(string: token)
            }
            let suffix = token.hasPrefix("/") ? token : "/\(token)"
            return URL(string: "https://\(prefix).\(host)/galleries/\(mediaId)\(suffix)")
        }

        let coverPage = makeURL(parts[1], prefix: "t1").map { Page(index: 0, kind: .cover, imageURL: $0, thumbnailURL: $0) }
        let thumbPage = makeURL(parts[2], prefix: "t1").map { Page(index: 0, kind: .thumbnail, imageURL: $0, thumbnailURL: $0) }
        var resultPages: [Page] = []
        if parts.count > 3 {
            for (offset, token) in parts[3...].enumerated() {
                if let url = makeURL(token, prefix: "i1") {
                    resultPages.append(Page(index: offset, kind: .page, imageURL: url))
                }
            }
        }
        return (coverPage, thumbPage, resultPages)
    }
}

public struct SimpleGallery: Codable, Hashable, Identifiable, Sendable {
    public var id: Int
    public var mediaId: Int
    public var title: String
    public var thumbnailURL: URL?
    public var language: Language
    public var pageCount: Int
    public var tags: TagList

    public init(
        id: Int,
        mediaId: Int,
        title: String,
        thumbnailURL: URL?,
        language: Language = .unknown,
        pageCount: Int = 0,
        tags: TagList = TagList()
    ) {
        self.id = id
        self.mediaId = mediaId
        self.title = title
        self.thumbnailURL = thumbnailURL
        self.language = language
        self.pageCount = pageCount
        self.tags = tags
    }
}

public struct Gallery: Codable, Hashable, Identifiable, Sendable {
    public var id: Int { data.id }
    public var data: GalleryData
    public var related: [SimpleGallery]
    public var isOnlineFavorite: Bool
    public var maxSize: GallerySize
    public var minSize: GallerySize

    public var language: Language { data.tags.detectedLanguage }

    public init(
        data: GalleryData,
        related: [SimpleGallery] = [],
        isOnlineFavorite: Bool = false
    ) {
        self.data = data
        self.related = related
        self.isOnlineFavorite = isOnlineFavorite

        var maxW = 0, maxH = 0
        var minW = Int.max, minH = Int.max
        for page in data.pages {
            if page.size.width > 0 {
                maxW = max(maxW, page.size.width)
                minW = min(minW, page.size.width)
            }
            if page.size.height > 0 {
                maxH = max(maxH, page.size.height)
                minH = min(minH, page.size.height)
            }
        }
        self.maxSize = GallerySize(width: maxW, height: maxH)
        self.minSize = GallerySize(
            width: minW == Int.max ? 0 : minW,
            height: minH == Int.max ? 0 : minH
        )
    }

    public func toSimpleGallery(titlePreference: TitleType) -> SimpleGallery {
        SimpleGallery(
            id: id,
            mediaId: data.mediaId,
            title: data.preferredTitle(for: titlePreference),
            thumbnailURL: data.thumbnail?.effectiveThumbnailURL ?? data.cover?.effectiveThumbnailURL,
            language: language,
            pageCount: data.pageCount,
            tags: data.tags
        )
    }

    public func webURL(host: String = "nhentai.net") -> URL {
        URL(string: "https://\(host)/g/\(id)/")!
    }

    public func pageWebURL(pageNumber: Int, host: String = "nhentai.net") -> URL {
        URL(string: "https://\(host)/g/\(id)/\(pageNumber)/")!
    }
}

public struct LocalGallery: Codable, Hashable, Identifiable, Sendable {
    public var id: Int
    public var directoryURL: URL
    public var title: String
    public var pageFiles: [URL]
    public var modifiedDate: Date
    public var metadata: GalleryData?

    public var pageCount: Int { pageFiles.count }
    public var coverURL: URL? { pageFiles.first }

    public init(
        id: Int,
        directoryURL: URL,
        title: String,
        pageFiles: [URL],
        modifiedDate: Date,
        metadata: GalleryData? = nil
    ) {
        self.id = id
        self.directoryURL = directoryURL
        self.title = title
        self.pageFiles = pageFiles
        self.modifiedDate = modifiedDate
        self.metadata = metadata
    }

    public func toGallery() -> Gallery {
        let pages = pageFiles.enumerated().map { index, url in
            Page(index: index, kind: .page, imageURL: url, thumbnailURL: url)
        }
        let cover = pageFiles.first.map { Page(index: 0, kind: .cover, imageURL: $0, thumbnailURL: $0) }
        var data = metadata ?? GalleryData(
            id: id,
            mediaId: 0,
            titleEnglish: title,
            titleJapanese: title,
            titlePretty: title,
            uploadDate: modifiedDate,
            favoriteCount: 0,
            pageCount: pages.count
        )
        data.pages = pages
        data.pageCount = pages.count
        data.cover = cover
        data.thumbnail = cover
        return Gallery(data: data, related: [], isOnlineFavorite: false)
    }
}

public struct Ranges: Codable, Hashable, Sendable {
    public enum TimeUnit: String, Codable, CaseIterable, Sendable, Identifiable {
        case hour = "h"
        case day = "d"
        case week = "w"
        case month = "m"
        case year = "y"

        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .hour: return "Hours"
            case .day: return "Days"
            case .week: return "Weeks"
            case .month: return "Months"
            case .year: return "Years"
            }
        }
    }

    public var fromPage: Int?
    public var toPage: Int?
    public var fromDate: Int?
    public var fromDateUnit: TimeUnit?
    public var toDate: Int?
    public var toDateUnit: TimeUnit?

    public init(
        fromPage: Int? = nil,
        toPage: Int? = nil,
        fromDate: Int? = nil,
        fromDateUnit: TimeUnit? = nil,
        toDate: Int? = nil,
        toDateUnit: TimeUnit? = nil
    ) {
        self.fromPage = fromPage
        self.toPage = toPage
        self.fromDate = fromDate
        self.fromDateUnit = fromDateUnit
        self.toDate = toDate
        self.toDateUnit = toDateUnit
    }

    public var isDefault: Bool {
        fromPage == nil && toPage == nil && fromDate == nil && toDate == nil
    }

    public func toQueryString() -> String {
        var tokens: [String] = []
        if let from = fromPage, let to = toPage, from == to {
            tokens.append("pages:\(from)")
        } else {
            if let from = fromPage { tokens.append("pages:>=\(from)") }
            if let to = toPage { tokens.append("pages:<=\(to)") }
        }

        if let from = fromDate, let fUnit = fromDateUnit,
           let to = toDate, let tUnit = toDateUnit,
           from == to && fUnit == tUnit {
            tokens.append("uploaded:\(from)\(fUnit.rawValue)")
        } else {
            if let from = fromDate, let unit = fromDateUnit {
                tokens.append("uploaded:>=\(from)\(unit.rawValue)")
            }
            if let to = toDate, let unit = toDateUnit {
                tokens.append("uploaded:<=\(to)\(unit.rawValue)")
            }
        }
        return tokens.joined(separator: " ")
    }
}
