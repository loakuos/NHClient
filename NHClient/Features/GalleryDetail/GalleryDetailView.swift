import NukeUI
import SwiftUI
import UIKit

public struct GalleryDetailView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    private let initialGalleryId: Int?
    private let initialGallery: Gallery?
    private let initialLocal: LocalGallery?
    private let initialJumpPage: Int?

    @State private var gallery: Gallery?
    @State private var localFolder: LocalGallery?
    @State private var isLocalMode: Bool = false
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?

    @State private var isLocalFavorite: Bool = false
    @State private var isOnlineFavorite: Bool = false
    @State private var currentStatus: ReadingStatus?
    @State private var resumePage: Int?

    @State private var readerStartPage: Int?
    @State private var showDownloadSheet: Bool = false
    @State private var showCommentsSheet: Bool = false
    @State private var showStatusSheet: Bool = false
    @State private var toastMessage: String?
    @State private var onlineGalleryRoute: Gallery?

    public init(galleryId: Int, initialPage: Int? = nil) {
        self.initialGalleryId = galleryId
        self.initialGallery = nil
        self.initialLocal = nil
        self.initialJumpPage = initialPage
    }

    public init(gallery: Gallery, initialPage: Int? = nil) {
        self.initialGalleryId = gallery.id
        self.initialGallery = gallery
        self.initialLocal = nil
        self.initialJumpPage = initialPage
    }

    public init(localGallery: LocalGallery) {
        self.initialGalleryId = localGallery.id > 0 ? localGallery.id : nil
        self.initialGallery = localGallery.toGallery()
        self.initialLocal = localGallery
        self.initialJumpPage = nil
    }

    public var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                mainContent(scrollProxy: proxy)

                if let resumePage, let gallery, resumePage >= 1, resumePage <= gallery.data.pageCount {
                    HStack(spacing: 12) {
                        Text("Resume from page \(resumePage)")
                            .font(.subheadline.weight(.medium))
                        Button("Resume") {
                            readerStartPage = resumePage - 1
                        }
                        .buttonStyle(.glassProminent)
                        .controlSize(.small)
                        Button {
                            withAnimation(.snappy) { self.resumePage = nil }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.bold))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.bottom, 14)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if let toastMessage {
                    Text(toastMessage)
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.bottom, resumePage != nil ? 68 : 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .toolbar {
                detailToolbar(scrollProxy: proxy)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: Binding(
            get: { readerStartPage.map { ReaderLaunchToken(pageIndex: $0) } },
            set: { readerStartPage = $0?.pageIndex }
        )) { token in
            if let gallery {
                ReaderView(
                    gallery: gallery,
                    localFolder: localFolder,
                    initialPageIndex: token.pageIndex
                )
            }
        }
        .sheet(isPresented: $showDownloadSheet) {
            if let gallery {
                DownloadRangeSheet(gallery: gallery) { start, end in
                    container.downloadManager.enqueue(gallery: gallery, startPage: start, endPage: end)
                    showToast("Download started (pages \(start + 1)–\(end + 1))")
                }
            }
        }
        .sheet(isPresented: $showCommentsSheet) {
            if let gallery {
                CommentsSheetView(galleryId: gallery.id, webURL: gallery.webURL(host: settings.siteHost))
            }
        }
        .sheet(isPresented: $showStatusSheet) {
            if let gallery {
                StatusPickerSheet(gallery: gallery, currentStatus: currentStatus) { updated in
                    currentStatus = updated
                    Task { await container.refreshCachedMetadata() }
                }
            }
        }
        .navigationDestination(item: $onlineGalleryRoute) { online in
            GalleryDetailView(gallery: online)
        }
        .task {
            await loadIfNeeded()
        }
        .onAppear {
            if settings.keepScreenOn {
                UIApplication.shared.isIdleTimerDisabled = true
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    @ViewBuilder
    private func mainContent(scrollProxy: ScrollViewProxy) -> some View {
        if isLoading && gallery == nil {
            ProgressView("Loading gallery…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage, gallery == nil {
            ContentUnavailableView {
                Label("Failed to Load Gallery", systemImage: "exclamationmark.triangle")
            } description: {
                Text(errorMessage)
            } actions: {
                Button("Retry") { Task { await loadIfNeeded(force: true) } }
                    .buttonStyle(.glassProminent)
            }
        } else if let gallery {
            let colCount = max(1, min(4, settings.galleryColumnCount))
            let gridColumns = Array(repeating: GridItem(.flexible(), spacing: colCount == 1 ? 0 : 8), count: colCount)
            let dataUsage = container.networkPolicy.effectiveDataUsage(settings: settings)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    headerSection(gallery: gallery)
                        .padding(.horizontal, 16)

                    tagSection(gallery: gallery)
                        .padding(.horizontal, 16)

                    LazyVGrid(columns: gridColumns, spacing: colCount == 1 ? 4 : 8) {
                        ForEach(Array(gallery.data.pages.enumerated()), id: \.offset) { index, page in
                            pageCell(page: page, index: index, singleColumn: colCount == 1, dataUsage: dataUsage)
                                .id("page_\(index + 1)")
                                .onTapGesture {
                                    readerStartPage = index
                                }
                        }
                    }
                    .padding(.horizontal, colCount == 1 ? 0 : 12)

                    if !isLocalMode && !gallery.related.isEmpty {
                        relatedSection(related: gallery.related, dataUsage: dataUsage)
                            .id("related_section")
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 80)
            }
        }
    }

    private func headerSection(gallery: Gallery) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(gallery.data.preferredTitle(for: settings.titleType))
                .font(.title3.bold())
                .textSelection(.enabled)
                .contextMenu {
                    Button {
                        UIPasteboard.general.string = gallery.data.preferredTitle(for: settings.titleType)
                        showToast("Title copied")
                    } label: {
                        Label("Copy Title", systemImage: "doc.on.doc")
                    }
                }

            HStack(spacing: 10) {
                if gallery.id > 0 {
                    Button {
                        UIPasteboard.general.string = String(gallery.id)
                        showToast("Copied #\(gallery.id)")
                    } label: {
                        Text("#\(gallery.id)")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                    }
                    .glassEffect(.regular.interactive(), in: .capsule)
                }

                Label("\(gallery.data.pageCount) pages", systemImage: "doc.on.doc")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if gallery.data.favoriteCount > 0 {
                    Label("\(gallery.data.favoriteCount)", systemImage: "heart.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if let currentStatus {
                    Button {
                        showStatusSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(currentStatus.swiftUIColor)
                                .frame(width: 8, height: 8)
                            Text(currentStatus.name)
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                    }
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
            }

            if gallery.data.uploadDate.timeIntervalSince1970 > 0 {
                Text("Uploaded \(gallery.data.uploadDate.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button {
                    readerStartPage = max(0, (resumePage ?? 1) - 1)
                } label: {
                    Label(resumePage != nil ? "Continue Reading" : "Start Reading", systemImage: "book.pages.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)

                if !isLocalMode {
                    Button {
                        toggleLocalFavorite()
                    } label: {
                        Image(systemName: isLocalFavorite ? "heart.fill" : "heart")
                            .foregroundStyle(isLocalFavorite ? .pink : .primary)
                    }
                    .buttonStyle(.glass)

                    if settings.hasValidApiKey {
                        Button {
                            toggleOnlineFavorite()
                        } label: {
                            Image(systemName: isOnlineFavorite ? "star.fill" : "star")
                                .foregroundStyle(isOnlineFavorite ? .yellow : .primary)
                        }
                        .buttonStyle(.glass)
                    }

                    Button {
                        showDownloadSheet = true
                    } label: {
                        Image(systemName: localFolder != nil ? "checkmark.circle.fill" : "arrow.down.circle")
                    }
                    .buttonStyle(.glass)
                }
            }
        }
    }

    @ViewBuilder
    private func tagSection(gallery: Gallery) -> some View {
        let orderedTypes: [TagType] = [.parody, .character, .tag, .artist, .group, .language, .category]
        let nonEmpty = orderedTypes.filter { !gallery.data.tags.tags(for: $0).isEmpty }

        if !nonEmpty.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(nonEmpty) { type in
                    let tags = gallery.data.tags.tags(for: type)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(type.displayName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        FlowLayout(spacing: 6) {
                            ForEach(tags) { tag in
                                NavigationLink(value: AppRoute.feed(FeedQuery(mode: .tag(tag), page: 1, sort: settings.sortType, language: settings.onlyLanguage))) {
                                    HStack(spacing: 4) {
                                        Text(tag.name)
                                            .font(.caption.weight(.medium))
                                        if tag.count > 0 {
                                            Text("\(tag.count)")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color(.secondarySystemFill), in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button {
                                        UIPasteboard.general.string = tag.name
                                        showToast("Copied \"\(tag.name)\"")
                                    } label: {
                                        Label("Copy Tag", systemImage: "doc.on.doc")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func pageCell(page: Page, index: Int, singleColumn: Bool, dataUsage: DataUsageType) -> some View {
        let localFileURL = localFolder?.pageFiles.indices.contains(index) == true ? localFolder?.pageFiles[index] : nil
        let targetURL: URL? = {
            if let localFileURL { return localFileURL }
            switch dataUsage {
            case .none: return nil
            case .thumbnail: return page.effectiveThumbnailURL
            case .full: return singleColumn ? page.imageURL : page.effectiveThumbnailURL
            }
        }()

        ZStack(alignment: .bottomTrailing) {
            if let targetURL {
                if targetURL.isFileURL {
                    LocalFileImageView(url: targetURL)
                        .aspectRatio(singleColumn ? CGFloat(page.size.aspectRatio) : 0.72, contentMode: singleColumn ? .fit : .fill)
                        .frame(maxWidth: .infinity)
                        .clipped()
                } else {
                    LazyImage(url: targetURL) { state in
                        if let image = state.image {
                            image
                                .resizable()
                                .aspectRatio(contentMode: singleColumn ? .fit : .fill)
                        } else if state.error != nil {
                            ZStack {
                                Color(.secondarySystemFill)
                                Image(systemName: "exclamationmark.triangle")
                                    .foregroundStyle(.secondary)
                            }
                            .aspectRatio(0.72, contentMode: .fit)
                        } else {
                            ZStack {
                                Color(.secondarySystemFill)
                                ProgressView().controlSize(.small)
                            }
                            .aspectRatio(0.72, contentMode: .fit)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .clipped()
                }
            } else {
                ZStack {
                    Color(.secondarySystemFill)
                    Text("Page \(index + 1)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .aspectRatio(0.72, contentMode: .fit)
            }

            Text("\(index + 1)")
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.black.opacity(0.65), in: Capsule())
                .padding(6)
        }
        .clipShape(RoundedRectangle(cornerRadius: singleColumn ? 0 : 10, style: .continuous))
    }

    private func relatedSection(related: [SimpleGallery], dataUsage: DataUsageType) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Related Galleries")
                .font(.headline)
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(related) { item in
                        NavigationLink(value: AppRoute.galleryId(item.id, initialPage: nil)) {
                            GalleryCardView(
                                title: item.title,
                                coverURL: item.thumbnailURL,
                                language: item.language,
                                pageCount: item.pageCount,
                                status: container.statusColorMap[item.id],
                                showTitle: settings.showTitles,
                                dataUsage: dataUsage
                            )
                            .frame(width: 140)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    @ToolbarContentBuilder
    private func detailToolbar(scrollProxy: ScrollViewProxy) -> some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                settings.galleryColumnCount = (settings.galleryColumnCount % 4) + 1
            } label: {
                Image(systemName: columnIcon)
            }
            .accessibilityLabel("Cycle Column Count")
        }

        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button {
                    showStatusSheet = true
                } label: {
                    Label("Change Status", systemImage: "tag.circle")
                }

                if !isLocalMode {
                    Button {
                        showCommentsSheet = true
                    } label: {
                        Label("Comments", systemImage: "bubble.left.and.bubble.right")
                    }

                    if let gallery, !gallery.related.isEmpty {
                        Button {
                            withAnimation {
                                scrollProxy.scrollTo("related_section", anchor: .top)
                            }
                        } label: {
                            Label("Jump to Related", systemImage: "rectangle.stack")
                        }
                    }
                } else if let id = initialGalleryId, id > 0 {
                    Button {
                        Task {
                            if let fetched = try? await container.api.fetchGallery(id: id, host: settings.siteHost) {
                                onlineGalleryRoute = fetched
                            }
                        }
                    } label: {
                        Label("Load Online Version", systemImage: "globe")
                    }
                }

                if let gallery, gallery.id > 0 {
                    ShareLink(item: gallery.webURL(host: settings.siteHost)) {
                        Label("Share Gallery", systemImage: "square.and.arrow.up")
                    }
                    Link(destination: gallery.webURL(host: settings.siteHost)) {
                        Label("Open in Safari", systemImage: "safari")
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }

    private var columnIcon: String {
        switch settings.galleryColumnCount {
        case 1: return "rectangle.grid.1x2"
        case 2: return "square.grid.2x2"
        case 3: return "square.grid.3x3"
        default: return "square.grid.4x3.fill"
        }
    }

    private func loadIfNeeded(force: Bool = false) async {
        if gallery != nil && !force { return }
        if let initialLocal {
            isLocalMode = true
            localFolder = initialLocal
            gallery = initialLocal.toGallery()
            await loadLocalStates(galleryId: initialLocal.id)
            return
        }

        if let initialGallery {
            gallery = initialGallery
            isOnlineFavorite = initialGallery.isOnlineFavorite
            localFolder = LocalLibraryScanner.findLocalFolder(for: initialGallery.id)
            await recordHistoryAndStates(for: initialGallery)
            if let initialJumpPage, initialJumpPage > 0 {
                readerStartPage = min(initialJumpPage - 1, max(0, initialGallery.data.pageCount - 1))
            }
            return
        }

        guard let id = initialGalleryId else { return }
        isLoading = true
        errorMessage = nil
        do {
            let fetched = try await container.api.fetchGallery(id: id, host: settings.siteHost)
            gallery = fetched
            isOnlineFavorite = fetched.isOnlineFavorite
            localFolder = LocalLibraryScanner.findLocalFolder(for: fetched.id)
            await recordHistoryAndStates(for: fetched)
            if let initialJumpPage, initialJumpPage > 0 {
                readerStartPage = min(initialJumpPage - 1, max(0, fetched.data.pageCount - 1))
            }
        } catch {
            if let cached = try? await container.database.fetchGallery(id: id, host: settings.siteHost) {
                gallery = cached
                localFolder = LocalLibraryScanner.findLocalFolder(for: id)
                await loadLocalStates(galleryId: id)
            } else {
                errorMessage = error.localizedDescription
            }
        }
        isLoading = false
    }

    private func recordHistoryAndStates(for gallery: Gallery) async {
        try? await container.database.addHistory(
            gallery: gallery.toSimpleGallery(titlePreference: settings.titleType),
            maxSize: settings.maxHistorySize
        )
        await loadLocalStates(galleryId: gallery.id)
    }

    private func loadLocalStates(galleryId: Int) async {
        guard galleryId > 0 else { return }
        isLocalFavorite = (try? await container.database.isLocalFavorite(galleryId: galleryId)) ?? false
        currentStatus = try? await container.database.fetchStatusForGallery(galleryId: galleryId)
        resumePage = try? await container.database.fetchResumePage(galleryId: galleryId)
    }

    private func toggleLocalFavorite() {
        guard let gallery else { return }
        let target = !isLocalFavorite
        isLocalFavorite = target
        Task {
            if target {
                try? await container.database.addLocalFavorite(gallery)
                showToast("Added to local favorites")
            } else {
                try? await container.database.removeLocalFavorite(galleryId: gallery.id)
                showToast("Removed from local favorites")
            }
        }
    }

    private func toggleOnlineFavorite() {
        guard let gallery else { return }
        let previous = isOnlineFavorite
        isOnlineFavorite = !previous
        Task {
            do {
                let updated = try await container.api.toggleOnlineFavorite(
                    galleryId: gallery.id,
                    currentlyFavorite: previous,
                    host: settings.siteHost
                )
                isOnlineFavorite = updated
                showToast(updated ? "Added to online favorites" : "Removed from online favorites")
            } catch {
                isOnlineFavorite = previous
                showToast(error.localizedDescription)
            }
        }
    }

    private func showToast(_ message: String) {
        withAnimation(.snappy) { toastMessage = message }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            withAnimation(.snappy) {
                if toastMessage == message { toastMessage = nil }
            }
        }
    }
}

private struct ReaderLaunchToken: Identifiable {
    let id = UUID()
    let pageIndex: Int
}

public struct FlowLayout: Layout {
    public var spacing: CGFloat = 6

    public init(spacing: CGFloat = 6) {
        self.spacing = spacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : x, height: y + rowHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
    }
}
