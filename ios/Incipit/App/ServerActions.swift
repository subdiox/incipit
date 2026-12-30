import SwiftUI

struct ServerActions: View {
    @Environment(Account.self) private var account
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ViewThatFits(in: .vertical) {
            actions.fixedSize(horizontal: false, vertical: true)
            ScrollView { actions }
        }
        .frame(idealWidth: typeSize.isAccessibilitySize ? 336 : 248)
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
            ForEach(account.servers) { server in
                let current = account.connection?.client.origin == server.origin
                Button {
                    dismiss()
                    Task { await account.switchServer(to: server) }
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(server.name)
                                .fontWeight(current ? .semibold : .regular)
                            Text(server.subtitle)
                                .font(.caption)
                                .foregroundStyle(current ? Theme.link : .secondary)
                        }
                        .multilineTextAlignment(.leading)
                    } icon: {
                        Image(systemName: "server.rack")
                    }
                    .foregroundStyle(current ? Theme.link : .primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .background(Theme.purple.opacity(current ? 0.12 : 0), in: .rect(cornerRadius: 12))
                    .contentShape(.rect)
                }
                .accessibilityAddTraits(current ? .isSelected : [])
            }
            Divider().padding(.horizontal, 12).padding(.vertical, 4)
            Button {
                dismiss()
                account.requestLogin()
            } label: {
                Label(String(localized: "servers.add"), systemImage: "plus")
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            SignOutButton()
                .foregroundStyle(.red)
                .padding(.horizontal, 12)
                .accessibilityIdentifier("serverSignOut")
        }
        .font(.subheadline)
        .labelStyle(SidebarLabelStyle())
        .padding(8)
    }
}
