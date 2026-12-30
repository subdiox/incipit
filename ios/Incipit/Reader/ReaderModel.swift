import SwiftUI

@Observable @MainActor
final class ReaderModel {
    let book: Book
    let images: Images
    let client: IncipitClient?
    private(set) var count = 0
    var page = 0
    var showingOverview = false
    var controls = false
    var error: String?
    var saveFailed = false
    private let restartFinished: Bool
    private var pending: IncipitClient.Position?
    private var lastSaved: IncipitClient.Position?
    private var timer: Task<Void, Never>?
    private var writing: Task<Void, Never>?

    init(book: Book, client: IncipitClient?, restartFinished: Bool = false) {
        self.restartFinished = restartFinished
        self.book = book
        self.client = client
        images = Images(client: client)
    }

    func open() async {
        error = nil
        guard let client else {
            count = 7
            return
        }
        do {
            let position = try await client.open(book.id)
            try Task.checkCancellation()
            page = restartFinished ? position.resumePage : position.page
            count = position.totalPages
            try? await client.recordView(book.id)
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    func prefetch(_ visible: [Int]) async {
        guard let start = visible.first, let end = visible.last else { return }
        for step in 1...3 {
            guard !Task.isCancelled else { return }
            async let next: Void = warm(end + step)
            async let previous: Void = warm(start - step)
            _ = await (next, previous)
        }
    }

    private func warm(_ page: Int) async {
        guard (0..<count).contains(page) else { return }
        _ = try? await images.image(book, page: page)
    }

    func remember(_ index: Int) {
        guard client != nil else { return }
        pending = .init(page: index, totalPages: count)
        timer?.cancel()
        timer = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            await self?.flush()
        }
    }

    /// Coalesce fast turns and serialize PUTs. A slow earlier request must
    /// never overwrite the page sent when dismissing or backgrounding.
    func flush() async {
        guard let client else { return }
        while let writing { await writing.value }
        guard let pending, pending != lastSaved else {
            saveFailed = false
            return
        }
        let task = Task {
            while let next = self.pending, next != lastSaved {
                do {
                    try await client.save(next, book: book.id)
                    lastSaved = next
                    saveFailed = false
                } catch {
                    saveFailed = true
                    break
                }
            }
            writing = nil
        }
        writing = task
        await task.value
    }
}
