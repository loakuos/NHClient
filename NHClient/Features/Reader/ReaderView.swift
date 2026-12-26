import Nuke
import Photos
import SwiftUI
import UIKit

public struct ReaderView: View {
    @Environment(AppContainer.self) private var container
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    public let gallery: Gallery
    public let localFolder: LocalGallery?
    public let initialPageIndex: Int

    @State private var currentPage: Int
    @State private var showHUD: Bool = true
    @State private var pageRotations: [Int: Int] = [:]
    @State private var loadedImages: [Int: UIImage] = [:]
    @State private var showPageJumpAlert = false
    @State private var pageJumpInput = ""
    @State private var showSharePrompt = false
    @State private var sharePayload: ReaderSharePayload?
    @State private var toastMessage: String?
    @State private var prefetcher = ImagePrefetcher()

    public init(gallery: Gallery, localFolder: LocalGallery?, initialPageIndex: Int) {
        self.gallery = gallery
        self.localFolder = localFolder
        let clamped = max(0, min(initialPageIndex, max(0, gallery.data.pageCount - 1)))
        self.initialPageIndex = clamped
        self._currentPage = State(initialValue: clamped)
    }

    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            readerContent

            if showHUD {
                hudOverlay
                    .transition(.opacity)
            } else {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Text("\(currentPage + 1) / \(max(1, gallery.data.pageCount))")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .glassEffect(.clear, in: .capsule)
                            .padding(.trailing, 14)
                            .padding(.bottom, 10)
                    }
                }
                .allowsHitTesting(false)
            }

            if let toastMessage {
                VStack {
                    Spacer()
                    Text(toastMessage)
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.bottom, showHUD ? 94 : 24)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .statusBarHidden(!showHUD)
        .persistentSystemOverlays(showHUD ? .automatic : .hidden)
        .focusable()
        .onKeyPress(.leftArrow) {
            stepPage(forward: settings.useRTL)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            stepPage(forward: !settings.useRTL)
            return .handled
        }
        .onKeyPress(.space) {
            stepPage(forward: true)
            return .handled
        }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
        .alert("Go to Page", isPresented: $showPageJumpAlert) {
            TextField("1 – \(gallery.data.pageCount)", text: $pageJumpInput)
                .keyboardType(.numberPad)
            Button("Go") {
                if let num = Int(pageJumpInput.trimmingCharacters(in: .whitespaces)) {
                    let target = max(0, min(gallery.data.pageCount - 1, num - 1))
                    currentPage = target
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Share Page", isPresented: $showSharePrompt, titleVisibility: .visible) {
            Button("Image + Gallery Link") {
                prepareShare(includeText: true)
            }
            Button("Image Only") {
                prepareShare(includeText: false)
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items)
        }
        .onAppear {
            if settings.keepScreenOn {
                UIApplication.shared.isIdleTimerDisabled = true
            }
            updatePrefetchWindow(around: currentPage)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            prefetcher.stopPrefetching()
        }
        .onChange(of: currentPage) { _, newPage in
            updatePrefetchWindow(around: newPage)
        }
    }

    @ViewBuilder
    private var readerContent: some View {
        let total = gallery.data.pages.count
        if total == 0 {
            ContentUnavailableView("No Pages", systemImage: "photo")
                .preferredColorScheme(.dark)
        } else if settings.readerScrollMode == .horizontal {
            TabView(selection: $currentPage) {
                ForEach(0..<total, id: \.self) { index in
                    pageView(for: index)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .environment(\.layoutDirection, settings.useRTL ? .rightToLeft : .leftToRight)
            .ignoresSafeArea()
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 4) {
                        ForEach(0..<total, id: \.self) { index in
                            pageView(for: index)
                                .containerRelativeFrame([.horizontal, .vertical])
                                .id(index)
                                .onAppear {
                                    currentPage = index
                                }
                        }
                    }
                }
                .scrollTargetBehavior(.paging)
                .ignoresSafeArea()
                .onAppear {
                    proxy.scrollTo(currentPage, anchor: .top)
                }
                .onChange(of: currentPage) { _, target in
                    withAnimation {
                        proxy.scrollTo(target, anchor: .top)
                    }
                }
            }
        }
    }

    private func pageView(for index: Int) -> some View {
        ZoomablePageView(
            pageURL: resolvedPageURL(at: index),
            rotationDegrees: pageRotations[index] ?? 0,
            defaultZoomScale: CGFloat(settings.defaultZoomPercent) / 100.0,
            tapEdgeChangePage: settings.tapEdgeChangePage,
            onCenterTap: {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    showHUD.toggle()
                }
            },
            onEdgeTap: { isRightSide in
                let forward = settings.useRTL ? !isRightSide : isRightSide
                stepPage(forward: forward)
            },
            onImageLoaded: { img in
                loadedImages[index] = img
            }
        )
    }

    private var hudOverlay: some View {
        VStack {
            // Top Liquid Glass Bar
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.callout.weight(.semibold))
                            .frame(width: 38, height: 38)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)

                    Text(gallery.data.preferredTitle(for: settings.titleType))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: .capsule)

                    Menu {
                        Button {
                            Task {
                                try? await container.database.saveResume(galleryId: gallery.id, page: currentPage + 1)
                                showToast("Bookmarked page \(currentPage + 1)")
                            }
                        } label: {
                            Label("Bookmark Resume Page", systemImage: "bookmark.fill")
                        }

                        Button {
                            pageRotations[currentPage, default: 0] = (pageRotations[currentPage, default: 0] + 90) % 360
                        } label: {
                            Label("Rotate 90°", systemImage: "rotate.right")
                        }

                        Picker("Scroll Mode", selection: Binding(
                            get: { settings.readerScrollMode },
                            set: { settings.readerScrollMode = $0 }
                        )) {
                            ForEach(ReaderScrollMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }

                        Button {
                            saveCurrentPageToPhotos()
                        } label: {
                            Label("Save Page to Photos", systemImage: "square.and.arrow.down")
                        }

                        Button {
                            if gallery.id > 0 {
                                showSharePrompt = true
                            } else {
                                prepareShare(includeText: false)
                            }
                        } label: {
                            Label("Share Page", systemImage: "square.and.arrow.up")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.callout.weight(.semibold))
                            .frame(width: 38, height: 38)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)

            Spacer()

            // Bottom Liquid Glass Scrubber
            let total = max(1, gallery.data.pageCount)
            GlassEffectContainer(spacing: 10) {
                VStack(spacing: 10) {
                    HStack(spacing: 12) {
                        Button {
                            stepPage(forward: settings.useRTL)
                        } label: {
                            Image(systemName: "chevron.backward")
                                .font(.callout.weight(.semibold))
                                .frame(width: 36, height: 36)
                        }
                        .glassEffect(.regular.interactive(), in: .circle)

                        Slider(
                            value: Binding(
                                get: { Double(currentPage) },
                                set: { currentPage = Int($0.rounded()) }
                            ),
                            in: 0...Double(max(0, total - 1)),
                            step: 1
                        )
                        .environment(\.layoutDirection, settings.useRTL ? .rightToLeft : .leftToRight)

                        Button {
                            stepPage(forward: !settings.useRTL)
                        } label: {
                            Image(systemName: "chevron.forward")
                                .font(.callout.weight(.semibold))
                                .frame(width: 36, height: 36)
                        }
                        .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .glassEffect(.regular, in: .capsule)

                    Button {
                        pageJumpInput = String(currentPage + 1)
                        showPageJumpAlert = true
                    } label: {
                        Text("\(currentPage + 1) / \(total)")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                    }
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 16)
        }
    }

    private func resolvedPageURL(at index: Int) -> URL? {
        if let localFolder, localFolder.pageFiles.indices.contains(index) {
            return localFolder.pageFiles[index]
        }
        guard gallery.data.pages.indices.contains(index) else { return nil }
        let page = gallery.data.pages[index]
        let policy = container.networkPolicy.effectiveDataUsage(settings: settings)
        switch policy {
        case .none: return nil
        case .thumbnail: return page.effectiveThumbnailURL
        case .full: return page.imageURL
        }
    }

    private func stepPage(forward: Bool) {
        let total = gallery.data.pages.count
        guard total > 0 else { return }
        if forward && currentPage < total - 1 {
            withAnimation(.snappy) { currentPage += 1 }
        } else if !forward && currentPage > 0 {
            withAnimation(.snappy) { currentPage -= 1 }
        }
    }

    private func updatePrefetchWindow(around index: Int) {
        let limit = max(1, settings.offscreenPageLimit)
        let total = gallery.data.pages.count
        guard total > 0 else { return }

        let low = max(0, index - limit)
        let high = min(total - 1, index + limit)
        var nearURLs: [URL] = []
        for idx in low...high {
            if let url = resolvedPageURL(at: idx), !url.isFileURL {
                nearURLs.append(url)
            }
        }
        let nearSet = Set(nearURLs)
        var farURLs: [URL] = []
        for idx in 0..<total where idx < low || idx > high {
            if let url = resolvedPageURL(at: idx), !url.isFileURL, !nearSet.contains(url) {
                farURLs.append(url)
            }
        }
        if !farURLs.isEmpty {
            prefetcher.stopPrefetching(with: farURLs)
        }
        if !nearURLs.isEmpty {
            prefetcher.startPrefetching(with: nearURLs)
        }
    }

    private func saveCurrentPageToPhotos() {
        guard let image = loadedImages[currentPage] else {
            showToast("Page image is still loading")
            return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                Task { @MainActor in
                    showToast("Photo Library permission denied")
                }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            } completionHandler: { success, _ in
                Task { @MainActor in
                    showToast(success ? "Saved page to Photos" : "Failed to save page")
                }
            }
        }
    }

    private func prepareShare(includeText: Bool) {
        guard let image = loadedImages[currentPage] else {
            showToast("Page image is still loading")
            return
        }
        var items: [Any] = [image]
        if includeText {
            let text = "\(gallery.data.preferredTitle(for: settings.titleType))\n\(gallery.pageWebURL(pageNumber: currentPage + 1, host: settings.siteHost).absoluteString)"
            items.append(text)
        }
        sharePayload = ReaderSharePayload(items: items)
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

private struct ReaderSharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

public struct ActivityShareSheet: UIViewControllerRepresentable {
    public let items: [Any]

    public init(items: [Any]) {
        self.items = items
    }

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
