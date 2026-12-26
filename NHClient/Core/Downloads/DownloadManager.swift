import Foundation
import Observation
import UIKit
import UserNotifications

public enum DownloadTaskState: String, Sendable {
    case queued
    case downloading
    case paused
    case finished
    case failed
    case canceled
}

public struct ActiveDownloadItem: Identifiable, Sendable {
    public let id: Int
    public var title: String
    public var thumbnailURL: URL?
    public var startPage: Int
    public var endPage: Int
    public var completedPages: Int
    public var totalPages: Int
    public var state: DownloadTaskState
    public var errorMessage: String?

    public var progress: Double {
        guard totalPages > 0 else { return 0 }
        return Double(completedPages) / Double(totalPages)
    }
}

@MainActor
@Observable
public final class DownloadManager {
    public private(set) var activeDownloads: [ActiveDownloadItem] = []
    public private(set) var localGalleries: [LocalGallery] = []

    private let database: AppDatabase
    private let api: NHentaiAPI
    private let settings: AppSettings

    private var tasks: [Int: Task<Void, Never>] = [:]
    private var pausedIds: Set<Int> = []
    private var galleryCache: [Int: Gallery] = [:]

    public init(database: AppDatabase, api: NHentaiAPI, settings: AppSettings) {
        self.database = database
        self.api = api
        self.settings = settings
    }

    public func refreshLocalLibrary() {
        let scanned = LocalLibraryScanner.scanDownloads()
        localGalleries = sortLocal(scanned, by: settings.localSortType)
    }

    public func resortLocalLibrary() {
        localGalleries = sortLocal(localGalleries, by: settings.localSortType)
    }

    public func restorePendingDownloads() async {
        refreshLocalLibrary()
        guard let records = try? await database.fetchPendingDownloadRecords() else { return }
        for record in records {
            if let gallery = try? await database.fetchGallery(id: record.idGallery, host: settings.siteHost) {
                enqueue(
                    gallery: gallery,
                    startPage: max(0, record.rangeStart),
                    endPage: record.rangeEnd >= 0 ? record.rangeEnd : max(0, gallery.data.pageCount - 1),
                    autoStart: false
                )
            }
        }
    }

    public func enqueue(gallery: Gallery, startPage: Int? = nil, endPage: Int? = nil, autoStart: Bool = true) {
        let maxIndex = max(0, gallery.data.pageCount - 1)
        let start = max(0, min(startPage ?? 0, maxIndex))
        let end = max(start, min(endPage ?? maxIndex, maxIndex))
        let total = max(1, end - start + 1)

        galleryCache[gallery.id] = gallery
        pausedIds.remove(gallery.id)

        let item = ActiveDownloadItem(
            id: gallery.id,
            title: gallery.data.preferredTitle(for: settings.titleType),
            thumbnailURL: gallery.data.thumbnail?.effectiveThumbnailURL ?? gallery.data.cover?.effectiveThumbnailURL,
            startPage: start,
            endPage: end,
            completedPages: 0,
            totalPages: total,
            state: autoStart ? .queued : .paused
        )

        if let idx = activeDownloads.firstIndex(where: { $0.id == gallery.id }) {
            activeDownloads[idx] = item
        } else {
            activeDownloads.insert(item, at: 0)
        }

        Task {
            try? await database.upsertDownloadRecord(
                DownloadRecord(idGallery: gallery.id, rangeStart: start, rangeEnd: end),
                gallery: gallery
            )
        }

        if autoStart {
            startDownload(galleryId: gallery.id)
        }
    }

