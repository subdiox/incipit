import SwiftUI

struct LibrarySettings: View {
    struct Library: Decodable {
        let path: String
        let readOnly: Bool
    }
    struct Directory: Decodable {
        struct Entry: Decodable {
            let name: String
            let path: String
        }
        let path: String
        let parent: String
        let entries: [Entry]?
    }
    let client: IncipitClient
    @Environment(\.dismiss) private var dismiss
    @Environment(Account.self) private var account
    @State private var action = SettingsAction()
    @State private var library: Library?
    @State private var directory: Directory?
    @State private var path = ""
    @State private var confirm = false

    var body: some View {
        Form {
            if let library {
                Section(String(localized: "library.cfgTitle")) {
                    LabeledContent(String(localized: "library.access"), value: library.readOnly ? String(localized: "library.readOnly") : String(localized: "library.readWrite"))
                    TextField(String(localized: "library.serverPath"), text: $path, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(String(localized: "picker.showFolders"), systemImage: "folder") { browse(path) }
                }
                if let directory {
                    Section(directory.path) {
                        if !directory.parent.isEmpty && directory.path != directory.parent {
                            Button(String(localized: "picker.parentFolder"), systemImage: "arrow.up") { browse(directory.parent) }
                        }
                        ForEach(directory.entries ?? [], id: \.path) { entry in
                            Button(entry.name, systemImage: "folder") { browse(entry.path) }
                        }
                    }
                }
                Button(String(localized: "library.change")) { confirm = true }
                    .disabled(path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || path == library.path)
                    .confirmationDialog(String(localized: "library.confirmChange"), isPresented: $confirm, titleVisibility: .visible) {
                        Button(String(localized: "library.confirmAction")) {
                            Task {
                                await action.run {
                                    let _: Library = try await client.write("admin/library", ["path": path])
                                    account.libraryChanged(client)
                                    dismiss()
                                }
                            }
                        }
                    } message: { Text(path) }
            } else if !action.busy {
                Button(String(localized: "common.reload")) { Task { await load() } }
            }
        }
        .navigationTitle(String(localized: "settings.tabLibrary"))
        .navigationBarTitleDisplayMode(.inline)
        .settingsAction(action)
        .task { await load() }
    }

    private func load() async {
        await action.run {
            let library: Library = try await client.read("admin/library")
            self.library = library
            path = library.path
        }
    }

    private func browse(_ target: String) {
        Task {
            await action.run {
                let listing: Directory = try await client.read("fs", query: ["path": target])
                directory = listing
                path = listing.path
            }
        }
    }
}
