import Foundation
import GRDB
import SwiftUI
import UIKit

public struct CommentUser: Codable, Hashable, Sendable {
    public var id: Int
    public var username: String
    public var avatarURL: URL?

    public init(id: Int, username: String, avatarURL: URL? = nil) {
        self.id = id
        self.username = username
        self.avatarURL = avatarURL
    }
}

public struct Comment: Codable, Hashable, Identifiable, Sendable {
    public var id: Int
    public var poster: CommentUser
    public var postDate: Date
    public var body: String

    public init(id: Int, poster: CommentUser, postDate: Date, body: String) {
        self.id = id
        self.poster = poster
        self.postDate = postDate
        self.body = body
    }
}

public struct Bookmark: Codable, Hashable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "Bookmark"

    public var id: String { url }
    public var url: String
    public var page: Int
    public var type: ApiRequestType
    public var tagId: Int

    public init(url: String, page: Int, type: ApiRequestType, tagId: Int = SpecialTagIds.invalidId) {
        self.url = url
        self.page = page
        self.type = type
        self.tagId = tagId
    }

    public var displayTitle: String {
        if let components = URLComponents(string: url),
           let q = components.queryItems?.first(where: { $0.name == "query" || $0.name == "q" })?.value,
           !q.isEmpty {
            return q.replacingOccurrences(of: "+", with: " ")
        }
        return url
    }
}

public struct HistoryEntry: Codable, Hashable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "History"

    public var id: Int
    public var mediaId: Int
    public var title: String
    public var thumbType: String
    public var time: Int64

    public init(id: Int, mediaId: Int, title: String, thumbType: String, time: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        self.id = id
        self.mediaId = mediaId
        self.title = title
        self.thumbType = thumbType
        self.time = time
    }

    public var thumbnailURL: URL? {
        if thumbType.hasPrefix("http://") || thumbType.hasPrefix("https://") {
            return URL(string: thumbType)
        }
        let ext: String
        switch thumbType {
        case "0", "jpg", "j": ext = "jpg"
        case "1", "png", "p": ext = "png"
        case "2", "gif", "g": ext = "gif"
        case "3", "webp", "w": ext = "webp"
        default: ext = "jpg"
        }
        return URL(string: "https://t1.nhentai.net/galleries/\(mediaId)/thumb.\(ext)")
    }

    public func toSimpleGallery() -> SimpleGallery {
        SimpleGallery(
            id: id,
            mediaId: mediaId,
            title: title,
            thumbnailURL: thumbnailURL
        )
    }
}

public struct ReadingStatus: Codable, Hashable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "Status"
    public static let defaultName = "Default"

    public var id: String { name }
    public var name: String
    public var color: Int

    public init(name: String, color: Int) {
        self.name = name
        self.color = color
    }

    public var swiftUIColor: Color {
        let r = Double((color >> 16) & 0xFF) / 255.0
        let g = Double((color >> 8) & 0xFF) / 255.0
        let b = Double(color & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }

    public static func argbInt(from color: Color) -> Int {
        let uiColor = UIColor(color)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        let ir = Int(round(r * 255)) & 0xFF
        let ig = Int(round(g * 255)) & 0xFF
        let ib = Int(round(b * 255)) & 0xFF
        return (0xFF << 24) | (ir << 16) | (ig << 8) | ib
    }
}

public struct StatusMangaRecord: Codable, Hashable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "StatusManga"

    public var gallery: Int
    public var name: String
    public var time: Int64

    public init(gallery: Int, name: String, time: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        self.gallery = gallery
        self.name = name
        self.time = time
    }
}

public struct ResumePosition: Codable, Hashable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "Resume"

    public var idGallery: Int
    public var page: Int

    enum CodingKeys: String, CodingKey {
        case idGallery = "id_gallery"
        case page
    }

    public init(idGallery: Int, page: Int) {
        self.idGallery = idGallery
        self.page = page
    }
}

public struct DownloadRecord: Codable, Hashable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "Downloads"

    public var id: Int { idGallery }
    public var idGallery: Int
    public var rangeStart: Int
    public var rangeEnd: Int

    enum CodingKeys: String, CodingKey {
        case idGallery = "id_gallery"
        case rangeStart = "range_start"
        case rangeEnd = "range_end"
    }

    public init(idGallery: Int, rangeStart: Int = -1, rangeEnd: Int = -1) {
        self.idGallery = idGallery
        self.rangeStart = rangeStart
        self.rangeEnd = rangeEnd
    }
}

public struct FavoriteRecord: Codable, Hashable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "Favorite"

    public var idGallery: Int
    public var time: Int64

    enum CodingKeys: String, CodingKey {
        case idGallery = "id_gallery"
        case time
    }

    public init(idGallery: Int, time: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        self.idGallery = idGallery
        self.time = time
    }
}