    public func enqueueSimple(gallery: SimpleGallery) {
        if activeDownloads.contains(where: { $0.id == gallery.id }) { return }
        let placeholder = ActiveDownloadItem(
            id: gallery.id,
            title: gallery.title,
            thumbnailURL: gallery.thumbnailURL,
            startPage: 0,
            endPage: max(0, gallery.pageCount - 1),
            completedPages: 0,
            totalPages: max(1, gallery.pageCount),
            state: .queued
        )
        activeDownloads.insert(placeholder, at: 0)

        let host = settings.siteHost
        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let full = try await api.fetchGallery(id: gallery.id, host: host)
                self.enqueue(gallery: full)
            } catch {
                self.updateState(galleryId: gallery.id, state: .failed, error: error.localizedDescription)
            }
        }
        tasks[gallery.id] = task
    }

    public func startDownload(galleryId: Int) {
        pausedIds.remove(galleryId)
        tasks[galleryId]?.cancel()

        guard let item = activeDownloads.first(where: { $0.id == galleryId }),
              let gallery = galleryCache[galleryId] else {
            return
        }

        updateState(galleryId: galleryId, state: .downloading, error: nil)

        let task = Task { [weak self] in
            guard let self else { return }
            let bgTaskId = UIApplication.shared.beginBackgroundTask(withName: "Download-\(galleryId)")
            defer {
                if bgTaskId != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTaskId)
                }
            }

            let folder = LocalLibraryScanner.resolveDownloadFolder(for: gallery)
            do {
                try LocalLibraryScanner.writeMetadata(gallery, to: folder)
            } catch {
                self.updateState(galleryId: galleryId, state: .failed, error: error.localizedDescription)
                return
            }

            let pages = gallery.data.pages
            guard !pages.isEmpty else {
                self.updateState(galleryId: galleryId, state: .failed, error: "Gallery has no pages.")
                return
            }

            let start = max(0, min(item.startPage, pages.count - 1))
            let end = max(start, min(item.endPage, pages.count - 1))
            var completed = 0

            for pageIndex in start...end {
                if Task.isCancelled || self.pausedIds.contains(galleryId) {
                    if self.pausedIds.contains(galleryId) {
                        self.updateState(galleryId: galleryId, state: .paused, error: nil)
                    }
                    return
                }

                let page = pages[pageIndex]
                let ext = page.imageURL.pathExtension.isEmpty ? "jpg" : page.imageURL.pathExtension
                let fileName = String(format: "%03d.%@", pageIndex + 1, ext)
                let destination = folder.appendingPathComponent(fileName)

                if FileManager.default.fileExists(atPath: destination.path) && !Self.isCorruptedImage(at: destination) {
                    completed += 1
                    self.updateProgress(galleryId: galleryId, completed: completed)
                    continue
                }

                do {
                    let (data, response) = try await URLSession.shared.data(from: page.imageURL)
                    guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode), !data.isEmpty else {
                        throw URLError(.badServerResponse)
                    }
                    try data.write(to: destination, options: .atomic)
                    if Self.isCorruptedImage(at: destination) {
                        try? FileManager.default.removeItem(at: destination)
                        throw URLError(.cannotDecodeRawData)
                    }
                    completed += 1
                    self.updateProgress(galleryId: galleryId, completed: completed)
                    try? await Task.sleep(nanoseconds: 50_000_000)
                } catch {
                    if Task.isCancelled { return }
                    await AppLogger.shared.warning("Download page \(pageIndex + 1) failed for #\(galleryId): \(error.localizedDescription)")
                    self.updateState(galleryId: galleryId, state: .failed, error: "Failed on page \(pageIndex + 1)")
                    return
                }
            }

            try? await self.database.removeDownloadRecord(galleryId: galleryId)
            self.activeDownloads.removeAll { $0.id == galleryId }
            self.tasks.removeValue(forKey: galleryId)
            self.refreshLocalLibrary()
            self.sendCompletionNotification(title: gallery.data.preferredTitle(for: self.settings.titleType))
        }
        tasks[galleryId] = task
    }

    public func pauseDownload(galleryId: Int) {
        pausedIds.insert(galleryId)
        tasks[galleryId]?.cancel()
        tasks.removeValue(forKey: galleryId)
        updateState(galleryId: galleryId, state: .paused, error: nil)
    }

    public func cancelDownload(galleryId: Int) {
        pausedIds.remove(galleryId)
        tasks[galleryId]?.cancel()
        tasks.removeValue(forKey: galleryId)
        if let gallery = galleryCache[galleryId] {
            let folder = LocalLibraryScanner.resolveDownloadFolder(for: gallery)
            try? FileManager.default.removeItem(at: folder)
        }
        galleryCache.removeValue(forKey: galleryId)
        activeDownloads.removeAll { $0.id == galleryId }
        Task {
            try? await database.removeDownloadRecord(galleryId: galleryId)
        }
    }

    public func deleteLocalGallery(_ local: LocalGallery) {
        try? FileManager.default.removeItem(at: local.directoryURL)
        localGalleries.removeAll { $0.directoryURL == local.directoryURL }
    }

    private func updateState(galleryId: Int, state: DownloadTaskState, error: String?) {
        guard let idx = activeDownloads.firstIndex(where: { $0.id == galleryId }) else { return }
        activeDownloads[idx].state = state
        activeDownloads[idx].errorMessage = error
    }

    private func updateProgress(galleryId: Int, completed: Int) {
        guard let idx = activeDownloads.firstIndex(where: { $0.id == galleryId }) else { return }
        activeDownloads[idx].completedPages = completed
    }

    private func sortLocal(_ items: [LocalGallery], by sort: LocalSortType) -> [LocalGallery] {
        items.sorted { lhs, rhs in
            let ordered: Bool
            switch sort.field {
            case .title:
                ordered = lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            case .date:
                ordered = lhs.modifiedDate < rhs.modifiedDate
            case .pageCount:
                ordered = lhs.pageCount < rhs.pageCount
            }
            return sort.descending ? !ordered : ordered
        }
    }

    nonisolated private static func isCorruptedImage(at url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url), data.count > 4 else { return true }
        let ext = url.pathExtension.lowercased()
        if ext == "jpg" || ext == "jpeg" {
            let bytes = [UInt8](data)
            let validStart = bytes[0] == 0xFF && bytes[1] == 0xD8
            let validEnd = bytes[bytes.count - 2] == 0xFF && bytes[bytes.count - 1] == 0xD9
            return !(validStart && validEnd)
        }
        return UIImage(data: data) == nil
    }

    private func sendCompletionNotification(title: String) {
        let content = UNMutableNotificationContent()
        content.title = "Download Complete"
        content.body = title
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "download-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
