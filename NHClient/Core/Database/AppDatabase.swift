import Foundation
import GRDB

public struct GalleryRow: Codable, Hashable, Sendable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "Gallery"

    public var idGallery: Int
    public var titleEng: String
    public var titleJp: String
    public var titlePretty: String
    public var favoriteCount: Int
    public var mediaId: Int
    public var pages: String
    public var upload: Int64
    public var maxW: Int
    public var maxH: Int
    public var minW: Int
    public var minH: Int

    enum CodingKeys: String, CodingKey {
        case idGallery
        case titleEng = "title_eng"
        case titleJp = "title_jp"
        case titlePretty = "title_pretty"
        case favoriteCount = "favorite_count"
        case mediaId
        case pages
        case upload
        case maxW
        case maxH
        case minW
        case minH
    }

    public init(gallery: Gallery) {
        self.idGallery = gallery.id
        self.titleEng = gallery.data.titleEnglish
        self.titleJp = gallery.data.titleJapanese
        self.titlePretty = gallery.data.titlePretty
        self.favoriteCount = gallery.data.favoriteCount
        self.mediaId = gallery.data.mediaId
        self.pages = gallery.data.serializePagePaths()
        self.upload = Int64(gallery.data.uploadDate.timeIntervalSince1970 * 1000)
        self.maxW = gallery.maxSize.width
        self.maxH = gallery.maxSize.height
        self.minW = gallery.minSize.width
        self.minH = gallery.minSize.height
    }

    public func toGallery(tags: TagList, host: String = "nhentai.net") -> Gallery {
        let parsed = GalleryData.deserializePagePaths(pages, mediaId: mediaId, host: host)
        let data = GalleryData(
            id: idGallery,
            mediaId: mediaId,
            titleEnglish: titleEng,
            titleJapanese: titleJp,
            titlePretty: titlePretty,
            uploadDate: Date(timeIntervalSince1970: TimeInterval(upload) / 1000.0),
            favoriteCount: favoriteCount,
            pageCount: parsed.pages.count,
            tags: tags,
            cover: parsed.cover,
            thumbnail: parsed.thumbnail,
            pages: parsed.pages
        )
        return Gallery(data: data, related: [], isOnlineFavorite: false)
    }
}

public final class AppDatabase: Sendable {
    public let dbWriter: any DatabaseWriter

    public init(_ dbWriter: any DatabaseWriter) throws {
        self.dbWriter = dbWriter
        try migrator.migrate(dbWriter)
    }

    public static func makeOnDisk() throws -> AppDatabase {
        let appSupport = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let dbURL = appSupport.appendingPathComponent("Entries.db")
        var config = Configuration()
        config.foreignKeysEnabled = true
        let pool = try DatabasePool(path: dbURL.path, configuration: config)
        return try AppDatabase(pool)
    }

    public static func makeInMemory() throws -> AppDatabase {
        var config = Configuration()
        config.foreignKeysEnabled = true
        let queue = try DatabaseQueue(configuration: config)
        return try AppDatabase(queue)
    }

