import Foundation

struct SeriesCard: Decodable {
    let id: Int
    let name: String
    let bookCount: Int
    let cover: Book?

    var series: Book.Series { Book.Series(id: id, name: name) }
}

enum LibraryTile: Identifiable {
    case book(Book, rank: Int? = nil)
    case series(SeriesCard)

    enum ID: Hashable {
        case book(Int), series(Int)
    }

    var id: ID {
        switch self {
        case .book(let book, _): .book(book.id)
        case .series(let card): .series(card.id)
        }
    }

    func matches(_ search: String) -> Bool {
        switch self {
        case .book(let book, _): book.title.localizedStandardContains(search) || book.byline.localizedStandardContains(search)
        case .series(let card): card.name.localizedStandardContains(search)
        }
    }
}

extension IncipitClient.Listing {
    var rowCount: Int { units?.count ?? books?.count ?? 0 }

    func tiles(firstRank: Int?) -> [LibraryTile] {
        if let units {
            return units.compactMap { unit in
                if let series = unit.series { return .series(series) }
                if let book = unit.book, book.isComic { return .book(book) }
                return nil
            }
        }
        return (books ?? []).enumerated().compactMap { index, book in
            guard book.isComic else { return nil }
            return .book(book, rank: firstRank.map { $0 + index })
        }
    }
}
