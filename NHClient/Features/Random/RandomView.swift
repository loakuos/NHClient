import NukeUI
import SwiftUI

public struct RandomView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings

    @State private var currentGallery: Gallery?
    @State private var preloadedQueue: [Gallery] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var isLocalFavorite = false
    @State private var censorRevealed = false
    @Namespace private var glassNamespace

    public init() {}

    public var body: some View {
        ZStack {
            if let gallery = currentGallery {
                ambientBackdrop(for: gallery)
                randomCard(for: gallery)
            } else if isLoading {
                ProgressView("Finding random gallery…")
            } else if let errorMessage {
                ContentUnavailableView {
                    Label("Unable to Load Random Gallery", systemImage: "shuffle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Try Again") {
                        Task { await loadNext() }
                    }
                    .buttonStyle(.glassProminent)
                }
            } else {
                ContentUnavailableView {
                    Label("Discover Random", systemImage: "shuffle")
                } description: {
                    Text("Tap Shuffle to load a random gallery.")
                } actions: {
                    Button("Shuffle") {
                        Task { await loadNext() }
                    }
                    .buttonStyle(.glassProminent)
                }
            }
        }
        .navigationTitle("Random")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if currentGallery == nil {
                await loadNext()
            }
        }
    }

    @ViewBuilder
    private func ambientBackdrop(for gallery: Gallery) -> some View {
        if let cover = gallery.data.cover?.effectiveThumbnailURL {
            LazyImage(url: cover) { state in
                if let img = state.image {
                    img
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 50)
                        .opacity(0.35)
                }
            }
            .ignoresSafeArea()
        }
    }

    private func randomCard(for gallery: Gallery) -> some View {
        let isCensored = !censorRevealed && gallery.data.tags.containsAny(
            avoidedIds: container.avoidedTagIds,
            avoidedNames: container.avoidedTagNames
        )
        return VStack(spacing: 16) {
            NavigationLink(value: AppRoute.gallery(gallery, initialPage: nil)) {
                ZStack {
                    if let cover = gallery.data.cover?.effectiveThumbnailURL {
                        LazyImage(url: cover) { state in
                            if let img = state.image {
                                img.resizable().scaledToFit()
                            } else {
                                ProgressView()
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .shadow(radius: 18)
                    }

                    if isCensored {
                        CensorOverlayView {
                            withAnimation(.snappy) { censorRevealed = true }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                }
                .frame(maxHeight: 460)
            }
            .buttonStyle(.plain)

            VStack(spacing: 6) {
                Text(gallery.data.preferredTitle(for: settings.titleType))
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)

                HStack(spacing: 12) {
                    Text(gallery.language.flagEmoji)
                    Label("\(gallery.data.pageCount) pages", systemImage: "doc.on.doc")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("#\(gallery.id)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal)

            GlassEffectContainer(spacing: 14) {
                HStack(spacing: 14) {
                    Button {
                        toggleFavorite(gallery)
                    } label: {
                        Image(systemName: isLocalFavorite ? "heart.fill" : "heart")
                            .font(.title3)
                            .foregroundStyle(isLocalFavorite ? .pink : .primary)
                            .frame(width: 50, height: 50)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)
                    .glassEffectID("random_fav", in: glassNamespace)

                    Button {
                        Task { await loadNext() }
                    } label: {
                        HStack(spacing: 8) {
                            if isLoading {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "shuffle")
                            }
                            Text("Shuffle")
                                .font(.headline)
                        }
                        .padding(.horizontal, 22)
                        .frame(height: 50)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(isLoading)
                    .glassEffectID("random_shuffle", in: glassNamespace)

                    ShareLink(item: gallery.webURL(host: settings.siteHost)) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.title3)
                            .frame(width: 50, height: 50)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)
                    .glassEffectID("random_share", in: glassNamespace)
                }
            }
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 20)
    }

    private func loadNext() async {
        censorRevealed = false
        errorMessage = nil

        if !preloadedQueue.isEmpty {
            let next = preloadedQueue.removeFirst()
            currentGallery = next
            isLocalFavorite = (try? await container.database.isLocalFavorite(galleryId: next.id)) ?? false
            prefetchQueue()
            return
        }

        isLoading = true
        do {
            let fetched = try await container.api.fetchRandom(favorite: false, host: settings.siteHost)
            currentGallery = fetched
            isLocalFavorite = (try? await container.database.isLocalFavorite(galleryId: fetched.id)) ?? false
            prefetchQueue()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func prefetchQueue() {
        let host = settings.siteHost
        Task {
            while preloadedQueue.count < 2 {
                if let next = try? await container.api.fetchRandom(favorite: false, host: host) {
                    preloadedQueue.append(next)
                } else {
                    break
                }
            }
        }
    }

    private func toggleFavorite(_ gallery: Gallery) {
        let target = !isLocalFavorite
        isLocalFavorite = target
        Task {
            if target {
                try? await container.database.addLocalFavorite(gallery)
            } else {
                try? await container.database.removeLocalFavorite(galleryId: gallery.id)
            }
        }
    }
}
