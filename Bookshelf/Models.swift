import Foundation
import SwiftData

enum WorkKind: String, Codable, CaseIterable, Identifiable {
    case book, movie, documentary
    var id: String { rawValue }
    var title: String {
        switch self { case .book: "书籍"; case .movie: "电影"; case .documentary: "纪录片" }
    }
    var symbol: String {
        switch self { case .book: "book.closed"; case .movie: "film"; case .documentary: "globe.asia.australia" }
    }
    var creatorLabel: String { self == .book ? "作者" : "导演" }
}

@Model final class WorkItem {
    @Attribute(.unique) var id: UUID
    var title: String
    var creator: String
    var kindRaw: String
    var coverFile: String?
    var createdAt: Date
    var updatedAt: Date
    @Relationship(deleteRule: .cascade, inverse: \ReadingNote.work) var notes: [ReadingNote] = []

    var kind: WorkKind { WorkKind(rawValue: kindRaw) ?? .book }
    init(id: UUID = UUID(), title: String, creator: String = "", kind: WorkKind,
         coverFile: String? = nil, createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id; self.title = title; self.creator = creator; self.kindRaw = kind.rawValue
        self.coverFile = coverFile; self.createdAt = createdAt; self.updatedAt = updatedAt
    }
}

@Model final class ReadingNote {
    @Attribute(.unique) var id: UUID
    var text: String
    var imageFiles: [String]
    var createdAt: Date
    var updatedAt: Date
    var work: WorkItem?
    init(id: UUID = UUID(), text: String, imageFiles: [String] = [], work: WorkItem?,
         createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id; self.text = text; self.imageFiles = imageFiles; self.work = work
        self.createdAt = createdAt; self.updatedAt = updatedAt
    }
}

enum AppError: LocalizedError {
    case message(String)
    var errorDescription: String? { switch self { case .message(let text): text } }
}

enum AppStoragePaths {
    static var isTesting: Bool { ProcessInfo.processInfo.arguments.contains("--ui-testing") }
    static var root: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(isTesting ? "BookshelfUITests" : "Bookshelf", isDirectory: true)
    }
    static func container(at root: URL = AppStoragePaths.root) throws -> ModelContainer {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let schema = Schema([WorkItem.self, ReadingNote.self])
        let config = ModelConfiguration(schema: schema, url: root.appendingPathComponent("library.store"),
                                        cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: config)
    }
}
