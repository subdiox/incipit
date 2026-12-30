import SwiftUI

struct UserEditor: View {
    struct Changes: Encodable, Equatable {
        var username: String?
        var password: String?
        var isAdmin: Bool
        var canDownload: Bool
        var canUpload: Bool
        var canEdit: Bool

        init(_ user: IncipitClient.User?) {
            username = user == nil ? "" : nil
            isAdmin = user?.isAdmin ?? false
            canDownload = user?.canDownload ?? true
            canUpload = user?.canUpload ?? false
            canEdit = user?.canEdit ?? false
        }
    }

    let connection: Account.Connection
    let user: IncipitClient.User?
    @Environment(\.dismiss) private var dismiss
    @State private var action = SettingsAction()
    @State private var changes: Changes

    init(connection: Account.Connection, user: IncipitClient.User?) {
        self.connection = connection
        self.user = user
        _changes = State(initialValue: Changes(user))
    }

    private var valid: Bool {
        if user == nil && (changes.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        let password = changes.password ?? ""
        return changes != Changes(user) && (password.count >= 8 || (user != nil && password.isEmpty))
    }

    var body: some View {
        Form {
            Section {
                if let user {
                    LabeledContent(String(localized: "admin.username"), value: user.username)
                    LabeledContent(String(localized: "admin.authMethod"), value: user.source == "local" ? String(localized: "admin.sourceLocal") : user.source.uppercased())
                } else {
                    TextField(String(localized: "admin.username"), text: $changes.username.or(""))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                SecureField(user == nil ? String(localized: "admin.password") : String(localized: "admin.newPassword"), text: $changes.password.or(""))
                    .textContentType(.newPassword)
            } footer: {
                Text(user == nil ? String(localized: "admin.passwordTooShort") : String(localized: "admin.changePasswordHint"))
            }
            Section(String(localized: "admin.colPermissions")) {
                Toggle(String(localized: "nav.administrator"), isOn: $changes.isAdmin)
                    .disabled(user?.id == connection.user.id)
                Toggle(String(localized: "admin.permDownload"), isOn: $changes.canDownload)
                Toggle(String(localized: "admin.permUpload"), isOn: $changes.canUpload)
                Toggle(String(localized: "admin.permEdit"), isOn: $changes.canEdit)
            }
        }
        .navigationTitle(user == nil ? String(localized: "admin.addUser") : String(localized: "admin.editUser"))
        .navigationBarTitleDisplayMode(.inline)
        .saveSettings(action, enabled: valid) {
            var body = changes
            if body.password?.isEmpty == true { body.password = nil }
            if let user {
                try await connection.client.submit("admin/users/\(user.id)", body)
            } else {
                try await connection.client.submit("admin/users", body, method: "POST")
            }
            dismiss()
        }
    }
}
