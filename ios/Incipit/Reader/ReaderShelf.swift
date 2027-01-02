import SwiftUI

struct ReaderShelf: View {
    let model: ReaderModel
    let layout: BookLayout
    let switchBook: (Book) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(Account.self) private var account: Account?
    @State private var others: [Book] = []
    @State private var thumbnails: [Int: UIImage] = [:]
    @State private var error: String?
    @State private var search = ""

    private func read(_ book: Book) {
        dismiss()
        if book.id != model.book.id { switchBook(book) }
    }

    var body: some View {
        NavigationStack {
            let grid = ScrollView {
                if let error {
                    Text(error).foregroundStyle(.secondary)
                }
                let pairs = model.client == nil && layout.spread
                let size = GridItem.Size.adaptive(minimum: pairs ? 190 : 125, maximum: pairs ? 310 : 190)
                LazyVGrid(columns: [GridItem(size, spacing: 16, alignment: .top)],
                          spacing: 20) {
                    if model.client == nil {
                        ForEach(0..<layout.groupCount, id: \.self) { group in
                            let page = layout.firstPage(in: group)
                            let pages = layout.previewPages(at: page)
                            Button {
                                model.page = page
                                dismiss()
                            } label: {
                                VStack {
                                    PagePreview(pages: pages) { thumbnails[$0] }
                                        .aspectRatio(0.75 * CGFloat(pages.count), contentMode: .fit)
                                        .clipShape(.rect(cornerRadius: 6))
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .aspectRatio(pairs ? 1.5 : 0.75, contentMode: .fit)
                                    Text(layout.pageLabel(at: page)).font(.subheadline.monospacedDigit())
                                }
                            }
                            .accessibilityIdentifier("preview-\(page)")
                            .task(id: pages) {
                                for index in pages where thumbnails[index] == nil {
                                    guard !Task.isCancelled else { return }
                                    let thumbnail = try? await model.images.preview(model.book, page: index)
                                    guard !Task.isCancelled else { return }
                                    thumbnails[index] = thumbnail
                                }
                            }
                            .onDisappear {
                                for index in pages { thumbnails[index] = nil }
                            }
                        }
                    } else {
                        ForEach(books) { book in
                            BookButton(item: BookSelection(book), action: { read(book) }) {
                                VStack(alignment: .leading, spacing: 8) {
                                    BookCover(book: book, images: model.images)
                                        .overlay {
                                            if book.id == model.book.id {
                                                RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.purple, lineWidth: 3)
                                            }
                                        }
                                    Text(book.title).font(.subheadline).lineLimit(2)
                                }
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding()
            }
            .background(Theme.background)
            .navigationTitle(model.client == nil ? String(localized: "reader.pages") : String(localized: "reader.openBooks"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: {
                        Label(String(localized: "common.close"), systemImage: "xmark")
                    }
                    .labelStyle(.iconOnly)
                }
            }
            .task {
                guard let client = model.client else { return }
                do {
                    others = try await client.reading().map(\.book).filter { $0.isComic && $0.id != model.book.id }
                } catch {
                    if !Task.isCancelled { self.error = error.localizedDescription }
                }
            }
            if let connection = account?.connection, connection.client === model.client {
                grid.searchable(text: $search, prompt: String(localized: "reader.findCurrent"))
                    .searchToolbarBehavior(.minimize)
                    .modifier(BookDetailPresenter(connection: connection, read: { book in
                        if book.id == model.book.id, model.page == model.count - 1 { model.page = 0 }
                        read(book)
                    }))
            } else {
                grid
            }
        }
    }

    private var books: [Book] {
        ([model.book] + others).filter { search.isEmpty || $0.title.localizedStandardContains(search) }
    }
}
