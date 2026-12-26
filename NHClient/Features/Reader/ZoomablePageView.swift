import ImageIO
import Nuke
import SwiftUI
import UIKit

public struct ZoomablePageView: View {
    public let pageURL: URL?
    public let rotationDegrees: Int
    public let defaultZoomScale: CGFloat
    public let tapEdgeChangePage: Bool
    public let onCenterTap: () -> Void
    public let onEdgeTap: (Bool) -> Void
    public let onImageLoaded: ((UIImage) -> Void)?

    @State private var loadedImage: UIImage?
    @State private var isLoading = false
    @State private var failed = false
    @State private var reloadToken = UUID()

    public init(
        pageURL: URL?,
        rotationDegrees: Int,
        defaultZoomScale: CGFloat,
        tapEdgeChangePage: Bool,
        onCenterTap: @escaping () -> Void,
        onEdgeTap: @escaping (Bool) -> Void,
        onImageLoaded: ((UIImage) -> Void)? = nil
    ) {
        self.pageURL = pageURL
        self.rotationDegrees = rotationDegrees
        self.defaultZoomScale = defaultZoomScale
        self.tapEdgeChangePage = tapEdgeChangePage
        self.onCenterTap = onCenterTap
        self.onEdgeTap = onEdgeTap
        self.onImageLoaded = onImageLoaded
    }

    public var body: some View {
        ZStack {
            Color.black
            if let loadedImage {
                ZoomableScrollImageRepresentable(
                    image: rotatedImage(loadedImage, degrees: rotationDegrees),
                    defaultZoomScale: defaultZoomScale,
                    tapEdgeChangePage: tapEdgeChangePage,
                    onCenterTap: onCenterTap,
                    onEdgeTap: onEdgeTap
                )
            } else if failed {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Button("Retry") {
                        reloadToken = UUID()
                    }
                    .buttonStyle(.glassProminent)
                }
            } else {
                ProgressView()
                    .tint(.white)
            }
        }
        .task(id: "\(pageURL?.absoluteString ?? "nil")_\(reloadToken)") {
            await load()
        }
    }

    private func load() async {
        guard let pageURL else {
            failed = true
            return
        }
        isLoading = true
        failed = false
        do {
            let image: UIImage?
            if pageURL.isFileURL {
                let url = pageURL
                image = await Task.detached(priority: .userInitiated) {
                    Self.decodeAnimatedOrStaticImage(from: try? Data(contentsOf: url))
                }.value
            } else {
                let (data, _) = try await ImagePipeline.shared.data(for: ImageRequest(url: pageURL))
                image = await Task.detached(priority: .userInitiated) {
                    Self.decodeAnimatedOrStaticImage(from: data)
                }.value
            }
            if let image {
                loadedImage = image
                onImageLoaded?(image)
            } else {
                failed = true
            }
        } catch {
            if !Task.isCancelled {
                failed = true
            }
        }
        isLoading = false
    }

    private func rotatedImage(_ image: UIImage, degrees: Int) -> UIImage {
        let normalized = ((degrees % 360) + 360) % 360
        guard normalized != 0 else { return image }
        let radians = CGFloat(normalized) * .pi / 180
        let newSize: CGSize = (normalized == 90 || normalized == 270)
            ? CGSize(width: image.size.height, height: image.size.width)
            : image.size
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = image.scale
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        return renderer.image { ctx in
            ctx.cgContext.translateBy(x: newSize.width / 2, y: newSize.height / 2)
            ctx.cgContext.rotate(by: radians)
            image.draw(in: CGRect(
                x: -image.size.width / 2,
                y: -image.size.height / 2,
                width: image.size.width,
                height: image.size.height
            ))
        }
    }

    nonisolated private static func decodeAnimatedOrStaticImage(from data: Data?) -> UIImage? {
        guard let data, !data.isEmpty else { return nil }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return UIImage(data: data)
        }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else {
            return UIImage(data: data)
        }
        var frames: [UIImage] = []
        var totalDuration: TimeInterval = 0
        for index in 0..<count {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(UIImage(cgImage: cgImage))
            let delay = frameDuration(source: source, index: index)
            totalDuration += delay
        }
        guard !frames.isEmpty else { return UIImage(data: data) }
        return UIImage.animatedImage(with: frames, duration: max(totalDuration, 0.1))
    }

    nonisolated private static func frameDuration(source: CGImageSource, index: Int) -> TimeInterval {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] else {
            return 0.1
        }
        if let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
            if let unclamped = gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double, unclamped > 0 {
                return unclamped
            }
            if let delay = gif[kCGImagePropertyGIFDelayTime] as? Double, delay > 0 {
                return delay
            }
        }
        if let webp = props[kCGImagePropertyWebPDictionary] as? [CFString: Any] {
            if let unclamped = webp[kCGImagePropertyWebPUnclampedDelayTime] as? Double, unclamped > 0 {
                return unclamped
            }
            if let delay = webp[kCGImagePropertyWebPDelayTime] as? Double, delay > 0 {
                return delay
            }
        }
        return 0.1
    }
}

