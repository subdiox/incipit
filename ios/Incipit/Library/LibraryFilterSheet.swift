import SwiftUI

struct LibraryFilterSheet: View {
    let client: IncipitClient
    let query: Catalog.Query
    let apply: (LibraryFilters) -> Void
    @State private var draft: LibraryFilters
    @Environment(\.dismiss) private var dismiss

    init(client: IncipitClient, query: Catalog.Query, apply: @escaping (LibraryFilters) -> Void) {
        self.client = client
        self.query = query
        self.apply = apply
        _draft = State(initialValue: query.filters)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(BookFacet.Kind.allCases, id: \.self) { kind in
                        NavigationLink {
                            FacetPicker(client: client, kind: kind, hiddenTags: query.hiddenTags(for: draft),
                                        filters: $draft)
                        } label: {
                            LabeledContent {
                                let names = draft.selected(kind).map(\.title)
                                Text(names.isEmpty ? String(localized: "library.all") : names.formatted(.list(type: .and)))
                                    .lineLimit(2)
                            } label: {
                                Label(kind.title, systemImage: kind.symbol)
                            }
                        }
                        .accessibilityIdentifier("filter-\(kind.rawValue)")
                    }
                } footer: {
                    if draft.selected(.tag).count > 1 {
                        Text(String(localized: "library.tagFilterHint"))
                    }
                }
                if query.site.pageFilter == true {
                    Section {
                        pageField(String(localized: "library.pagesMin"), label: String(localized: "library.minimumPages"), text: $draft.pages.lower, id: "minPages")
                        pageField(String(localized: "library.pagesMax"), label: String(localized: "library.maximumPages"), text: $draft.pages.upper, id: "maxPages")
                    } header: {
                        Text(String(localized: "library.pages"))
                    } footer: {
                        if let error = draft.pages.error {
                            Text(error).foregroundStyle(.red)
                        }
                    }
                }
                if !draft.isEmpty {
                    Section {
                        Button(String(localized: "library.clearFilters")) { draft = LibraryFilters() }
                            .accessibilityIdentifier("resetFilters")
                    }
                }
            }
            .navigationTitle(String(localized: "library.filters"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Label(String(localized: "common.cancel"), systemImage: "xmark")
                    }
                    .accessibilityIdentifier("cancelFilters")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        apply(draft)
                        dismiss()
                    } label: {
                        Label(String(localized: "common.apply"), systemImage: "checkmark")
                    }
                    .disabled(draft.pages.error != nil)
                    .accessibilityIdentifier("applyFilters")
                }
            }
        }
        .tint(Theme.link)
    }

    private func pageField(_ title: String, label: String, text: Binding<String>, id: String) -> some View {
        LabeledContent(title) {
            TextField(String(localized: "library.pagesUnset"), text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(label)
                .accessibilityIdentifier(id)
        }
    }
}
