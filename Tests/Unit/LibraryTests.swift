import XCTest
import SwiftData
import UIKit
import ZIPFoundation
@testable import Bookshelf

@MainActor final class LibraryTests: XCTestCase {
    private var roots: [URL] = []
    private func root() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        roots.append(url); return url
    }
    override func tearDown() {
        for root in roots { try? FileManager.default.removeItem(at: root) }
        roots = []; super.tearDown()
    }
    private func image(_ color: UIColor = .green) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 50, height: 80)).pngData { ctx in
            color.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 50, height: 80))
        }
    }
    private func library() throws -> (ModelContainer, MediaStore) {
        let folder = try root()
        let store = try AppStoragePaths.container(at: folder)
        store.mainContext.autosaveEnabled = false
        return (store, MediaStore(root: folder))
    }
    private func fixture(context: ModelContext, media: MediaStore) throws -> WorkItem {
        let first = try media.importImage(image())
        let second = try media.importImage(image(.blue))
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let work = WorkItem(title: "测试书籍", creator: "作者", kind: .book, coverFile: first, createdAt: date, updatedAt: date)
        context.insert(work)
        context.insert(ReadingNote(text: "图文记录", imageFiles: [second, first], work: work, createdAt: date, updatedAt: date))
        context.insert(ReadingNote(text: "纯文字感想", work: work, createdAt: date, updatedAt: date))
        context.insert(ReadingNote(text: "", imageFiles: [first], work: work, createdAt: date, updatedAt: date))
        try context.save(); return work
    }
    func testDiskPersistenceAndIndependentImages() throws {
        let (store, media) = try library()
        let work = try fixture(context: store.mainContext, media: media)
        let other = try AppStoragePaths.container(at: media.root)
        let fetched = try other.mainContext.fetch(FetchDescriptor<WorkItem>())
        XCTAssertEqual(fetched.count, 1); XCTAssertEqual(fetched.first?.id, work.id)
        XCTAssertEqual(fetched.first?.notes.count, 3)
        XCTAssertEqual(try media.data(for: work.coverFile!, thumbnail: false), image())
        XCTAssertNotNil(UIImage(data: try media.data(for: work.coverFile!, thumbnail: true)))
    }
    func testBackupRoundTripPreservesOrderAndRepeatedImportIsIdempotent() throws {
        let (source, sourceMedia) = try library()
        let original = try fixture(context: source.mainContext, media: sourceMedia)
        let document = try BackupService.snapshot(context: source.mainContext)
        let zip = try BackupService.export(document, media: sourceMedia)
        defer { try? FileManager.default.removeItem(at: zip) }
        let prepared = try BackupService.prepare(zip); defer { prepared.discard() }
        let (destination, destinationMedia) = try library()
        try BackupService.merge(prepared, container: destination, media: destinationMedia)
        try BackupService.merge(prepared, container: destination, media: destinationMedia)
        let works = try destination.mainContext.fetch(FetchDescriptor<WorkItem>())
        let notes = try destination.mainContext.fetch(FetchDescriptor<ReadingNote>())
        XCTAssertEqual(works.count, 1); XCTAssertEqual(notes.count, 3)
        let expected = original.notes.first { $0.text == "图文记录" }!
        XCTAssertEqual(notes.first { $0.id == expected.id }?.imageFiles, expected.imageFiles)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: destinationMedia.directory.path).count, 2)
        for name in document.mediaNames {
            XCTAssertEqual(try sourceMedia.data(for: name, thumbnail: false), try destinationMedia.data(for: name, thumbnail: false))
        }
    }
    func testNewerLocalVersionWinsAndNewerBackupUpdates() throws {
        let (store, media) = try library()
        let work = try fixture(context: store.mainContext, media: media)
        var snapshot = try BackupService.snapshot(context: store.mainContext)
        work.title = "本机较新版本"; work.updatedAt = Date(timeIntervalSince1970: 1_800_000_000)
        try store.mainContext.save()
        let folder = try root()
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("media"), withIntermediateDirectories: true)
        for name in snapshot.mediaNames { try FileManager.default.copyItem(at: media.url(for: name), to: folder.appendingPathComponent("media/" + name)) }
        try BackupService.merge(PreparedBackup(folder: folder, document: snapshot), container: store, media: media)
        let freshContext = ModelContext(store)
        XCTAssertEqual(try freshContext.fetch(FetchDescriptor<WorkItem>()).first?.title, "本机较新版本")
        snapshot.works[0].title = "备份较新版本"
        snapshot.works[0].updatedAt = Date(timeIntervalSince1970: 1_900_000_000)
        try BackupService.merge(PreparedBackup(folder: folder, document: snapshot), container: store, media: media)
        XCTAssertEqual(try ModelContext(store).fetch(FetchDescriptor<WorkItem>()).first?.title, "备份较新版本")
    }
    func testInvalidAndIncompleteBackupsAreRejected() throws {
        let id = UUID()
        let row = WorkSnapshot(id: id, title: "作品", creator: "", kind: .movie, coverFile: nil, createdAt: .now, updatedAt: .now)
        var document = BackupDocument(works: [row, row], notes: [])
        XCTAssertThrowsError(try document.validate(availableMedia: []))
        document.works = [row]; document.formatVersion = 9
        XCTAssertThrowsError(try document.validate(availableMedia: []))
        document.formatVersion = 1; document.works[0].coverFile = UUID().uuidString + ".image"
        XCTAssertThrowsError(try document.validate(availableMedia: []))
        document.works[0].coverFile = "../outside.image"
        XCTAssertThrowsError(try document.validate(availableMedia: ["../outside.image"]))
        document.works[0].coverFile = nil
        document.notes = [NoteSnapshot(id: UUID(), workID: UUID(), text: "孤立记录", imageFiles: [], createdAt: .now, updatedAt: .now)]
        XCTAssertThrowsError(try document.validate(availableMedia: []))
        let invalid = try root().appendingPathComponent("invalid.zip")
        try Data("not a zip".utf8).write(to: invalid)
        XCTAssertThrowsError(try BackupService.prepare(invalid))
    }
    func testMaliciousZIPPathsAreRejected() throws {
        let archiveURL = try root().appendingPathComponent("bad.zip")
        let archive = try Archive(url: archiveURL, accessMode: .create)
        let bytes = Data("bad".utf8)
        try archive.addEntry(with: "../escape", type: .file, uncompressedSize: Int64(bytes.count)) { position, size in
            bytes.subdata(in: Int(position)..<min(Int(position) + size, bytes.count))
        }
        XCTAssertThrowsError(try BackupService.prepare(archiveURL))
    }
    func testFailedMergeDoesNotChangeLibraryOrLeaveCopiedImages() throws {
        let (store, media) = try library()
        _ = try fixture(context: store.mainContext, media: media)
        let before = try BackupService.snapshot(context: store.mainContext)
        let missing = UUID().uuidString + ".image"
        let row = WorkSnapshot(id: UUID(), title: "未完成导入", creator: "", kind: .documentary,
                               coverFile: missing, createdAt: .now, updatedAt: .now)
        let prepared = PreparedBackup(folder: try root(), document: BackupDocument(works: [row], notes: []))
        XCTAssertThrowsError(try BackupService.merge(prepared, container: store, media: media))
        XCTAssertEqual(try ModelContext(store).fetchCount(FetchDescriptor<WorkItem>()), before.works.count)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: media.directory.path).count, 2)
    }
    func testImageValidationRejectsInvalidDataAndPaths() throws {
        let media = MediaStore(root: try root())
        XCTAssertThrowsError(try media.importImage(Data("this is not an image".utf8)))
        XCTAssertFalse(MediaStore.validName("../../escape.image"))
        XCTAssertThrowsError(try media.data(for: "../escape.image", thumbnail: false))
    }
    func testDeletingWorkCascadesToNotes() throws {
        let (store, media) = try library()
        let work = try fixture(context: store.mainContext, media: media)
        // Use the same transactional deletion behavior without shared production media cleanup.
        store.mainContext.delete(work); try store.mainContext.save()
        XCTAssertEqual(try store.mainContext.fetchCount(FetchDescriptor<WorkItem>()), 0)
        XCTAssertEqual(try store.mainContext.fetchCount(FetchDescriptor<ReadingNote>()), 0)
    }
    func testPhotoLayoutFitsWholeImageAndPreservesZoom() {
        let viewer = PhotoZoomScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 600))
        viewer.display(UIImage(data: image()))
        viewer.layoutIfNeeded()
        XCTAssertEqual(viewer.picture.frame.width, 320, accuracy: 0.5)
        XCTAssertEqual(viewer.picture.frame.height, 512, accuracy: 0.5)
        XCTAssertEqual(viewer.contentInset.top, 44, accuracy: 0.5)
        viewer.setZoomScale(2, animated: false)
        viewer.setNeedsLayout(); viewer.layoutIfNeeded()
        XCTAssertEqual(viewer.zoomScale, 2, accuracy: 0.01)
        XCTAssertEqual(viewer.contentSize.width, 640, accuracy: 0.5)
        XCTAssertEqual(viewer.picture.accessibilityValue, "200%")
        viewer.setZoomScale(1, animated: false)
        viewer.layoutIfNeeded()
        XCTAssertEqual(viewer.contentInset.top, 44, accuracy: 0.5)
    }
}
