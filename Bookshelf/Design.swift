import SwiftUI

enum ShelfStyle {
    static let background = Color(red: 0.980, green: 0.965, blue: 0.937)
    static let ink = Color(red: 0.24, green: 0.22, blue: 0.19)
    static let secondary = Color(red: 0.52, green: 0.48, blue: 0.42)
    static let accent = Color(red: 0.40, green: 0.45, blue: 0.34)
    static let wood = Color(red: 0.81, green: 0.69, blue: 0.54)
}

struct LocalImage: View {
    let name: String
    var thumbnail = true
    @State private var image: UIImage?
    @State private var failed = false
    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit() }
            else if failed { Image(systemName: "photo").foregroundStyle(ShelfStyle.secondary).padding() }
            else { ProgressView().tint(ShelfStyle.accent) }
        }
        .task(id: name) {
            image = nil; failed = false
            let fileName = name; let small = thumbnail
            let data = await Task.detached(priority: .userInitiated) { try? MediaStore.shared.data(for: fileName, thumbnail: small) }.value
            if !Task.isCancelled { image = data.flatMap(UIImage.init(data:)); failed = image == nil }
        }
    }
}

struct CoverView: View {
    let work: WorkItem
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.55))
                if let file = work.coverFile {
                    LocalImage(name: file).frame(width: geometry.size.width, height: geometry.size.height)
                } else {
                    RoundedRectangle(cornerRadius: 5).fill(placeholderColor)
                    VStack(spacing: 12) {
                        Image(systemName: work.kind.symbol).font(.title2).opacity(0.7)
                        Text(work.title).font(.system(.headline, design: .serif)).multilineTextAlignment(.center).lineLimit(5)
                    }.foregroundStyle(.white).padding(12)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .shadow(color: ShelfStyle.ink.opacity(0.13), radius: 4, x: 2, y: 4)
        }
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
        .accessibilityHidden(true)
    }
    private var placeholderColor: Color {
        switch work.kind {
        case .book: Color(red: 0.52, green: 0.58, blue: 0.45)
        case .movie: Color(red: 0.63, green: 0.46, blue: 0.37)
        case .documentary: Color(red: 0.40, green: 0.53, blue: 0.57)
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct ImageViewer: View {
    let names: [String]
    let initialIndex: Int
    @State private var selection: Int
    @Environment(\.dismiss) private var dismiss
    init(names: [String], initialIndex: Int) {
        self.names = names; self.initialIndex = initialIndex
        _selection = State(initialValue: initialIndex)
    }
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            TabView(selection: $selection) {
                ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                    ZoomableImage(name: name).tag(index)
                }
            }.tabViewStyle(.page(indexDisplayMode: .always))
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.headline).padding(13).background(.ultraThinMaterial, in: Circle())
            }.tint(.white).padding().accessibilityLabel("关闭图片")
        }.preferredColorScheme(.dark)
    }
}

struct ZoomableImage: UIViewRepresentable {
    let name: String
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIScrollView {
        let scroll = ImageScrollView()
        scroll.minimumZoomScale = 1; scroll.maximumZoomScale = 5
        scroll.delegate = context.coordinator
        scroll.showsHorizontalScrollIndicator = false; scroll.showsVerticalScrollIndicator = false
        let view = scroll.picture; view.contentMode = .scaleAspectFit
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        context.coordinator.imageView = view
        let imageName = name
        context.coordinator.task = Task { @MainActor [weak view] in
            let data = await Task.detached { try? MediaStore.shared.data(for: imageName, thumbnail: false) }.value
            guard !Task.isCancelled else { return }
            view?.image = data.flatMap(UIImage.init(data:))
        }
        return scroll
    }
    func updateUIView(_ scroll: UIScrollView, context: Context) {
        if scroll.zoomScale == 1 { context.coordinator.imageView?.frame = scroll.bounds }
    }
    static func dismantleUIView(_ view: UIScrollView, coordinator: Coordinator) { coordinator.task?.cancel() }
    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var imageView: UIImageView?
        var task: Task<Void, Never>?
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            guard let view = imageView else { return }
            view.center = CGPoint(x: max(scrollView.bounds.width, scrollView.contentSize.width) / 2,
                                  y: max(scrollView.bounds.height, scrollView.contentSize.height) / 2)
        }
    }
    final class ImageScrollView: UIScrollView {
        let picture = UIImageView()
        override init(frame: CGRect) { super.init(frame: frame); addSubview(picture) }
        required init?(coder: NSCoder) { fatalError("Not used by the programmatic image viewer") }
        override func layoutSubviews() {
            super.layoutSubviews()
            if zoomScale == 1 { picture.frame = bounds; contentSize = bounds.size }
        }
    }
}
