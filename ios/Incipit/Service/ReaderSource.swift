import Foundation

/// A source uses zero-based page numbers, including at the save/resume boundary.
protocol ReaderSource: Sendable {
    func open(_ id: Int) async throws -> IncipitClient.Position
    func recordView(_ id: Int) async throws
    func save(_ position: IncipitClient.Position, book id: Int) async throws
    func image(_ book: Book, page: Int?, preview: Bool) async throws -> Data
}

extension ReaderSource {
    func recordView(_ id: Int) async throws {}
}

extension IncipitClient: ReaderSource {}
