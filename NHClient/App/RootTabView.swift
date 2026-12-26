import SwiftUI

public enum AppTab: Hashable {
    case browse
    case library
    case random
    case settings
    case search
}

public enum AppRoute: Hashable {
    case galleryId(Int, initialPage: Int?)
    case gallery(Gallery, initialPage: Int?)
    case localGallery(LocalGallery)
    case feed(FeedQuery)
    case tagFilter(TagType?)
    case favorites
    case downloads
    case statuses
    case bookmarks
    case history
}

public struct RootTabView: View {
    @Environment(AppContainer.self) private var container
    @State private var selectedTab: AppTab = .browse
    @State private var browsePath = NavigationPath()
    @State private var libraryPath = NavigationPath()
    @State private var searchPath = NavigationPath()
    @State private var searchText = ""

    public init() {}

    public var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Browse", systemImage: "books.vertical.fill", value: AppTab.browse) {
                NavigationStack(path: $browsePath) {
                    BrowseView()
                        .navigationDestination(for: AppRoute.self) { route in
                            routeDestination(route)
                        }
                }
            }

            Tab("Library", systemImage: "square.stack.fill", value: AppTab.library) {
                NavigationStack(path: $libraryPath) {
                    LibraryHubView()
                        .navigationDestination(for: AppRoute.self) { route in
                            routeDestination(route)
                        }
                }
            }

            Tab("Random", systemImage: "shuffle", value: AppTab.random) {
                NavigationStack {
                    RandomView()
                        .navigationDestination(for: AppRoute.self) { route in
                            routeDestination(route)
                        }
                }
            }

            Tab("Settings", systemImage: "gearshape.fill", value: AppTab.settings) {
                NavigationStack {
                    SettingsView()
                        .navigationDestination(for: AppRoute.self) { route in
                            routeDestination(route)
                        }
                }
            }

            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                NavigationStack(path: $searchPath) {
                    SearchView(searchText: $searchText)
                        .navigationDestination(for: AppRoute.self) { route in
                            routeDestination(route)
                        }
                }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .onChange(of: container.pendingDeepLink) { _, target in
            guard let target else { return }
            handleDeepLink(target)
            container.pendingDeepLink = nil
        }
    }

    @ViewBuilder
    private func routeDestination(_ route: AppRoute) -> some View {
        switch route {
        case .galleryId(let id, let initialPage):
            GalleryDetailView(galleryId: id, initialPage: initialPage)
        case .gallery(let gallery, let initialPage):
            GalleryDetailView(gallery: gallery, initialPage: initialPage)
        case .localGallery(let local):
            GalleryDetailView(localGallery: local)
        case .feed(let query):
            FeedView(initialQuery: query)
        case .tagFilter(let initialTab):
            TagFilterView(initialTab: initialTab)
        case .favorites:
            FavoritesView()
        case .downloads:
            DownloadsView()
        case .statuses:
            StatusViewerView()
        case .bookmarks:
            BookmarksView()
        case .history:
            HistoryView()
        }
    }

    private func handleDeepLink(_ target: DeepLinkTarget) {
        switch target {
        case .gallery(let id, let page):
            selectedTab = .browse
            browsePath.append(AppRoute.galleryId(id, initialPage: page))
        case .feed(let query):
            selectedTab = .browse
            browsePath.append(AppRoute.feed(query))
        case .random:
            selectedTab = .random
        case .tagFilter(let tab):
            selectedTab = .library
            libraryPath.append(AppRoute.tagFilter(tab))
        case .localFavorites:
            selectedTab = .library
            libraryPath.append(AppRoute.favorites)
        }
    }
}
