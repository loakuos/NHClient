import SwiftUI

public struct LibraryHubView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    @State private var recentHistory: [HistoryEntry] = []

    public init() {}

    public var body: some View {
        List {
            Section("Collections") {
                NavigationLink(value: AppRoute.favorites) {
                    Label("Favorites", systemImage: "heart.fill")
                        .foregroundStyle(.primary, .pink)
                }

                if settings.hasValidApiKey {
                    NavigationLink(value: AppRoute.feed(FeedQuery(mode: .onlineFavorites(query: ""), page: 1))) {
                        Label("Online Favorites", systemImage: "star.fill")
                            .foregroundStyle(.primary, .yellow)
                    }
                }

                NavigationLink(value: AppRoute.downloads) {
                    HStack {
                        Label("Downloads", systemImage: "arrow.down.circle.fill")
                            .foregroundStyle(.primary, .blue)
                        Spacer()
                        let active = container.downloadManager.activeDownloads.count
                        let local = container.downloadManager.localGalleries.count
                        if active > 0 {
                            Text("\(active) active")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .glassEffect(.regular, in: .capsule)
                        } else if local > 0 {
                            Text("\(local)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                NavigationLink(value: AppRoute.statuses) {
                    Label("Statuses", systemImage: "tag.circle.fill")
                        .foregroundStyle(.primary, .purple)
                }
            }

            Section("Discovery & Filtering") {
                NavigationLink(value: AppRoute.tagFilter(nil)) {
                    Label("Tag Filter Manager", systemImage: "number.square.fill")
                        .foregroundStyle(.primary, .teal)
                }

                NavigationLink(value: AppRoute.bookmarks) {
                    Label("Bookmarks", systemImage: "bookmark.fill")
                        .foregroundStyle(.primary, .orange)
                }

                NavigationLink(value: AppRoute.history) {
                    Label("History", systemImage: "clock.fill")
                        .foregroundStyle(.primary, .indigo)
                }
            }

            if !recentHistory.isEmpty {
                Section("Recently Viewed") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(recentHistory.prefix(10)) { entry in
                                NavigationLink(value: AppRoute.galleryId(entry.id, initialPage: nil)) {
                                    GalleryCardView(
                                        title: entry.title,
                                        coverURL: entry.thumbnailURL,
                                        status: container.statusColorMap[entry.id],
                                        showTitle: settings.showTitles,
                                        dataUsage: container.networkPolicy.effectiveDataUsage(settings: settings)
                                    )
                                    .frame(width: 112)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                }
            }
        }
        .navigationTitle("Library")
        .task {
            container.downloadManager.refreshLocalLibrary()
            recentHistory = (try? await container.database.fetchHistory()) ?? []
        }
    }
}
