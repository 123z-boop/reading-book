import UIKit
import SwiftData

// Preview fixtures are generated locally and are only enabled by UI-test launch arguments.
@MainActor enum DemoLibrary {
    static func seed(context: ModelContext) throws {
        guard try context.fetchCount(FetchDescriptor<WorkItem>()) == 0 else { return }
        let entries: [(String, String, WorkKind, UIColor)] = [
            ("山间来信", "林间", .book, UIColor(red: 0.40, green: 0.49, blue: 0.36, alpha: 1)),
            ("光影之间", "陈远", .movie, UIColor(red: 0.35, green: 0.43, blue: 0.53, alpha: 1)),
            ("蓝色星球", "自然影像", .documentary, UIColor(red: 0.26, green: 0.52, blue: 0.60, alpha: 1)),
            ("慢慢生活", "许知", .book, UIColor(red: 0.72, green: 0.51, blue: 0.38, alpha: 1)),
            ("风经过的地方", "周野", .movie, UIColor(red: 0.66, green: 0.65, blue: 0.47, alpha: 1)),
            ("时间的纹理", "沈川", .book, UIColor(red: 0.47, green: 0.43, blue: 0.48, alpha: 1))
        ]
        for (index, entry) in entries.enumerated() {
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 600))
            let image = renderer.image { ctx in
                entry.3.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 600))
                UIColor.white.withAlphaComponent(0.13).setFill()
                ctx.cgContext.fillEllipse(in: CGRect(x: 90, y: 230, width: 280, height: 280))
                UIColor.white.withAlphaComponent(0.08).setFill()
                ctx.cgContext.fillEllipse(in: CGRect(x: -70, y: 330, width: 350, height: 350))
                let paragraph = NSMutableParagraphStyle(); paragraph.alignment = .center
                (entry.0 as NSString).draw(in: CGRect(x: 40, y: 90, width: 320, height: 180), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 40, weight: .medium), .foregroundColor: UIColor.white, .paragraphStyle: paragraph
                ])
                (entry.1 as NSString).draw(in: CGRect(x: 40, y: 500, width: 320, height: 40), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 18), .foregroundColor: UIColor.white.withAlphaComponent(0.8), .paragraphStyle: paragraph
                ])
            }
            let cover = try MediaStore.shared.importImage(image.pngData()!)
            let work = WorkItem(title: entry.0, creator: entry.1, kind: entry.2, coverFile: cover,
                                createdAt: Date(timeIntervalSince1970: 1_790_000_000 - Double(index * 86400)))
            context.insert(work)
            if index == 0 {
                let excerpt = UIGraphicsImageRenderer(size: CGSize(width: 650, height: 300)).image { ctx in
                    UIColor(red: 0.94, green: 0.92, blue: 0.86, alpha: 1).setFill()
                    ctx.fill(CGRect(x: 0, y: 0, width: 650, height: 300))
                    ("让生活慢下来，\n才能听见心里的回声。" as NSString).draw(
                        in: CGRect(x: 55, y: 90, width: 540, height: 160), withAttributes: [
                            .font: UIFont.systemFont(ofSize: 30, weight: .light),
                            .foregroundColor: UIColor(red: 0.28, green: 0.31, blue: 0.25, alpha: 1)
                        ])
                }
                let excerptFile = try MediaStore.shared.importImage(excerpt.pngData()!)
                let note = ReadingNote(text: "有些书读得很慢，却会在某个普通的下午，突然想起其中的一句话。\n\n今天想记住的是：给自己一点留白，让生活有被看见的余地。",
                                       imageFiles: ProcessInfo.processInfo.arguments.contains("--gallery-fixture") ? [excerptFile, cover] : [excerptFile],
                                       work: work, createdAt: Date(timeIntervalSince1970: 1_790_000_000))
                context.insert(note)
            }
        }
        if ProcessInfo.processInfo.arguments.contains("--large-shelf") {
            for index in 0..<300 {
                context.insert(WorkItem(title: "书架里的第 \(index + 1) 部作品", kind: WorkKind.allCases[index % 3],
                                        createdAt: Date(timeIntervalSince1970: 1_600_000_000 - Double(index))))
            }
        }
        try context.save()
    }
}
