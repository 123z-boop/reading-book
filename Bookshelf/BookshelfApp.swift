import SwiftUI
import SwiftData

@main struct BookshelfApp: App {
    private let container: ModelContainer?
    private let failure: String?
    init() {
        do {
            if AppStoragePaths.isTesting && ProcessInfo.processInfo.arguments.contains("--reset") {
                // Only a separate UI-test sandbox is reset; personal data is never touched.
                try? FileManager.default.removeItem(at: AppStoragePaths.root)
            }
            let store = try AppStoragePaths.container()
            store.mainContext.autosaveEnabled = false
            if ProcessInfo.processInfo.arguments.contains("--screenshots"), AppStoragePaths.isTesting {
                try DemoLibrary.seed(context: store.mainContext)
            }
            container = store; failure = nil
        } catch { container = nil; failure = error.localizedDescription }
    }
    var body: some Scene {
        WindowGroup {
            if let container {
                ShelfView().modelContainer(container).tint(ShelfStyle.accent).preferredColorScheme(.light)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
            } else {
                ContentUnavailableView("暂时无法打开书架", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text("数据仍保存在本机，请保留应用并尝试重新打开。\n" + (failure ?? "")))
            }
        }
    }
}
