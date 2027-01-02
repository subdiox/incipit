import SwiftUI

struct AddRemoteServer: View {
    let kind: RemoteServer.Kind
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var user = ""
    @State private var password = ""
    @State private var connecting = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "login.serverURL"), text: $address,
                              prompt: Text(verbatim: kind == .smb ? "smb://nas.local/Books" : "https://example.com"))
                        .textContentType(.URL).keyboardType(.URL)
                    TextField(String(localized: "login.username"), text: $user).textContentType(.username)
                    SecureField(String(localized: "login.password"), text: $password).textContentType(.password)
                        .onSubmit { Task { await connect() } }
                } footer: {
                    if kind.isShare { Text(String(localized: "device.copyHint")) }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                if let error { Text(error).foregroundStyle(.red).font(.footnote) }
                Section {
                    Button { Task { await connect() } } label: {
                        HStack {
                            Text(String(localized: "device.connect"))
                            Spacer()
                            if connecting { ProgressView() }
                        }
                    }.disabled(address.isEmpty)
                }
                PrivacyPolicyLink()
            }
            .disabled(connecting)
            .navigationTitle(kind.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Label(String(localized: "common.cancel"), systemImage: "xmark") }
                        .disabled(connecting)
                }
            }
        }
        .interactiveDismissDisabled(connecting)
    }

    private func connect() async {
        guard !connecting else { return }
        connecting = true
        defer { connecting = false }
        do {
            let server = try RemoteServer(kind: kind, address: address, user: user, password: password)
            _ = try await RemoteLibrary(server).entries()
            try account.add(server)
        } catch { self.error = error.localizedDescription }
    }
}
