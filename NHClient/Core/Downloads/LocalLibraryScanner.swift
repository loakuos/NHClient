import Foundation

public enum LocalStoragePaths {
    public static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    }

    public static var downloadsDirectory: URL {
        ensureDirectory(documentsDirectory.appendingPathComponent("Downloads", isDirectory: true))
    }

    public static var pdfDirectory: URL {
        ensureDirectory(documentsDirectory.appendingPathComponent("PDF", isDirectory: true))
    }

    public static var zipDirectory: URL {
        ensureDirectory(documentsDirectory.appendingPathComponent("ZIP", isDirectory: true))
    }

    public static var backupDirectory: URL {
        ensureDirectory(documentsDirectory.appendingPathComponent("Backups", isDirectory: true))
    }

    public static func ensureDirectory(_ url: URL) -> URL {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

public enum LocalLibraryScanner {
    private static let supportedExtensions: Set<String> = ["jpg", "jpeg", "png", "gif", "webp"]

    public static func scanDownloads(in root: URL = LocalStoragePaths.downloadsDirectory) -> [LocalGallery] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var galleries: [LocalGallery] = []
        for dir in entries {
            guard (try? dir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            if let local = inspectFolder(dir) {
                galleries.append(local)
            }
        }
        return galleries
    }

    public static func inspectFolder(_ folder: URL) -> LocalGallery? {
        let fm = FileManager.default
        guard let allFiles = try? fm.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: []
        ) else {
            return nil
        }

        var detectedId = SpecialTagIds.invalidId
        var metadata: GalleryData?
        var pageFiles: [URL] = []

        for file in allFiles {
            let name = file.lastPathComponent
            if name.hasPrefix("."), let parsedId = Int(name.dropFirst()), parsedId > 0 {
                detectedId = parsedId
                continue
            }
            if name == ".nomedia" || name == "metadata.json" {
                if let data = try? Data(contentsOf: file),
                   let parsed = parseMetadataJSON(data) {
                    metadata = parsed
                    if detectedId == SpecialTagIds.invalidId {
                        detectedId = parsed.id
                    }
                }
                continue
            }
            let ext = file.pathExtension.lowercased()
            if supportedExtensions.contains(ext) {
                pageFiles.append(file)
            }
        }

        guard !pageFiles.isEmpty else { return nil }

        pageFiles.sort { lhs, rhs in
            let lNum = extractPageNumber(from: lhs.lastPathComponent)
            let rNum = extractPageNumber(from: rhs.lastPathComponent)
            if lNum != rNum { return lNum < rNum }
            return lhs.lastPathComponent.localizedStandardCompare(rhs.lastPathComponent) == .orderedAscending
        }

        let modDate = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        let title = metadata?.preferredTitle(for: .pretty) ?? folder.lastPathComponent

        return LocalGallery(
            id: detectedId,
            directoryURL: folder,
            title: title,
            pageFiles: pageFiles,
            modifiedDate: modDate,
            metadata: metadata
        )
    }

    public static func findLocalFolder(for galleryId: Int, in root: URL = LocalStoragePaths.downloadsDirectory) -> LocalGallery? {
        guard galleryId > 0 else { return nil }
        return scanDownloads(in: root).first { $0.id == galleryId }
    }

    public static func resolveDownloadFolder(
        for gallery: Gallery,
        in root: URL = LocalStoragePaths.downloadsDirectory
    ) -> URL {
        let baseName = GalleryData.sanitizedPathTitle(gallery.data.preferredTitle(for: .pretty), fallback: "Gallery_\(gallery.id)")
        var candidate = root.appendingPathComponent(baseName, isDirectory: true)
        if isUsableFolder(candidate, forId: gallery.id) {
            return candidate
        }
        var suffix = 1
        while true {
            candidate = root.appendingPathComponent("\(baseName).DUP\(suffix)", isDirectory: true)
            if isUsableFolder(candidate, forId: gallery.id) {
                return candidate
            }
            suffix += 1
        }
    }

    public static func writeMetadata(_ gallery: Gallery, to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let idMarker = folder.appendingPathComponent(".\(gallery.id)")
        if !FileManager.default.fileExists(atPath: idMarker.path) {
            try Data().write(to: idMarker)
        }

        let tagDicts: [[String: Any]] = gallery.data.tags.tags.map { tag in
            [
                "id": tag.id,
                "type": tag.type.singularName,
                "name": tag.name,
                "count": tag.count
            ]
        }
        let payload: [String: Any] = [
            "id": gallery.id,
            "media_id": gallery.data.mediaId,
            "upload_date": Int64(gallery.data.uploadDate.timeIntervalSince1970),
            "num_favorites": gallery.data.favoriteCount,
            "title": [
                "japanese": gallery.data.titleJapanese,
                "pretty": gallery.data.titlePretty,
                "english": gallery.data.titleEnglish
            ],
            "tags": tagDicts
        ]
        let jsonData = try JSONSerialization.data(withJSONObject: payload, options: [])
        try jsonData.write(to: folder.appendingPathComponent(".nomedia"), options: .atomic)
    }

    public static func parseMetadataJSON(_ data: Data) -> GalleryData? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = (obj["id"] as? NSNumber)?.intValue else {
            return nil
        }
        let mediaId = (obj["media_id"] as? NSNumber)?.intValue ?? 0
        let uploadTs = (obj["upload_date"] as? NSNumber)?.doubleValue ?? 0
        let favCount = (obj["num_favorites"] as? NSNumber)?.intValue ?? 0
        let titles = obj["title"] as? [String: Any] ?? [:]
        let rawTags = obj["tags"] as? [[String: Any]] ?? []
        let tags: [Tag] = rawTags.compactMap { item in
            guard let tId = (item["id"] as? NSNumber)?.intValue,
                  let name = item["name"] as? String else { return nil }
            let count = (item["count"] as? NSNumber)?.intValue ?? 0
            let typeStr = item["type"] as? String ?? "tag"
            return Tag(id: tId, name: name, type: TagType.from(name: typeStr), count: count)
        }
        return GalleryData(
            id: id,
            mediaId: mediaId,
            titleEnglish: titles["english"] as? String ?? "",
            titleJapanese: titles["japanese"] as? String ?? "",
            titlePretty: titles["pretty"] as? String ?? "",
            uploadDate: Date(timeIntervalSince1970: uploadTs),
            favoriteCount: favCount,
            pageCount: 0,
            tags: TagList(tags)
        )
    }

    private static func isUsableFolder(_ folder: URL, forId galleryId: Int) -> Bool {
        let fm = FileManager.default
        if !fm.fileExists(atPath: folder.path) { return true }
        if fm.fileExists(atPath: folder.appendingPathComponent(".\(galleryId)").path) { return true }
        if let existing = inspectFolder(folder) {
            return existing.id == galleryId
        }
        return false
    }

    private static func extractPageNumber(from filename: String) -> Int {
        let stem = (filename as NSString).deletingPathExtension
        let digits = stem.filter(\.isNumber)
        return Int(digits) ?? Int.max
    }
}
