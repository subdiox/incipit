import SwiftUI

struct SiteSettings: View {
    let client: IncipitClient
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss
    @State private var action = SettingsAction()
    @State private var original: Site?
    @State private var site = Site(title: "")

    private var valid: Bool {
        let title = site.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return !title.isEmpty && title.unicodeScalars.count <= 80 && original != nil && original != site
    }

    var body: some View {
        Form {
            if original != nil {
                Section(String(localized: "server.siteTitle")) {
                    TextField(String(localized: "server.siteTitle"), text: $site.title)
                        .accessibilityIdentifier("siteTitle")
                }
                Section(String(localized: "server.features")) {
                    Toggle(String(localized: "server.recommendations"), isOn: $site.recommendations.or(false))
                    Toggle(String(localized: "server.rankings"), isOn: $site.rankings.or(false))
                    Toggle(String(localized: "server.popularity"), isOn: $site.popularity.or(false))
                    Toggle(String(localized: "server.sortByHistory"), isOn: $site.readingActivity.or(true))
                    Toggle(String(localized: "server.pageCountFilter"), isOn: $site.pageFilter.or(false))
                }
                TagRules(client: client, included: $site.homeTags.or([]), excluded: $site.homeExcludeTags.or([]),
                         matchAny: $site.homeMatchAny.or(false), title: String(localized: "server.homeFilter"))
                if original?.pageFilter == true {
                    PageIndexSection(client: client)
                }
            } else if !action.busy {
                Button(String(localized: "common.reload")) { Task { await load() } }
            }
        }
        .navigationTitle(String(localized: "settings.tabGeneral"))
        .navigationBarTitleDisplayMode(.inline)
        .task { if original == nil { await load() } }
        .saveSettings(action, enabled: valid) {
            guard let original else { return }
            let saved: Site = try await client.write("admin/site", site.changes(from: original))
            account.update(client, site: saved)
            dismiss()
        }
    }

    private func load() async {
        await action.run {
            site = try await client.site()
            original = site
        }
    }
}

extension Binding {
    func or<T: Sendable>(_ fallback: T) -> Binding<T> where Value == T? {
        Binding<T>(get: { wrappedValue ?? fallback }, set: { wrappedValue = $0 })
    }
}
