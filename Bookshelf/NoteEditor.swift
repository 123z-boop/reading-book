import SwiftUI
import SwiftData
import PhotosUI

struct NoteEditor: View {
    let work: WorkItem
    let note: ReadingNote?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var text: String
    @State private var images: [String]
    @State private var selection: [PhotosPickerItem] = []
    @State private var imported: [String] = []
    @State private var busy = false
    @State private var discard = false
    @State private var error: String?
    @State private var viewer: ImageSelection?
    init(work: WorkItem, note: ReadingNote? = nil) {
        self.work = work; self.note = note
        _text = State(initialValue: note?.text ?? "")
        _images = State(initialValue: note?.imageFiles ?? [])
    }
    private var changed: Bool { text != (note?.text ?? "") || images != (note?.imageFiles ?? []) }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(work.title).font(.subheadline).foregroundStyle(ShelfStyle.secondary)
                    ForEach(Array(images.enumerated()), id: \.offset) { index, name in
                        VStack(spacing: 10) {
                            Button { viewer = ImageSelection(names: images, index: index) } label: {
                                LocalImage(name: name).frame(maxWidth: .infinity).frame(minHeight: 80)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }.buttonStyle(.plain).accessibilityLabel("预览第 \(index + 1) 张图片")
                                .accessibilityIdentifier("editor.image.\(index)")
                            HStack {
                                Text("图片 \(index + 1)").font(.caption).foregroundStyle(ShelfStyle.secondary)
                                Spacer()
                                Button { images.swapAt(index, index - 1) } label: { Image(systemName: "arrow.up") }
                                    .disabled(index == 0).accessibilityLabel("上移图片 \(index + 1)")
                                Button { images.swapAt(index, index + 1) } label: { Image(systemName: "arrow.down") }
                                    .disabled(index == images.count - 1).accessibilityLabel("下移图片 \(index + 1)")
                                Button(role: .destructive) {
                                    let removed = images.remove(at: index)
                                    if imported.contains(removed) {
                                        MediaStore.shared.remove([removed]); imported.removeAll { $0 == removed }
                                    }
                                } label: { Image(systemName: "trash") }
                                    .accessibilityLabel("移除图片 \(index + 1)")
                            }.buttonStyle(.borderless)
                        }.padding(12).background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 14))
                    }
                    PhotosPicker(selection: $selection, maxSelectionCount: 20, matching: .images, photoLibrary: .shared()) {
                        Label(images.isEmpty ? "添加图片或截图" : "继续添加图片", systemImage: "photo.badge.plus")
                            .font(.subheadline).frame(maxWidth: .infinity).padding(15)
                            .background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 12))
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("此刻的感想").font(.headline)
                        ZStack(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("写下打动你的句子，或突然闪过的灵感…")
                                    .foregroundStyle(ShelfStyle.secondary.opacity(0.7)).padding(.top, 8).padding(.leading, 5)
                            }
                            TextEditor(text: $text).frame(minHeight: 220).scrollContentBackground(.hidden)
                                .accessibilityIdentifier("note.text")
                        }
                    }.padding(16).background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 14))
                    Text("图片和文字可以只选一种。图片按上方顺序保存。")
                        .font(.caption).foregroundStyle(ShelfStyle.secondary)
                }.padding(22)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(ShelfStyle.background).foregroundStyle(ShelfStyle.ink)
            .navigationTitle(note == nil ? "留下一条灵感" : "编辑灵感").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { if changed { discard = true } else { dismiss() } }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }.fontWeight(.semibold)
                        .disabled(busy || (text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && images.isEmpty))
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
            .onChange(of: selection) { _, items in
                guard !items.isEmpty else { return }
                busy = true
                Task { @MainActor in
                    defer { busy = false; selection = [] }
                    do {
                        for item in items {
                            guard let data = try await item.loadTransferable(type: Data.self) else { throw AppError.message("其中一张图片无法读取，请重试。") }
                            let name = try await Task.detached { try MediaStore.shared.importImage(data) }.value
                            imported.append(name); images.append(name)
                        }
                    } catch { self.error = error.localizedDescription }
                }
            }
        }
    }
    private func save() {
        let oldImages = note?.imageFiles ?? []
        let entry = note ?? ReadingNote(text: text, work: work)
        if note == nil { context.insert(entry) }
        entry.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.imageFiles = images; entry.updatedAt = .now; work.updatedAt = .now
        do {
            try context.save()
            MediaStore.shared.remove(imported.filter { !images.contains($0) })
            LibraryRepository.cleanMedia(oldImages, context: context)
            dismiss()
        } catch { context.rollback(); self.error = "保存失败，内容仍在编辑器中。\n" + error.localizedDescription }
    }
}
