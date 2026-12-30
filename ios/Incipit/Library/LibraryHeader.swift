import SwiftUI

struct LibraryHeader: ToolbarContent {
    let showMenu: () -> Void
    let showFilters: () -> Void
    @Binding var query: Catalog.Query

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: showMenu) {
                Label(String(localized: "nav.menu"), systemImage: "sidebar.left")
            }
            .accessibilityIdentifier("libraryMenu")
        }
        if query.allowsFilters {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: showFilters) {
                    Label(String(localized: "library.filters"), systemImage: query.filters.isEmpty
                          ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                }
                .accessibilityValue(query.filters.isEmpty ? String(localized: "common.none") : L10n.count("library.itemCount", query.filters.count))
                .accessibilityIdentifier("libraryFilters")
            }
        }
        if query.allowsSort {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker(String(localized: "library.sortBy"), selection: $query.sort) {
                        ForEach(query.site.sorts, id: \.self) { sort in
                            Text(sort.title).tag(sort)
                        }
                    }
                    Picker(String(localized: "library.sortOrder"), selection: $query.descending) {
                        Label(String(localized: "library.ascending"), systemImage: "arrow.up").tag(false)
                        Label(String(localized: "library.descending"), systemImage: "arrow.down").tag(true)
                    }
                } label: {
                    Label(String(localized: "library.sortBy"), systemImage: "arrow.up.arrow.down")
                }
            }
        }
    }
}
