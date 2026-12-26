import Foundation

public actor TagScrapeService {
    private static let baseFolder = "https://raw.githubusercontent.com/maxwai/NClientV3/main/data/"
    private static let versionURL = URL(string: "\(baseFolder)tagsVersion")!
    private static let tagsURL = URL(string: "\(baseFolder)tags.json")!
    private static let daysBetweenSync = 7

    private let database: AppDatabase
    private let session: URLSession
    private var isSyncing = false

    public init(database: AppDatabase, session: URLSession = .shared) {
        self.database = database
        self.session = session
    }

    public func syncIfNeeded(
        lastSyncDate: Date?,
        lastVersion: Int,
        force: Bool = false
    ) async -> (synced: Bool, newVersion: Int)? {
        guard !isSyncing else { return nil }
        if !force, let lastSyncDate {
            let days = Calendar.current.dateComponents([.day], from: lastSyncDate, to: Date()).day ?? 0
            if days < Self.daysBetweenSync {
                return nil
            }
        }
        isSyncing = true
        defer { isSyncing = false }

        do {
            let (versionData, _) = try await session.data(from: Self.versionURL)
            let versionString = String(data: versionData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let remoteVersion = Int(versionString) ?? -1
            if !force && lastVersion > -1 && remoteVersion > -1 && lastVersion >= remoteVersion {
                return (false, remoteVersion)
            }

            await AppLogger.shared.info("Syncing tags.json (version \(remoteVersion))...")
            let (tagsData, _) = try await session.data(from: Self.tagsURL)
            guard let rawArray = try JSONSerialization.jsonObject(with: tagsData) as? [[Any]] else {
                return nil
            }

            let batchSize = 5000
            var batch: [Tag] = []
            batch.reserveCapacity(batchSize)

            for entry in rawArray {
                guard entry.count >= 4,
                      let id = (entry[0] as? NSNumber)?.intValue,
                      let name = entry[1] as? String,
                      let count = (entry[2] as? NSNumber)?.intValue,
                      let typeId = (entry[3] as? NSNumber)?.intValue,
                      let tagType = TagType(rawValue: typeId) else { continue }
                batch.append(Tag(id: id, name: name, type: tagType, count: count))
                if batch.count >= batchSize {
                    try await database.bulkUpsertScrapedTags(batch)
                    batch.removeAll(keepingCapacity: true)
                }
            }
            if !batch.isEmpty {
                try await database.bulkUpsertScrapedTags(batch)
            }
            await AppLogger.shared.info("Tag sync finished (\(rawArray.count) tags).")
            return (true, remoteVersion)
        } catch {
            await AppLogger.shared.warning("Tag sync failed: \(error.localizedDescription)")
            return nil
        }
    }
}
