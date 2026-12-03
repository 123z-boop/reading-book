import Foundation
import UIKit
import ImageIO

struct MediaStore: Sendable {
    static let shared = MediaStore(root: AppStoragePaths.root)
    let root: URL
    var directory: URL { root.appendingPathComponent("media", isDirectory: true) }
    var thumbnails: URL { root.appendingPathComponent("thumbnails", isDirectory: true) }

    static func validName(_ name: String) -> Bool {
        guard name.hasSuffix(".image") else { return false }
        return UUID(uuidString: String(name.dropLast(6))) != nil
            && !name.contains("/") && !name.contains("\\")
    }
    func url(for name: String, thumbnail: Bool = false) -> URL {
        (thumbnail ? thumbnails : directory).appendingPathComponent(name)
    }
    @discardableResult func importImage(_ data: Data) throws -> String {
        guard data.count <= 50 * 1024 * 1024, let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
              let height = properties[kCGImagePropertyPixelHeight] as? NSNumber,
              width.doubleValue > 0, height.doubleValue > 0,
              width.doubleValue * height.doubleValue <= 100_000_000 else {
            throw AppError.message("这张图片无法读取或过大，请选择其他图片（单张不超过 50 MB）。")
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".image"
        try data.write(to: url(for: name), options: .atomic)
        return name
    }
    func data(for name: String, thumbnail: Bool) throws -> Data {
        guard Self.validName(name) else { throw AppError.message("图片路径无效。") }
        let original = url(for: name)
        guard thumbnail else { return try Data(contentsOf: original) }
        let cached = url(for: name, thumbnail: true)
        if let data = try? Data(contentsOf: cached) { return data }
        guard let source = CGImageSourceCreateWithURL(original as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1000
              ] as CFDictionary), let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.85)
        else { throw AppError.message("无法显示这张图片。") }
        try? FileManager.default.createDirectory(at: thumbnails, withIntermediateDirectories: true)
        try? data.write(to: cached, options: .atomic)
        return data
    }
    func remove(_ names: [String]) {
        for name in names where Self.validName(name) {
            try? FileManager.default.removeItem(at: url(for: name))
            try? FileManager.default.removeItem(at: url(for: name, thumbnail: true))
        }
    }
    static func download(_ input: String) async throws -> Data {
        guard let url = URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", url.host != nil else {
            throw AppError.message("请粘贴以 https:// 开头的图片直链。")
        }
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let (temporary, response) = try await session.download(for: URLRequest(url: url, timeoutInterval: 30))
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              response.url?.scheme?.lowercased() == "https" else {
            throw AppError.message("图片下载失败，请检查链接后重试。")
        }
        let size = try temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= 50 * 1024 * 1024 else { throw AppError.message("图片超过 50 MB，请使用较小的图片。") }
        return try Data(contentsOf: temporary)
    }
}
