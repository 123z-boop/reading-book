import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct BackupView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var importing = false
    @State private var prepared: PreparedBackup?
    @State private var confirmImport = false
    @State private var share: ShareFile?
    @State private var busy = false
    @State private var error: String?
    @State private var message: String?

    var body: some View {
        NavigationStack {
            settingsForm
            .scrollContentBackground(.hidden).background(ShelfStyle.background)
            .navigationTitle("备份与设置").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() }.disabled(busy) } }
            .disabled(busy).interactiveDismissDisabled(busy)
            .overlay { if busy { ProgressView("正在处理，请稍候…").padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)) } }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.zip], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls): if let url = urls.first { prepareBackup(url) }
                case .failure(let error): self.error = error.localizedDescription
                }
            }
            .sheet(item: $share, onDismiss: { cleanExports() }) { ShareSheet(url: $0.url) }
            .alert("确认合并备份？", isPresented: $confirmImport, presenting: prepared) { backup in
                Button("合并恢复") { mergeBackup(backup) }
                Button("取消", role: .cancel) { backup.discard(); prepared = nil }
            } message: { backup in
                Text("包含 \(backup.document.works.count) 部作品、\(backup.document.notes.count) 条记录和 \(backup.document.mediaNames.count) 张图片。现有较新的记录会保留。")
            }
            .alert("恢复完成", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("好", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
            .errorAlert($error)
            .onDisappear { prepared?.discard() }
        }
    }
    private var settingsForm: some View {
        Form {
            Section {
                Label("你的书架，只属于你", systemImage: "lock.shield")
                    .font(.headline).foregroundStyle(ShelfStyle.ink)
                Text("作品、图片和感想都保存在本机，无需注册。请定期导出备份，并在卸载或更换安装签名前保存一份。")
                    .font(.subheadline).foregroundStyle(ShelfStyle.secondary)
            }
            Section {
                Button { exportBackup() } label: { Label("导出全部作品与图片", systemImage: "square.and.arrow.up") }
                    .accessibilityIdentifier("backup.export")
                Button { importing = true } label: { Label("从备份恢复", systemImage: "square.and.arrow.down") }
                    .accessibilityIdentifier("backup.import")
            } header: { Text("完整备份") } footer: {
                Text("导出 ZIP 文件可存到“文件”App。恢复时合并记录，同一条记录保留更新时间较新的版本；重复导入不会新增副本。单个备份最多支持 2 GB。")
            }
            Section("关于") {
                LabeledContent("书架", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.1")
                Text("收好一本书、一部影片，和当时的自己。")
                    .font(.subheadline).foregroundStyle(ShelfStyle.secondary)
            }
        }
    }
    private func exportBackup() {
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let snapshot = try BackupService.snapshot(context: context)
                let url = try await Task.detached { try BackupService.export(snapshot, media: .shared) }.value
                share = ShareFile(url: url)
            } catch { self.error = "无法导出备份。\n" + error.localizedDescription }
        }
    }
    private func prepareBackup(_ url: URL) {
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                prepared?.discard()
                prepared = try await Task.detached { try BackupService.prepare(url) }.value
                confirmImport = true
            } catch { self.error = "无法读取备份。\n" + error.localizedDescription }
        }
    }
    private func mergeBackup(_ backup: PreparedBackup) {
        busy = true
        Task { @MainActor in
            defer { busy = false; backup.discard(); prepared = nil }
            await Task.yield()
            do {
                try BackupService.merge(backup, container: context.container, media: .shared)
                message = "作品与图文记录已合并到本机书架。"
            } catch { self.error = "恢复失败，原有记录已保留。\n" + error.localizedDescription }
        }
    }
    private func cleanExports() {
        let fm = FileManager.default
        for url in (try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil)) ?? []
        where url.lastPathComponent.hasPrefix("书架备份-") { try? fm.removeItem(at: url) }
    }
}
private struct ShareFile: Identifiable { let id = UUID(); let url: URL }
