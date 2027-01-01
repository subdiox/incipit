import Foundation

struct Book: Decodable, Identifiable, Sendable {
    struct Author: Decodable {
        let name: String
        var id: Int?
    }
    struct Tag: Decodable, Identifiable {
        let id: Int
        let name: String
    }
    struct Publisher: Decodable { let name: String }
    struct Series: Decodable, Hashable, Identifiable {
        let id: Int
        let name: String
    }
    struct File: Decodable {
        let format: String
        var size: Int64?
    }

    let id: Int
    let title: String
    let authors: [Author]?
    let series: Series?
    let lastModified: String?
    let formats: [File]?
    var seriesIndex: Double?
    var tags: [Tag]?
    var comments: String?
    var publisher: Publisher?
    var languages: [String]?
    var identifiers: [String: String]?
    var rating: Int?
    var favorites: Int?
    var timestamp: String?
    var pubdate: String?

    var byline: String { authors?.map(\.name).formatted(.list(type: .and)) ?? "" }
    var isComic: Bool { formats?.contains { $0.format.uppercased() == "CBZ" } == true }

    static let samplePageCount = 11
    static let sample = Book(id: -1, title: String(localized: "sample.title"), authors: [.init(name: "Piti Yindee")],
                             series: nil, lastModified: nil, formats: nil)
}
