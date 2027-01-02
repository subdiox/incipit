#if targetEnvironment(simulator)
import Foundation
import Testing
import UIKit
@testable import Incipit

/// Opt-in local integration checks. The fixture directory belongs to the test
/// simulator. Neither sample books nor server credentials are app resources.
struct ServerIntegrationTests {
    static let fixtures = URL.documentsDirectory.appending(path: "qa")
    static var configured: Bool { FileManager.default.fileExists(atPath: fixtures.appending(path: "config.json").path) }

    @Test(.enabled(if: Self.configured), arguments: ["zip", "cbz", "rar", "cbr", "epub"])
    func importBook(_ ext: String) async throws {
        let store = BookStore(root: URL.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: store.root) }
        let file = Self.fixtures.appending(path: ext == "epub" ? "Novel.epub" : "Comic." + ext)
        let item = try await store.add(file)
        let source = DeviceSource(item, store: store)
        let count = try await source.open(0).totalPages
        if ext == "epub" {
            #expect(item.title == "夜の図書館")
            #expect(item.rightBound == true)
            #expect(count >= 4)
        } else {
            #expect(count == 2)
        }
        for index in item.pages.indices {
            let data = try await source.image(item.book, page: index, preview: ext != "epub")
            #expect(UIImage(data: data) != nil)
            if ext == "epub" { try data.write(to: Self.fixtures.appending(path: "page-\(index).jpg")) }
            else if index == 0 { #expect(data.count < 200_000) }
        }
        try await source.save(.init(page: 1, totalPages: count), book: 0)
        #expect(try await DeviceSource(item, store: store).open(0).page == 1)
    }

    @Test(.enabled(if: Self.configured), arguments: RemoteServer.Kind.allCases)
    func browseReadResume(_ kind: RemoteServer.Kind) async throws {
        let data = try Data(contentsOf: Self.fixtures.appending(path: "config.json"))
        let secrets = try JSONDecoder().decode([String: String].self, from: data)
        let address: String = switch kind {
        case .komga: "http://127.0.0.1:28981"
        case .kavita: "http://127.0.0.1:28982"
        case .smb: "smb://127.0.0.1:28983/Books"
        case .webDAV: "http://127.0.0.1:28984"
        }
        let password = try #require(secrets[kind.isShare ? "share" : kind.rawValue.lowercased()])
        let server = try RemoteServer(kind: kind, address: address, user: kind == .komga ? "reader@example.invalid" : "reviewer",
                                      password: password)
        let library = RemoteLibrary(server)
        var entries = try await library.entries()
        let first = try #require(entries.first)
        if first.folder { entries = try await library.entries(in: first) }
        #expect(entries.count >= 2)
        let entry = try #require(entries.first)
        let store = BookStore(root: URL.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: store.root) }
        let source: any ReaderSource
        let reopened: any ReaderSource
        if kind.isShare {
            let item = try await library.download(entry, store: store)
            source = DeviceSource(item, store: store)
            reopened = DeviceSource(item, store: store)
        } else {
            source = RemoteReader(library: library, entry: entry)
            reopened = RemoteReader(library: RemoteLibrary(server), entry: entry)
        }
        let initial = try await source.open(0)
        #expect(initial.totalPages >= 4)
        for page in [nil, 0, 1] as [Int?] {
            let image = try await source.image(entry.book, page: page, preview: false)
            #expect(UIImage(data: image) != nil)
        }
        let preview = try await source.image(entry.book, page: 1, preview: true)
        #expect(UIImage(data: preview) != nil)
        let target = initial.page == 1 ? 2 : 1
        try await source.save(.init(page: target, totalPages: initial.totalPages), book: 0)
        #expect(try await reopened.open(0).page == target)
    }
}
#endif
