import NukeUI
import SwiftUI
import UIKit

public struct GalleryCardView: View {
    public let title: String
    public let coverURL: URL?
    public let language: Language
    public let pageCount: Int
    public let status: ReadingStatus?
    public let isCensored: Bool
    public let showTitle: Bool
    public let dataUsage: DataUsageType

    @State private var revealed = false

    public init(
        title: String,
        coverURL: URL?,
        language: Language = .unknown,
        pageCount: Int = 0,
        status: ReadingStatus? = nil,
        isCensored: Bool = false,
        showTitle: Bool = true,
        dataUsage: DataUsageType = .full
    ) {
        self.title = title
        self.coverURL = coverURL
        self.language = language
        self.pageCount = pageCount
        self.status = status
        self.isCensored = isCensored
        self.showTitle = showTitle
        self.dataUsage = dataUsage
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomLeading) {
                coverContent
                    .aspectRatio(0.71, contentMode: .fill)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                if isCensored && !revealed {
                    CensorOverlayView {
                        withAnimation(.snappy) {
                            revealed = true
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else {
                    HStack(spacing: 4) {
                        if language != .unknown && language != .all {
                            Text(language.flagEmoji)
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(.black.opacity(0.65), in: Capsule())
                        }
                        Spacer(minLength: 0)
                        if pageCount > 0 {
                            Text("\(pageCount)p")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(.black.opacity(0.65), in: Capsule())
                        }
                    }
                    .padding(6)
                }

                if let status {
                    VStack {
                        HStack {
                            Spacer()
                            Circle()
                                .fill(status.swiftUIColor)
                                .frame(width: 11, height: 11)
                                .overlay(Circle().stroke(.white.opacity(0.85), lineWidth: 1.5))
                                .padding(7)
                        }
                        Spacer()
                    }
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(status?.swiftUIColor.opacity(0.85) ?? Color.primary.opacity(0.08), lineWidth: status != nil ? 2 : 0.5)
            )

            if showTitle {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private var coverContent: some View {
        if dataUsage == .none {
            ZStack {
                Color(.secondarySystemFill)
                Image(systemName: "photo")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
        } else if let coverURL {
            if coverURL.isFileURL {
                LocalFileImageView(url: coverURL)
            } else {
                LazyImage(url: coverURL) { state in
                    if let image = state.image {
                        image
                            .resizable()
                            .scaledToFill()
                    } else if state.error != nil {
                        ZStack {
                            Color(.secondarySystemFill)
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        ZStack {
                            Color(.secondarySystemFill)
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                }
            }
        } else {
            Color(.secondarySystemFill)
        }
    }
}

public struct LocalFileImageView: View {
    public let url: URL
    @State private var uiImage: UIImage?

    public init(url: URL) {
        self.url = url
    }

    public var body: some View {
        Group {
            if let uiImage {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color(.secondarySystemFill)
                    ProgressView().controlSize(.small)
                }
            }
        }
        .task(id: url) {
            let fileURL = url
            let loaded = await Task.detached(priority: .utility) {
                UIImage(contentsOfFile: fileURL.path)
            }.value
            uiImage = loaded
        }
    }
}
