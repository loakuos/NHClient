import NukeUI
import SafariServices
import SwiftUI

public struct CommentsSheetView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    public let galleryId: Int
    public let webURL: URL

    @State private var comments: [Comment] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showSafari = false

    public init(galleryId: Int, webURL: URL) {
        self.galleryId = galleryId
        self.webURL = webURL
    }

    public var body: some View {
        NavigationStack {
            Group {
                if isLoading && comments.isEmpty {
                    ProgressView("Loading comments…")
                } else if let errorMessage, comments.isEmpty {
                    ContentUnavailableView {
                        Label("Unable to Load Comments", systemImage: "bubble.left.and.exclamationmark.bubble.right")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("Retry") { Task { await fetch() } }
                            .buttonStyle(.glassProminent)
                    }
                } else if comments.isEmpty {
                    ContentUnavailableView(
                        "No Comments Yet",
                        systemImage: "bubble.left",
                        description: Text("Be the first to comment on the website.")
                    )
                } else {
                    List(comments) { comment in
                        HStack(alignment: .top, spacing: 12) {
                            if let avatar = comment.poster.avatarURL {
                                LazyImage(url: avatar) { state in
                                    if let img = state.image {
                                        img.resizable().scaledToFill()
                                    } else {
                                        Image(systemName: "person.circle.fill")
                                            .resizable()
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .frame(width: 38, height: 38)
                                .clipShape(Circle())
                            } else {
                                Image(systemName: "person.circle.fill")
                                    .font(.system(size: 36))
                                    .foregroundStyle(.secondary)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(comment.poster.username)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(comment.postDate.formatted(.relative(presentation: .named)))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Text(comment.body)
                                    .font(.body)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listStyle(.plain)
                    .refreshable {
                        await fetch()
                    }
                }
            }
            .navigationTitle("Comments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSafari = true
                    } label: {
                        Label("Post on Web", systemImage: "safari")
                    }
                }
            }
            .sheet(isPresented: $showSafari) {
                SafariSheetView(url: webURL)
            }
        }
        .task {
            await fetch()
        }
    }

    private func fetch() async {
        isLoading = true
        errorMessage = nil
        do {
            comments = try await container.api.fetchComments(galleryId: galleryId, host: settings.siteHost)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

public struct SafariSheetView: UIViewControllerRepresentable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    public func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}
