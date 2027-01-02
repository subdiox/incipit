import Foundation
import Testing
import UIKit
@testable import Incipit

struct BookImportTests {
    @Test func rubyAndWritingDirection() throws {
        let content = EPUBMarkup()
        let parser = XMLParser(data: Data("""
            <html class="tate"><body><p>🌙<ruby>月<rp>（</rp><rt>つき</rt><rp>）</rp></ruby>が出た。</p></body></html>
            """.utf8))
        parser.delegate = content
        #expect(parser.parse())
        #expect(content.isVertical("html.tate { -epub-writing-mode: vertical-rl; }"))
        #expect(!content.isVertical(".other { writing-mode: vertical-rl } body { writing-mode: horizontal-tb; }"))
        guard case .text(let chapter) = content.parts.first else { Issue.record("Missing text"); return }
        #expect(chapter.text == "🌙月が出た。")
        #expect(chapter.ruby.first?.reading == "つき")
        #expect(chapter.ruby.first?.start == 2)
        #expect(EPUB.resolve("../images/cover%201.jpg#part", from: "OPS/Text/book.xhtml") == "OPS/images/cover 1.jpg")
    }

    @Test func pagination() throws {
        for vertical in [false, true] {
            let chapter = EPUBChapter(vertical: vertical, text: String(repeating: "おはよう。", count: 300))
            let offsets = try TypesetChapter(chapter).offsets()
            #expect(offsets.count > 1)
            #expect(offsets.first == 0)
            #expect(offsets == offsets.sorted())
            #expect(Set(offsets).count == offsets.count)
        }
    }

    @Test @MainActor func pdfLifecycle() async throws {
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appending(path: "test.pdf")
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 300, height: 400))
        try renderer.writePDF(to: url) { context in
            for i in 1...3 {
                context.beginPage()
                NSString(string: "Page \(i)").draw(at: CGPoint(x: 10, y: 20), withAttributes: nil)
            }
        }
        let store = BookStore(root: root.appending(path: "library"))
        let book = try await store.add(url)
        let source = DeviceSource(book, store: store)
        #expect(try await source.open(0).totalPages == 3)
        try await source.save(.init(page: 1, totalPages: 3), book: 0)
        let copy = try await store.add(url)
        #expect(copy.page == 1)
        #expect(try await store.list().count == 1)
        let image = try await source.image(book.book, page: 1, preview: true)
        #expect(UIImage(data: image)?.size == CGSize(width: 300, height: 400))
        try await store.delete(book)
        #expect(try await store.list().isEmpty)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }
}
