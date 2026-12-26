import Foundation
import GRDB
import ZIPFoundation

public enum BackupServiceError: LocalizedError, Sendable {
    case missingDatabaseJSON
    case invalidBackupFormat

    public var errorDescription: String? {
        switch self {
        case .missingDatabaseJSON: return "Backup archive does not contain Database.json."
        case .invalidBackupFormat: return "Backup JSON structure is invalid."
        }
    }
}

public enum BackupSettingValue: Sendable {
    case string(String)
    case bool(Bool)
    case int(Int)
    case double(Double)
}

/// Cross-compatible with Android NClientV3's `Backup_*.zip` (`Database.json` + `Settings.json`).
public actor BackupService {
    private static let tableNames: [String] = [
        "Gallery",
        "Tags",
        "GalleryTags",
        "Bookmark",
        "Downloads",
        "History",
        "Favorite",
        "Resume",
        "Status",
        "StatusManga"
    ]

    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func exportBackup(settingsSnapshot: [String: BackupSettingValue], to destinationURL: URL? = nil) async throws -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let fileName = "Backup_\(formatter.string(from: Date())).zip"
        let outputURL = destinationURL ?? LocalStoragePaths.backupDirectory.appendingPathComponent(fileName)

        if FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.removeItem(at: outputURL)
        }

        let tables = Self.tableNames
        let dbData: Data = try await database.dbWriter.read { db in
            var result: [String: [[String: Any]]] = [:]
            for table in tables {
                let rows = try Row.fetchAll(db, sql: "SELECT * FROM \(table)")
                var mapped: [[String: Any]] = []
                for row in rows {
                    var entry: [String: Any] = [:]
                    for (column, dbValue) in row {
                        switch dbValue.storage {
                        case .null:
                            entry[column] = NSNull()
                        case .int64(let v):
                            entry[column] = v
                        case .double(let v):
                            entry[column] = v
                        case .string(let v):
                            entry[column] = v
                        case .blob:
                            continue
                        }
                    }
                    mapped.append(entry)
                }
                result[table] = mapped
            }
            return try JSONSerialization.data(withJSONObject: result, options: [])
        }

        let settingsTyped = Self.encodeAndroidTypedSettings(settingsSnapshot)
        let settingsData = try JSONSerialization.data(withJSONObject: settingsTyped, options: [.prettyPrinted])

        let archive = try Archive(url: outputURL, accessMode: .create)
        try Self.addDataEntry(dbData, named: "Database.json", to: archive)
        try Self.addDataEntry(settingsData, named: "Settings.json", to: archive)
        return outputURL
    }

    public func importBackup(from zipURL: URL) async throws -> Int {
        let archive = try Archive(url: zipURL, accessMode: .read)
        guard let dbEntry = archive["Database.json"] else {
            throw BackupServiceError.missingDatabaseJSON
        }

        var extractedData = Data()
        _ = try archive.extract(dbEntry) { chunk in
            extractedData.append(chunk)
        }
        let dbData = extractedData

        // Insert in foreign-key-safe parent-first order
        let importOrder = [
            "Gallery",
            "Tags",
            "Status",
            "GalleryTags",
            "Bookmark",
            "Downloads",
            "History",
            "Favorite",
            "Resume",
            "StatusManga"
        ]

        return try await database.dbWriter.write { db in
            guard let root = try JSONSerialization.jsonObject(with: dbData) as? [String: [[String: Any]]] else {
                throw BackupServiceError.invalidBackupFormat
            }
            var insertedCount = 0
            try db.execute(sql: "PRAGMA foreign_keys = OFF")
            defer { try? db.execute(sql: "PRAGMA foreign_keys = ON") }

            for table in importOrder {
                guard let rows = root[table] else { continue }
                for row in rows {
                    let columns = Array(row.keys)
                    guard !columns.isEmpty else { continue }
                    let colList = columns.map { "\"\($0)\"" }.joined(separator: ", ")
                    let placeholders = columns.map { _ in "?" }.joined(separator: ", ")
                    let args: [any DatabaseValueConvertible] = columns.map { key in
                        let val = row[key]
                        if val is NSNull || val == nil { return DatabaseValue.null }
                        if let s = val as? String { return s }
                        if let b = val as? Bool { return b ? 1 : 0 }
                        if let n = val as? NSNumber {
                            let objCType = String(cString: n.objCType)
                            if objCType == "d" || objCType == "f" {
                                return n.doubleValue
                            }
                            return n.int64Value
                        }
                        return String(describing: val!)
                    }
                    try db.execute(
                        sql: "INSERT OR REPLACE INTO \"\(table)\" (\(colList)) VALUES (\(placeholders))",
                        arguments: StatementArguments(args)
                    )
                    insertedCount += 1
                }
            }
            return insertedCount
        }
    }

    private static func addDataEntry(_ data: Data, named name: String, to archive: Archive) throws {
        try archive.addEntry(
            with: name,
            type: .file,
            uncompressedSize: Int64(data.count),
            compressionMethod: .deflate
        ) { position, size in
            let start = Int(position)
            let end = min(data.count, start + size)
            return data.subdata(in: start..<end)
        }
    }

    private static func encodeAndroidTypedSettings(_ dict: [String: BackupSettingValue]) -> [String: Any] {
        var wrapped: [String: Any] = [:]
        for (key, value) in dict {
            switch value {
            case .string(let s): wrapped[key] = ["STRING": s]
            case .bool(let b): wrapped[key] = ["BOOLEAN": b]
            case .int(let i): wrapped[key] = ["INT": i]
            case .double(let d): wrapped[key] = ["FLOAT": d]
            }
        }
        return wrapped
    }
}
