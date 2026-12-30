import Foundation

enum LibrarySection: Hashable {
    case home, reading, history, recommended
    case collection(LibraryCollection)
    case ranking(Ranking)
    case shelf(IncipitClient.Shelf)

    var title: String {
        switch self {
        case .home: String(localized: "nav.library")
        case .reading: String(localized: "history.inProgress")
        case .history: String(localized: "nav.history")
        case .recommended: String(localized: "nav.recommended")
        case .collection(let collection): collection.name
        case .ranking: String(localized: "nav.rankings")
        case .shelf(let shelf): shelf.isDefault ? String(localized: "shelves.favorites") : shelf.name
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .reading: "book"
        case .history: "clock.arrow.circlepath"
        case .recommended: "star"
        case .collection: "line.3.horizontal.decrease.circle"
        case .ranking: "chart.bar"
        case .shelf(let shelf):
            if shelf.isDefault { "heart" }
            else { shelf.isPublic ? "person.2" : "books.vertical" }
        }
    }

    var paginated: Bool {
        switch self {
        case .home, .collection, .ranking: true
        default: false
        }
    }

    var shelfID: Int? {
        if case .shelf(let shelf) = self { shelf.id } else { nil }
    }

    var ranking: Ranking? {
        if case .ranking(let value) = self { value } else { nil }
    }
}
