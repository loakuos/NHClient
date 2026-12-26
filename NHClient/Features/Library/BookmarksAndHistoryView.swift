import SwiftUI

public struct BookmarksView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    @State private var bookmarks: [Bookmark] = []

    public init() {}

    public var body: some View {
        Group {
            if bookmarks.isEmpty {
                ContentUnavailableView(
                    "No Bookmarks",
                    systemImage: "bookmark",
                    description: Text("Save any feed, tag, or search page from the overflow menu.")
                )
            } else {
                List {
                    ForEach(bookmarks) { bookmark in
                        NavigationLink(
                            value: AppRoute.feed(
                                FeedQuery(
                                    mode: .bookmark(bookmark),
                                    page: bookmark.page,
                                    sort: settings.sortType,
                                    language: settings.onlyLanguage
                                )
                            )
                        ) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(bookmark.displayTitle)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(2)
                                Text("Page \(bookmark.page)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                Task {
                                    try? await container.database.deleteBookmark(url: bookmark.url)
                                    await reload()
                                }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Bookmarks")
        .task {
            await reload()
        }
    }

    private func reload() async {
        bookmarks = (try? await container.database.fetchBookmarks()) ?? []
    }
}

public struct HistoryView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    @State private var entries: [HistoryEntry] = []
    @State private var showClearConfirm = false

    public init() {}

    public var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let cols = max(1, isLandscape ? settings.colLandHistory : settings.colPortHistory)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: cols)
            let dataUsage = container.networkPolicy.effectiveDataUsage(settings: settings)

            ScrollView {
                if entries.isEmpty {
                    ContentUnavailableView(
                        "No Reading History",
                        systemImage: "clock",
                        description: Text("Galleries you open will appear here.")
                    )
                    .frame(minHeight: 340)
                } else {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(entries) { entry in
                            NavigationLink(value: AppRoute.galleryId(entry.id, initialPage: nil)) {
                                GalleryCardView(
                                    title: entry.title,
                                    coverURL: entry.thumbnailURL,
                                    status: container.statusColorMap[entry.id],
                                    showTitle: settings.showTitles,
                                    dataUsage: dataUsage
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
            }
        }
        .navigationTitle("History")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    showClearConfirm = true
                } label: {
                    Image(systemName: "trash")
                }
                .disabled(entries.isEmpty)
            }
        }
        .confirmationDialog("Clear all reading history?", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("Clear History", role: .destructive) {
                Task {
                    try? await container.database.clearHistory()
                    entries = []
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .task {
            entries = (try? await container.database.fetchHistory()) ?? []
        }
    }
}
