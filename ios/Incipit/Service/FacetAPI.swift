import Foundation

extension IncipitClient {
    struct Facet: Decodable, Identifiable {
        let id: Int
        let name: String
        let count: Int?

        func selection(for kind: BookFacet.Kind) -> BookFacet {
            switch kind {
            case .author: .author(id, name)
            case .series: .series(Book.Series(id: id, name: name))
            case .tag: .tag(id, name)
            }
        }
    }

    func facets(_ kind: BookFacet.Kind, search: String) async throws -> [Facet] {
        // The series endpoint returns the whole list. Only authors and tags support q.
        if kind == .series { return try await read("series") }
        let path = kind == .author ? "authors" : "tags"
        return try await read(path, query: ["q": search, "limit": "100"])
    }
}
