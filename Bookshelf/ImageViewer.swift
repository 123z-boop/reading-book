import SwiftUI
import UIKit
import ImageIO

struct ImageSelection: Identifiable {
    let id = UUID()
    let names: [String]
    let index: Int
}

struct ImageViewer: View {
    let names: [String]
    @State private var selection: Int
    @Environment(\.dismiss) private var dismiss

    init(names: [String], initialIndex: Int) {
        self.names = names
        _selection = State(initialValue: max(0, min(initialIndex, names.count - 1)))
    }
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $selection) {
                ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                    ZoomableImage(name: name, index: index).tag(index)
                }
            }.tabViewStyle(.page(indexDisplayMode: .never))
            VStack {
                HStack {
                    Text("\(names.isEmpty ? 0 : selection + 1) / \(names.count)")
                        .font(.subheadline.monospacedDigit()).foregroundStyle(.white)
                        .accessibilityIdentifier("viewer.page")
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.headline).foregroundStyle(.white)
                            .padding(13).background(.ultraThinMaterial, in: Circle())
                    }.accessibilityLabel("关闭图片")
                }
                Spacer()
                Text("双指缩放 · 双击放大或还原")
                    .font(.caption).foregroundStyle(.white.opacity(0.7))
                    .allowsHitTesting(false)
            }.padding()
        }.preferredColorScheme(.dark)
    }
}

struct ZoomableImage: UIViewRepresentable {
    let name: String
    let index: Int
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> PhotoZoomScrollView {
        let scroll = PhotoZoomScrollView()
        scroll.accessibilityIdentifier = "viewer.zoom.\(index)"
        scroll.picture.accessibilityIdentifier = "viewer.image.\(index)"
        scroll.picture.accessibilityLabel = "第 \(index + 1) 张图片"
        context.coordinator.load(name, into: scroll)
        return scroll
    }
    func updateUIView(_ scroll: PhotoZoomScrollView, context: Context) {
        // Updating SwiftUI state must never replace the image or reset a user's zoom.
        context.coordinator.load(name, into: scroll)
    }
    static func dismantleUIView(_ view: PhotoZoomScrollView, coordinator: Coordinator) {
        coordinator.task?.cancel()
    }
    @MainActor final class Coordinator {
        var name: String?
        var task: Task<Void, Never>?
        func load(_ name: String, into scroll: PhotoZoomScrollView) {
            guard self.name != name else { return }
            self.name = name; task?.cancel(); scroll.startLoading()
            task = Task { @MainActor [weak scroll] in
                let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                    guard MediaStore.validName(name),
                          let source = CGImageSourceCreateWithURL(MediaStore.shared.url(for: name) as CFURL, nil),
                          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                            kCGImageSourceCreateThumbnailFromImageAlways: true,
                            kCGImageSourceCreateThumbnailWithTransform: true,
                            kCGImageSourceShouldCacheImmediately: true,
                            kCGImageSourceThumbnailMaxPixelSize: 4096
                          ] as CFDictionary) else { return nil }
                    return UIImage(cgImage: image)
                }.value
                guard !Task.isCancelled else { return }
                scroll?.display(image)
            }
        }
    }
}

final class PhotoZoomScrollView: UIScrollView, UIScrollViewDelegate {
    let picture = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .large)
    private let status = UILabel()
    private var viewport: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self; minimumZoomScale = 1; maximumZoomScale = 10
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false; showsVerticalScrollIndicator = false
        backgroundColor = .black; bouncesZoom = true
        picture.contentMode = .scaleAspectFit; picture.isAccessibilityElement = true
        picture.accessibilityTraits = .image
        addSubview(picture)
        spinner.color = .white; spinner.hidesWhenStopped = true; addSubview(spinner)
        status.textColor = .white; status.font = .preferredFont(forTextStyle: .subheadline)
        status.textAlignment = .center; status.numberOfLines = 0; addSubview(status)
        let tap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        tap.numberOfTapsRequired = 2; addGestureRecognizer(tap)
    }
    required init?(coder: NSCoder) { fatalError("The photo viewer is created programmatically") }

    func startLoading() {
        picture.image = nil; picture.isAccessibilityElement = false
        status.text = nil; viewport = .zero; spinner.startAnimating()
        setZoomScale(1, animated: false); setNeedsLayout()
    }
    func display(_ image: UIImage?) {
        spinner.stopAnimating(); picture.image = image
        picture.isAccessibilityElement = image != nil
        status.text = image == nil ? "无法读取这张图片，请关闭后重试。" : nil
        viewport = .zero; setNeedsLayout(); layoutIfNeeded()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        if viewport != bounds.size, bounds.width > 0, bounds.height > 0, let image = picture.image {
            viewport = bounds.size
            setZoomScale(1, animated: false)
            let scale = min(bounds.width / image.size.width, bounds.height / image.size.height)
            picture.frame = CGRect(origin: .zero, size: CGSize(width: image.size.width * scale, height: image.size.height * scale))
            contentSize = picture.bounds.size
            centerImage()
            setContentOffset(CGPoint(x: -contentInset.left, y: -contentInset.top), animated: false)
        } else { centerImage() }
        spinner.center = CGPoint(x: bounds.midX, y: bounds.midY)
        status.frame = CGRect(x: bounds.minX + 24, y: bounds.midY - 45, width: max(0, bounds.width - 48), height: 90)
        updateAccessibilityValue()
    }
    private func centerImage() {
        let inset = UIEdgeInsets(top: max(0, (bounds.height - contentSize.height) / 2), left: max(0, (bounds.width - contentSize.width) / 2),
                                 bottom: max(0, (bounds.height - contentSize.height) / 2), right: max(0, (bounds.width - contentSize.width) / 2))
        if contentInset != inset { contentInset = inset }
    }
    private func updateAccessibilityValue() { picture.accessibilityValue = "\(Int((zoomScale * 100).rounded()))%" }
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { centerImage(); updateAccessibilityValue() }
    @objc private func doubleTapped(_ tap: UITapGestureRecognizer) {
        guard picture.image != nil else { return }
        if zoomScale > minimumZoomScale + 0.01 {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let scale: CGFloat = 3
            let point = tap.location(in: picture)
            let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
        }
    }
}
