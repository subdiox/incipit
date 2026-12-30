import SwiftUI

extension LibraryCollection: Encodable {
    // The admin endpoint rejects unknown keys, including the read-only ID.
    enum Fields: String, CodingKey { case name, tagIds, excludeTagIds, matchAny, sort, sortOrder, position }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: Fields.self)
        try fields.encode(name, forKey: .name)
        try fields.encode(tagIds, forKey: .tagIds)
        try fields.encode(excludeTagIds, forKey: .excludeTagIds)
        try fields.encode(matchAny, forKey: .matchAny)
        try fields.encode(sort, forKey: .sort)
        try fields.encode(sortOrder, forKey: .sortOrder)
        try fields.encode(position, forKey: .position)
    }
}

struct CollectionEditor: View {
    let connection: Account.Connection
    @Environment(\.dismiss) private var dismiss
    @State private var action = SettingsAction()
    @State private var draft: LibraryCollection

    init(connection: Account.Connection, value: LibraryCollection) {
        self.connection = connection
        _draft = State(initialValue: value)
    }

    var body: some View {
        Form {
            Section(String(localized: "collections.name")) {
                TextField(String(localized: "collections.nameField"), text: $draft.name)
            }
            TagRules(client: connection.client, included: $draft.tagIds, excluded: $draft.excludeTagIds,
                     matchAny: $draft.matchAny, title: String(localized: "collections.conditions"))
            Section(String(localized: "library.sortBy")) {
                Picker(String(localized: "collections.sorting"), selection: $draft.sort) {
                    Text(String(localized: "collections.userSettings")).tag("")
                    ForEach(BookSort.allCases, id: \.self) { sort in
                        if connection.site.sorts.contains(sort) || draft.sort == sort.rawValue {
                            Text(sort.title).tag(sort.rawValue)
                        }
                    }
                }
                .onChange(of: draft.sort) {
                    if !draft.sort.isEmpty && draft.sortOrder.isEmpty { draft.sortOrder = "desc" }
                }
                if !draft.sort.isEmpty {
                    Picker(String(localized: "library.sortOrder"), selection: $draft.sortOrder) {
                        Text(String(localized: "library.ascending")).tag("asc")
                        Text(String(localized: "library.descending")).tag("desc")
                    }
                }
            }
        }
        .navigationTitle(draft.id == 0 ? String(localized: "collections.newTitle") : String(localized: "collections.editTitle"))
        .navigationBarTitleDisplayMode(.inline)
        .saveSettings(action, enabled: !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
            if draft.id == 0 {
                try await connection.client.submit("admin/collections", draft, method: "POST")
            } else {
                try await connection.client.submit("admin/collections/\(draft.id)", draft)
            }
            dismiss()
        }
    }
}
