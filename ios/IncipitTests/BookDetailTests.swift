import Foundation
import Testing
@testable import Incipit

struct BookDetailTests {
    private var volume: Book {
        Book(id: 44, title: "海", authors: [.init(name: "海野", id: 13)], series: .init(id: 2, name: "夏"),
             lastModified: nil, formats: [.init(format: "CBZ")])
    }

    @Test func volumeAndSeriesMembershipAreIndependent() throws {
        let one = BookSelection(volume).target
        let all = BookSelection(volume, asSeries: true).target
        #expect(one.path == "books/44")
        #expect(all.path == "series/2")
        let standalone = Book(id: 45, title: "川", authors: nil, series: nil, lastModified: nil, formats: nil)
        #expect(BookSelection(standalone, asSeries: true).target == .book(45))
        let data = Data(#"{"book":[1,3],"series":[3,4]}"#.utf8)
        var membership = try JSONDecoder().decode(ShelfMembership.self, from: data)
        #expect(membership[one].contains(1))
        #expect(!membership[all].contains(1))
        membership[one].remove(3)
        membership[all].insert(1)
        #expect(membership.book == [1])
        #expect(membership.series == [1, 3, 4])
    }

    @Test @MainActor func onlyOwnShelvesCanBeChosen() throws {
        let shelves = ShelfDirectory()
        let reader = LibraryQueryTests.reader
        shelves.add(.init(id: 1, name: "Favorites", isDefault: true, isPublic: false, ownerName: nil, userId: reader.id))
        shelves.add(.init(id: 2, name: "他の人の本棚", isDefault: false, isPublic: true, ownerName: "nagi", userId: 9))
        shelves.add(.init(id: 3, name: "共有", isDefault: false, isPublic: true, ownerName: nil, userId: reader.id))
        let client = IncipitClient(origin: try IncipitClient.serverURL("https://library.example"))
        let connection = Account.Connection(user: reader, site: Site(title: "夏"), client: client,
                                            images: Images(client: client), shelves: shelves)
        let model = BookDetailModel(selection: BookSelection(volume), connection: connection)
        #expect(model.favorite?.id == 1)
        #expect(model.others.map(\.id) == [3])
    }

    @Test func metadataAndPlainTextDoNotLoadMarkup() throws {
        let data = Data(#"{"id":8,"title":"夏","authors":[{"name":"海野","id":13}],"tags":[{"name":"旅","id":7}],"rating":9,"formats":[{"format":"CBZ","size":2345}]}"#.utf8)
        let book = try JSONDecoder().decode(Book.self, from: data)
        #expect(book.authors?.first?.id == 13)
        #expect(book.tags?.first?.name == "旅")
        #expect(book.formats?.first?.size == 2345)
        let summary = BookText.summary("<p>海 &amp; 空<br>旅&#x306e;話</p><script>ignored()</script><img src='unused'><p>第&#49;巻</p>")
        #expect(summary == "海 & 空\n旅の話\n第1巻")
        #expect(BookText.date("0001-01-01T00:00:00Z") == nil)
        #expect(BookText.date("2026-07-14T23:59:59Z") != nil)
    }

    @Test func browsingAnAuthorOrTagEscapesHomeFilters() {
        let site = Site(title: "夏", homeTags: [9], homeExcludeTags: [7])
        var query = Catalog.Query(site: site, user: LibraryQueryTests.reader)
        var filters = LibraryFilters()
        filters.select(.tag(7, "旅"))
        query.setFilters(filters)
        #expect(!query.isLanding && !query.grouped)
        let tags = query.items(offset: 0).filter { $0.name.lowercased().contains("tag") }
        #expect(tags == [URLQueryItem(name: "tag", value: "7")])
        filters.remove(.tag(7, "旅"))
        filters.select(.author(13, "海野"))
        query.setFilters(filters)
        #expect(query.items(offset: 0).contains(URLQueryItem(name: "author", value: "13")))
    }

    @Test func finishedBooksResumeFromTheBeginning() {
        #expect(IncipitClient.Position(page: 5, totalPages: 6).resumePage == 0)
        #expect(IncipitClient.Position(page: 2, totalPages: 6).resumePage == 2)
    }
}
