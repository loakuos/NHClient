import SwiftUI

public struct BrowseView: View {
    @Environment(AppSettings.self) private var settings

    public init() {}

    public var body: some View {
        FeedView(
            initialQuery: FeedQuery(
                mode: .main,
                page: 1,
                sort: settings.sortType,
                language: settings.onlyLanguage
            )
        )
    }
}

public struct FeedView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    public let initialQuery: FeedQuery

    @State private var query: FeedQuery
    @State private var galleries: [SimpleGallery] = []
    @State private var totalPages: Int = 1
    @State private var lastRequestURL: URL?
    @State private var lastRequestType: ApiRequestType = .byAll
    @State private var isLoading: Bool = false
    @State private var isLoadingMore: Bool = false
    @State private var errorMessage: String?
    @State private var tagStatus: TagStatus = .default
    @State private var onlineFavSearchText: String = ""
    @State private var showDownloadAllConfirm = false
    @State private var toastMessage: String?
    @State private var randomFavoriteGallery: Gallery?

    public init(initialQuery: FeedQuery) {
        self.initialQuery = initialQuery
        self._query = State(initialValue: initialQuery)
    }

    public var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let columnsCount = max(1, isLandscape ? settings.colLandMain : settings.colPortMain)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: columnsCount)

            ZStack(alignment: .bottom) {
                contentBody(columns: columns)

                if !settings.infiniteScrollMain && totalPages > 1 && !galleries.isEmpty {
                    FloatingPageSwitcher(
                        currentPage: query.page,
                        totalPages: totalPages
                    ) { newPage in
                        query.page = newPage
                        Task { await loadFeed(reset: true) }
                    }
                    .padding(.bottom, 12)
                }

                if let toastMessage {
                    Text(toastMessage)
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.bottom, settings.infiniteScrollMain ? 16 : 64)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .navigationTitle(query.navigationTitle)
        .navigationBarTitleDisplayMode(isMainMode ? .large : .inline)
        .toolbar {
            feedToolbar
        }
        .modifier(OnlineFavoriteSearchModifier(
            isEnabled: isOnlineFavoritesMode,
            text: $onlineFavSearchText,
            onSubmit: {
                query.mode = .onlineFavorites(query: onlineFavSearchText)
                query.page = 1
                Task { await loadFeed(reset: true) }
            }
        ))
        .confirmationDialog(
            "Download all galleries on this page?",
            isPresented: $showDownloadAllConfirm,
            titleVisibility: .visible
        ) {
            Button("Download \(galleries.count) Galleries") {
                for item in galleries {
                    container.downloadManager.enqueueSimple(gallery: item)
                }
                showToast("Queued \(galleries.count) galleries for download")
            }
            Button("Cancel", role: .cancel) {}
        }
        .navigationDestination(item: $randomFavoriteGallery) { gallery in
            GalleryDetailView(gallery: gallery)
        }
        .task(id: initialQuery) {
            if case .tag(let tag) = query.mode {
                if let dbTag = try? await container.database.findTag(name: tag.name, type: tag.type) {
                    tagStatus = dbTag.status
                } else {
                    tagStatus = tag.status
                }
            }
            if galleries.isEmpty {
                await loadFeed(reset: true)
            }
        }
    }

    @ViewBuilder
    private func contentBody(columns: [GridItem]) -> some View {
        let dataUsage = container.networkPolicy.effectiveDataUsage(settings: settings)
        ScrollView {
            if isLoading && galleries.isEmpty {
                ProgressView("Loading galleries…")
                    .frame(maxWidth: .infinity, minHeight: 320)
            } else if let errorMessage, galleries.isEmpty {
                ContentUnavailableView {
                    Label("Unable to Load", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Retry") {
                        Task { await loadFeed(reset: true) }
                    }
                    .buttonStyle(.glassProminent)
                }
                .frame(minHeight: 340)
            } else if galleries.isEmpty {
                ContentUnavailableView(
                    "No Galleries Found",
                    systemImage: "books.vertical",
                    description: Text("Try adjusting your search query, language, or tag filters.")
                )
                .frame(minHeight: 340)
            } else {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(galleries) { item in
                        NavigationLink(value: AppRoute.galleryId(item.id, initialPage: nil)) {
                            let censored = !settings.removeAvoidedGalleries &&
                                item.tags.containsAny(avoidedIds: container.avoidedTagIds, avoidedNames: container.avoidedTagNames)
                            GalleryCardView(
                                title: item.title,
                                coverURL: item.thumbnailURL,
                                language: item.language,
                                pageCount: item.pageCount,
                                status: container.statusColorMap[item.id],
                                isCensored: censored,
                                showTitle: settings.showTitles,
                                dataUsage: dataUsage
                            )
                        }
                        .buttonStyle(.plain)
                        .onAppear {
                            if settings.infiniteScrollMain,
                               item.id == galleries.last?.id,
                               query.page < totalPages,
                               !isLoadingMore {
                                Task { await loadNextPage() }
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, settings.infiniteScrollMain ? 24 : 76)

                if isLoadingMore {
                    ProgressView()
                        .padding(.vertical, 16)
                }
            }
        }
        .refreshable {
            if settings.infiniteScrollMain { query.page = 1 }
            await container.refreshCachedMetadata()
            await loadFeed(reset: true)
        }
    }

    @ToolbarContentBuilder
    private var feedToolbar: some ToolbarContent {
        if !isOnlineFavoritesMode {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort By", selection: Binding(
                        get: { query.sort },
                        set: { newSort in
                            query.sort = newSort
                            if isMainMode { settings.sortType = newSort }
                            query.page = 1
                            Task { await loadFeed(reset: true) }
                        }
                    )) {
                        ForEach(SortType.allCases) { sort in
                            Text(sort.displayName).tag(sort)
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
                .accessibilityLabel("Sort")
            }
        }

        if isMainMode {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Language", selection: Binding(
                        get: { query.language },
                        set: { newLang in
                            query.language = newLang
                            settings.onlyLanguage = newLang
                            query.page = 1
                            Task { await loadFeed(reset: true) }
                        }
                    )) {
                        ForEach(Language.filterOptions) { lang in
                            Text("\(lang.flagEmoji) \(lang.displayName)").tag(lang)
                        }
                    }
                } label: {
                    Text(query.language.flagEmoji)
                }
                .accessibilityLabel("Filter Language")
            }
        }

        if case .tag(let tag) = query.mode, tag.id > 0 {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    let next = tagStatus.next()
                    tagStatus = next
                    Task {
                        try? await container.database.updateTagStatus(tagId: tag.id, status: next)
                        await container.refreshCachedMetadata()
                        showToast("Tag marked \(next == .accepted ? "Accepted" : (next == .avoided ? "Avoided" : "Default"))")
                    }
                } label: {
                    Image(systemName: tagStatusIcon)
                        .foregroundStyle(tagStatusColor)
                }
                .accessibilityLabel("Toggle Tag Filter Status")
            }
        }

        if isOnlineFavoritesMode {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task {
                        if let random = try? await container.api.fetchRandom(favorite: true, host: settings.siteHost) {
                            randomFavoriteGallery = random
                        }
                    }
                } label: {
                    Image(systemName: "shuffle")
                }
                .accessibilityLabel("Random Online Favorite")
            }
        }

        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button {
                    saveBookmark()
                } label: {
                    Label("Add Bookmark", systemImage: "bookmark.fill")
                }

                Button {
                    showDownloadAllConfirm = true
                } label: {
                    Label("Download Page", systemImage: "arrow.down.circle")
                }
                .disabled(galleries.isEmpty)

                if let url = webURLForCurrentFeed() {
                    Link(destination: url) {
                        Label("Open in Safari", systemImage: "safari")
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }

    private var isMainMode: Bool {
        if case .main = query.mode { return true }
        return false
    }

    private var isOnlineFavoritesMode: Bool {
        if case .onlineFavorites = query.mode { return true }
        return false
    }

    private var tagStatusIcon: String {
        switch tagStatus {
        case .default: return "tag"
        case .accepted: return "checkmark.circle.fill"
        case .avoided: return "xmark.circle.fill"
        }
    }

    private var tagStatusColor: Color {
        switch tagStatus {
        case .default: return .primary
        case .accepted: return .green
        case .avoided: return .red
        }
    }

    private func loadFeed(reset: Bool) async {
        isLoading = true
        errorMessage = nil
        do {
            let response = try await container.api.fetchFeed(
                query: query,
                host: settings.siteHost,
                onlyTagMode: settings.onlyTagMode,
                removeAvoided: settings.removeAvoidedGalleries,
                exactTagMatch: settings.exactTagMatch
            )
            galleries = response.galleries
            totalPages = response.pageCount
            lastRequestURL = response.requestURL
            lastRequestType = response.requestType
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func loadNextPage() async {
        guard !isLoadingMore, query.page < totalPages else { return }
        isLoadingMore = true
        let nextPage = query.page + 1
        var nextQuery = query
        nextQuery.page = nextPage
        do {
            let response = try await container.api.fetchFeed(
                query: nextQuery,
                host: settings.siteHost,
                onlyTagMode: settings.onlyTagMode,
                removeAvoided: settings.removeAvoidedGalleries,
                exactTagMatch: settings.exactTagMatch
            )
            query.page = nextPage
            totalPages = response.pageCount
            let existingIds = Set(galleries.map(\.id))
            galleries.append(contentsOf: response.galleries.filter { !existingIds.contains($0.id) })
        } catch {
            showToast(error.localizedDescription)
        }
        isLoadingMore = false
    }

    private func saveBookmark() {
        guard let url = lastRequestURL else { return }
        var tagId = SpecialTagIds.invalidId
        if case .tag(let tag) = query.mode { tagId = tag.id }
        let bookmark = Bookmark(url: url.absoluteString, page: query.page, type: lastRequestType, tagId: tagId)
        Task {
            try? await container.database.addBookmark(bookmark)
            showToast("Bookmark saved")
        }
    }

    private func webURLForCurrentFeed() -> URL? {
        switch query.mode {
        case .main:
            return URL(string: "https://\(settings.siteHost)/")
        case .onlineFavorites:
            return URL(string: "https://\(settings.siteHost)/favorites/")
        case .tag(let tag):
            let slug = tag.name.replacingOccurrences(of: " ", with: "-")
            return URL(string: "https://\(settings.siteHost)/\(tag.type.singularName)/\(slug)/")
        case .search(let q, _, _, _):
            let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
            return URL(string: "https://\(settings.siteHost)/search/?q=\(encoded)")
        case .bookmark(let b):
            return URL(string: b.url)
        }
    }

    private func showToast(_ message: String) {
        withAnimation(.snappy) {
            toastMessage = message
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            withAnimation(.snappy) {
                if toastMessage == message { toastMessage = nil }
            }
        }
    }
}

private struct OnlineFavoriteSearchModifier: ViewModifier {
    let isEnabled: Bool
    @Binding var text: String
    let onSubmit: () -> Void

    func body(content: Content) -> some View {
        if isEnabled {
            content
                .searchable(text: $text, prompt: "Search online favorites")
                .onSubmit(of: .search, onSubmit)
        } else {
            content
        }
    }
}
