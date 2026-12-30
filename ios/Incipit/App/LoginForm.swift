import SwiftUI

struct LoginForm: View {
    @Environment(Account.self) private var account
    @State private var address: String
    @State private var name: String
    @State private var password = ""
    @State private var visible = false
    @FocusState private var focused: Field?
    private enum Field { case address, name, password }

    init(address: String, name: String = "") {
        _address = State(initialValue: address)
        _name = State(initialValue: name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LoginField(label: String(localized: "login.serverURL"), focused: focused == .address) {
                TextField("https://example.com", text: $address)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .focused($focused, equals: .address)
                    .onSubmit { focused = .name }
                    .accessibilityIdentifier("address")
            }
            LoginField(label: String(localized: "login.username"), focused: focused == .name) {
                TextField(String(localized: "login.username"), text: $name, prompt: Text(""))
                    .textContentType(.username)
                    .focused($focused, equals: .name)
                    .onSubmit { focused = .password }
                    .accessibilityIdentifier("username")
            }
            LoginField(label: String(localized: "login.password"), focused: focused == .password) {
                Group {
                    if visible {
                        TextField(String(localized: "login.password"), text: $password, prompt: Text(""))
                    } else {
                        SecureField(String(localized: "login.password"), text: $password, prompt: Text(""))
                    }
                }
                .textContentType(.password)
                .focused($focused, equals: .password)
                .submitLabel(.go)
                .onSubmit(submit)
                .accessibilityIdentifier("password")
                Button(visible ? String(localized: "login.hidePassword") : String(localized: "login.showPassword"), systemImage: visible ? "eye.slash" : "eye") {
                    visible.toggle()
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(Theme.secondary)
                .frame(width: 44, height: 44)
            }
            if let message = account.message {
                Text(message).font(.footnote).foregroundStyle(.red)
            }
            Button(action: submit) {
                HStack {
                    if account.busy { ProgressView().tint(.white) }
                    Text(String(localized: "login.signin")).font(.subheadline.weight(.medium))
                }
                .frame(maxWidth: .infinity, minHeight: 46)
                .foregroundStyle(.white)
                .background(Theme.action, in: .rect(cornerRadius: 14))
            }
            .disabled(account.busy)
            .accessibilityIdentifier("signIn")
        }
        .submitLabel(.next)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .padding(24)
        .background(Theme.card.opacity(0.85), in: .rect(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).stroke(Theme.border) }
        .shadow(color: .black.opacity(0.07), radius: 10, y: 6)
    }

    private func submit() {
        guard !address.isEmpty, !name.isEmpty, !password.isEmpty else {
            focused = address.isEmpty ? .address : name.isEmpty ? .name : .password
            return
        }
        focused = nil
        Task { await account.login(address: address, name: name, password: password) }
    }
}
