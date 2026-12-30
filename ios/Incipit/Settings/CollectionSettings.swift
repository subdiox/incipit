import SwiftUI

struct CollectionSettings: View {
    let connection: Account.Connection
    @State private var action = SettingsAction()
    @State private var entries: [LibraryCollection] = []
    @State private var removing: LibraryCollection?

    var body: some View {
        List {
            ForEach(entries) { item in
                NavigationLink {
                    CollectionEditor(connection: connection, value: item)
                } label: {
                    if let sort = connection.site.allowedSort(item.sort) {
                        LabeledContent(item.name, value: sort.title)
                    } else {
                        Text(item.name)
                    }
                }
                .swipeActions {
                    Button(String(localized: "common.delete"), role: .destructive) { removing = item }
                }
            }
            .onMove(perform: reorder)
            NavigationLink {
                CollectionEditor(connection: connection, value: LibraryCollection())
            } label: {
                Label(String(localized: "collections.add"), systemImage: "plus")
            }
        }
        .navigationTitle(String(localized: "settings.tabCollections"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if entries.count > 1 {
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
        }
        .settingsAction(action)
        .task { await load() }
        .refreshable { await load() }
        .confirmationDialog(L10n.format("collections.confirmRemoval", removing?.name ?? ""),
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { item in
            Button(String(localized: "common.delete"), role: .destructive) {
                Task {
                    await action.run {
                        try await connection.client.delete("admin/collections/\(item.id)")
                        entries = try await connection.client.collections()
                    }
                }
            }
        } message: { _ in Text(String(localized: "collections.keepBooks")) }
    }

    private func load() async {
        await action.run { entries = try await connection.client.collections() }
    }

    private func reorder(from indices: IndexSet, to index: Int) {
        var reordered = entries
        reordered.move(fromOffsets: indices, toOffset: index)
        Task {
            await action.run {
                try await connection.client.submit("admin/collections/reorder", ["ids": reordered.map(\.id)])
                entries = try await connection.client.collections()
            }
        }
    }
}
