import Foundation

extension IncipitClient {
    struct User: Decodable, Identifiable, Equatable {
        let id: Int
        let username: String
        let isAdmin: Bool
        let source: String
        let canDownload: Bool
        let canUpload: Bool
        let canEdit: Bool
        let canLogin: Bool?
        let language: String?
        let pageSize: Int?
        let sort: String?
        let sortOrder: String?
        let groupSeries: Bool?
        let showRecommended: Bool?
        let showHistory: Bool?
    }

    func site() async throws -> Site { try await decode(request("site")) }

    func collections() async throws -> [LibraryCollection] {
        try await decode(request("collections"))
    }

    func rankings() async throws -> [Ranking] {
        try await decode(request("rankings"))
    }

    struct Recommendation: Decodable {
        let book: Book
        let reasonKind: String?
        let reasonName: String?

        var caption: String {
            guard let name = reasonName, !name.isEmpty else { return String(localized: "home.recommended") }
            switch reasonKind {
            case "author": return L10n.format("recommend.reason.author", name)
            case "tag": return L10n.format("recommend.reason.tag", name)
            case "series": return L10n.format("recommend.reason.series", name)
            default: return String(localized: "home.recommended")
            }
        }
    }

    func recommendations(limit: Int) async throws -> [Recommendation] {
        let items: [Recommendation] = try await decode(request("me/recommendations", query: ["limit": String(limit)]))
        return items.filter(\.book.isComic)
    }

    func books(_ query: Catalog.Query, offset: Int) async throws -> Listing {
        try await decode(request("books", items: query.items(offset: offset)))
    }
}
