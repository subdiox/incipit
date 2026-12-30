import SwiftUI

struct LibraryHeader: ToolbarContent {
    let outerBarEdge: HorizontalEdge?
    let showMenu: () -> Void
    let showFilters: () -> Void
    @Binding var query: Catalog.Query

    private var sidebarItem: some ToolbarContent {
        ToolbarItem(placement: outerBarEdge == .leading ? .topBarTrailing : .topBarLeading) {
            Button(action: showMenu) {
                Label(String(localized: "nav.menu"), systemImage: "sidebar.left")
            }
            .accessibilityIdentifier("libraryMenu")
        }
    }

    var body: some ToolbarContent {
        // Only let the toggle join a vertical bar on the right of the cover display.
        if #available(iOS 27.1, *), outerBarEdge != .trailing {
            sidebarItem.axisBehavior(.horizontalOnly)
        } else {
            sidebarItem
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