    private var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1_nclientv3_schema") { db in
            try db.execute(sql: """
                CREATE TABLE IF NOT EXISTS Gallery (
                    idGallery INTEGER NOT NULL PRIMARY KEY,
                    title_eng TEXT NOT NULL,
                    title_jp TEXT NOT NULL,
                    title_pretty TEXT NOT NULL,
                    favorite_count INTEGER NOT NULL,
                    mediaId INTEGER NOT NULL,
                    pages TEXT NOT NULL,
                    upload INTEGER NOT NULL,
                    maxW INTEGER NOT NULL,
                    maxH INTEGER NOT NULL,
                    minW INTEGER NOT NULL,
                    minH INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS Tags (
                    idTag INTEGER NOT NULL PRIMARY KEY,
                    name TEXT NOT NULL,
                    type INTEGER NOT NULL,
                    count INTEGER NOT NULL,
                    status INTEGER NOT NULL,
                    online INTEGER NOT NULL DEFAULT 0
                );
                CREATE TABLE IF NOT EXISTS GalleryTags (
                    id_gallery INTEGER NOT NULL,
                    id_tag INTEGER NOT NULL,
                    PRIMARY KEY (id_gallery, id_tag),
                    FOREIGN KEY (id_gallery) REFERENCES Gallery(idGallery) ON UPDATE CASCADE ON DELETE CASCADE,
                    FOREIGN KEY (id_tag) REFERENCES Tags(idTag) ON UPDATE CASCADE ON DELETE RESTRICT
                );
                CREATE TABLE IF NOT EXISTS Bookmark (
                    url TEXT NOT NULL UNIQUE,
                    page INTEGER NOT NULL,
                    type INTEGER NOT NULL,
                    tagId INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS Downloads (
                    id_gallery INTEGER NOT NULL PRIMARY KEY,
                    range_start INTEGER NOT NULL,
                    range_end INTEGER NOT NULL,
                    FOREIGN KEY (id_gallery) REFERENCES Gallery(idGallery) ON UPDATE CASCADE ON DELETE CASCADE
                );
                CREATE TABLE IF NOT EXISTS History (
                    id INTEGER NOT NULL PRIMARY KEY,
                    mediaId INTEGER NOT NULL,
                    title TEXT NOT NULL,
                    thumbType TEXT NOT NULL,
                    time INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS Favorite (
                    id_gallery INTEGER NOT NULL PRIMARY KEY,
                    time INTEGER NOT NULL,
                    FOREIGN KEY (id_gallery) REFERENCES Gallery(idGallery) ON UPDATE CASCADE ON DELETE CASCADE
                );
                CREATE TABLE IF NOT EXISTS Resume (
                    id_gallery INTEGER NOT NULL PRIMARY KEY,
                    page INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS Status (
                    name TEXT NOT NULL PRIMARY KEY,
                    color INTEGER NOT NULL
                );
                CREATE TABLE IF NOT EXISTS StatusManga (
                    gallery INTEGER NOT NULL PRIMARY KEY,
                    name TEXT NOT NULL,
                    time INTEGER NOT NULL,
                    FOREIGN KEY (gallery) REFERENCES Gallery(idGallery) ON UPDATE CASCADE ON DELETE CASCADE,
                    FOREIGN KEY (name) REFERENCES Status(name) ON UPDATE CASCADE ON DELETE CASCADE
                );
                CREATE INDEX IF NOT EXISTS idx_tags_type_count ON Tags(type, count DESC);
                CREATE INDEX IF NOT EXISTS idx_tags_name ON Tags(name);
                CREATE INDEX IF NOT EXISTS idx_tags_status ON Tags(status);
                """)

            let defaultTags: [Tag] = [
                Tag(id: SpecialTagIds.languageEnglish, name: "english", type: .language),
                Tag(id: SpecialTagIds.languageJapanese, name: "japanese", type: .language),
                Tag(id: SpecialTagIds.languageChinese, name: "chinese", type: .language),
                Tag(id: 33172, name: "doujinshi", type: .category),
                Tag(id: 33173, name: "manga", type: .category),
                Tag(id: 97152, name: "misc", type: .category),
                Tag(id: 34125, name: "western", type: .category),
                Tag(id: 34065, name: "non-h", type: .category),
                Tag(id: 36320, name: "artistcg", type: .category)
            ]
            for tag in defaultTags {
                try db.execute(
                    sql: "INSERT OR IGNORE INTO Tags (idTag, name, type, count, status, online) VALUES (?, ?, ?, ?, ?, ?)",
                    arguments: [tag.id, tag.name, tag.type.rawValue, tag.count, tag.status.rawValue, 0]
                )
            }

