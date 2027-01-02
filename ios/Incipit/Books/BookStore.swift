import CryptoKit
import Foundation
import CoreGraphics
import UniformTypeIdentifiers

struct DeviceBook: Identifiable, Codable, Sendable {
    enum Page: Codable {
        case image(String)
        case pdf(Int)
        case text(String, Int)
    }

    let id: String
    var title: String
    let format: String
    var pages: [Page] = []
    var page = 0
    var modified = Date()
    var favorite = false
    var rightBound: Bool?

    var book: Book {
        Book(id: 0, title: title, authors: nil, series: nil, lastModified: nil, formats: [.init(format: format)])
    }
}

enum ImportError: LocalizedError {
    case unsupported, protected, tooLarge

    var errorDescription: String? {
        switch self {
        case .unsupported: String(localized: "import.unsupported")
        case .protected: String(localized: "import.protected")
        case .tooLarge: String(localized: "import.large")
        }
    }
}

/// The provider's URL is only used while coordinated access is active. All reading,
/// including after the original moves or goes offline, uses the app's private copy.
actor BookStore {
    static let shared = BookStore(root: URL.applicationSupportDirectory.appending(path: "Books"))
    static let extensions = ["cbz", "zip", "cbr", "rar", "pdf", "epub"]
    static var types: [UTType] {
        extensions.compactMap { UTType(filenameExtension: $0) } + [.zip, .pdf, .epub]
    }

    nonisolated let root: URL
    init(root: URL) { self.root = root }

    nonisolated func directory(_ id: String) -> URL { root.appending(path: id, directoryHint: .isDirectory) }

    func list() throws -> [DeviceBook] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        let directories = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil,
                                                                      options: .skipsHiddenFiles)
        return directories.compactMap { try? get($0.lastPathComponent) }.sorted { $0.modified > $1.modified }
    }

    func get(_ id: String) throws -> DeviceBook {
        let item = try JSONDecoder().decode(DeviceBook.self, from: Data(contentsOf: directory(id).appending(path: "book.json")))
        guard item.id == id else { throw ImportError.unsupported }
        return item
    }

    func update(_ id: String, page: Int? = nil, favorite: Bool? = nil) throws {
        var item = try get(id)
        if let page {
            item.page = page
            item.modified = Date()
        }
        if let favorite { item.favorite = favorite }
        try write(item, in: directory(id))
    }

    private func write(_ item: DeviceBook, in folder: URL) throws {
        try JSONEncoder().encode(item).write(to: folder.appending(path: "book.json"), options: .atomic)
    }

    func delete(_ item: DeviceBook) throws {
        try FileManager.default.removeItem(at: directory(item.id))
    }

    func add(_ url: URL) throws -> DeviceBook {
        guard url.isFileURL, Self.extensions.contains(url.pathExtension.lowercased()) else { throw ImportError.unsupported }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var error: NSError?
        var result: Result<DeviceBook, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &error) { source in
            result = Result { try ingest(source, name: url.lastPathComponent) }
        }
        if let error { throw error }
        guard let result else { throw ImportError.unsupported }
        return try result.get()
    }

    private func ingest(_ url: URL, name: String) throws -> DeviceBook {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var digest = SHA256()
        while let data = try file.read(upToCount: 1024 * 1024), !data.isEmpty {
            try Task.checkCancellation()
            digest.update(data: data)
        }
        let id = digest.finalize().map { String(format: "%02x", $0) }.joined()
        if let item = try? get(id) { return item }

        let manager = FileManager.default
        let staging = root.appending(path: "." + UUID().uuidString, directoryHint: .isDirectory)
        try manager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: staging) }
        let title = (name as NSString).deletingPathExtension
        var item = DeviceBook(id: id, title: title, format: (name as NSString).pathExtension.uppercased())
        if item.format == "PDF" {
            guard let document = CGPDFDocument(url as CFURL) else { throw ImportError.unsupported }
            guard document.isUnlocked else { throw ImportError.protected }
            guard document.numberOfPages > 0 else { throw IncipitError.noPages }
            item.pages = (1...document.numberOfPages).map(DeviceBook.Page.pdf)
            try manager.copyItem(at: url, to: staging.appending(path: "book.pdf"))
        } else {
            let archive = try BookArchive(url: url, folder: staging, epub: item.format == "EPUB")
            if item.format == "EPUB" {
                try EPUB(archive: archive).read(into: &item)
            } else {
                item.pages = archive.images.sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
                    .map { .image($0.value) }
            }
        }
        guard !item.pages.isEmpty else { throw IncipitError.noPages }
        try Task.checkCancellation()
        try write(item, in: staging)
        try manager.moveItem(at: staging, to: directory(id))
        return item
    }
}
