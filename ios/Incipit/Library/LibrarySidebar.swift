import SwiftUI

struct LibrarySidebar: View {
    @Environment(Account.self) private var account
    let connection: Account.Connection
    let catalog: Catalog
    let showSettings: () -> Void
    let selection: LibrarySection
    let close: (() -> Void)?
    let select: (LibrarySection) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var loading = true
    @State private var error: String?

    private var sections: [LibrarySection] {
        var values: [LibrarySection] = [.home]
        values += catalog.collections.map(LibrarySection.collection)
        if let ranking = selection.ranking ?? catalog.rankings.first, connection.site.rankings == true {
            values.append(.ranking(ranking))
        }
        if connection.showsRecommendations && !catalog.recommended.isEmpty {
            values.append(.recommended)
        }
        return values + [.reading, .history]
    }

    var body: some View {
        List {
            Section {
                ForEach(sections, id: \.self) { section in
                    LibrarySidebarItem(section: section, selected: section == selection, select: select)
                }
                if let issue = catalog.discoveryError {
                    Button { Task { await catalog.discover(connection) } } label: {
                        Label(String(localized: "library.reloadCategories"), systemImage: "arrow.clockwise")
                            .font(.footnote)
                    }
                    .accessibilityHint(issue)
                }
            }
            Section {
                ForEach(connection.shelves.all) { shelf in
                    LibrarySidebarItem(section: .shelf(shelf), selected: selection.shelfID == shelf.id, select: select)
                }
                if let error {
                    VStack(alignment: .leading) {
                        Text(error).font(.footnote).foregroundStyle(.secondary)
                        Button(String(localized: "common.reload")) { Task { await loadShelves() } }
                    }
                } else if loading && connection.shelves.all.isEmpty {
                    ProgressView()
                }
            } header: {
                Text(String(localized: "nav.shelves")).font(.footnote.weight(.medium))
                    .listRowInsets(.horizontal, 8)
            }
            Section {
                Button { account.useDevice() } label: {
                    Label(String(localized: "device.title"), systemImage: "internaldrive")
                        .font(.subheadline).labelStyle(SidebarLabelStyle())
                }
            }
            if typeSize.isAccessibilitySize {
                Section {
                    LibraryAccount(connection: connection)
                }
            }
        }
        .listStyle(.sidebar)
        .contentMargins(.horizontal, 12, for: .scrollContent)
        .environment(\.defaultMinListRowHeight, 44)
        .listSectionSpacing(8)
        .tint(Theme.link)
        .safeAreaBar(edge: .top) {
            HStack(spacing: 10) {
                Text(String(localized: "settings.tabLibrary")).font(.headline)
                Spacer()
                Button(action: showSettings) {
                    Label(String(localized: "nav.settings"), systemImage: "gearshape")
                        .labelStyle(.iconOnly)
                        .font(.body)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("settings")
                if let close {
                    Button(action: close) {
                        Label(String(localized: "nav.closeMenu"), systemImage: "xmark")
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
            }
            .padding(.leading, 20)
            .padding(.trailing, close == nil ? 8 : 12)
            .frame(minHeight: 44)
            .padding(.vertical, 6)
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if !typeSize.isAccessibilitySize {
                LibraryAccount(connection: connection)
            }
        }
        .ignoresSafeArea(.container, edges: typeSize.isAccessibilitySize ? [] : .bottom)
        .task { await loadShelves() }
        .refreshable {
            async let discovery: Void = catalog.discover(connection)
            await loadShelves()
            await discovery
        }
    }

    private func loadShelves() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            try await connection.shelves.reload(connection.client)
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}
