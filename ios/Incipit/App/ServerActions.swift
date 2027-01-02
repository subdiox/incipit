import SwiftUI

/// The same switcher is available in navigation titles and at the foot of
/// the Incipit sidebar, including while browsing a nested folder or series.
struct LibrarySwitcher: View {
    let title: String
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label {
                Text(title).font(.headline).lineLimit(1).truncationMode(.tail)
            } icon: {
                Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            .labelStyle(SwitcherLabelStyle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showing) { ServerActions() }
        .accessibilityLabel(String(localized: "servers.switch"))
        .accessibilityValue(title)
        .accessibilityIdentifier("librarySwitcher")
    }
}

private struct SwitcherLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.title
            configuration.icon
        }
        .contentShape(.rect)
    }
}

struct AddServerOptions: View {
    @Environment(Account.self) private var account
    var beforeSelection: () -> Void = {}

    var body: some View {
        Button {
            beforeSelection()
            account.requestLogin()
        } label: { Label("Incipit", systemImage: "server.rack") }
        ForEach(RemoteServer.Kind.allCases) { kind in
            Button {
                beforeSelection()
                account.addingSource = kind
            } label: { Label(kind.rawValue, systemImage: kind.icon) }
        }
    }
}

struct ServerActions: View {
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var removing = false

    var body: some View {
        ViewThatFits(in: .vertical) {
            actions.fixedSize(horizontal: false, vertical: true)
            ScrollView { actions }
        }
        .frame(idealWidth: typeSize.isAccessibilitySize ? 336 : 272)
        .buttonStyle(.plain)
        .disabled(account.busy)
        .presentationCompactAdaptation(.popover)
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(String(localized: "servers.switch"))
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            row(String(localized: "device.title"), icon: "internaldrive",
                current: account.connection == nil && account.currentSource == nil) {
                account.useDevice()
            }
            ForEach(account.servers) { server in
                row(server.name, subtitle: server.subtitle, icon: "server.rack",
                    current: account.connection?.client.origin == server.origin) {
                    Task { await account.switchServer(to: server) }
                }
            }
            ForEach(account.sources) { source in
                row(source.kind.rawValue, subtitle: source.subtitle, icon: source.kind.icon,
                    current: account.currentSource?.id == source.id) {
                    account.select(source)
                }
            }
            Divider().padding(.horizontal, 12).padding(.vertical, 4)
            Menu {
                AddServerOptions { dismiss() }
            } label: {
                Label(String(localized: "servers.add"), systemImage: "plus")
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            if let source = account.currentSource {
                Button { removing = true } label: {
                    Label(String(localized: "nav.logout"), systemImage: "rectangle.portrait.and.arrow.right")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .foregroundStyle(.red)
                .padding(.horizontal, 12)
                .alert(String(localized: "servers.confirmSignOut"), isPresented: $removing) {
                    Button(String(localized: "nav.logout"), role: .destructive) {
                        dismiss()
                        account.remove(source)
                    }
                    Button(String(localized: "common.cancel"), role: .cancel) {}
                } message: { Text(source.subtitle) }
            } else if account.connection != nil {
                SignOutButton()
                    .foregroundStyle(.red)
                    .padding(.horizontal, 12)
                    .accessibilityIdentifier("serverSignOut")
            }
        }
        .font(.subheadline)
        .labelStyle(SidebarLabelStyle())
        .padding(8)
    }

    private func row(_ title: String, subtitle: String? = nil, icon: String, current: Bool,
                     select: @escaping () -> Void) -> some View {
        Button {
            dismiss()
            if !current { select() }
        } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).fontWeight(current ? .semibold : .regular)
                    if let subtitle {
                        Text(subtitle).font(.caption)
                            .foregroundStyle(current ? Theme.link : .secondary)
                    }
                }
                .multilineTextAlignment(.leading)
            } icon: { Image(systemName: icon) }
            .foregroundStyle(current ? Theme.link : .primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(Theme.purple.opacity(current ? 0.12 : 0), in: .rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}
