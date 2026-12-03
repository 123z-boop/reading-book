import SwiftUI
import SwiftData

struct NotesView: View {
    let work: WorkItem
    @Query private var notes: [ReadingNote]
    @Environment(\.modelContext) private var context
    @State private var adding = false
    @State private var editing: ReadingNote?
    @State private var deleting: ReadingNote?
    @State private var confirmDelete = false
    @State private var viewer: ImageSelection?
    @State private var error: String?
    init(work: WorkItem) {
        self.work = work
        let workID = work.id
        _notes = Query(filter: #Predicate<ReadingNote> { $0.work?.id == workID },
                       sort: \ReadingNote.createdAt, order: .reverse)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .center, spacing: 18) {
                    if let cover = work.coverFile {
                        Button { viewer = ImageSelection(names: [cover], index: 0) } label: {
                            CoverView(work: work).frame(width: 70)
                        }.buttonStyle(.plain).accessibilityLabel("查看作品封面")
                    } else { CoverView(work: work).frame(width: 70) }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(work.kind.title).font(.caption).foregroundStyle(ShelfStyle.accent)
                        Text(work.title).font(.system(.title2, design: .serif).weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        if !work.creator.isEmpty { Text(work.creator).font(.subheadline).foregroundStyle(ShelfStyle.secondary) }
                        Text("\(notes.count) 条灵感").font(.caption).foregroundStyle(ShelfStyle.secondary)
                            .accessibilityIdentifier("notes.count")
                    }
                    Spacer(minLength: 0)
                }.padding(.top, 6)
                Button { adding = true } label: {
                    Label("留下一条灵感", systemImage: "square.and.pencil")
                        .font(.subheadline.weight(.medium)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                }.buttonStyle(.borderedProminent).accessibilityIdentifier("note.add")
                if notes.isEmpty {
                    ContentUnavailableView("记住此刻的触动", systemImage: "text.book.closed",
                                           description: Text("一张摘录、一帧画面，\n或一句只属于你的感想。"))
                        .padding(.top, 35)
                }
                LazyVStack(spacing: 18) {
                    ForEach(notes) { note in
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(Array(note.imageFiles.enumerated()), id: \.offset) { index, name in
                                Button { viewer = ImageSelection(names: note.imageFiles, index: index) } label: {
                                    LocalImage(name: name).frame(maxWidth: .infinity).frame(minHeight: 45)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }.buttonStyle(.plain).accessibilityLabel("查看第 \(index + 1) 张图片")
                            }
                            if !note.text.isEmpty {
                                Text(note.text).font(.body).lineSpacing(6).textSelection(.enabled)
                                    .accessibilityIdentifier("note.text.\(note.id)")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            HStack {
                                Text(note.createdAt.formatted(.dateTime.locale(Locale(identifier: "zh_CN")).year().month().day().hour().minute()))
                                    .font(.caption2).foregroundStyle(ShelfStyle.secondary)
                                Spacer()
                                Menu {
                                    Button("编辑记录", systemImage: "pencil") { editing = note }
                                    Button("删除记录", systemImage: "trash", role: .destructive) {
                                        deleting = note; confirmDelete = true
                                    }
                                } label: { Image(systemName: "ellipsis").padding(8).contentShape(Rectangle()) }
                                    .accessibilityLabel("记录操作")
                                    .accessibilityIdentifier("note.actions.\(note.id)")
                            }
                        }.padding(18).background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 16))
                    }
                }
            }.padding(.horizontal, 22).padding(.bottom, 30)
        }
        .background(ShelfStyle.background).foregroundStyle(ShelfStyle.ink)
        .navigationTitle("灵感与感想").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $adding) { NoteEditor(work: work) }
        .sheet(item: $editing) { NoteEditor(work: work, note: $0) }
        .fullScreenCover(item: $viewer) { ImageViewer(names: $0.names, initialIndex: $0.index) }
        .alert("删除这条记录？", isPresented: $confirmDelete, presenting: deleting) { note in
            Button("删除记录", role: .destructive) {
                do { try LibraryRepository.delete(note, context: context) } catch { self.error = error.localizedDescription }
                deleting = nil
            }
            Button("取消", role: .cancel) { deleting = nil }
        } message: { _ in Text("记录中的文字和图片将一并删除。") }
        .errorAlert($error)
    }
}
