import SwiftUI

struct ActiveFilters: View {
    let filters: LibraryFilters
    let apply: (LibraryFilters) -> Void

    var body: some View {
        TagLayout {
            ForEach(filters.facets, id: \.self) { facet in
                chip(facet.title, symbol: facet.kind.symbol, label: L10n.format("library.filterDescription", facet.kind.title, facet.title)) {
                    var updated = filters
                    updated.remove(facet)
                    apply(updated)
                }
                .accessibilityIdentifier("remove-\(facet.kind.rawValue)-\(facet.id)")
            }
            if !filters.pages.isEmpty {
                chip(filters.pages.title, symbol: "doc.plaintext", label: filters.pages.title) {
                    var updated = filters
                    updated.pages = PageFilter()
                    apply(updated)
                }
                .accessibilityIdentifier("remove-pages")
            }
        }
    }

    private func chip(_ title: String, symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                Text(title).lineLimit(1)
                Image(systemName: "xmark").font(.caption2.bold())
            }
            .font(.subheadline)
            .foregroundStyle(Theme.link)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Theme.purple.opacity(0.1), in: .capsule)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.format("library.removeFilter", label))
    }
}
