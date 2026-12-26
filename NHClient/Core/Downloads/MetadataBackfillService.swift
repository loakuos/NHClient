import Foundation

public actor MetadataBackfillService {
    private let api: NHentaiAPI

    public init(api: NHentaiAPI) {
        self.api = api
    }

    public func backfillMissingMetadata(
        host: String,
        progress: (@Sendable (Int, Int) -> Void)? = nil
    ) async -> Int {
        let folders = LocalLibraryScanner.scanDownloads()
        let missing = folders.filter { $0.id > 0 && $0.metadata == nil }
        guard !missing.isEmpty else { return 0 }

        var updated = 0
        for (index, local) in missing.enumerated() {
            do {
                let gallery = try await api.fetchGallery(id: local.id, host: host)
                try LocalLibraryScanner.writeMetadata(gallery, to: local.directoryURL)
                updated += 1
            } catch {
                await AppLogger.shared.warning("Metadata backfill failed for #\(local.id): \(error.localizedDescription)")
            }
            progress?(index + 1, missing.count)
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return updated
    }
}
