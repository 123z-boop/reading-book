import Foundation
import SwiftData

@MainActor enum LibraryRepository {
    static func cleanMedia(_ candidates: [String], context: ModelContext) {
        guard let works = try? context.fetch(FetchDescriptor<WorkItem>()),
              let notes = try? context.fetch(FetchDescriptor<ReadingNote>()) else { return }
        let used = Set(works.compactMap(\.coverFile) + notes.flatMap(\.imageFiles))
        MediaStore.shared.remove(candidates.filter { !used.contains($0) })
    }
    static func delete(_ work: WorkItem, context: ModelContext) throws {
        let media = work.notes.flatMap(\.imageFiles) + [work.coverFile].compactMap { $0 }
        context.delete(work)
        do { try context.save() } catch { context.rollback(); throw error }
        cleanMedia(media, context: context)
    }
    static func delete(_ note: ReadingNote, context: ModelContext) throws {
        let media = note.imageFiles
        note.work?.updatedAt = .now
        context.delete(note)
        do { try context.save() } catch { context.rollback(); throw error }
        cleanMedia(media, context: context)
    }
}
