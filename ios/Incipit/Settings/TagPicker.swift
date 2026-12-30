import SwiftUI

struct TagPicker: View {
    let client: IncipitClient
    let title: String
    @Binding var selection: [Int]
    @State private var query = ""
    @State private var names: [Int: String] = [:]
    @State private var results: [IncipitClient.Facet] = []
    @State private var error: String?

    var body: some View {
        List {
            if !selection.isEmpty {
                Section(String(localized: "common.selected")) {
                    ForEach(selection, id: \.self) { id in
                        Button {
                            selection.removeAll { $0 == id }
                        } label: {
                            Label(names[id] ?? L10n.format("collections.tagNumber", String(id)), systemImage: "checkmark.circle.fill")
                        }
                        .accessibilityAddTraits(.isSelected)
                    }
                }
            }
            Section(String(localized: "library.tags")) {
                if let error { Text(error).foregroundStyle(.secondary) }
                ForEach(results.filter { !selection.contains($0.id) }) { item in
                    Button {
                        names[item.id] = item.name
                        selection.append(item.id)
                    } label: {
                        Label(item.name, systemImage: "circle")
                    }
                    .foregroundStyle(.primary)
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: String(localized: "collections.searchTags"))
        .task {
            guard !selection.isEmpty else { return }
            let ids = selection.map(String.init).joined(separator: ",")
            if let tags: [IncipitClient.Facet] = try? await client.read("tags", query: ["ids": ids]) {
                for tag in tags { names[tag.id] = tag.name }
            }
        }
        .task(id: query) {
            do {
                if !query.isEmpty { try await Task.sleep(for: .milliseconds(250)) }
                let tags: [IncipitClient.Facet] = try await client.facets(.tag, search: query)
                try Task.checkCancellation()
                results = tags
                error = nil
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}
