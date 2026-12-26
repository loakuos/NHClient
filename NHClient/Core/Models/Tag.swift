import Foundation
import GRDB

public struct Tag: Codable, Hashable, Identifiable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "Tags"

    public var id: Int
    public var name: String
    public var type: TagType
    public var count: Int
    public var status: TagStatus
    public var isOnlineBlacklisted: Bool

    public init(
        id: Int,
        name: String,
        type: TagType,
        count: Int = 0,
        status: TagStatus = .default,
        isOnlineBlacklisted: Bool = false
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.count = count
        self.status = status
        self.isOnlineBlacklisted = isOnlineBlacklisted
    }

    enum CodingKeys: String, CodingKey {
        case id = "idTag"
        case name
        case type
        case count
        case status
        case isOnlineBlacklisted = "online"
    }

    public func toQueryTag(overrideStatus: TagStatus? = nil) -> String {
        let effective = overrideStatus ?? status
        let prefix = effective == .avoided ? "-" : ""
        let quotedName = name.contains(" ") ? "\"\(name)\"" : name
        return "\(prefix)\(type.singularName):\(quotedName)"
    }
}

public struct TagList: Codable, Hashable, Sendable {
    public var tags: [Tag]

    public init(_ tags: [Tag] = []) {
        self.tags = tags
    }

    public func tags(for type: TagType) -> [Tag] {
        tags.filter { $0.type == type }.sorted { $0.count > $1.count }
    }

    public var allTagSet: Set<Tag> { Set(tags) }

    public var detectedLanguage: Language {
        for tag in tags where tag.type == .language {
            switch tag.id {
            case SpecialTagIds.languageJapanese: return .japanese
            case SpecialTagIds.languageEnglish: return .english
            case SpecialTagIds.languageChinese: return .chinese
            default: continue
            }
        }
        return .unknown
    }

    public func matchesExactFilter(_ requiredTags: Set<Tag>) -> Bool {
        let ownIds = Set(tags.map(\.id))
        let ownNames = Set(tags.map { "\($0.type.rawValue):\($0.name.lowercased())" })
        for tag in requiredTags {
            let hasTag = ownIds.contains(tag.id) || ownNames.contains("\(tag.type.rawValue):\(tag.name.lowercased())")
            if tag.status == .accepted && !hasTag { return false }
            if tag.status == .avoided && hasTag { return false }
        }
        return true
    }

    public func containsAny(avoidedIds: Set<Int>, avoidedNames: Set<String>) -> Bool {
        for tag in tags {
            if avoidedIds.contains(tag.id) || avoidedNames.contains(tag.name.lowercased()) {
                return true
            }
        }
        return false
    }
}
