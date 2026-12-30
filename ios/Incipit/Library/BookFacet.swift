import Foundation

enum BookFacet: Hashable {
    case author(Int, String)
    case series(Book.Series)
    case tag(Int, String)

    enum Kind: String, CaseIterable {
        case author, series, tag

        var title: String {
            switch self {
            case .author: String(localized: "library.authors")
            case .series: String(localized: "library.series")
            case .tag: String(localized: "library.tags")
            }
        }

        var symbol: String {
            switch self {
            case .author: "person"
            case .series: "books.vertical"
            case .tag: "tag"
            }
        }
    }

    var kind: Kind {
        switch self {
        case .author: .author
        case .series: .series
        case .tag: .tag
        }
    }

    var id: Int {
        switch self {
        case .author(let id, _), .tag(let id, _): id
        case .series(let series): series.id
        }
    }

    var title: String {
        switch self {
        case .author(_, let name), .tag(_, let name): name
        case .series(let series): series.name
        }
    }

    var item: URLQueryItem { URLQueryItem(name: kind.rawValue, value: String(id)) }
}
