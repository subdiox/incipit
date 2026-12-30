import SwiftUI
import Testing
@testable import Incipit

struct LibraryLayoutTests {
    @MainActor @Test func sidebarRowsGrowWithDynamicType() {
        func rowHeight(_ size: DynamicTypeSize) -> CGFloat {
            let row = LibrarySidebarItem(section: .reading, selected: true) { _ in }
                .environment(\.dynamicTypeSize, size)
            let host = UIHostingController(rootView: row)
            return host.sizeThatFits(in: CGSize(width: 184, height: 1000)).height
        }
        let standard = rowHeight(.large)
        #expect(standard >= 44)
        #expect(rowHeight(.accessibility3) > standard)
    }

    @Test @MainActor func railCardSizeDoesNotDependOnTitleLength() throws {
        let url = try IncipitClient.serverURL("https://library.example")
        let images = Images(client: IncipitClient(origin: url))
        func size(_ title: String, type: DynamicTypeSize) -> CGSize {
            let book = Book(id: 1, title: title, authors: nil, series: nil, lastModified: nil, formats: nil)
            let card = BookCard(book: book, images: images, progress: nil, open: { _ in },
                                filter: { _ in }, railWidth: 130)
                .frame(width: 130)
                .environment(\.dynamicTypeSize, type)
            return UIHostingController(rootView: card).sizeThatFits(in: CGSize(width: 130, height: 1200))
        }
        for type: DynamicTypeSize in [.large, .xxxLarge, .accessibility2] {
            let short = size("海", type: type)
            let long = size("遠い夏の日に出会った名前のない港町の小さな本屋について", type: type)
            #expect(abs(short.height - long.height) < 1)
            #expect(short.width == long.width)
            #expect(short.height > 195)
        }
    }

    @Test @MainActor func activeFiltersWrapOnNarrowScreensAndAtLargerTextSizes() {
        var filters = LibraryFilters()
        filters.select(.author(1, "海野あおい"))
        filters.select(.tag(1, "日常"))
        filters.select(.tag(2, "旅行"))
        filters.pages = PageFilter(lower: "100", upper: "200")
        func size(_ width: CGFloat, type: DynamicTypeSize) -> CGSize {
            let chips = ActiveFilters(filters: filters, apply: { _ in })
                .environment(\.dynamicTypeSize, type)
            return UIHostingController(rootView: chips).sizeThatFits(in: CGSize(width: width, height: 1200))
        }
        let wide = size(680, type: .large)
        let narrow = size(300, type: .large)
        let larger = size(300, type: .accessibility2)
        #expect(wide.height >= 44)
        #expect(narrow.height > wide.height && narrow.width <= 300)
        #expect(larger.height > narrow.height && larger.width <= 300)
    }

    @Test func columnsFollowTheWindowAndDuoFold() {
        #expect(LibraryLayout(size: CGSize(width: 951, height: 669)) == .sideBySide)
        #expect(LibraryLayout(size: CGSize(width: 669, height: 951)) == .compact)
        #expect(LibraryLayout(size: CGSize(width: 678, height: 466)) == .overlay)
        #expect(LibraryLayout(size: CGSize(width: 466, height: 678)) == .compact)
        #expect(LibraryLayout(size: CGSize(width: 420, height: 380)) == .compact)
        #expect(LibraryLayout(size: CGSize(width: 820, height: 1180)) == .sideBySide)
    }

    @MainActor @Test func historyAndShelvesSearchLocally() {
        let shelf = IncipitClient.Shelf(id: 3, name: "Favorites", isDefault: true, isPublic: false, ownerName: nil, userId: 1)
        #expect(LibrarySection.shelf(shelf).title == String(localized: "shelves.favorites"))
        let site = Site(title: "本の森")
        let user = LibraryQueryTests.reader
        for section in [LibrarySection.reading, .history, .recommended, .shelf(shelf)] {
            var query = Catalog.Query(section: section, site: site, user: user)
            #expect(!query.allowsFilters)
            query.search = "海"
            #expect(query.request == Catalog.Query(section: section, site: site, user: user))
        }
        var query = Catalog.Query(site: site, user: user)
        var filters = LibraryFilters()
        filters.select(.series(.init(id: 1, name: "旅")))
        query.setFilters(filters)
        query.search = "海"
        #expect(query.request == query)
    }
}
