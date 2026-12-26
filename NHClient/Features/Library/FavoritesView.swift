import SwiftUI

public struct FavoritesView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    @State private var galleries: [Gallery] = []
    @State private var totalCount: Int = 0
    @State private var currentPage: Int = 1
    @State private var searchText: String = ""
    @State private var sortByTitle: Bool = false
    @State private var randomGallery: Gallery?
    @State private var showDownloadAllConfirm = false
    @State private var toastMessage: String?

    private let perPage = 24

    public init() {}

    public var body: some View {
        let totalPages = max(1, Int(ceil(Double(totalCount) / Double(perPage))))
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let cols = max(1, isLandscape ? settings.colLandFavorite : settings.colPortFavorite)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: cols)
            let dataUsage = container.networkPolicy.effectiveDataUsage(settings: settings)

            ZStack(alignment: .bottom) {
                ScrollView {
                    if galleries.isEmpty {
                        ContentUnavailableView(
                            "No Local Favorites",
                            systemImage: "heart",
                            description: Text("Tap the heart icon on any gallery to save it to your local favorites.")
                        )
                        .frame(minHeight: 340)
                    } else {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(galleries) { gallery in
                                NavigationLink(value: AppRoute.gallery(gallery, initialPage: nil)) {
                                    GalleryCardView(
                                        title: gallery.data.preferredTitle(for: settings.titleType),
                                        coverURL: gallery.data.thumbnail?.effectiveThumbnailURL ?? gallery.data.cover?.effectiveThumbnailURL,
                                        language: gallery.language,
                                        pageCount: gallery.data.pageCount,
                                        status: container.statusColorMap[gallery.id],
                                        showTitle: settings.showTitles,
                                        dataUsage: dataUsage
                                    )
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button {
                                        container.downloadManager.enqueue(gallery: gallery)
                                        showToast("Queued download")
                                    } label: {
                                        Label("Download", systemImage: "arrow.down.circle")
                                    }
                                    Button(role: .destructive) {
                                        Task {
                                            try? await container.database.removeLocalFavorite(galleryId: gallery.id)
                                            await reload()
                                        }
                                    } label: {
                                        Label("Remove Favorite", systemImage: "heart.slash")
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                        .padding(.bottom, settings.infiniteScrollFavorite ? 24 : 76)
                    }
                }
                .refreshable {
                    await reload()
                }

                if !settings.infiniteScrollFavorite && totalPages > 1 {
                    FloatingPageSwitcher(currentPage: currentPage, totalPages: totalPages) { newPage in
                        currentPage = newPage
                        Task { await reload() }
                    }
                    .padding(.bottom, 12)
                }

                if let toastMessage {
                    Text(toastMessage)
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.bottom, settings.infiniteScrollFavorite ? 16 : 64)
                }
            }
        }
        .navigationTitle("Favorites")
        .searchable(text: $searchText, prompt: "Search favorites")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 12) {
                    Button {
                        randomGallery = galleries.randomElement()
                    } label: {
                        Image(systemName: "shuffle")
                    }
                    .disabled(galleries.isEmpty)

                    Button {
                        sortByTitle.toggle()
                        Task { await reload() }
                    } label: {
                        Image(systemName: sortByTitle ? "textformat.abc" : "clock")
                    }

                    Menu {
                        Button {
                            showDownloadAllConfirm = true
                        } label: {
                            Label("Download Page", systemImage: "arrow.down.circle")
                        }
                        .disabled(galleries.isEmpty)

                        if let url = URL(string: "https://\(settings.siteHost)/favorites/") {
                            Link(destination: url) {
                                Label("Open Online Favorites in Safari", systemImage: "safari")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .confirmationDialog("Download all visible favorites?", isPresented: $showDownloadAllConfirm, titleVisibility: .visible) {
            Button("Download \(galleries.count) Galleries") {
                for g in galleries { container.downloadManager.enqueue(gallery: g) }
                showToast("Queued \(galleries.count) downloads")
            }
            Button("Cancel", role: .cancel) {}
        }
        .navigationDestination(item: $randomGallery) { gallery in
            GalleryDetailView(gallery: gallery)
        }
        .task(id: "\(searchText)_\(currentPage)_\(sortByTitle)") {
            await reload()
        }
    }

    private func reload() async {
        let pageParam: Int? = settings.infiniteScrollFavorite ? nil : currentPage
        if let result = try? await container.database.fetchLocalFavorites(
            query: searchText,
            sortByTitle: sortByTitle,
            page: pageParam,
            perPage: perPage,
            host: settings.siteHost
        ) {
            galleries = result.galleries
            totalCount = result.totalCount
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
