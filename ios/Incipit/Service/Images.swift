import UIKit
import ImageIO

/// Decoding off the main actor keeps the curl interactive. Synchronous cache hits
/// let UIKit capture the back of a leaf in the same frame as the gesture begins.
@MainActor
final class Images {
    private let client: IncipitClient?
    private let cache = NSCache<NSString, UIImage>()
    private let pageBytes = NSCache<NSString, NSData>()
    private var downloads: [String: Task<Data, Error>] = [:]
    private var requests: [String: Task<UIImage, Error>] = [:]

    init(client: IncipitClient?) {
        self.client = client
        cache.totalCostLimit = 112 * 1024 * 1024
        pageBytes.totalCostLimit = 48 * 1024 * 1024
    }

    private func key(_ book: Book, _ page: Int?) -> String {
        "\(book.id)/\(book.lastModified ?? "")/\(page ?? -1)"
    }

    func cached(_ book: Book, page: Int) -> UIImage? {
        cache.object(forKey: key(book, page) as NSString)
    }

    // Keep distant scans compressed so they don't evict the next curl's decoded faces.
    func prefetch(_ book: Book, page: Int, decode: Bool) async {
        guard !Task.isCancelled, cached(book, page: page) == nil else { return }
        if decode {
            _ = try? await image(book, page: page)
        } else if let client {
            _ = try? await download(book, page: page, client: client)
        }
    }

    private func download(_ book: Book, page: Int, client: IncipitClient) async throws -> Data {
        let key = key(book, page)
        if let data = pageBytes.object(forKey: key as NSString) { return data as Data }
        if let existing = downloads[key] { return try await existing.value }
        let task = Task { try await client.image(book, page: page) }
        downloads[key] = task
        defer { downloads[key] = nil }
        let data = try await task.value
        pageBytes.setObject(data as NSData, forKey: key as NSString, cost: data.count)
        return data
    }

    func image(_ book: Book, page: Int? = nil) async throws -> UIImage {
        let key = key(book, page)
        if let image = cache.object(forKey: key as NSString) { return image }
        guard let page else {
            // Scrolling past a cover cancels the SwiftUI task and its URL request.
            let image = try await Self.load(client, book: book, page: nil)
            cache.setObject(image, forKey: key as NSString, cost: Int(image.size.width * image.size.height) * 4)
            return image
        }
        if let existing = requests[key] { return try await existing.value }
        let task = Task {
            if let client {
                let data = try await download(book, page: page, client: client)
                return try await Self.decode(data, page: page, preview: false, sample: false)
            }
            return try await Self.load(nil, book: book, page: page)
        }
        requests[key] = task
        defer { requests[key] = nil }
        let image: UIImage
        do {
            image = try await task.value
        } catch {
            // Retrying a malformed response must fetch fresh bytes.
            pageBytes.removeObject(forKey: key as NSString)
            throw error
        }
        if let cg = image.cgImage {
            cache.setObject(image, forKey: key as NSString, cost: cg.bytesPerRow * cg.height)
        }
        return image
    }

    // The filmstrip can span hundreds of pages. Never fetch full-resolution pages
    // for it or retain their decoded bitmaps in the thumbnail cache.
    func preview(_ book: Book, page: Int) async throws -> UIImage {
        let key = ("preview/" + key(book, page)) as NSString
        if let image = cache.object(forKey: key) { return image }
        let thumbnail: UIImage
        if let full = cached(book, page: page),
           let small = await full.byPreparingThumbnail(ofSize: CGSize(width: 200, height: 300)) {
            thumbnail = small
        } else {
            thumbnail = try await Self.load(client, book: book, page: page, preview: true)
        }
        cache.setObject(thumbnail, forKey: key, cost: 240_000)
        return thumbnail
    }

    @concurrent
    private static func load(_ client: IncipitClient?, book: Book, page: Int?, preview: Bool = false) async throws -> UIImage {
        let data: Data
        if let client {
            data = try await client.image(book, page: page, preview: preview)
        } else {
            if page == nil || page == 0 { return UIImage(resource: .sampleCover) }
            let name = "Sample\(((page ?? 0) + 1) / 2)"
            guard let url = Bundle.main.url(forResource: name, withExtension: "jpg") else {
                throw IncipitError.invalidImage
            }
            data = try Data(contentsOf: url)
        }

        return try await decode(data, page: page, preview: preview, sample: client == nil)
    }

    @concurrent
    private static func decode(_ data: Data, page: Int?, preview: Bool, sample: Bool) async throws -> UIImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: preview ? 400 : page == nil ? 680 : 3600
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw IncipitError.invalidImage
        }
        if sample, let page, page > 0 {
            let half = image.width / 2
            let rect = CGRect(x: page.isMultiple(of: 2) ? 0 : half, y: 0, width: half, height: image.height)
            guard let leaf = image.cropping(to: rect) else { throw IncipitError.invalidImage }
            return UIImage(cgImage: leaf)
        }
        return UIImage(cgImage: image)
    }
}
