import SwiftUI
import SwiftData
import PhotosUI

struct WorkEditor: View {
    let work: WorkItem?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title: String
    @State private var creator: String
    @State private var kind: WorkKind
    @State private var cover: String?
    @State private var photo: PhotosPickerItem?
    @State private var link = ""
    @State private var imported: [String] = []
    @State private var busy = false
    @State private var discard = false
    @State private var error: String?
    @State private var viewer: ImageSelection?

    init(work: WorkItem? = nil) {
        self.work = work
        _title = State(initialValue: work?.title ?? "")
        _creator = State(initialValue: work?.creator ?? "")
        _kind = State(initialValue: work?.kind ?? .book)
        _cover = State(initialValue: work?.coverFile)
    }
    private var changed: Bool {
        title != (work?.title ?? "") || creator != (work?.creator ?? "") || kind != (work?.kind ?? .book)
            || cover != work?.coverFile || !link.isEmpty
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("作品信息") {
                    TextField("作品名称（必填）", text: $title).accessibilityIdentifier("work.title")
                    Picker("类型", selection: $kind) { ForEach(WorkKind.allCases) { Text($0.title).tag($0) } }
                        .accessibilityIdentifier("work.kind")
                    TextField("\(kind.creatorLabel)（选填）", text: $creator).accessibilityIdentifier("work.creator")
                }
                Section {
                    HStack {
                        Spacer()
                        if let cover {
                            Button { viewer = ImageSelection(names: [cover], index: 0) } label: {
                                LocalImage(name: cover).frame(width: 140, height: 190)
                            }.buttonStyle(.plain).accessibilityLabel("预览作品封面")
                        }
                        else {
                            VStack(spacing: 12) {
                                Image(systemName: kind.symbol).font(.largeTitle)
                                Text("添加封面或海报").font(.caption)
                            }.foregroundStyle(ShelfStyle.secondary).frame(width: 140, height: 190)
                                .background(ShelfStyle.background, in: RoundedRectangle(cornerRadius: 8))
                        }
                        Spacer()
                    }.padding(.vertical, 6)
                    PhotosPicker(selection: $photo, matching: .images, photoLibrary: .shared()) {
                        Label("从相册选择", systemImage: "photo.on.rectangle")
                    }
                    TextField("粘贴 HTTPS 图片直链", text: $link)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("cover.link")
                    Button { downloadCover() } label: { Label("下载这张封面", systemImage: "arrow.down.circle") }
                        .disabled(link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if cover != nil {
                        Button("移除封面", role: .destructive) {
                            if let cover, imported.contains(cover) {
                                MediaStore.shared.remove([cover]); imported.removeAll { $0 == cover }
                            }
                            cover = nil
                        }
                    }
                } header: { Text("封面") } footer: {
                    Text("图片会独立保存在书架中。没有封面也可以保存，书架会展示作品名称。网页地址需为图片本身的链接。")
                }
            }
            .scrollContentBackground(.hidden).background(ShelfStyle.background)
            .navigationTitle(work == nil ? "添加作品" : "编辑作品").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { cancel() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }.fontWeight(.semibold)
                        .disabled(busy || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("editor.save")
                }
            }
            .disabled(busy)
            .overlay { if busy { ProgressView("正在导入图片…").padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)) } }
            .interactiveDismissDisabled(changed || busy)
            .confirmationDialog("放弃未保存的修改？", isPresented: $discard, titleVisibility: .visible) {
                Button("放弃修改", role: .destructive) { MediaStore.shared.remove(imported); dismiss() }
                Button("继续编辑", role: .cancel) {}
            }
            .errorAlert($error)
            .fullScreenCover(item: $viewer) { ImageViewer(names: $0.names, initialIndex: $0.index) }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                busy = true
                Task { @MainActor in
                    defer { busy = false; photo = nil }
                    do {
                        guard let data = try await item.loadTransferable(type: Data.self) else { throw AppError.message("无法读取所选图片，请重试。") }
                        try await importCover(data)
                    } catch { self.error = error.localizedDescription }
                }
            }
        }
    }
    private func importCover(_ data: Data) async throws {
        let name = try await Task.detached { try MediaStore.shared.importImage(data) }.value
        MediaStore.shared.remove(imported)
        imported = []
        imported.append(name); cover = name
    }
    private func downloadCover() {
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let data = try await MediaStore.download(link)
                try await importCover(data); link = ""
            }
            catch { self.error = error.localizedDescription }
        }
    }
    private func cancel() { if changed { discard = true } else { MediaStore.shared.remove(imported); dismiss() } }
    private func save() {
        let previous = work?.coverFile
        let item = work ?? WorkItem(title: title, kind: kind)
        if work == nil { context.insert(item) }
        item.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        item.creator = creator.trimmingCharacters(in: .whitespacesAndNewlines)
        item.kindRaw = kind.rawValue; item.coverFile = cover; item.updatedAt = .now
        do {
            try context.save()
            MediaStore.shared.remove(imported.filter { $0 != cover })
            LibraryRepository.cleanMedia([previous].compactMap { $0 }, context: context)
            dismiss()
        } catch { context.rollback(); self.error = "保存失败，内容仍在编辑器中。\n" + error.localizedDescription }
    }
}
