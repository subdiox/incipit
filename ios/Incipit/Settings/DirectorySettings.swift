import SwiftUI

struct DirectorySettings: View {
    struct Configuration: Codable, Equatable {
        var enabled = false
        var url = ""
        var startTLS = false
        var bindDN = ""
        var bindPassword: String?
        var baseDN = ""
        var userFilter = ""
        var usernameAttribute = ""
        var adminGroupDN = ""
        var loginGroupDN = ""
    }

    struct Test: Decodable {
        let ok: Bool
        let error: String?
    }

    struct Import: Decodable {
        let scanned: Int
        let created: Int
        let existing: Int
    }

    let client: IncipitClient
    @Environment(\.dismiss) private var dismiss
    @State private var action = SettingsAction()
    @State private var original: Configuration?
    @State private var config = Configuration()
    @State private var message: String?
    @State private var confirm = false

    var body: some View {
        Form {
            if original != nil {
                Section("LDAP") {
                    Toggle(String(localized: "ldap.title"), isOn: $config.enabled)
                    field(String(localized: "ldap.url"), $config.url)
                    Toggle("StartTLS", isOn: $config.startTLS)
                }
                Section {
                    field(String(localized: "ldap.bindDN"), $config.bindDN)
                    SecureField(String(localized: "ldap.bindPassword"), text: $config.bindPassword.or(""))
                } footer: {
                    Text(String(localized: "ldap.bindPasswordKeep"))
                }
                Section(String(localized: "ldap.userSearch")) {
                    field(String(localized: "ldap.baseDN"), $config.baseDN)
                    field(String(localized: "ldap.userFilter"), $config.userFilter)
                    field(String(localized: "ldap.usernameAttribute"), $config.usernameAttribute)
                    field(String(localized: "ldap.adminGroupDN"), $config.adminGroupDN)
                    field(String(localized: "ldap.loginGroupDN"), $config.loginGroupDN)
                }
                Section(String(localized: "ldap.savedSettings")) {
                    Button(String(localized: "ldap.test")) {
                        Task {
                            await action.run {
                                let test: Test = try await client.decode(client.request("admin/ldap/test", method: "POST"))
                                message = test.ok ? String(localized: "ldap.testOk") : test.error ?? String(localized: "ldap.connectionFailed")
                            }
                        }
                    }
                    Button(String(localized: "ldap.import")) { confirm = true }
                        .disabled(original?.enabled != true)
                        .confirmationDialog(String(localized: "ldap.confirmImport"), isPresented: $confirm, titleVisibility: .visible) {
                            Button(String(localized: "ldap.importAction")) {
                                Task {
                                    await action.run {
                                        let result: Import = try await client.decode(client.request("admin/ldap/import", method: "POST"))
                                        message = L10n.format("ldap.importSummary", result.scanned.formatted(), result.created.formatted(), result.existing.formatted())
                                    }
                                }
                            }
                        }
                    if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                }
                .disabled(original != config)
            } else if !action.busy {
                Button(String(localized: "common.reload")) { Task { await load() } }
            }
        }
        .navigationTitle(String(localized: "settings.tabAuth"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .saveSettings(action, enabled: original != nil && original != config) {
            try await client.submit("admin/ldap", config)
            dismiss()
        }
    }

    private func load() async {
        await action.run {
            config = try await client.read("admin/ldap")
            original = config
        }
    }

    private func field(_ label: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            TextField(label, text: text, axis: .vertical)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }
}
