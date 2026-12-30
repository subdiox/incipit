import SwiftUI

@MainActor @Observable
final class Catalog {
    private(set) var tiles: [LibraryTile] = []
    private(set) var collections: [LibraryCollection] = []
    private(set) var rankings: [Ranking] = []
    private(set) var recommended: [IncipitClient.Recommendation] = []
    private(set) var discoveryError: String?
    private var discoveryGeneration = 0
    private(set) var reading: [IncipitClient.Reading] = []
    private(set) var total = 0
    private(set) var progress: [Int: IncipitClient.Progress] = [:]
    private(set) var error: String?
    private(set) var loading = false
    private(set) var hasMore = false
    private var offset = 0
    private var seen: Set<LibraryTile.ID> = []
    private var generation = 0

    func discover(_ connection: Account.Connection) async {
        discoveryGeneration += 1
        let current = discoveryGeneration
        let client = connection.client
        discoveryError = nil
        let showsRankings = connection.site.rankings == true
        if !showsRankings { rankings = [] }
        if !connection.showsRecommendations { recommended = [] }
        async let categories = client.collections()
        async let charts = showsRankings ? client.rankings() : []
        async let books = connection.showsRecommendations ? client.recommendations(limit: 24) : []
        do {
            let values = try await categories
            guard !Task.isCancelled, current == discoveryGeneration else { return }
            collections = values
        } catch {
            if current == discoveryGeneration && !Task.isCancelled { discoveryError = error.localizedDescription }
        }
        let lists = try? await charts
        let suggestions = try? await books
        guard !Task.isCancelled, current == discoveryGeneration else { return }
        if let lists { rankings = lists }
        if let suggestions { recommended = suggestions }
    }

    func refreshReading(_ client: IncipitClient) async {
        do {
            async let positions = client.progress()
            let items = try await client.reading()
            let entries = try await positions
            try Task.checkCancellation()
            progress = Dictionary(entries.map { ($0.bookId, $0) }, uniquingKeysWith: { first, _ in first })
            reading = items.filter(\.book.isComic)
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    func reload(_ client: IncipitClient, query: Query) async {
        generation += 1
        offset = 0
        tiles = []
        seen.removeAll()
        total = 0
        hasMore = query.section.paginated
        error = nil
        let current = generation
        loading = !hasMore
        defer { if generation == current { loading = false } }
        do {
            switch query.section {
            case .home, .collection, .ranking:
                await more(client, query: query)
                return
            case .reading, .history:
                let history = try await client.reading(includingFinished: query.section == .history, limit: nil)
                guard current == generation, !Task.isCancelled else { return }
                tiles = history.map(\.book).filter(\.isComic).map { .book($0) }
            case .recommended:
                let books = try await client.recommendations(limit: 500)
                guard current == generation, !Task.isCancelled else { return }
                tiles = books.map { .book($0.book) }
            case .shelf(let shelf):
                let contents = try await client.contents(of: shelf)
                guard current == generation, !Task.isCancelled else { return }
                tiles = contents.series.map(LibraryTile.series) + contents.books.filter(\.isComic).map { .book($0) }
            }
            total = tiles.count
        } catch {
            if generation == current && !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    func more(_ client: IncipitClient, query: Query) async {
        guard !loading, hasMore else { return }
        let current = generation
        loading = true
        error = nil
        defer { if generation == current { loading = false } }
        do {
            if offset == 0 && !query.search.isEmpty { try await Task.sleep(for: .milliseconds(280)) }
            let initialCount = tiles.count
            // Older servers ignore the format parameter. Advance by raw rows,
            // including whole pages of non-comics, until we have something to show.
            repeat {
                let result = try await client.books(query, offset: offset)
                try Task.checkCancellation()
                guard generation == current else { return }
                let rows = result.tiles(firstRank: query.section.ranking == nil ? nil : offset + 1)
                tiles.append(contentsOf: rows.filter { seen.insert($0.id).inserted })
                offset += result.rowCount
                total = result.total
                hasMore = result.rowCount > 0 && offset < result.total
                if !hasMore { total = tiles.count }
            } while hasMore && tiles.count == initialCount
        } catch {
            if generation == current && !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}
