import Foundation

struct Site: Codable, Equatable {
    var title: String
    var pageFilter: Bool?
    var popularity: Bool?
    var readingActivity: Bool?
    var rankings: Bool?
    var recommendations: Bool?
    var homeTags: [Int]?
    var homeExcludeTags: [Int]?
    var homeMatchAny: Bool?

    var displayName: String {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Incipit" : name
    }

    // Re-sending enabled flags can restart server-side indexes and recommendations.
    // The API requires a title and accepts partial updates for all other fields.
    func changes(from original: Site) -> Site {
        var patch = Site(title: displayName)
        if pageFilter != original.pageFilter { patch.pageFilter = pageFilter }
        if popularity != original.popularity { patch.popularity = popularity }
        if readingActivity != original.readingActivity { patch.readingActivity = readingActivity }
        if rankings != original.rankings { patch.rankings = rankings }
        if recommendations != original.recommendations { patch.recommendations = recommendations }
        if homeTags != original.homeTags { patch.homeTags = homeTags }
        if homeExcludeTags != original.homeExcludeTags { patch.homeExcludeTags = homeExcludeTags }
        if homeMatchAny != original.homeMatchAny { patch.homeMatchAny = homeMatchAny }
        return patch
    }

    var sorts: [BookSort] {
        BookSort.allCases.filter {
            switch $0 {
            case .favorites: popularity == true
            case .views, .lastread: readingActivity != false
            default: true
            }
        }
    }

    func allowedSort(_ key: String?) -> BookSort? {
        sorts.first { $0.rawValue == key }
    }
}

enum BookSort: String, CaseIterable {
    case timestamp, title, author, series, pubdate, rating, favorites, views, lastread

    var title: String {
        switch self {
        case .timestamp: String(localized: "library.sort.dateAdded")
        case .title: String(localized: "library.sort.title")
        case .author: String(localized: "library.sort.author")
        case .series: String(localized: "library.sort.series")
        case .pubdate: String(localized: "library.sort.pubdate")
        case .rating: String(localized: "library.sort.rating")
        case .favorites: String(localized: "library.sort.favorites")
        case .views: String(localized: "library.sort.views")
        case .lastread: String(localized: "library.sort.lastread")
        }
    }
}

struct LibraryCollection: Decodable, Hashable, Identifiable {
    var id = 0
    var name = ""
    var tagIds: [Int] = []
    var excludeTagIds: [Int] = []
    var matchAny = false
    var sort = ""
    var sortOrder = ""
    var position = 0
}

struct Ranking: Decodable, Hashable, Identifiable {
    let key: String
    let label: String
    var id: String { key }
}
