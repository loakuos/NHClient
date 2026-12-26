import XCTest
@testable import NHClient

final class NHClientTests: XCTestCase {

    // MARK: - QueryBuilder & Ranges

    func testRangesQueryFormatting() {
        let single = Ranges(fromPage: 20, toPage: 20, fromDate: 7, fromDateUnit: .day, toDate: 7, toDateUnit: .day)
        XCTAssertEqual(single.toQueryString(), "pages:20 uploaded:7d")

        let bounded = Ranges(fromPage: 10, toPage: 50, fromDate: 1, fromDateUnit: .week, toDate: 2, toDateUnit: .month)
        XCTAssertEqual(bounded.toQueryString(), "pages:>=10 pages:<=50 uploaded:>=1w uploaded:<=2m")
        XCTAssertTrue(Ranges().isDefault)
    }

    func testQueryBuilderMainAndPopularFallback() {
        let recent = QueryBuilder.buildURL(for: FeedQuery(mode: .main, page: 2, sort: .recentAllTime, language: .all))
        XCTAssertEqual(recent.requestType, .byAll)
        XCTAssertTrue(recent.url.absoluteString.contains("/api/v2/galleries?page=2"))

        let popular = QueryBuilder.buildURL(for: FeedQuery(mode: .main, page: 1, sort: .popularWeekly, language: .all))
        XCTAssertEqual(popular.requestType, .bySearch)
        XCTAssertTrue(popular.url.absoluteString.contains("-nclientv3"))
        XCTAssertTrue(popular.url.absoluteString.contains("sort=popular-week"))
    }

    func testQueryBuilderTagsAndDeepLinks() {
        let avoided = Tag(id: 99, name: "full color", type: .tag, status: .avoided)
        XCTAssertEqual(avoided.toQueryTag(), "-tag:\"full color\"")

        let accepted = Tag(id: 100, name: "manga", type: .category, status: .accepted)
        XCTAssertEqual(accepted.toQueryTag(), "category:manga")

        let deepGallery = QueryBuilder.parseDeepLink(URL(string: "nhclient://g/177013/5")!, hasValidApiKey: false)
        XCTAssertEqual(deepGallery, .gallery(id: 177013, page: 5))

        let deepRandom = QueryBuilder.parseDeepLink(URL(string: "https://nhentai.net/random/")!, hasValidApiKey: false)
        XCTAssertEqual(deepRandom, .random)
    }

    // MARK: - Page Path Serialization (NClientV3 SQLite Format)

    func testGalleryDataPagePathRoundTrip() {
        let cover = Page(index: 0, kind: .cover, imageURL: URL(string: "https://t1.nhentai.net/galleries/999/cover.jpg")!)
        let thumb = Page(index: 0, kind: .thumbnail, imageURL: URL(string: "https://t1.nhentai.net/galleries/999/thumb.webp")!)
        let p1 = Page(index: 0, kind: .page, imageURL: URL(string: "https://i1.nhentai.net/galleries/999/1.jpg")!)
        let p2 = Page(index: 1, kind: .page, imageURL: URL(string: "https://i1.nhentai.net/galleries/999/2.webp")!)

        let data = GalleryData(id: 12345, mediaId: 999, cover: cover, thumbnail: thumb, pages: [p1, p2])
        let serialized = data.serializePagePaths()
        XCTAssertEqual(serialized, "2;/cover.jpg;/thumb.webp;/1.jpg;/2.webp;")

        let restored = GalleryData.deserializePagePaths(serialized, mediaId: 999)
        XCTAssertEqual(restored.pages.count, 2)
        XCTAssertEqual(restored.cover?.imageURL.absoluteString, "https://t1.nhentai.net/galleries/999/cover.jpg")
        XCTAssertEqual(restored.pages[1].imageURL.absoluteString, "https://i1.nhentai.net/galleries/999/2.webp")
    }

    // MARK: - GRDB 10-Table Database & BackupService Interop

