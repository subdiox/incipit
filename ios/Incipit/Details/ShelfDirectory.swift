import SwiftUI

/// The sidebar and detail sheets share one directory for this signed-in library.
@MainActor @Observable
final class ShelfDirectory {
    private(set) var all: [IncipitClient.Shelf] = []
    private(set) var lastChanged: Int?
    private(set) var revision = 0
    private var generation = 0

    func reload(_ client: IncipitClient) async throws {
        generation += 1
        let current = generation
        let result = try await client.shelves()
        try Task.checkCancellation()
        if generation == current { all = result }
    }

    func add(_ shelf: IncipitClient.Shelf) {
        generation += 1
        if !all.contains(where: { $0.id == shelf.id }) { all.append(shelf) }
    }

    func membershipChanged(_ shelf: IncipitClient.Shelf) {
        lastChanged = shelf.id
        revision += 1
    }
}
