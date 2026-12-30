import Foundation
import Testing
@testable import Incipit

struct LibraryQueryTests {
    static let reader = IncipitClient.User(id: 1, username: "sora", isAdmin: false, source: "local",
                                            canDownload: true, canUpload: false, canEdit: false, canLogin: nil,
                                            language: "", pageSize: 25, sort: "author", sortOrder: "asc",
                                            groupSeries: true, showRecommended: true, showHistory: true)

    private let site = Site(title: "風待ち文庫", popularity: false, readingActivity: false,
                            homeTags: [3, 4], homeExcludeTags: [8, 12], homeMatchAny: false)

    @Test func homeTagsOnlyScopeLanding() {
        var query = Catalog.Query(site: site, user: Self.reader)
        let params = query.items(offset: 25)
        #expect(params.filter { $0.name == "tag" }.compactMap(\.value) == ["3", "4"])
        #expect(params.filter { $0.name == "notTag" }.compactMap(\.value) == ["8", "12"])
        #expect(params.contains(URLQueryItem(name: "group", value: "series")))
        #expect(params.contains(URLQueryItem(name: "format", value: "CBZ")))
        #expect(params.contains(URLQueryItem(name: "limit", value: "25")))
        #expect(params.contains(URLQueryItem(name: "offset", value: "25")))
        query.search = "雨"
        let search = query.items(offset: 0)
        #expect(!search.contains { ["group", "tag", "notTag"].contains($0.name) })
        #expect(search.contains(URLQueryItem(name: "search", value: "雨")))
        #expect(query.sort == .author && !query.descending)
    }

    @Test func collectionFiltersStayDuringSearchAndRespectSortPrecedence() throws {
        var collection = LibraryCollection(id: 3, name: "単行本", tagIds: [1, 7], excludeTagIds: [5],
                                           matchAny: true, sort: "title", sortOrder: "desc")
        var query = Catalog.Query(section: .collection(collection), site: site, user: Self.reader)
        query.search = "夏"
        let items = query.items(offset: 0)
        #expect(items.filter { $0.name == "anyTag" }.compactMap(\.value) == ["1", "7"])
        #expect(items.filter { $0.name == "notTag" }.compactMap(\.value) == ["5"])
        #expect(query.sort == .title && query.descending && !query.allowsSort)
        var series = Catalog.Query(section: .collection(collection), site: site, user: Self.reader)
        var filters = LibraryFilters()
        filters.select(.series(.init(id: 3, name: "旅")))
        series.setFilters(filters)
        #expect(series.sort == .series && !series.descending && !series.allowsSort)
        series.setFilters(LibraryFilters())
        #expect(series.sort == .title && series.descending && !series.allowsSort)
        collection.sort = "views"
        let inherited = Catalog.Query(section: .collection(collection), site: site, user: Self.reader)
        #expect(inherited.sort == .author && inherited.allowsSort)
        let body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(collection)) as? [String: Any]
        #expect(body?["id"] == nil)
        #expect(body?["position"] != nil)
    }

    @Test func rankingsKeepOriginalRanks() throws {
        let section = LibrarySection.ranking(Ranking(key: "monthly", label: "月間"))
        let query = Catalog.Query(section: section, site: site, user: Self.reader)
        #expect(!query.allowsSort)
        #expect(query.items(offset: 25).map(\.name) == ["format", "limit", "offset", "ranking"])
        let data = Data(#"{"total":2,"books":[{"id":1,"title":"A","formats":[{"format":"PDF"}]},{"id":2,"title":"B","formats":[{"format":"CBZ"}]}]}"#.utf8)
        let listing = try JSONDecoder().decode(IncipitClient.Listing.self, from: data)
        let tiles = listing.tiles(firstRank: 26)
        #expect(listing.rowCount == 2 && tiles.count == 1)
        guard case .book(_, let rank) = tiles.first else { Issue.record("Expected book"); return }
        #expect(rank == 27)
    }

    @Test func siteAndPreferencesWorkWithSparseResponses() throws {
        let site = try JSONDecoder().decode(Site.self, from: Data(#"{"title":"  "}"#.utf8))
        #expect(site.displayName == "Incipit")
        #expect(site.sorts.contains(.lastread) && !site.sorts.contains(.favorites))
        let original = Preferences(Self.reader, site: site)
        var modified = original
        modified.showHistory = false
        let body = try JSONEncoder().encode(modified.changes(from: original))
        let fields = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        #expect(fields?.count == 1)
        #expect(fields?["showHistory"] as? Bool == false)
        #expect(fields?["language"] == nil)
        #expect(fields?["isAdmin"] == nil)
    }

    @Test func editingSiteNameDoesNotRestartIndexingAndEmptyFiltersClearTheServer() throws {
        let original = Site(title: "文庫", pageFilter: true, recommendations: true, homeTags: [7])
        var modified = original
        modified.title = "  風待ち文庫  "
        modified.homeTags = []
        let body = try JSONEncoder().encode(modified.changes(from: original))
        let fields = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        #expect(fields?["title"] as? String == "風待ち文庫")
        #expect(fields?["homeTags"] as? [Int] == [])
        #expect(fields?["recommendations"] == nil)
        #expect(fields?["pageFilter"] == nil)
    }
}
