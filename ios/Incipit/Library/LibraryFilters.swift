import Foundation

struct LibraryFilters: Hashable {
    private(set) var facets: [BookFacet] = []
    var pages = PageFilter()

    var count: Int { facets.count + (pages.isEmpty ? 0 : 1) }
    var isEmpty: Bool { count == 0 }
    var hasSeries: Bool { facets.contains { $0.kind == .series } }

    func selected(_ kind: BookFacet.Kind) -> [BookFacet] {
        facets.filter { $0.kind == kind }
    }

    mutating func select(_ facet: BookFacet) {
        facets.removeAll { $0.kind == facet.kind && (facet.kind != .tag || $0.id == facet.id) }
        facets.append(facet)
    }

    mutating func remove(_ facet: BookFacet) {
        facets.removeAll { $0 == facet }
    }

    mutating func excludeTags(_ ids: Set<Int>) {
        facets.removeAll { $0.kind == .tag && ids.contains($0.id) }
    }
}
