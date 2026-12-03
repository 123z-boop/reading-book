import Foundation
import SwiftData
import ImageIO
import ZIPFoundation

struct WorkSnapshot: Codable, Sendable {
    var id: UUID
    var title: String
    var creator: String
    var kind: WorkKind
    var coverFile: String?
    var createdAt: Date
    var updatedAt: Date
}
struct NoteSnapshot: Codable, Sendable {
    var id: UUID
    var workID: UUID
    var text: String
    var imageFiles: [String]
    var createdAt: Date
    var updatedAt: Date
}
struct BackupDocument: Codable, Sendable {
    var formatVersion: Int = 1
    var exportedAt: Date = .now
    var works: [WorkSnapshot]
    var notes: [NoteSnapshot]
    var mediaNames: Set<String> { Set(works.compactMap(\.coverFile) + notes.flatMap(\.imageFiles)) }

    func validate(availableMedia: Set<String>) throws {
        guard formatVersion == 1 else { throw AppError.message("备份版本暂不支持，请使用对应版本的书架打开。") }
        let workIDs = Set(works.map(\.id))
        guard works.count <= 50_000, notes.count <= 100_000,
              workIDs.count == works.count, Set(notes.map(\.id)).count == notes.count,
              works.allSatisfy({ !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              notes.allSatisfy({ workIDs.contains($0.workID) && (!$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !$0.imageFiles.isEmpty) }),
              mediaNames.allSatisfy(MediaStore.validName), mediaNames.isSubset(of: availableMedia) else {
            throw AppError.message("备份不完整或格式错误，未修改现有记录。")
        }
    }
}
struct PreparedBackup: Sendable {
    let folder: URL
    let document: BackupDocument
    func discard() { try? FileManager.default.removeItem(at: folder) }
}

enum BackupService {
    @MainActor static func snapshot(context: ModelContext) throws -> BackupDocument {
        let works = try context.fetch(FetchDescriptor<WorkItem>()).map {
            WorkSnapshot(id: $0.id, title: $0.title, creator: $0.creator, kind: $0.kind,
                         coverFile: $0.coverFile, createdAt: $0.createdAt, updatedAt: $0.updatedAt)
        }
        let notes = try context.fetch(FetchDescriptor<ReadingNote>()).compactMap { note -> NoteSnapshot? in
            guard let work = note.work else { return nil }
            return NoteSnapshot(id: note.id, workID: work.id, text: note.text, imageFiles: note.imageFiles,
                                createdAt: note.createdAt, updatedAt: note.updatedAt)
        }
        return BackupDocument(works: works, notes: notes)
    }

    static func export(_ document: BackupDocument, media: MediaStore) throws -> URL {
        let fm = FileManager.default
        let stage = fm.temporaryDirectory.appendingPathComponent("Bookshelf-export-" + UUID().uuidString)
        let output = fm.temporaryDirectory.appendingPathComponent("书架备份-" + UUID().uuidString + ".zip")
        try fm.createDirectory(at: stage.appendingPathComponent("media"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stage) }
        try document.validate(availableMedia: Set((try? fm.contentsOfDirectory(atPath: media.directory.path)) ?? []))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(document).write(to: stage.appendingPathComponent("backup.json"), options: .atomic)
        var totalBytes: Int64 = 0
        for name in document.mediaNames {
            let bytes = try media.url(for: name).resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            totalBytes += Int64(bytes)
            guard totalBytes <= 2 * 1024 * 1024 * 1024 - 50 * 1024 * 1024 else {
                throw AppError.message("图片总量超过单个备份的 2 GB 限制，暂时无法导出。")
            }
            try fm.copyItem(at: media.url(for: name), to: stage.appendingPathComponent("media/" + name))
        }
        do { try fm.zipItem(at: stage, to: output, shouldKeepParent: false) }
        catch { try? fm.removeItem(at: output); throw error }
        return output
    }

    static func prepare(_ source: URL) throws -> PreparedBackup {
        let allowed = source.startAccessingSecurityScopedResource()
        defer { if allowed { source.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let stage = fm.temporaryDirectory.appendingPathComponent("Bookshelf-import-" + UUID().uuidString)
        try fm.createDirectory(at: stage, withIntermediateDirectories: true)
        do {
            let archive = try Archive(url: source, accessMode: .read)
            var seen = Set<String>()
            var total: UInt64 = 0
            var count = 0
            for entry in archive {
                count += 1
                guard count <= 150_002 else { throw AppError.message("备份包含过多文件。") }
                if entry.type == .directory {
                    guard entry.path == "media/" else { throw AppError.message("备份目录无效。") }
                    continue
                }
                guard entry.type == .file, seen.insert(entry.path.lowercased()).inserted,
                      entry.path == "backup.json" || (entry.path.hasPrefix("media/") && MediaStore.validName(String(entry.path.dropFirst(6)))) else {
                    throw AppError.message("备份包含无效路径或重复文件，未修改现有记录。")
                }
                let size = UInt64(entry.uncompressedSize)
                total += size
                guard size <= 50 * 1024 * 1024, total <= 2 * 1024 * 1024 * 1024 else {
                    throw AppError.message("备份过大，单个备份最多支持 2 GB。")
                }
            }
            for entry in archive {
                let destination = stage.appendingPathComponent(entry.path)
                try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                let checksum = try archive.extract(entry, to: destination)
                guard checksum == entry.checksum else { throw AppError.message("备份校验失败，文件可能已损坏。") }
            }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .millisecondsSince1970
            let document = try decoder.decode(BackupDocument.self, from: Data(contentsOf: stage.appendingPathComponent("backup.json")))
            let names = Set((try? fm.contentsOfDirectory(atPath: stage.appendingPathComponent("media").path)) ?? [])
            try document.validate(availableMedia: names)
            for name in document.mediaNames {
                let file = stage.appendingPathComponent("media/" + name)
                guard let image = CGImageSourceCreateWithURL(file as CFURL, nil), CGImageSourceGetCount(image) > 0 else {
                    throw AppError.message("备份中的图片损坏，未修改现有记录。")
                }
            }
            return PreparedBackup(folder: stage, document: document)
        } catch { try? fm.removeItem(at: stage); throw error }
    }

    @MainActor static func merge(_ prepared: PreparedBackup, container: ModelContainer,
                                 media: MediaStore) throws {
        // All edits are explicit saves. Reusing the main context also refreshes visible @Query models.
        let context = container.mainContext
        context.autosaveEnabled = false
        let existingWorks = try context.fetch(FetchDescriptor<WorkItem>())
        let existingNotes = try context.fetch(FetchDescriptor<ReadingNote>())
        var worksByID = Dictionary(uniqueKeysWithValues: existingWorks.map { ($0.id, $0) })
        let notesByID = Dictionary(uniqueKeysWithValues: existingNotes.map { ($0.id, $0) })
        let worksToApply = prepared.document.works.filter { row in worksByID[row.id].map { row.updatedAt > $0.updatedAt } ?? true }
        let notesToApply = prepared.document.notes.filter { row in notesByID[row.id].map { row.updatedAt > $0.updatedAt } ?? true }
        let names = Set(worksToApply.compactMap(\.coverFile) + notesToApply.flatMap(\.imageFiles))
        var mapping: [String: String] = [:]
        var copied: [String] = []
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: media.directory, withIntermediateDirectories: true)
            for name in names {
                let source = prepared.folder.appendingPathComponent("media/" + name)
                var destinationName = name
                if fm.fileExists(atPath: media.url(for: name).path) {
                    if fm.contentsEqual(atPath: source.path, andPath: media.url(for: name).path) {
                        mapping[name] = name; continue
                    }
                    destinationName = UUID().uuidString + ".image"
                }
                try fm.copyItem(at: source, to: media.url(for: destinationName))
                copied.append(destinationName); mapping[name] = destinationName
            }
            for row in worksToApply {
                let work = worksByID[row.id] ?? WorkItem(id: row.id, title: row.title, kind: row.kind)
                if worksByID[row.id] == nil { context.insert(work); worksByID[row.id] = work }
                work.title = row.title; work.creator = row.creator; work.kindRaw = row.kind.rawValue
                work.coverFile = row.coverFile.flatMap { mapping[$0] }
                work.createdAt = row.createdAt; work.updatedAt = row.updatedAt
            }
            for row in notesToApply {
                guard let work = worksByID[row.workID] else { throw AppError.message("备份中缺少关联作品。") }
                let note = notesByID[row.id] ?? ReadingNote(id: row.id, text: row.text, work: work)
                if notesByID[row.id] == nil { context.insert(note) }
                note.text = row.text; note.imageFiles = row.imageFiles.compactMap { mapping[$0] }
                note.work = work; note.createdAt = row.createdAt; note.updatedAt = row.updatedAt
            }
            try context.save()
        } catch {
            context.rollback(); media.remove(copied); throw error
        }
    }
}
