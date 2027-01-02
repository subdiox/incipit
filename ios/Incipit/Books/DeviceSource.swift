import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

actor DeviceSource: ReaderSource {
    private let store: BookStore
    private let item: DeviceBook
    private let folder: URL
    private var pdf: CGPDFDocument?
    private var chapter: (String, TypesetChapter)?

    init(_ item: DeviceBook, store: BookStore = .shared) {
        self.item = item
        self.store = store
        folder = store.directory(item.id)
    }

    func open(_ id: Int) async throws -> IncipitClient.Position {
        let current = try await store.get(item.id)
        return .init(page: current.page, totalPages: current.pages.count)
    }

    func save(_ position: IncipitClient.Position, book id: Int) async throws {
        try await store.update(item.id, page: position.page)
    }

    func image(_ book: Book, page: Int?, preview: Bool) async throws -> Data {
        try Task.checkCancellation()
        let index = page ?? 0
        guard item.pages.indices.contains(index) else { throw IncipitError.noPages }
        let limit: CGFloat = preview ? 400 : page == nil ? 680 : 2800
        switch item.pages[index] {
        case .image(let file):
            return try Data(contentsOf: folder.appending(path: file), options: .mappedIfSafe)
        case .pdf(let number):
            if pdf == nil { pdf = CGPDFDocument(folder.appending(path: "book.pdf") as CFURL) }
            guard let pdfPage = pdf?.page(at: number) else { throw IncipitError.noPages }
            let box = pdfPage.getBoxRect(.cropBox)
            let size = pdfPage.rotationAngle % 180 == 0 ? box.size : CGSize(width: box.height, height: box.width)
            return try Self.render(size: size, limit: limit) { context in
                context.concatenate(pdfPage.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: size),
                                                                rotate: 0, preserveAspectRatio: true))
                context.drawPDFPage(pdfPage)
            }
        case .text(let file, let offset):
            if chapter?.0 != file {
                let data = try Data(contentsOf: folder.appending(path: file))
                chapter = (file, TypesetChapter(try JSONDecoder().decode(EPUBChapter.self, from: data)))
            }
            guard let layout = chapter?.1 else { throw IncipitError.noPages }
            return try Self.render(size: TypesetChapter.size, limit: limit) { context in
                layout.draw(from: offset, in: context)
            }
        }
    }

    private static func render(size: CGSize, limit: CGFloat, draw: (CGContext) -> Void) throws -> Data {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { throw IncipitError.invalidImage }
        let scale = limit / max(size.width, size.height)
        guard scale.isFinite,
              let context = CGContext(data: nil, width: Int((size.width * scale).rounded()),
                                      height: Int((size.height * scale).rounded()), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw IncipitError.invalidImage }
        context.scaleBy(x: scale, y: scale)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(origin: .zero, size: size))
        draw(context)
        let data = NSMutableData()
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw IncipitError.invalidImage }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.93] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw IncipitError.invalidImage }
        return data as Data
    }
}
