import SwiftUI

struct Preferences: Equatable {
    var language: String
    var pageSize: Int
    var sort: String
    var sortOrder: String
    var groupSeries: Bool
    var showRecommended: Bool
    var showHistory: Bool

    struct Changes: Encodable {
        var language: String?
        var pageSize: Int?
        var sort: String?
        var sortOrder: String?
        var groupSeries: Bool?
        var showRecommended: Bool?
        var showHistory: Bool?
    }

    func changes(from original: Preferences) -> Changes {
        var patch = Changes()
        if language != original.language { patch.language = language }
        if pageSize != original.pageSize { patch.pageSize = pageSize }
        if sort != original.sort { patch.sort = sort }
        if sortOrder != original.sortOrder { patch.sortOrder = sortOrder }
        if groupSeries != original.groupSeries { patch.groupSeries = groupSeries }
        if showRecommended != original.showRecommended { patch.showRecommended = showRecommended }
        if showHistory != original.showHistory { patch.showHistory = showHistory }
        return patch
    }

    init(_ user: IncipitClient.User, site: Site) {
        language = user.language.flatMap { L10n.languages.contains($0) ? $0 : nil } ?? ""
        pageSize = user.pageSize ?? 36
        sort = site.allowedSort(user.sort)?.rawValue ?? "timestamp"
        sortOrder = user.sortOrder == "asc" ? "asc" : "desc"
        groupSeries = user.groupSeries ?? true
        showRecommended = user.showRecommended ?? true
        showHistory = user.showHistory ?? true
    }
}

struct AccountSettings: View {
    let connection: Account.Connection
    @Environment(\.openURL) private var openURL
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = "system"
    @State private var action = SettingsAction()
    @State private var preferences: Preferences
    @State private var original: Preferences

    init(connection: Account.Connection) {
        self.connection = connection
        let initial = Preferences(connection.user, site: connection.site)
        _preferences = State(initialValue: initial)
        _original = State(initialValue: initial)
    }

    var body: some View {
        Form {
            Section {
                LabeledContent(String(localized: "account.username"), value: connection.user.username)
                LabeledContent(String(localized: "account.role"), value: connection.user.isAdmin ? String(localized: "nav.administrator") : String(localized: "nav.member"))
            }
            Section(String(localized: "account.device")) {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    LabeledContent(String(localized: "account.appLanguage"),
                                   value: L10n.languageName(Bundle.main.preferredLocalizations.first ?? "en"))
                }
                Picker(String(localized: "account.theme"), selection: $appearance) {
                    Text(String(localized: "theme.system")).tag("system")
                    Text(String(localized: "theme.light")).tag("light")
                    Text(String(localized: "theme.dark")).tag("dark")
                }
            }
            Section(String(localized: "nav.library")) {
                Toggle(String(localized: "account.showHistory"), isOn: $preferences.showHistory)
                    .accessibilityIdentifier("showHistory")
                if connection.site.recommendations == true {
                    Toggle(String(localized: "account.showRecommended"), isOn: $preferences.showRecommended)
                        .accessibilityIdentifier("showRecommended")
                }
                Toggle(String(localized: "account.grouping"), isOn: $preferences.groupSeries)
            }
            Section(String(localized: "settings.tabLibrary")) {
                Picker(String(localized: "library.sortBy"), selection: $preferences.sort) {
                    ForEach(connection.site.sorts, id: \.self) { Text($0.title).tag($0.rawValue) }
                }
                Picker(String(localized: "library.sortOrder"), selection: $preferences.sortOrder) {
                    Text(String(localized: "library.ascending")).tag("asc")
                    Text(String(localized: "library.descending")).tag("desc")
                }
                Picker(String(localized: "account.pageSize"), selection: $preferences.pageSize) {
                    ForEach(Set([25, 50, 100, preferences.pageSize]).sorted(), id: \.self) {
                        Text(L10n.count("library.itemCount", $0)).tag($0)
                    }
                }
                Picker(String(localized: "account.webLanguage"), selection: $preferences.language) {
                    Text(String(localized: "account.browserDefault")).tag("")
                    ForEach(L10n.languages, id: \.self) { tag in
                        Text(verbatim: L10n.languageName(tag)).tag(tag)
                    }
                }
                .pickerStyle(.navigationLink)
            }
        }
        .navigationTitle(String(localized: "nav.account"))
        .navigationBarTitleDisplayMode(.inline)
        .saveSettings(action, enabled: preferences != original) {
            let client = connection.client
            let user: IncipitClient.User = try await client.write("auth/me", preferences.changes(from: original))
            account.update(client, user: user)
            dismiss()
        }
    }
}
