import SwiftUI

struct LibraryRail: View {
    let title: String
    let books: [Book]
    let images: Images
    let progress: [Int: IncipitClient.Progress]
    let subtitle: (Book) -> String?
    let showAll: () -> Void
    let open: (Book) -> Void
    let filter: (Book.Series?) -> Void
    @ScaledMetric(relativeTo: .subheadline) private var width = 130

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: showAll) {
                HStack(spacing: 5) {
                    Text(title).font(.headline)
                    Image(systemName: "chevron.forward")
                        .font(.footnote.bold()).foregroundStyle(.secondary)
                }
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint(String(localized: "common.seeAll"))
            .padding(.horizontal, 20)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(books) { book in
                        BookCard(book: book, images: images, progress: progress[book.id],
                                 open: open, filter: filter, railWidth: width, subtitle: subtitle(book))
                            .frame(width: width, alignment: .topLeading)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
        }
    }
}
