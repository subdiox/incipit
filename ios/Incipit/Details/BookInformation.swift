import SwiftUI

struct BookInformation: View {
    let model: BookDetailModel
    let browse: ((BookFacet) -> Void)?
    @Environment(\.dynamicTypeSize) private var type
    private var book: Book { model.book }

    var body: some View {
        if let summary = book.comments.map(BookText.summary), !summary.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "book.description")).font(.headline).accessibilityAddTraits(.isHeader)
                Text(verbatim: summary)
                    .font(.body)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if let tags = book.tags, !tags.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                tagRow(tags.filter { $0.name.hasPrefix("ジャンル:") })
                tagRow(tags.filter { !$0.name.hasPrefix("ジャンル:") })
            }
        }
        Divider()
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "book.information")).font(.headline).accessibilityAddTraits(.isHeader)
            if let name = book.publisher?.name, !name.isEmpty { row(String(localized: "book.publisher"), name) }
            if let date = BookText.date(book.pubdate) { row(String(localized: "book.published"), date) }
            if let page = model.position {
                row(String(localized: "book.pages"), L10n.count("book.pageCount", page.totalPages))
            }
            if let languages = book.languages, !languages.isEmpty {
                row(String(localized: "book.languages"), languages.map(BookText.language).formatted(.list(type: .and)))
            }
            if let formats = book.formats, !formats.isEmpty {
                row(String(localized: "book.formats"), formats.map { file in
                    guard let size = file.size, size > 0 else { return file.format }
                    return "\(file.format)  \(size.formatted(.byteCount(style: .file)))"
                }.formatted(.list(type: .and)))
            }
            if let date = BookText.date(book.timestamp) { row(String(localized: "book.added"), date) }
            if model.connection.site.readingActivity != false, let views = model.views {
                row(String(localized: "book.views"), views.formatted())
            }
            if model.connection.site.popularity == true, let count = book.favorites, count > 0 {
                row(String(localized: "book.favoriteCount"), count.formatted())
            }
            if let identifiers = book.identifiers {
                ForEach(identifiers.keys.sorted(), id: \.self) { key in
                    if let value = identifiers[key], !value.isEmpty { row(key.uppercased(), value) }
                }
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
                                              : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
        return layout {
            Text(label).foregroundStyle(.secondary)
            if !type.isAccessibilitySize { Spacer() }
            Text(value).textSelection(.enabled).multilineTextAlignment(type.isAccessibilitySize ? .leading : .trailing)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func tagRow(_ tags: [Book.Tag]) -> some View {
        if !tags.isEmpty {
            TagLayout {
                ForEach(tags) { tag in
                    let text = Text(tag.name)
                        .font(.subheadline)
                        .foregroundStyle(Theme.link)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Theme.purple.opacity(0.1), in: .capsule)
                    if let browse {
                        Button { browse(.tag(tag.id, tag.name)) } label: {
                            text.frame(minHeight: 44).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(String(localized: "book.browseTag"))
                        .accessibilityIdentifier("tag-\(tag.id)")
                    } else {
                        text
                    }
                }
            }
        }
    }
}
