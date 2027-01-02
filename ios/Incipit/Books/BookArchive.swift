import Foundation
import LibArchive
import ImageIO

/// Never extract entry paths or links to disk. Only the EPUB resolver sees the
/// logical names. Store validated image payloads under app-generated names.
struct BookArchive {
    let folder: URL
    private(set) var images: [String: String] = [:]
    private(set) var documents: [String: Data] = [:]

    init(url: URL, folder: URL, epub: Bool) throws {
        self.folder = folder
        let reader = ArchiveReader(readOptions: .automaticHeaderEncoding(candidates: [.utf8, .shiftJIS]))
        var bytes = Data()
        var path = ""
        var count = 0
        var total = 0
        var documentBytes = 0
        var image = false
        let imageTypes = ["jpg", "jpeg", "png", "gif", "webp", "bmp", "tif", "tiff", "heic", "avif", "jxl"]
        let textTypes = ["xml", "opf", "xhtml", "html", "htm", "css", "svg"]
        try reader.readDataBlocks(in: url, selecting: { entry in
            try Task.checkCancellation()
            count += 1
            guard count <= 50_000 else { throw ImportError.tooLarge }
            guard entry.fileType == .regular, entry.hardlinkTarget == nil, entry.symlinkTarget == nil else { return .skip }
            let parts = entry.path.replacing("\\", with: "/").split(separator: "/").filter { $0 != "." }
            guard !parts.contains(where: { $0.hasPrefix(".") || $0 == "__MACOSX" }) else { return .skip }
            path = parts.joined(separator: "/")
            let ext = (path as NSString).pathExtension.lowercased()
            image = imageTypes.contains(ext)
            guard image || (epub && textTypes.contains(ext)) else { return .skip }
            guard !entry.isDataEncrypted, !entry.isMetadataEncrypted else { throw ImportError.protected }
            guard entry.size <= 96 * 1024 * 1024 else { throw ImportError.tooLarge }
            bytes = Data()
            return .read
        }, didFinishEntry: { _, _ in
            if image {
                guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
                      CGImageSourceGetCount(source) > 0 else { throw IncipitError.invalidImage }
                let file = "image-\(count)"
                try bytes.write(to: folder.appending(path: file))
                images[path] = file
            } else {
                documents[path] = bytes
            }
        }) { _, block in
            try Task.checkCancellation()
            total += block.data.count
            if !image { documentBytes += block.data.count }
            guard block.offset == bytes.count, bytes.count + block.data.count <= 96 * 1024 * 1024,
                  documentBytes <= 32 * 1024 * 1024, total <= 4 * 1024 * 1024 * 1024 else { throw ImportError.tooLarge }
            bytes.append(block.data)
            return .continueReading
        }
    }
}
