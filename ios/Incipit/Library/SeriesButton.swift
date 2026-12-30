import SwiftUI

struct SeriesButton: View {
    let card: SeriesCard
    let images: Images
    let select: (Book.Series?) -> Void

    var body: some View {
        BookButton(item: card.cover.map { BookSelection($0, asSeries: true) },
                   action: { select(card.series) }) {
            VStack(alignment: .leading, spacing: 4) {
                Group {
                    if let cover = card.cover {
                        BookCover(book: cover, images: images)
                    } else {
                        RoundedRectangle(cornerRadius: 14).fill(Theme.fill)
                            .aspectRatio(2 / 3, contentMode: .fit)
                            .overlay { Image(systemName: "books.vertical").font(.title) }
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    Label(L10n.count("library.bookCount", card.bookCount), systemImage: "books.vertical")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.regularMaterial, in: .capsule)
                        .padding(8)
                }
                .padding(.bottom, 6)
                Text(card.name).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text)
                Text(String(localized: "library.series")).font(.footnote).foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("series-\(card.id)")
    }
}
