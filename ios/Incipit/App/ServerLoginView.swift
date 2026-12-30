import SwiftUI

struct ServerLoginView: View {
    let request: Account.LoginRequest
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LoginForm(address: request.address, name: request.name)
                    .frame(maxWidth: 420)
                    .padding()
                    .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle(request.address.isEmpty ? String(localized: "servers.add") : String(localized: "login.signInAgain"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Label(String(localized: "common.cancel"), systemImage: "xmark")
                    }
                    .disabled(account.busy)
                }
            }
        }
        .interactiveDismissDisabled(account.busy)
    }
}
