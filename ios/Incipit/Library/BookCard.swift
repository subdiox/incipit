import SwiftUI

struct BookCard: View {
    let book: Book
    let images: Images
    let progress: IncipitClient.Progress?
    let open: (Book) -> Void
    let filter: (Book.Series?) -> Void

    var railWidth: CGFloat?
    var subtitle: String?
    var rank: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BookButton(item: BookSelection(book), action: { open(book) }) {
                VStack(alignment: .leading, spacing: 3) {
                    BookCover(book: book, images: images, progress: progress)
                        .frame(width: railWidth, height: railWidth.map { $0 * 1.5 })
                        .overlay(alignment: .topLeading) {
                            if let rank {
                                Text(L10n.format("library.rank", rank.formatted())).font(.caption.bold())
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(.regularMaterial, in: .capsule)
                                    .padding(8)
                            }
                        }
                        .padding(.bottom, 7)
                    Group {
                        if railWidth != nil {
                            Text(book.title).lineLimit(2, reservesSpace: true)
                        } else {
                            Text(book.title)
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle ?? (book.byline.isEmpty ? String(localized: "common.unknownAuthor") : book.byline))
                        .font(.footnote)
                        .lineLimit(subtitle == nil ? 1 : 2)
                        .foregroundStyle(subtitle == nil ? Theme.secondary : Theme.link)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("comic-\(book.id)")
            if let series = book.series {
                Button { filter(series) } label: {
                    Text(series.name)
                        .font(.caption)
                        .foregroundStyle(Theme.link)
                        .lineLimit(1)
                        .padding(.top, 3)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.bottom, -17)
            }
        }
    }
}
