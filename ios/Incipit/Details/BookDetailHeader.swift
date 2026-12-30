import SwiftUI

struct BookDetailHeader: View {
    @Bindable var model: BookDetailModel
    let read: (Book) -> Void
    let browse: ((BookFacet) -> Void)?
    @Environment(\.dynamicTypeSize) private var type
    private var book: Book { model.book }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(book.title)
                    .font(.title2.bold())
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityAddTraits(.isHeader)
                if let authors = book.authors, !authors.isEmpty {
                    ForEach(Array(authors.enumerated()), id: \.offset) { _, author in
                        if let id = author.id, let browse {
                            Button(author.name) { browse(.author(id, author.name)) }
                                .accessibilityHint(String(localized: "book.browseAuthor"))
                        } else {
                            Text(author.name).foregroundStyle(.secondary)
                        }
                    }
                }
                if let series = book.series {
                    let title = series.name + (book.seriesIndex.flatMap { $0 > 0 ? "  ·  " + L10n.format("book.volumeNumber", $0.formatted()) : nil } ?? "")
                    if let browse {
                        Button { browse(.series(series)) } label: {
                            Label(title, systemImage: "books.vertical")
                                .font(.subheadline)
                                .multilineTextAlignment(.leading)
                        }
                        .accessibilityIdentifier("browseSeries")
                    } else {
                        Text(title).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            if let rating = book.rating, rating > 0 {
                HStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { star in
                        let value = rating - star * 2
                        Image(systemName: value >= 2 ? "star.fill" : value == 1 ? "star.leadinghalf.filled" : "star")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.orange)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.format("book.ratingValue", (Double(rating) / 2).formatted()))
            }
            Button { read(book) } label: {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Label(model.readLabel, systemImage: "book")
                        if let position = model.position, position.page > 0, !position.finished {
                            Text("\(position.page + 1) / \(position.totalPages)")
                                .font(.subheadline.monospacedDigit())
                        }
                    }
                    Text(model.readLabel)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.action)
            .controlSize(.large)
            .accessibilityIdentifier("readBook")
            .disabled(model.busy || !book.isComic)
            if let error = model.shelfError {
                Text(error).font(.footnote).foregroundStyle(.secondary)
                Button(String(localized: "shelves.reload")) { Task { await model.loadShelves() } }
            } else if model.membership != nil {
                if book.series != nil {
                    ShelfTargetPicker(model: model)
                }
                actions
            } else {
                ProgressView(String(localized: "shelves.loading")).font(.footnote)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var actions: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            if let favorite = model.favorite {
                let selected = model.contains(favorite)
                Button {
                    Task { await model.toggle(favorite) }
                } label: {
                    Label(String(localized: "shelves.favorites"), systemImage: selected ? "heart.fill" : "heart")
                        .frame(maxWidth: .infinity)
                }
                .tint(selected ? .pink : Theme.link)
                .accessibilityValue(selected ? String(localized: "book.isFavorite") : String(localized: "book.notFavorite"))
                .accessibilityHint(selected ? String(localized: "addToShelf.unfavorite") : String(localized: "addToShelf.favorite"))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("favorite")
                .sensoryFeedback(.selection, trigger: selected)
            }
            NavigationLink {
                BookShelfPicker(model: model)
            } label: {
                Label(model.count > 0 ? L10n.format("shelves.membership", model.count.formatted()) : String(localized: "nav.shelves"), systemImage: "books.vertical")
                    .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("editShelves")
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .font(.subheadline.weight(.medium))
        .disabled(model.busy)
    }
}
