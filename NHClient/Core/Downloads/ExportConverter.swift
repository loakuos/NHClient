import Foundation
import UIKit
import ZIPFoundation

public enum ExportConverterError: LocalizedError, Sendable {
    case noPages
    case archiveFailed(String)

    public var errorDescription: String? {
        switch self {
        case .noPages: return "No pages available to export."
        case .archiveFailed(let reason): return "Export failed: \(reason)"
        }
    }
}

public actor ExportConverter {
    public init() {}

    public func createPDF(
        from local: LocalGallery,
        progress: (@Sendable (Int, Int) -> Void)? = nil
    ) throws -> URL {
        let pages = local.pageFiles
        guard !pages.isEmpty else { throw ExportConverterError.noPages }

        let safeTitle = GalleryData.sanitizedPathTitle(local.title, fallback: "Gallery_\(local.id)")
        let outputURL = LocalStoragePaths.pdfDirectory.appendingPathComponent("\(safeTitle).pdf")
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.removeItem(at: outputURL)
        }

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
        try renderer.writePDF(to: outputURL) { context in
            for (index, fileURL) in pages.enumerated() {
                autoreleasepool {
                    guard let image = UIImage(contentsOfFile: fileURL.path) else { return }
                    let pageBounds = CGRect(origin: .zero, size: image.size)
                    context.beginPage(withBounds: pageBounds, pageInfo: [:])
                    image.draw(in: pageBounds)
                }
                progress?(index + 1, pages.count)
            }
        }
        return outputURL
    }

    public func createZIP(
        from local: LocalGallery,
        progress: (@Sendable (Int, Int) -> Void)? = nil
    ) throws -> URL {
        let pages = local.pageFiles
        guard !pages.isEmpty else { throw ExportConverterError.noPages }

        let safeTitle = GalleryData.sanitizedPathTitle(local.title, fallback: "Gallery_\(local.id)")
        let outputURL = LocalStoragePaths.zipDirectory.appendingPathComponent("\(safeTitle).zip")
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.removeItem(at: outputURL)
        }

        let archive = try Archive(url: outputURL, accessMode: .create)
        for (index, fileURL) in pages.enumerated() {
            try archive.addEntry(
                with: fileURL.lastPathComponent,
                fileURL: fileURL,
                compressionMethod: .deflate
            )
            progress?(index + 1, pages.count)
        }
        return outputURL
    }
}
