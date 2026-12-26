import SwiftUI

@main
struct NHClientApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootTabView()
                    .environment(container)
                    .environment(container.settings)
                    .appThemeCanvas(container.settings.theme)
                    .sheet(isPresented: Bindable(container.cloudflare).isPresentingChallenge) {
                        CloudflareChallengeSheet(manager: container.cloudflare)
                    }
                    .sheet(item: $container.availableUpdate) { release in
                        UpdateAvailableSheet(release: release)
                    }

                if container.settings.hideInAppSwitcher && scenePhase != .active {
                    PrivacyBlurOverlay()
                        .transition(.opacity)
                }

                if container.lockManager.isLocked {
                    AppLockView(lockManager: container.lockManager)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: scenePhase)
            .animation(.easeInOut(duration: 0.2), value: container.lockManager.isLocked)
            .task {
                await container.bootstrap()
            }
            .onOpenURL { url in
                container.handleIncomingURL(url)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    container.lockManager.lockIfRequired(settings: container.settings)
                }
            }
        }
    }
}

private struct UpdateAvailableSheet: View {
    let release: AppReleaseInfo
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label("Version \(release.tagName) Available", systemImage: "arrow.down.circle.fill")
                        .font(.title3.bold())
                    if !release.notes.isEmpty {
                        Text(release.notes)
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    VStack(spacing: 12) {
                        if let ipa = release.ipaDownloadURL {
                            Link(destination: ipa) {
                                Label("Download IPA", systemImage: "arrow.down.doc.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glassProminent)
                        }
                        Link(destination: release.htmlURL) {
                            Label("View on GitHub", systemImage: "safari")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                    }
                }
                .padding()
            }
            .navigationTitle("Update Available")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Later") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
