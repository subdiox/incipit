import SwiftUI

struct FacetPicker: View {
    let client: IncipitClient
    let kind: BookFacet.Kind
    let hiddenTags: Set<Int>
    @Binding var filters: LibraryFilters
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var rows: [IncipitClient.Facet] = []
    @State private var loading = true
    @State private var error: String?

    private var term: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var remoteTerm: String { kind == .series ? "" : term }

    private var visibleRows: [IncipitClient.Facet] {
        switch kind {
        case .author: rows
        case .series: term.isEmpty ? rows : rows.filter { $0.name.localizedStandardContains(term) }
        case .tag: rows.filter { !hiddenTags.contains($0.id) }
        }
    }

    var body: some View {
        let results = visibleRows
        let selected = filters.selected(kind)
        let ids = Set(selected.map(\.id))
        let offscreen = selected.filter { facet in !results.contains { $0.id == facet.id } }
        List {
            if !offscreen.isEmpty {
                Section(String(localized: "common.selected")) {
                    ForEach(offscreen, id: \.id) { facet in
                        row(facet, selected: true)
                    }
                }
            }
            Section {
                if let error {
                    Text(error).foregroundStyle(.secondary)
                    Button(String(localized: "common.retry")) { Task { await load() } }
                } else if loading {
                    ProgressView().frame(maxWidth: .infinity)
                } else if results.isEmpty {
                    Text(String(localized: "library.facetNoMatch")).foregroundStyle(.secondary)
                } else {
                    ForEach(results) { option in
                        row(option.selection(for: kind), selected: ids.contains(option.id), count: option.count)
                    }
                }
            } header: {
                if !offscreen.isEmpty { Text(kind.title) }
            }
        }
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: String(localized: "library.facetSearch"))
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .task(id: remoteTerm) { await load() }
    }

    private func row(_ facet: BookFacet, selected: Bool, count: Int? = nil) -> some View {
        Button {
            if selected { filters.remove(facet) } else { filters.select(facet) }
            if kind != .tag { dismiss() }
        } label: {
            HStack {
                if kind == .tag {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? Theme.link : Color.secondary)
                }
                Text(facet.title).foregroundStyle(.primary)
                Spacer()
                if let count {
                    Text(count.formatted()).font(.subheadline).foregroundStyle(.secondary)
                        .accessibilityLabel(L10n.count("library.bookCount", count))
                }
                if selected && kind != .tag {
                    Image(systemName: "checkmark").foregroundStyle(Theme.link)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("option-\(kind.rawValue)-\(facet.id)")
    }

    private func load() async {
        error = nil
        loading = true
        do {
            if !remoteTerm.isEmpty { try await Task.sleep(for: .milliseconds(250)) }
            let options = try await client.facets(kind, search: remoteTerm)
            try Task.checkCancellation()
            rows = options
        } catch {
            guard !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
        loading = false
    }
}