            let defaultStatuses: [(String, Int)] = [
                ("Reading", 0xFF0A84FF),
                ("Completed", 0xFF30D158),
                ("On Hold", 0xFFFFD60A),
                ("Dropped", 0xFFFF453A),
                ("Plan to Read", 0xFF8E8E93),
                (ReadingStatus.defaultName, 0xFF000000)
            ]
            for (name, color) in defaultStatuses {
                try db.execute(
                    sql: "INSERT OR IGNORE INTO Status (name, color) VALUES (?, ?)",
                    arguments: [name, color]
                )
            }
        }
        return migrator
    }

    // MARK: - Galleries

    public func upsertGallery(_ gallery: Gallery) async throws {
        try await dbWriter.write { db in
            try Self.upsertGallerySync(gallery, in: db)
        }
    }

    nonisolated static func upsertGallerySync(_ gallery: Gallery, in db: Database) throws {
        let row = GalleryRow(gallery: gallery)
        try row.save(db)
        for tag in gallery.data.tags.tags {
            try db.execute(
                sql: """
                    INSERT INTO Tags (idTag, name, type, count, status, online)
                    VALUES (?, ?, ?, ?, ?, ?)
                    ON CONFLICT(idTag) DO UPDATE SET
                        name = excluded.name,
                        type = excluded.type,
                        count = MAX(Tags.count, excluded.count)
                    """,
                arguments: [tag.id, tag.name, tag.type.rawValue, tag.count, tag.status.rawValue, tag.isOnlineBlacklisted ? 1 : 0]
            )
            try db.execute(
                sql: "INSERT OR IGNORE INTO GalleryTags (id_gallery, id_tag) VALUES (?, ?)",
                arguments: [gallery.id, tag.id]
            )
        }
    }

    public func fetchGallery(id: Int, host: String = "nhentai.net") async throws -> Gallery? {
        try await dbWriter.read { db in
            guard let row = try GalleryRow.fetchOne(db, key: id) else { return nil }
            let tags = try Tag.fetchAll(
                db,
                sql: """
                    SELECT Tags.* FROM Tags
                    INNER JOIN GalleryTags ON Tags.idTag = GalleryTags.id_tag
                    WHERE GalleryTags.id_gallery = ?
                    ORDER BY Tags.count DESC
                    """,
                arguments: [id]
            )
            return row.toGallery(tags: TagList(tags), host: host)
        }
    }

    // MARK: - Tags

    public func upsertTags(_ tags: [Tag]) async throws {
        try await dbWriter.write { db in
            for tag in tags {
                try db.execute(
                    sql: """
                        INSERT INTO Tags (idTag, name, type, count, status, online)
                        VALUES (?, ?, ?, ?, ?, ?)
                        ON CONFLICT(idTag) DO UPDATE SET
                            name = excluded.name,
                            type = excluded.type,
                            count = MAX(Tags.count, excluded.count)
                        """,
                    arguments: [tag.id, tag.name, tag.type.rawValue, tag.count, tag.status.rawValue, tag.isOnlineBlacklisted ? 1 : 0]
                )
            }
        }
    }

    public func bulkUpsertScrapedTags(_ tags: [Tag]) async throws {
        try await dbWriter.write { db in
            for tag in tags {
                try db.execute(
                    sql: """
                        INSERT INTO Tags (idTag, name, type, count, status, online)
                        VALUES (?, ?, ?, ?, 0, 0)
                        ON CONFLICT(idTag) DO UPDATE SET
                            name = excluded.name,
                            type = excluded.type,
                            count = excluded.count
                        """,
                    arguments: [tag.id, tag.name, tag.type.rawValue, tag.count]
                )
            }
        }
    }

    public func updateTagStatus(tagId: Int, status: TagStatus) async throws {
        try await dbWriter.write { db in
            try db.execute(
                sql: "UPDATE Tags SET status = ? WHERE idTag = ?",
                arguments: [status.rawValue, tagId]
            )
        }
    }

    public func resetTagStatuses(for type: TagType? = nil) async throws {
        try await dbWriter.write { db in
            if let type {
                try db.execute(
                    sql: "UPDATE Tags SET status = 0 WHERE type = ?",
                    arguments: [type.rawValue]
                )
            } else {
                try db.execute(sql: "UPDATE Tags SET status = 0")
            }
        }
    }

    public func fetchTags(byIds ids: [Int]) async throws -> [Tag] {
        guard !ids.isEmpty else { return [] }
        return try await dbWriter.read { db in
            let placeholders = ids.map { _ in "?" }.joined(separator: ",")
            return try Tag.fetchAll(
                db,
                sql: "SELECT * FROM Tags WHERE idTag IN (\(placeholders)) ORDER BY count DESC",
                arguments: StatementArguments(ids)
            )
        }
    }

    public func fetchTags(status: TagStatus) async throws -> [Tag] {
        try await dbWriter.read { db in
            try Tag.fetchAll(
                db,
                sql: "SELECT * FROM Tags WHERE status = ? ORDER BY count DESC",
                arguments: [status.rawValue]
            )
        }
    }

    public func fetchAllFilteredTags() async throws -> [Tag] {
        try await dbWriter.read { db in
            try Tag.fetchAll(
                db,
                sql: "SELECT * FROM Tags WHERE status != 0 ORDER BY count DESC"
            )
        }
    }

    public func fetchOnlineBlacklistedTags() async throws -> [Tag] {
        try await dbWriter.read { db in
            try Tag.fetchAll(
                db,
                sql: "SELECT * FROM Tags WHERE online = 1 ORDER BY count DESC"
            )
        }
    }

    public func fetchTags(
        type: TagType?,
        query: String = "",
        minCount: Int = 0,
        sortByName: Bool = false,
        onlyFiltered: Bool = false,
        limit: Int = 500
    ) async throws -> [Tag] {
        try await dbWriter.read { db in
            var clauses: [String] = []
            var args: [any DatabaseValueConvertible] = []
            if let type {
                clauses.append("type = ?")
                args.append(type.rawValue)
            }
            if onlyFiltered {
                clauses.append("status != 0")
            } else if minCount > 0 && query.isEmpty {
                clauses.append("(count >= ? OR status != 0)")
                args.append(minCount)
            }
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                clauses.append("name LIKE ?")
                args.append("%\(trimmed)%")
            }
            let whereClause = clauses.isEmpty ? "" : "WHERE " + clauses.joined(separator: " AND ")
            let orderClause = sortByName ? "ORDER BY name ASC" : "ORDER BY count DESC, name ASC"
            args.append(limit)
            return try Tag.fetchAll(
                db,
                sql: "SELECT * FROM Tags \(whereClause) \(orderClause) LIMIT ?",
                arguments: StatementArguments(args)
            )
        }
    }

    public func fetchTopTags(type: TagType, limit: Int) async throws -> [Tag] {
        try await dbWriter.read { db in
            try Tag.fetchAll(
                db,
                sql: "SELECT * FROM Tags WHERE type = ? ORDER BY count DESC LIMIT ?",
                arguments: [type.rawValue, limit]
            )
        }
    }

    public func findTag(name: String, type: TagType? = nil) async throws -> Tag? {
        try await dbWriter.read { db in
            if let type {
                return try Tag.fetchOne(
                    db,
                    sql: "SELECT * FROM Tags WHERE LOWER(name) = LOWER(?) AND type = ? LIMIT 1",
                    arguments: [name, type.rawValue]
                )
            }
            return try Tag.fetchOne(
                db,
                sql: "SELECT * FROM Tags WHERE LOWER(name) = LOWER(?) LIMIT 1",
                arguments: [name]
            )
        }
    }

    // MARK: - Favorites

    public func isLocalFavorite(galleryId: Int) async throws -> Bool {
        try await dbWriter.read { db in
            try Bool.fetchOne(
                db,
                sql: "SELECT EXISTS(SELECT 1 FROM Favorite WHERE id_gallery = ?)",
                arguments: [galleryId]
            ) ?? false
        }
    }

    public func addLocalFavorite(_ gallery: Gallery) async throws {
        try await dbWriter.write { db in
            try Self.upsertGallerySync(gallery, in: db)
            let record = FavoriteRecord(idGallery: gallery.id)
            try record.save(db)
        }
    }

    public func removeLocalFavorite(galleryId: Int) async throws {
        try await dbWriter.write { db in
            try db.execute(sql: "DELETE FROM Favorite WHERE id_gallery = ?", arguments: [galleryId])
        }
    }

    public func fetchLocalFavorites(
        query: String = "",
        sortByTitle: Bool = false,
        page: Int? = nil,
        perPage: Int = 24,
        host: String = "nhentai.net"
    ) async throws -> (galleries: [Gallery], totalCount: Int) {
        try await dbWriter.read { db in
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            var whereClause = ""
            var countArgs: [any DatabaseValueConvertible] = []
            if !trimmed.isEmpty {
                whereClause = "WHERE g.title_eng LIKE ? OR g.title_jp LIKE ? OR g.title_pretty LIKE ?"
                let like = "%\(trimmed)%"
                countArgs = [like, like, like]
            }

            let totalCount = try Int.fetchOne(
                db,
                sql: """
                    SELECT COUNT(*) FROM Favorite f
                    INNER JOIN Gallery g ON g.idGallery = f.id_gallery
                    \(whereClause)
                    """,
                arguments: StatementArguments(countArgs)
            ) ?? 0

            let order = sortByTitle ? "ORDER BY g.title_pretty ASC" : "ORDER BY f.time DESC"
            var queryArgs = countArgs
            var limitClause = ""
            if let page {
                let offset = max(0, (page - 1) * perPage)
                limitClause = "LIMIT ? OFFSET ?"
                queryArgs.append(perPage)
                queryArgs.append(offset)
            }

            let rows = try GalleryRow.fetchAll(
                db,
                sql: """
                    SELECT g.* FROM Favorite f
                    INNER JOIN Gallery g ON g.idGallery = f.id_gallery
                    \(whereClause)
                    \(order)
                    \(limitClause)
                    """,
                arguments: StatementArguments(queryArgs)
            )

            let galleries = try rows.map { row -> Gallery in
                let tags = try Tag.fetchAll(
                    db,
                    sql: """
                        SELECT Tags.* FROM Tags
                        INNER JOIN GalleryTags ON Tags.idTag = GalleryTags.id_tag
                        WHERE GalleryTags.id_gallery = ?
                        """,
                    arguments: [row.idGallery]
                )
                return row.toGallery(tags: TagList(tags), host: host)
            }
            return (galleries, totalCount)
        }
    }

    // MARK: - History

    public func addHistory(gallery: SimpleGallery, maxSize: Int) async throws {
        guard gallery.id > 0, maxSize > 0 else { return }
        try await dbWriter.write { db in
            let entry = HistoryEntry(
                id: gallery.id,
                mediaId: gallery.mediaId,
                title: gallery.title,
                thumbType: gallery.thumbnailURL?.absoluteString ?? "jpg"
            )
            try entry.save(db)
            try db.execute(
                sql: """
                    DELETE FROM History WHERE id NOT IN (
                        SELECT id FROM History ORDER BY time DESC LIMIT ?
                    )
                    """,
                arguments: [maxSize]
            )
        }
    }

    public func fetchHistory() async throws -> [HistoryEntry] {
        try await dbWriter.read { db in
            try HistoryEntry.fetchAll(db, sql: "SELECT * FROM History ORDER BY time DESC")
        }
    }

    public func clearHistory() async throws {
        try await dbWriter.write { db in
            try db.execute(sql: "DELETE FROM History")
        }
    }

    // MARK: - Bookmarks

    public func addBookmark(_ bookmark: Bookmark) async throws {
        try await dbWriter.write { db in
            try db.execute(
                sql: "INSERT OR REPLACE INTO Bookmark (url, page, type, tagId) VALUES (?, ?, ?, ?)",
                arguments: [bookmark.url, bookmark.page, bookmark.type.rawValue, bookmark.tagId]
            )
        }
    }

    public func fetchBookmarks() async throws -> [Bookmark] {
        try await dbWriter.read { db in
            try Bookmark.fetchAll(db, sql: "SELECT * FROM Bookmark")
        }
    }

    public func deleteBookmark(url: String) async throws {
        try await dbWriter.write { db in
            try db.execute(sql: "DELETE FROM Bookmark WHERE url = ?", arguments: [url])
        }
    }

    // MARK: - Resume

    public func saveResume(galleryId: Int, page: Int) async throws {
        guard galleryId > 0, page > 0 else { return }
        try await dbWriter.write { db in
            try ResumePosition(idGallery: galleryId, page: page).save(db)
        }
    }

    public func fetchResumePage(galleryId: Int) async throws -> Int? {
        try await dbWriter.read { db in
            try Int.fetchOne(db, sql: "SELECT page FROM Resume WHERE id_gallery = ?", arguments: [galleryId])
        }
    }

    // MARK: - Statuses & StatusManga

    public func fetchStatuses(includeDefault: Bool = false) async throws -> [ReadingStatus] {
        try await dbWriter.read { db in
            if includeDefault {
                return try ReadingStatus.fetchAll(db, sql: "SELECT * FROM Status ORDER BY name ASC")
            }
            return try ReadingStatus.fetchAll(
                db,
                sql: "SELECT * FROM Status WHERE name != ? ORDER BY name ASC",
                arguments: [ReadingStatus.defaultName]
            )
        }
    }

    public func upsertStatus(_ status: ReadingStatus, oldName: String? = nil) async throws {
        try await dbWriter.write { db in
            if let oldName, oldName != status.name {
                try db.execute(
                    sql: "UPDATE Status SET name = ?, color = ? WHERE name = ?",
                    arguments: [status.name, status.color, oldName]
                )
            } else {
                try status.save(db)
            }
        }
    }

    public func deleteStatus(name: String) async throws {
        guard name != ReadingStatus.defaultName else { return }
        try await dbWriter.write { db in
            try db.execute(sql: "DELETE FROM Status WHERE name = ?", arguments: [name])
        }
    }

    public func assignStatus(gallery: Gallery, statusName: String) async throws {
        try await dbWriter.write { db in
            try Self.upsertGallerySync(gallery, in: db)
            try StatusMangaRecord(gallery: gallery.id, name: statusName).save(db)
        }
    }

    public func removeStatusAssignment(galleryId: Int) async throws {
        try await dbWriter.write { db in
            try db.execute(sql: "DELETE FROM StatusManga WHERE gallery = ?", arguments: [galleryId])
        }
    }

    public func fetchStatusForGallery(galleryId: Int) async throws -> ReadingStatus? {
        try await dbWriter.read { db in
            try ReadingStatus.fetchOne(
                db,
                sql: """
                    SELECT s.* FROM Status s
                    INNER JOIN StatusManga sm ON sm.name = s.name
                    WHERE sm.gallery = ?
                    """,
                arguments: [galleryId]
            )
        }
    }

    public func fetchStatusColorMap() async throws -> [Int: ReadingStatus] {
        try await dbWriter.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT sm.gallery AS galleryId, s.name, s.color
                    FROM StatusManga sm
                    INNER JOIN Status s ON s.name = sm.name
                    """
            )
            var map: [Int: ReadingStatus] = [:]
            for row in rows {
                let id: Int = row["galleryId"]
                let name: String = row["name"]
                let color: Int = row["color"]
                map[id] = ReadingStatus(name: name, color: color)
            }
            return map
        }
    }

    public func fetchGalleries(
        forStatus statusName: String,
        query: String = "",
        sortByTitle: Bool = false,
        host: String = "nhentai.net"
    ) async throws -> [Gallery] {
        try await dbWriter.read { db in
            var sql = """
                SELECT g.* FROM StatusManga sm
                INNER JOIN Gallery g ON g.idGallery = sm.gallery
                WHERE sm.name = ?
                """
            var args: [any DatabaseValueConvertible] = [statusName]
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                sql += " AND (g.title_eng LIKE ? OR g.title_jp LIKE ? OR g.title_pretty LIKE ?)"
                let like = "%\(trimmed)%"
                args.append(contentsOf: [like, like, like])
            }
            sql += sortByTitle ? " ORDER BY g.title_pretty ASC" : " ORDER BY sm.time DESC"
            let rows = try GalleryRow.fetchAll(db, sql: sql, arguments: StatementArguments(args))
            return try rows.map { row in
                let tags = try Tag.fetchAll(
                    db,
                    sql: """
                        SELECT Tags.* FROM Tags
                        INNER JOIN GalleryTags ON Tags.idTag = GalleryTags.id_tag
                        WHERE GalleryTags.id_gallery = ?
                        """,
                    arguments: [row.idGallery]
                )
                return row.toGallery(tags: TagList(tags), host: host)
            }
        }
    }

    // MARK: - Downloads table

    public func upsertDownloadRecord(_ record: DownloadRecord, gallery: Gallery) async throws {
        try await dbWriter.write { db in
            try Self.upsertGallerySync(gallery, in: db)
            try record.save(db)
        }
    }

    public func removeDownloadRecord(galleryId: Int) async throws {
        try await dbWriter.write { db in
            try db.execute(sql: "DELETE FROM Downloads WHERE id_gallery = ?", arguments: [galleryId])
        }
    }

    public func fetchPendingDownloadRecords() async throws -> [DownloadRecord] {
        try await dbWriter.read { db in
            try DownloadRecord.fetchAll(db, sql: "SELECT * FROM Downloads")
        }
    }
}
