import SwiftUI

@Observable @MainActor
final class ReaderModel {
    let book: Book
    let images: Images
    let source: (any ReaderSource)?
    var client: IncipitClient? { source as? IncipitClient }
    private(set) var count = 0
    private(set) var readingForward = true
    var page = 0 {
        didSet {
            if page != oldValue { readingForward = page > oldValue }
        }
    }
    var showingOverview = false
    var controls = false
    var error: String?
    var saveFailed = false
    private let restartFinished: Bool
    private var pending: IncipitClient.Position?
    private var lastSaved: IncipitClient.Position?
    private var timer: Task<Void, Never>?
    private var writing: Task<Void, Never>?

    init(book: Book, client: (any ReaderSource)?, restartFinished: Bool = false) {
        self.restartFinished = restartFinished
        self.book = book
        self.source = client
        images = Images(client: client)
    }

    func open() async {
        error = nil
        guard let client = source else {
            #if DEBUG && targetEnvironment(simulator)
            count = ReaderPreview.count
            #else
            error = IncipitError.expired.localizedDescription
            #endif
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

    func prefetch(_ groups: [BookLayout.PrefetchGroup]) async {
        // Load both faces together, with only one spread in flight at a time.
        for group in groups {
            guard !Task.isCancelled else { return }
            await withTaskGroup(of: Void.self) { tasks in
                for page in group.pages {
                    tasks.addTask { [images, book] in
                        await images.prefetch(book, page: page, decode: group.adjacent)
                    }
                }
            }
        }
    }

    func remember(_ index: Int) {
        guard source != nil else { return }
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
        guard let client = source else { return }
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
