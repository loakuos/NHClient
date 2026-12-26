import Foundation

public enum Language: Int, Codable, CaseIterable, Sendable, Identifiable {
    case english = 0
    case chinese = 1
    case japanese = 2
    case unknown = 3
    case all = 4

    public var id: Int { rawValue }

    public static var filterOptions: [Language] {
        [.all, .english, .japanese, .chinese]
    }

    public var displayName: String {
        switch self {
        case .english: return "English"
        case .chinese: return "Chinese"
        case .japanese: return "Japanese"
        case .unknown: return "Unknown"
        case .all: return "All Languages"
        }
    }

    public var flagEmoji: String {
        switch self {
        case .english: return "🇬🇧"
        case .chinese: return "🇨🇳"
        case .japanese: return "🇯🇵"
        case .unknown: return "🏳️"
        case .all: return "🌐"
        }
    }

    public var tagId: Int? {
        switch self {
        case .english: return SpecialTagIds.languageEnglish
        case .japanese: return SpecialTagIds.languageJapanese
        case .chinese: return SpecialTagIds.languageChinese
        case .unknown, .all: return nil
        }
    }
}

public enum SpecialTagIds {
    public static let invalidId = -1
    public static let languageEnglish = 12227
    public static let languageJapanese = 6346
    public static let languageChinese = 29963
    public static let tagTranslated = 17249
}

public enum SortType: Int, Codable, CaseIterable, Sendable, Identifiable {
    case recentAllTime = 0
    case popularAllTime = 1
    case popularWeekly = 2
    case popularDaily = 3
    case popularMonthly = 4

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .recentAllTime: return "Recent"
        case .popularAllTime: return "Popular (All Time)"
        case .popularMonthly: return "Popular (Month)"
        case .popularWeekly: return "Popular (Week)"
        case .popularDaily: return "Popular (Today)"
        }
    }

    public var apiParameter: String? {
        switch self {
        case .recentAllTime: return nil
        case .popularAllTime: return "popular"
        case .popularWeekly: return "popular-week"
        case .popularDaily: return "popular-today"
        case .popularMonthly: return "popular-month"
        }
    }

    public static func from(apiParameter: String?) -> SortType {
        guard let param = apiParameter else { return .recentAllTime }
        for type in SortType.allCases {
            if let value = type.apiParameter, param.contains(value) {
                return type
            }
        }
        return .recentAllTime
    }
}

public enum TagType: Int, Codable, CaseIterable, Sendable, Identifiable {
    case unknown = 0
    case parody = 1
    case character = 2
    case tag = 3
    case artist = 4
    case group = 5
    case language = 6
    case category = 7

    public var id: Int { rawValue }

    public var singularName: String {
        switch self {
        case .unknown: return "unknown"
        case .parody: return "parody"
        case .character: return "character"
        case .tag: return "tag"
        case .artist: return "artist"
        case .group: return "group"
        case .language: return "language"
        case .category: return "category"
        }
    }

    public var displayName: String {
        switch self {
        case .unknown: return "Unknown"
        case .parody: return "Parodies"
        case .character: return "Characters"
        case .tag: return "Tags"
        case .artist: return "Artists"
        case .group: return "Groups"
        case .language: return "Languages"
        case .category: return "Categories"
        }
    }

    public static func from(name: String) -> TagType {
        switch name.lowercased() {
        case "parody", "parodies": return .parody
        case "character", "characters": return .character
        case "tag", "tags": return .tag
        case "artist", "artists": return .artist
        case "group", "groups": return .group
        case "language", "languages": return .language
        case "category", "categories": return .category
        default: return .unknown
        }
    }
}

public enum TagStatus: Int, Codable, CaseIterable, Sendable {
    case `default` = 0
    case accepted = 1
    case avoided = 2

    public func next(allowAvoided: Bool = true) -> TagStatus {
        switch self {
        case .default: return .accepted
        case .accepted: return allowAvoided ? .avoided : .default
        case .avoided: return .default
        }
    }
}

public enum TitleType: String, Codable, CaseIterable, Sendable, Identifiable {
    case pretty
    case english
    case japanese

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pretty: return "Pretty"
        case .english: return "English"
        case .japanese: return "Japanese"
        }
    }
}

public enum ApiRequestType: Int, Codable, Sendable {
    case byAll = 0
    case bySingle = 1
    case bySearch = 2
    case byTag = 3
    case random = 4
    case favorite = 5
    case randomFavorite = 6

    public var isSingle: Bool {
        self == .bySingle || self == .random || self == .randomFavorite
    }
}

public enum DataUsageType: Int, Codable, CaseIterable, Sendable, Identifiable {
    case none = 0
    case thumbnail = 1
    case full = 2

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "No Images"
        case .thumbnail: return "Thumbnails Only"
        case .full: return "Full Quality"
        }
    }
}

public enum AppTheme: String, Codable, CaseIterable, Sendable, Identifiable {
    case system
    case light
    case dark
    case oledBlack

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        case .oledBlack: return "OLED Black"
        }
    }
}

public enum ReaderScrollMode: Int, Codable, CaseIterable, Sendable, Identifiable {
    case horizontal = 0
    case vertical = 1

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .horizontal: return "Horizontal Pager"
        case .vertical: return "Vertical Scroll"
        }
    }
}

public struct LocalSortType: Codable, Hashable, Sendable {
    public enum Field: Int, Codable, CaseIterable, Sendable, Identifiable {
        case title = 0
        case date = 1
        case pageCount = 2

        public var id: Int { rawValue }

        public var displayName: String {
            switch self {
            case .title: return "Title"
            case .date: return "Date"
            case .pageCount: return "Page Count"
            }
        }
    }

    public var field: Field
    public var descending: Bool

    public init(field: Field = .date, descending: Bool = true) {
        self.field = field
        self.descending = descending
    }
}
