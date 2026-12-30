import SwiftUI

struct UserSettings: View {
    let connection: Account.Connection
    @State private var action = SettingsAction()
    @State private var users: [IncipitClient.User] = []
    @State private var removing: IncipitClient.User?

    var body: some View {
        List {
            ForEach(users) { user in
                NavigationLink {
                    UserEditor(connection: connection, user: user)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(user.username)
                        Text(user.canLogin == false ? String(localized: "admin.cannotLogin") : (user.isAdmin ? String(localized: "nav.administrator") : String(localized: "nav.member")))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .swipeActions {
                    if user.id != connection.user.id {
                        Button(String(localized: "common.delete"), role: .destructive) { removing = user }
                    }
                }
            }
            NavigationLink {
                UserEditor(connection: connection, user: nil)
            } label: {
                Label(String(localized: "admin.addUser"), systemImage: "person.badge.plus")
            }
        }
        .navigationTitle(String(localized: "settings.tabUsers"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .settingsAction(action)
        .confirmationDialog(L10n.format("admin.confirmRemoval", removing?.username ?? ""),
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { user in
            Button(String(localized: "common.delete"), role: .destructive) {
                Task {
                    await action.run {
                        try await connection.client.delete("admin/users/\(user.id)")
                        users.removeAll { $0.id == user.id }
                    }
                }
            }
        }
    }

    private func load() async {
        await action.run { users = try await connection.client.read("admin/users") }
    }
}
