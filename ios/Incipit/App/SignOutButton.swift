import SwiftUI

struct SignOutButton: View {
    @Environment(Account.self) private var account
    @State private var confirming = false

    var body: some View {
        if let connection = account.connection {
            Button {
                confirming = true
            } label: {
                Label(String(localized: "nav.logout"), systemImage: "rectangle.portrait.and.arrow.right")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .disabled(account.busy)
            .alert(String(localized: "servers.confirmSignOut"), isPresented: $confirming) {
                Button(String(localized: "nav.logout"), role: .destructive) {
                    Task { await account.logout(from: connection.client) }
                }
                Button(String(localized: "common.cancel"), role: .cancel) {}
            } message: {
                let server = account.servers.first { $0.origin == connection.client.origin }
                let name = server?.name ?? connection.site.displayName
                Text(L10n.format("servers.signOutMessage", name, connection.user.username))
            }
        }
    }
}
