import Foundation

enum ShelfTarget: Hashable {
    case book(Int)
    case series(Int)

    var path: String {
        switch self {
        case .book(let id): "books/\(id)"
        case .series(let id): "series/\(id)"
        }
    }

    var title: String {
        switch self {
        case .book: String(localized: "addToShelf.volume")
        case .series: String(localized: "addToShelf.wholeSeries")
        }
    }
}

struct ShelfMembership: Decodable, Equatable {
    var book: Set<Int>
    var series: Set<Int>

    subscript(target: ShelfTarget) -> Set<Int> {
        get {
            switch target {
            case .book: book
            case .series: series
            }
        }
        set {
            switch target {
            case .book: book = newValue
            case .series: series = newValue
            }
        }
    }
}

extension IncipitClient {
    func membership(for book: Book) async throws -> ShelfMembership {
        var query = ["book": String(book.id)]
        if let series = book.series { query["series"] = String(series.id) }
        return try await read("me/shelf-membership", query: query)
    }

    func setMembership(_ included: Bool, target: ShelfTarget, shelf: Shelf) async throws {
        _ = try await request("shelves/\(shelf.id)/\(target.path)", method: included ? "POST" : "DELETE")
    }

    func createPrivateShelf(name: String) async throws -> Shelf {
        struct NewShelf: Encodable {
            let name: String
            let isPublic = false
        }
        return try await write("shelves", NewShelf(name: name), method: "POST")
    }

    func viewCount(_ id: Int) async throws -> Int {
        struct Count: Decodable { let views: Int }
        let count: Count = try await read("books/\(id)/views")
        return count.views
    }
}
