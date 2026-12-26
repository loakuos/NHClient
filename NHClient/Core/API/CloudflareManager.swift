import Foundation
import Observation
import SwiftUI
import WebKit

@MainActor
@Observable
public final class CloudflareManager {
    public var isPresentingChallenge: Bool = false
    public var challengeURL: URL = URL(string: "https://nhentai.net/")!
    public var resolvedUserAgent: String?

    private var waiters: [CheckedContinuation<Bool, Never>] = []

    public init() {}

    public func requestVerification(for host: String) async -> Bool {
        if let url = URL(string: "https://\(host)/") {
            challengeURL = url
        }
        return await withCheckedContinuation { continuation in
            waiters.append(continuation)
            if !isPresentingChallenge {
                isPresentingChallenge = true
            }
        }
    }

    public func completeChallenge(succeeded: Bool, cookies: [HTTPCookie] = [], userAgent: String? = nil) {
        if let userAgent, !userAgent.isEmpty {
            resolvedUserAgent = userAgent
        }
        for cookie in cookies {
            HTTPCookieStorage.shared.setCookie(cookie)
        }
        isPresentingChallenge = false
        let currentWaiters = waiters
        waiters.removeAll()
        for waiter in currentWaiters {
            waiter.resume(returning: succeeded)
        }
    }
}

public struct CloudflareChallengeSheet: View {
    @Bindable var manager: CloudflareManager

    public init(manager: CloudflareManager) {
        self.manager = manager
    }

    public var body: some View {
        NavigationStack {
            CloudflareWebView(url: manager.challengeURL) { cookies, userAgent in
                manager.completeChallenge(succeeded: true, cookies: cookies, userAgent: userAgent)
            }
            .navigationTitle("Verification Required")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        manager.completeChallenge(succeeded: false)
                    }
                }
            }
        }
    }
}

private struct CloudflareWebView: UIViewRepresentable {
    let url: URL
    let onClearanceCaptured: @MainActor ([HTTPCookie], String?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onClearanceCaptured: onClearanceCaptured)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        let onClearanceCaptured: @MainActor ([HTTPCookie], String?) -> Void
        private var finished = false

        init(onClearanceCaptured: @escaping @MainActor ([HTTPCookie], String?) -> Void) {
            self.onClearanceCaptured = onClearanceCaptured
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView, !self.finished else { return }
                let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
                let hasClearance = cookies.contains { $0.name == "cf_clearance" }
                if hasClearance {
                    let ua = try? await webView.evaluateJavaScript("navigator.userAgent") as? String
                    guard !self.finished else { return }
                    self.finished = true
                    self.onClearanceCaptured(cookies, ua)
                }
            }
        }
    }
}
