import Foundation
import Testing
@testable import Incipit

struct LibraryFilterTests {
    private let reader = LibraryQueryTests.reader
    private let site = Site(title: "夏", pageFilter: true, homeTags: [99], homeExcludeTags: [8], homeMatchAny: true)

    @Test func combinedFiltersPersistAcrossPagesAndRestoreSort() {
        var query = Catalog.Query(site: site, user: reader)
        query.search = "潮風"
        query.sort = .title
        query.descending = true
        var filters = LibraryFilters()
        filters.select(.author(2, "夏野"))
        filters.select(.author(1, "冬木"))
        filters.select(.tag(8, "旅"))
        filters.select(.tag(3, "日常"))
        filters.select(.tag(3, "日常"))
        filters.select(.series(.init(id: 1, name: "海")))
        filters.select(.series(.init(id: 2, name: "空")))
        filters.pages = PageFilter(lower: "６", upper: "120")
        query.setFilters(filters)
        #expect(!query.grouped && !query.isLanding && !query.allowsSort)
        #expect(query.filters.count == 5)
        for offset in [0, 25] {
            let items = query.items(offset: offset)
            func values(_ name: String) -> [String] { items.filter { $0.name == name }.compactMap(\.value) }
            #expect(values("author") == ["1"])
            #expect(values("tag") == ["8", "3"])
            #expect(values("anyTag").isEmpty && values("notTag").isEmpty)
            #expect(values("series") == ["2"])
            #expect(values("minPages") == ["6"] && values("maxPages") == ["120"])
            #expect(values("sort") == ["series"] && values("order") == ["asc"])
            #expect(values("search") == ["潮風"] && values("offset") == [String(offset)])
            #expect(values("group").isEmpty)
        }
        filters.remove(.series(.init(id: 2, name: "空")))
        query.setFilters(filters)
        #expect(query.allowsSort && query.sort == .title && query.descending)
        query.setFilters(LibraryFilters())
        #expect(query.search == "潮風" && !query.grouped)
        query.search = ""
        #expect(query.grouped && query.isLanding)
    }

    @Test func homeRulesOnlyHideTagSuggestionsBeforeSearching() {
        var query = Catalog.Query(site: site, user: reader)
        var draft = LibraryFilters()
        #expect(query.hiddenTags(for: draft) == [99, 8])
        draft.select(.author(1, "冬木"))
        #expect(query.hiddenTags(for: draft).isEmpty)
        query.search = "潮風"
        #expect(query.hiddenTags(for: LibraryFilters()).isEmpty)
    }

    @Test(arguments: [true, false])
    func collectionRulesAreLockedAndUserTagsAreAlwaysRequired(matchAny: Bool) {
        let category = LibraryCollection(id: 1, name: "単行本", tagIds: [4, 9], excludeTagIds: [3],
                                         matchAny: matchAny, sort: "title")
        var query = Catalog.Query(section: .collection(category), site: site, user: reader)
        #expect(query.allowsFilters && !query.allowsSort)
        var filters = LibraryFilters()
        for id in [4, 3, 5, 7] { filters.select(.tag(id, String(id))) }
        query.setFilters(filters)
        #expect(query.filters.facets.map(\.id) == [5, 7])
        let items = query.items(offset: 0)
        let tags = items.filter { $0.name == "tag" }.compactMap(\.value)
        let anyTags = items.filter { $0.name == "anyTag" }.compactMap(\.value)
        #expect(tags == (matchAny ? ["5", "7"] : ["4", "9", "5", "7"]))
        #expect(anyTags == (matchAny ? ["4", "9"] : []))
        #expect(items.filter { $0.name == "notTag" }.compactMap(\.value) == ["3"])
        #expect(!query.grouped)
        query.setFilters(LibraryFilters())
        #expect(query.grouped && !query.isLanding)
    }

    @Test func pagesAreOptionalAndRequireServerOptIn() {
        for bounds in [PageFilter(lower: "20"), PageFilter(upper: "60"), PageFilter(lower: "35", upper: "35")] {
            var filters = LibraryFilters()
            filters.pages = bounds
            var query = Catalog.Query(site: site, user: reader)
            query.setFilters(filters)
            let items = query.items(offset: 0)
            #expect(!query.grouped && !query.isLanding)
            #expect(!items.contains { $0.name.lowercased().contains("tag") })
            #expect(items.first { $0.name == "minPages" }?.value == bounds.minimum.map(String.init))
            #expect(items.first { $0.name == "maxPages" }?.value == bounds.maximum.map(String.init))
            for flag in [false, nil] {
                var disabled = Catalog.Query(site: Site(title: "冬", pageFilter: flag), user: reader)
                disabled.setFilters(query.filters)
                #expect(disabled.isLanding && disabled.grouped)
                filters.select(.tag(1, "海"))
                disabled.setFilters(filters)
                #expect(disabled.filters.count == 1 && disabled.filters.pages.isEmpty)
                #expect(!disabled.items(offset: 0).contains { $0.name.hasSuffix("Pages") })
                filters.remove(.tag(1, "海"))
            }
        }
    }

    @Test func pageInputsRejectInvalidRangesAndSupportJapaneseDigits() {
        #expect(PageFilter().error == nil)
        #expect(PageFilter(lower: "５", upper: "５").title == L10n.count("library.exactPages", 5))
        #expect(PageFilter(lower: "6", upper: "5").error != nil)
        for value in ["-1", "0", "2.5", "春", String(repeating: "9", count: 26)] {
            #expect(PageFilter(lower: value).error != nil)
            #expect(PageFilter(upper: value).error != nil)
        }
    }
}
