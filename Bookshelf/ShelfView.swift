import SwiftUI
import SwiftData

struct ShelfView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query(sort: \WorkItem.createdAt, order: .reverse) private var works: [WorkItem]
    @State private var search = ""
    @State private var filter: WorkKind?
    @State private var adding = false
    @State private var editing: WorkItem?
    @State private var deleting: WorkItem?
    @State private var confirmDelete = false
    @State private var settings = false
    @State private var error: String?

    private var filtered: [WorkItem] {
        works.filter { work in
            (filter == nil || work.kind == filter) && (search.isEmpty || work.title.localizedStandardContains(search)
                || work.creator.localizedStandardContains(search))
        }
    }
    private var columnCount: Int { typeSize.isAccessibilitySize ? 2 : 3 }
    private var rows: [[WorkItem]] {
        let items = filtered
        return stride(from: 0, to: items.count, by: columnCount).map { Array(items[$0..<min($0 + columnCount, items.count)]) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("书架").font(.system(size: 36, weight: .semibold, design: .serif))
                        Text("把读过与看过的，慢慢留下。")
                            .font(.subheadline).foregroundStyle(ShelfStyle.secondary)
                    }.padding(.top, 8)
                    HStack(spacing: 9) {
                        Image(systemName: "magnifyingglass").foregroundStyle(ShelfStyle.secondary)
                        TextField("寻找书籍、电影、纪录片", text: $search)
                            .font(.subheadline).accessibilityIdentifier("shelf.search")
                        if !search.isEmpty {
                            Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                                .foregroundStyle(ShelfStyle.secondary).accessibilityLabel("清除搜索")
                        }
                    }.padding(13).background(.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 13))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            filterButton("全部", kind: nil)
                            ForEach(WorkKind.allCases) { kind in filterButton(kind.title, kind: kind) }
                        }
                    }
                    if filtered.isEmpty {
                        ContentUnavailableView {
                            Label(works.isEmpty ? "你的故事，从这里开始" : "没有找到作品", systemImage: "books.vertical")
                        } description: {
                            Text(works.isEmpty ? "放上第一本书，或一部喜欢的影片，\n为每一次触动留个位置。" : "试试其他名称或分类。")
                        } actions: {
                            if works.isEmpty {
                                Button("添加第一部作品") { adding = true }
                                    .buttonStyle(.borderedProminent).foregroundStyle(.white)
                            }
                        }.padding(.top, 55)
                    } else {
                        HStack {
                            Text("共 \(filtered.count) 部作品").font(.caption).foregroundStyle(ShelfStyle.secondary)
                            Spacer()
                            Text("点击封面，打开灵感").font(.caption).foregroundStyle(ShelfStyle.secondary)
                        }
                        LazyVStack(spacing: 26) {
                            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                                VStack(spacing: 11) {
                                    HStack(alignment: .top, spacing: 15) {
                                        ForEach(row) { work in
                                            NavigationLink(value: work.id) {
                                                VStack(alignment: .leading, spacing: 10) {
                                                    CoverView(work: work)
                                                    Text(work.title).font(.system(size: 13, weight: .medium))
                                                        .lineLimit(2, reservesSpace: true).frame(maxWidth: .infinity, alignment: .leading)
                                                    Text("\(work.notes.count) 条灵感").font(.system(size: 11))
                                                        .foregroundStyle(ShelfStyle.secondary)
                                                }
                                                .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
                                            .accessibilityLabel("\(work.title)，\(work.kind.title)，\(work.notes.count) 条灵感")
                                            .accessibilityIdentifier("work.\(work.title)")
                                            .contextMenu {
                                                Button("编辑作品", systemImage: "pencil") { editing = work }
                                                Button("删除作品", systemImage: "trash", role: .destructive) {
                                                    deleting = work; confirmDelete = true
                                                }
                                            }
                                        }
                                        ForEach(0..<(columnCount - row.count), id: \.self) { _ in
                                            Color.clear.frame(maxWidth: .infinity)
                                        }
                                    }
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(LinearGradient(colors: [ShelfStyle.wood.opacity(0.45), ShelfStyle.wood.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                                        .frame(height: 7)
                                        .shadow(color: ShelfStyle.wood.opacity(0.16), radius: 4, y: 4)
                                }
                            }
                        }
                    }
                }.padding(.horizontal, 22).padding(.bottom, 35)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(ShelfStyle.background)
            .foregroundStyle(ShelfStyle.ink)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { settings = true } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel("备份与设置")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { adding = true } label: { Image(systemName: "plus").fontWeight(.medium) }
                        .accessibilityLabel("添加作品").accessibilityIdentifier("work.add")
                }
            }
            .navigationDestination(for: UUID.self) { id in
                if let work = works.first(where: { $0.id == id }) { NotesView(work: work) }
            }
            .sheet(isPresented: $adding) { WorkEditor() }
            .sheet(item: $editing) { WorkEditor(work: $0) }
            .sheet(isPresented: $settings) { BackupView() }
            .alert("删除作品？", isPresented: $confirmDelete, presenting: deleting) { work in
                Button("删除作品与记录", role: .destructive) {
                    do { try LibraryRepository.delete(work, context: context) } catch { self.error = error.localizedDescription }
                    deleting = nil
                }
                Button("取消", role: .cancel) { deleting = nil }
            } message: { work in Text("《\(work.title)》及其全部图文记录将被删除。") }
            .errorAlert($error)
        }
    }
    private func filterButton(_ title: String, kind: WorkKind?) -> some View {
        Button { filter = kind } label: {
            Text(title).font(.subheadline.weight(filter == kind ? .medium : .regular))
                .padding(.horizontal, 17).padding(.vertical, 9)
                .foregroundStyle(filter == kind ? .white : ShelfStyle.secondary)
                .background(filter == kind ? ShelfStyle.accent : .white.opacity(0.6), in: Capsule())
        }.buttonStyle(.plain).accessibilityIdentifier("filter.\(title)")
    }
}

extension View {
    func errorAlert(_ message: Binding<String?>) -> some View {
        alert("未能完成操作", isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })) {
            Button("好", role: .cancel) { message.wrappedValue = nil }
        } message: { Text(message.wrappedValue ?? "") }
    }
}
