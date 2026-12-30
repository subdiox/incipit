import SwiftUI

struct LibraryAccount: View {
    let connection: Account.Connection
    @Environment(Account.self) private var account
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showingServers = false

    var body: some View {
        let large = typeSize.isAccessibilitySize
        Button {
            showingServers = true
        } label: {
            HStack(spacing: 8) {
                if !large {
                    Text(connection.user.username.prefix(1).uppercased())
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.link)
                        .frame(minWidth: 30, minHeight: 30)
                        .background(Theme.purple.opacity(0.14), in: .circle)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(connection.user.username).font(.subheadline.weight(.medium))
                        if account.busy {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Text(connection.site.displayName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(large ? nil : 1)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture().onEnded { _ in showingServers = true })
        .popover(isPresented: $showingServers) {
            ServerActions()
        }
        .accessibilityLabel(String(localized: "servers.switch"))
        .accessibilityValue(L10n.format("servers.currentAccount", connection.user.username, connection.site.displayName))
        .accessibilityIdentifier("serverSwitcher")
        .padding(.leading, large ? 0 : 20)
        .padding(.trailing, large ? 0 : 8)
        .padding(.vertical, large ? 0 : 6)
    }
}
