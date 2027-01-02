import SwiftUI

struct ServerLoginView: View {
    let request: Account.LoginRequest
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SignInView(request: request)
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