    func testDatabaseFavoritesStatusesAndBackupRoundTrip() async throws {
        let db = try AppDatabase.makeInMemory()

        let seededStatuses = try await db.fetchStatuses()
        XCTAssertEqual(seededStatuses.count, 5)

        let englishTag = Tag(id: SpecialTagIds.languageEnglish, name: "english", type: .language, count: 100, status: .accepted)
        try await db.updateTagStatus(tagId: englishTag.id, status: .accepted)

        let sampleGallery = Gallery(
            data: GalleryData(
                id: 424242,
                mediaId: 88888,
                titleEnglish: "Sample English Title",
                titleJapanese: "サンプル",
                titlePretty: "Sample Pretty",
                uploadDate: Date(timeIntervalSince1970: 1_700_000_000),
                favoriteCount: 55,
                pageCount: 2,
                tags: TagList([englishTag]),
                cover: Page(index: 0, kind: .cover, imageURL: URL(string: "https://t1.nhentai.net/galleries/88888/cover.jpg")!),
                thumbnail: Page(index: 0, kind: .thumbnail, imageURL: URL(string: "https://t1.nhentai.net/galleries/88888/thumb.jpg")!),
                pages: [
                    Page(index: 0, kind: .page, imageURL: URL(string: "https://i1.nhentai.net/galleries/88888/1.jpg")!),
                    Page(index: 1, kind: .page, imageURL: URL(string: "https://i1.nhentai.net/galleries/88888/2.jpg")!)
                ]
            )
        )

        try await db.addLocalFavorite(sampleGallery)
        try await db.saveResume(galleryId: 424242, page: 2)
        try await db.assignStatus(gallery: sampleGallery, statusName: "Reading")

        let isFav = try await db.isLocalFavorite(galleryId: 424242)
        XCTAssertTrue(isFav)

        // Bulk scraped tag upsert MUST preserve user accepted status
        try await db.bulkUpsertScrapedTags([
            Tag(id: SpecialTagIds.languageEnglish, name: "english", type: .language, count: 50000, status: .default)
        ])
        let preserved = try await db.fetchTags(status: .accepted)
        XCTAssertTrue(preserved.contains(where: { $0.id == SpecialTagIds.languageEnglish && $0.count == 50000 }))

        // Export Backup_*.zip and import into a brand-new database
        let tempZip = FileManager.default.temporaryDirectory.appendingPathComponent("TestBackup_\(UUID().uuidString).zip")
        defer { try? FileManager.default.removeItem(at: tempZip) }

        let exporter = BackupService(database: db)
        _ = try await exporter.exportBackup(settingsSnapshot: ["theme": .string("oledBlack")], to: tempZip)

        let freshDB = try AppDatabase.makeInMemory()
        let importer = BackupService(database: freshDB)
        let importedRows = try await importer.importBackup(from: tempZip)
        XCTAssertGreaterThan(importedRows, 0)

        let restoredFav = try await freshDB.isLocalFavorite(galleryId: 424242)
        let restoredResume = try await freshDB.fetchResumePage(galleryId: 424242)
        let restoredStatus = try await freshDB.fetchStatusForGallery(galleryId: 424242)

        XCTAssertTrue(restoredFav)
        XCTAssertEqual(restoredResume, 2)
        XCTAssertEqual(restoredStatus?.name, "Reading")
    }

    // MARK: - API v2 JSON Decoding

    @MainActor
    func testApiV2FeedAndDetailDecoding() async throws {
        let db = try AppDatabase.makeInMemory()
        let api = NHentaiAPI(database: db, cloudflare: CloudflareManager())

        let feedJSON = """
        {
          "result": [
            {
              "id": 500001,
              "media_id": "2900001",
              "thumbnail": "galleries/2900001/thumb.jpg.webp",
              "english_title": "Test Gallery V2",
              "japanese_title": "",
              "tag_ids": [12227],
              "num_pages": 18
            }
          ],
          "num_pages": 12
        }
        """.data(using: .utf8)!

        let decodedFeed = try await api.decodeFeedJSON(data: feedJSON, host: "nhentai.net", currentPage: 1)
        XCTAssertEqual(decodedFeed.pageCount, 12)
        XCTAssertEqual(decodedFeed.galleries.count, 1)
        XCTAssertEqual(decodedFeed.galleries[0].id, 500001)
        XCTAssertEqual(decodedFeed.galleries[0].language, .english)
        XCTAssertEqual(decodedFeed.galleries[0].thumbnailURL?.absoluteString, "https://t1.nhentai.net/galleries/2900001/thumb.jpg.webp")

        let detailJSON = """
        {
          "id": 500001,
          "media_id": "2900001",
          "upload_date": 1700000000,
          "num_favorites": 42,
          "num_pages": 1,
          "is_favorited": true,
          "title": { "english": "Test Gallery V2", "japanese": "テスト", "pretty": "Test V2" },
          "cover": { "path": "galleries/2900001/cover.jpg", "width": 350, "height": 500 },
          "thumbnail": { "path": "galleries/2900001/thumb.jpg", "width": 250, "height": 350 },
          "pages": [
            { "path": "galleries/2900001/1.webp", "thumbnail": "galleries/2900001/1t.webp", "width": 1280, "height": 1800 }
          ],
          "tags": [
            { "id": 12227, "type": "language", "name": "english", "count": 100000 }
          ],
          "related": []
        }
        """.data(using: .utf8)!

        let gallery = try await api.decodeGalleryDetailJSON(data: detailJSON, host: "nhentai.net")
        XCTAssertEqual(gallery.id, 500001)
        XCTAssertTrue(gallery.isOnlineFavorite)
        XCTAssertEqual(gallery.data.pages.count, 1)
        XCTAssertEqual(gallery.data.pages[0].imageURL.absoluteString, "https://i1.nhentai.net/galleries/2900001/1.webp")
    }

    // MARK: - LocalLibraryScanner

    func testLocalLibraryScannerReadsMetadataAndOrderedPages() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("LocalScan_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let gallery = Gallery(
            data: GalleryData(
                id: 77777,
                mediaId: 55555,
                titleEnglish: "Offline Title",
                titlePretty: "Offline Title",
                pageCount: 2
            )
        )
        let folder = LocalLibraryScanner.resolveDownloadFolder(for: gallery, in: root)
        try LocalLibraryScanner.writeMetadata(gallery, to: folder)
        try Data([0xFF, 0xD8, 0xFF, 0xD9]).write(to: folder.appendingPathComponent("002.jpg"))
        try Data([0xFF, 0xD8, 0xFF, 0xD9]).write(to: folder.appendingPathComponent("001.jpg"))

        let scanned = LocalLibraryScanner.scanDownloads(in: root)
        XCTAssertEqual(scanned.count, 1)
        XCTAssertEqual(scanned[0].id, 77777)
        XCTAssertEqual(scanned[0].pageFiles.map(\.lastPathComponent), ["001.jpg", "002.jpg"])
    }
}