private struct ZoomableScrollImageRepresentable: UIViewRepresentable {
    let image: UIImage
    let defaultZoomScale: CGFloat
    let tapEdgeChangePage: Bool
    let onCenterTap: () -> Void
    let onEdgeTap: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            tapEdgeChangePage: tapEdgeChangePage,
            onCenterTap: onCenterTap,
            onEdgeTap: onEdgeTap
        )
    }

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.backgroundColor = .black
        scrollView.delegate = context.coordinator
        scrollView.minimumZoomScale = 1.0
        scrollView.maximumZoomScale = 8.0
        scrollView.bouncesZoom = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never

        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = true
        scrollView.addSubview(imageView)

        context.coordinator.scrollView = scrollView
        context.coordinator.imageView = imageView

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1
        singleTap.require(toFail: doubleTap)
        scrollView.addGestureRecognizer(singleTap)

        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        context.coordinator.tapEdgeChangePage = tapEdgeChangePage
        context.coordinator.onCenterTap = onCenterTap
        context.coordinator.onEdgeTap = onEdgeTap

        guard let imageView = context.coordinator.imageView else { return }
        let imageChanged = imageView.image !== image
        if imageChanged {
            imageView.image = image
        }

        let bounds = scrollView.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        if imageView.frame.size != bounds.size || imageChanged {
            scrollView.setZoomScale(1.0, animated: false)
            imageView.frame = CGRect(origin: .zero, size: bounds.size)
            scrollView.contentSize = bounds.size

            // Match NClientV3's ZoomFragment.calculateScaleFactor for tall vertical strips
            let targetScale = computeInitialScale(imageSize: image.size, containerSize: bounds.size)
            if targetScale > 1.01 {
                scrollView.setZoomScale(targetScale, animated: false)
                scrollView.contentOffset = .zero
            }
        }
    }

    private func computeInitialScale(imageSize: CGSize, containerSize: CGSize) -> CGFloat {
        guard imageSize.width > 0, imageSize.height > 0, containerSize.height > 0 else {
            return max(1.0, min(8.0, defaultZoomScale))
        }
        if imageSize.height < imageSize.width * 2 {
            return max(1.0, min(8.0, defaultZoomScale))
        }
        let stripScale = (containerSize.width * imageSize.height) / (containerSize.height * imageSize.width)
        return max(1.0, min(8.0, max(defaultZoomScale, floor(stripScale))))
    }

    @MainActor
    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var scrollView: UIScrollView?
        weak var imageView: UIImageView?
        var tapEdgeChangePage: Bool
        var onCenterTap: () -> Void
        var onEdgeTap: (Bool) -> Void

        init(tapEdgeChangePage: Bool, onCenterTap: @escaping () -> Void, onEdgeTap: @escaping (Bool) -> Void) {
            self.tapEdgeChangePage = tapEdgeChangePage
            self.onCenterTap = onCenterTap
            self.onEdgeTap = onEdgeTap
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            imageView
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            guard let imageView else { return }
            let offsetX = max((scrollView.bounds.width - scrollView.contentSize.width) * 0.5, 0)
            let offsetY = max((scrollView.bounds.height - scrollView.contentSize.height) * 0.5, 0)
            imageView.center = CGPoint(
                x: scrollView.contentSize.width * 0.5 + offsetX,
                y: scrollView.contentSize.height * 0.5 + offsetY
            )
        }

        @objc func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
            guard let scrollView, let imageView else { return }
            if scrollView.zoomScale > 1.05 {
                scrollView.setZoomScale(1.0, animated: true)
            } else {
                let point = gesture.location(in: imageView)
                let targetScale: CGFloat = 2.5
                let width = scrollView.bounds.width / targetScale
                let height = scrollView.bounds.height / targetScale
                let rect = CGRect(x: point.x - width / 2, y: point.y - height / 2, width: width, height: height)
                scrollView.zoom(to: rect, animated: true)
            }
        }

        @objc func handleSingleTap(_ gesture: UITapGestureRecognizer) {
            guard let scrollView else { return }
            let loc = gesture.location(in: scrollView)
            let ratio = loc.x / max(1, scrollView.bounds.width)
            if tapEdgeChangePage && (ratio < 0.2 || ratio > 0.8) {
                onEdgeTap(ratio > 0.8)
            } else {
                onCenterTap()
            }
        }
    }
}
