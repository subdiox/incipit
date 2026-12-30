import Foundation

extension Catalog {
    struct Query: Equatable {
        let section: LibrarySection
        var search = ""
        private(set) var filters = LibraryFilters()
        private var preferredSort: BookSort
        private var preferredDescending: Bool
        private let sortLocked: Bool
        let site: Site
        let limit: Int
        let groupSeries: Bool

        init(section: LibrarySection = .home, site: Site, user: IncipitClient.User) {
            self.section = section
            self.site = site
            limit = user.pageSize ?? 36
            groupSeries = user.groupSeries ?? true
            if case .collection(let collection) = section, let pinned = site.allowedSort(collection.sort) {
                preferredSort = pinned
                preferredDescending = collection.sortOrder != "asc"
                sortLocked = true
            } else {
                preferredSort = site.allowedSort(user.sort) ?? .timestamp
                preferredDescending = user.sortOrder != "asc"
                sortLocked = false
            }
        }

        var allowsFilters: Bool { section.paginated && section.ranking == nil }
        var allowsSort: Bool { allowsFilters && !sortLocked && !filters.hasSeries }

        // A series uses volume order temporarily. Clearing it restores the previous sort.
        var sort: BookSort {
            get { filters.hasSeries ? .series : preferredSort }
            set { preferredSort = newValue }
        }

        var descending: Bool {
            get { !filters.hasSeries && preferredDescending }
            set { preferredDescending = newValue }
        }

        private var lockedTags: Set<Int> {
            guard case .collection(let collection) = section else { return [] }
            return Set(collection.tagIds + collection.excludeTagIds)
        }

        func hiddenTags(for draft: LibraryFilters) -> Set<Int> {
            if section == .home && search.isEmpty && draft.isEmpty {
                return Set((site.homeTags ?? []) + (site.homeExcludeTags ?? []))
            }
            return lockedTags
        }

        mutating func setFilters(_ value: LibraryFilters) {
            guard allowsFilters else { return }
            filters = value
            filters.excludeTags(lockedTags)
            if site.pageFilter != true || filters.pages.error != nil { filters.pages = PageFilter() }
        }

        // Shelves, history and recommendations arrive in full and are searched locally.
        var request: Self {
            var result = self
            if !section.paginated { result.search = "" }
            return result
        }

        var isLanding: Bool { section == .home && search.isEmpty && filters.isEmpty }
        var grouped: Bool { groupSeries && allowsFilters && filters.isEmpty && search.isEmpty }

        func items(offset: Int) -> [URLQueryItem] {
            var result = [
                URLQueryItem(name: "format", value: "CBZ"),
                URLQueryItem(name: "limit", value: String(limit)),
                URLQueryItem(name: "offset", value: String(offset))
            ]
            if let ranking = section.ranking {
                result.append(URLQueryItem(name: "ranking", value: ranking.key))
                return result
            }
            result.append(URLQueryItem(name: "sort", value: sort.rawValue))
            result.append(URLQueryItem(name: "order", value: descending ? "desc" : "asc"))
            if !search.isEmpty { result.append(URLQueryItem(name: "search", value: search)) }
            if grouped {
                result.append(URLQueryItem(name: "group", value: "series"))
            }
            // Home narrows the initial browse only. A collection keeps its scope during search.
            func addTags(_ included: [Int], _ excluded: [Int], any: Bool) {
                result += included.map { URLQueryItem(name: any ? "anyTag" : "tag", value: String($0)) }
                result += excluded.map { URLQueryItem(name: "notTag", value: String($0)) }
            }
            if case .collection(let collection) = section {
                addTags(collection.tagIds, collection.excludeTagIds, any: collection.matchAny)
            } else if isLanding {
                addTags(site.homeTags ?? [], site.homeExcludeTags ?? [], any: site.homeMatchAny == true)
            }
            result += filters.facets.map(\.item)
            if let minimum = filters.pages.minimum {
                result.append(URLQueryItem(name: "minPages", value: String(minimum)))
            }
            if let maximum = filters.pages.maximum {
                result.append(URLQueryItem(name: "maxPages", value: String(maximum)))
            }
            return result
        }
    }
}
