import SwiftUI

struct SettingsView: View {
    let connection: Account.Connection
    @Environment(\.dismiss) private var dismiss
    @Environment(Account.self) private var account

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        AccountSettings(connection: connection)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(String(localized: "nav.account"))
                                Text(connection.user.username).font(.subheadline).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "person.crop.circle")
                        }
                    }
                    .accessibilityIdentifier("accountSettings")
                    NavigationLink {
                        KindleSettings(client: connection.client)
                    } label: {
                        Label(String(localized: "kindle.title"), systemImage: "paperplane")
                    }
                } header: {
                    Text(connection.site.displayName)
                }
                if connection.user.isAdmin {
                    Section(String(localized: "nav.admin")) {
                        NavigationLink {
                            SiteSettings(client: connection.client)
                        } label: {
                            Label(String(localized: "settings.tabGeneral"), systemImage: "gearshape")
                        }
                        .accessibilityIdentifier("siteSettings")
                        NavigationLink {
                            LibrarySettings(client: connection.client)
                        } label: {
                            Label(String(localized: "settings.tabLibrary"), systemImage: "books.vertical")
                        }
                        NavigationLink {
                            DirectorySettings(client: connection.client)
                        } label: {
                            Label(String(localized: "settings.tabAuth"), systemImage: "key")
                        }
                        NavigationLink {
                            CollectionSettings(connection: connection)
                        } label: {
                            Label(String(localized: "settings.tabCollections"), systemImage: "line.3.horizontal.decrease.circle")
                        }
                        .accessibilityIdentifier("collectionSettings")
                        NavigationLink {
                            UserSettings(connection: connection)
                        } label: {
                            Label(String(localized: "settings.tabUsers"), systemImage: "person.2")
                        }
                    }
                }
                Section {
                    PrivacyPolicyLink()
                }
                Section {
                    SignOutButton()
                        .font(.body)
                        .listRowInsets(.vertical, 0)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("settingsSignOut")
                }
            }
            .navigationTitle(String(localized: "nav.settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Label(String(localized: "common.close"), systemImage: "xmark") }
                        .accessibilityIdentifier("closeSettings")
                }
            }
        }
        .tint(Theme.link)
        .task {
            let client = connection.client
            if let user = try? await client.me(), !Task.isCancelled { account.update(client, user: user) }
        }
    }
}
