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

