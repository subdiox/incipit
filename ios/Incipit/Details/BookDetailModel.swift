import SwiftUI

@MainActor @Observable
final class BookDetailModel {
    let connection: Account.Connection
    private(set) var book: Book
    var target: ShelfTarget
    private(set) var position: IncipitClient.Position?
    private(set) var views: Int?
    private(set) var membership: ShelfMembership?
    private(set) var busy = false
    private(set) var loading = true
    private(set) var shelfError: String?
    private(set) var detailError: String?
    var message: String?

    init(selection: BookSelection, connection: Account.Connection) {
        self.connection = connection
        book = selection.book
        target = selection.target
    }

    var destinations: [IncipitClient.Shelf] {
        connection.shelves.all.filter { $0.userId == connection.user.id }
    }

    var favorite: IncipitClient.Shelf? { destinations.first(where: \.isDefault) }
    var others: [IncipitClient.Shelf] { destinations.filter { !$0.isDefault } }
    var count: Int { others.filter { contains($0) }.count }

    func contains(_ shelf: IncipitClient.Shelf) -> Bool {
        membership?[target].contains(shelf.id) == true
    }

    var readLabel: String {
        guard let position else { return String(localized: "book.read") }
        if position.finished { return String(localized: "book.readFromStart") }
        return position.page > 0 ? String(localized: "history.continue") : String(localized: "book.read")
    }

    func load() async {
        loading = true
        detailError = nil
        let id = book.id
        let client = connection.client
        async let info: Book = client.read("books/\(id)")
        async let progress = try? client.open(id)
        async let hits = connection.site.readingActivity == false ? nil : try? client.viewCount(id)
        async let directory: Void = loadShelves()
        do {
            let updated = try await info
            guard !Task.isCancelled else { return }
            book = updated
        } catch {
            if !Task.isCancelled { detailError = error.localizedDescription }
        }
        await directory
        loading = false
        position = await progress
        views = await hits
    }

    func loadShelves() async {
        shelfError = nil
        do {
            try await connection.shelves.reload(connection.client)
            let result = try await connection.client.membership(for: book)
            try Task.checkCancellation()
            membership = result
        } catch {
            if !Task.isCancelled { shelfError = error.localizedDescription }
        }
    }

    func toggle(_ shelf: IncipitClient.Shelf) async {
        guard !busy, membership != nil, shelf.userId == connection.user.id else { return }
        busy = true
        defer { busy = false }
        await change(shelf, target: target, adding: !contains(shelf))
    }

    func createAndAdd(_ name: String) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, membership != nil, !trimmed.isEmpty else { return }
        busy = true
        defer { busy = false }
        let selected = target
        do {
            let shelf = try await connection.client.createPrivateShelf(name: trimmed)
            connection.shelves.add(shelf)
            await change(shelf, target: selected, adding: true)
        } catch {
            message = error.localizedDescription
        }
    }

    private func change(_ shelf: IncipitClient.Shelf, target: ShelfTarget, adding: Bool) async {
        do {
            try await connection.client.setMembership(adding, target: target, shelf: shelf)
            if adding { membership?[target].insert(shelf.id) }
            else { membership?[target].remove(shelf.id) }
            connection.shelves.membershipChanged(shelf)
        } catch {
            message = error.localizedDescription
        }
    }
}
