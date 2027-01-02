import SwiftUI

private extension EnvironmentValues {
    var libraryVerticalBarEdge: HorizontalEdge? {
        if #available(iOS 27.1, *) { toolbarVerticalEdge } else { nil }
    }
}

struct LibraryView: View {
    let connection: Account.Connection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.libraryVerticalBarEdge) private var verticalBarEdge
    @State private var catalog = Catalog()
    @Environment(Account.self) private var account
    @State private var settings = false
    @State private var query: Catalog.Query
    @State private var visibility: NavigationSplitViewVisibility = .all
    @State private var compactColumn: NavigationSplitViewColumn = .detail
    @State private var selection: LibrarySection = .home
    private struct ReaderRequest: Identifiable {
        let book: Book
        var restartFinished = false
        var id: Int { book.id }
    }

    @State private var current: ReaderRequest?
    @State private var showingFilters = false
    @ScaledMetric private var minimumWidth = 154
    @ScaledMetric(relativeTo: .subheadline) private var sidebarWidth = 224

    init(connection: Account.Connection) {
        self.connection = connection
        _query = State(initialValue: Catalog.Query(site: connection.site, user: connection.user))
    }

    var body: some View {
        GeometryReader { geometry in
            // Duo's status area can consume a side inset even in landscape.
            let width = geometry.size.width + geometry.safeAreaInsets.leading + geometry.safeAreaInsets.trailing
            let height = geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom
            let layout = LibraryLayout(size: CGSize(width: width, height: height))
            let columnWidth = max(204, min(sidebarWidth, width * 0.46))
            let outerBarEdge = hasDisplayDivision(geometry) ? nil : verticalBarEdge
            NavigationSplitView(columnVisibility: $visibility, preferredCompactColumn: $compactColumn) {
                LibrarySidebar(connection: connection, catalog: catalog, showSettings: { settings = true },
                               selection: selection, close: layout != .compact ? nil : {
                    compactColumn = .detail
                }) { section in
                    select(section)
                    compactColumn = .detail
                    if layout == .overlay { visibility = .detailOnly }
                }
                .toolbar(removing: .sidebarToggle)
                .toolbar(.hidden, for: .navigationBar)
                .navigationSplitViewColumnWidth(min: 204, ideal: columnWidth, max: max(320, columnWidth))
            } detail: {
                library
                    .navigationTitle(selection == .home ? connection.site.displayName : selection.title)
                    .toolbarTitleDisplayMode(.inline)
                    .navigationBarBackButtonHidden(true)
                    .toolbar(removing: .sidebarToggle)
                    .toolbar {
                        ToolbarItem(placement: .principal) {
                            LibrarySwitcher(title: selection == .home ? connection.site.displayName : selection.title)
                        }
                        LibraryHeader(outerBarEdge: outerBarEdge, showMenu: {
                            withAnimation(reduceMotion ? nil : .default) {
                                if layout != .compact {
                                    visibility = visibility == .detailOnly ? .all : .detailOnly
                                } else {
                                    compactColumn = .sidebar
                                }
                            }
                        }, showFilters: { showingFilters = true }, query: $query)
                    }
                    .modifier(LibrarySearch(text: $query.search, enabled: query.section.ranking == nil))
            }
            .navigationSplitViewStyle(.balanced)
            .environment(\.horizontalSizeClass, layout == .compact ? .compact : .regular)
            .onChange(of: layout) {
                visibility = .all
                compactColumn = .detail
            }
        }
        .modifier(BookDetailPresenter(connection: connection, read: {
            current = ReaderRequest(book: $0, restartFinished: true)
        }, browse: browse))
        .onChange(of: connection.shelves.revision) {
            Task {
                if case .shelf(let shelf) = query.section, shelf.id == connection.shelves.lastChanged {
                    await catalog.reload(connection.client, query: query.request)
                }
                await catalog.discover(connection)
            }
        }
        .task(id: query.request) { await catalog.reload(connection.client, query: query.request) }
        .task { await catalog.refreshReading(connection.client) }
        .task { await catalog.discover(connection) }
        .onChange(of: catalog.collections) {
            if case .collection(let previous) = selection {
                let updated = catalog.collections.first { $0.id == previous.id }
                if previous != updated { select(updated.map(LibrarySection.collection) ?? .home) }
            }
        }
        .onChange(of: catalog.rankings) {
            if let active = selection.ranking, !catalog.rankings.contains(active) {
                select(catalog.rankings.first.map(LibrarySection.ranking) ?? .home)
            }
        }
        .onChange(of: connection.user) { refreshPreferences() }
        .onChange(of: connection.site) { refreshPreferences() }
        .sheet(isPresented: $showingFilters) {
            LibraryFilterSheet(client: connection.client, query: query, apply: applyFilters)
                .presentationSizing(.form)
        }
        .sheet(isPresented: $settings, onDismiss: { Task { await refresh() } }) {
            SettingsView(connection: connection)
        }
        .fullScreenCover(item: $current, onDismiss: refreshReading) { request in
            ReaderView(book: request.book, client: connection.client, restartFinished: request.restartFinished)
        }
    }

    private func hasDisplayDivision(_ geometry: GeometryProxy) -> Bool {
        guard #available(iOS 27.1, *) else { return false }
        return !geometry.reservedRegions(kind: .division, options: .includeInactive).isEmpty
    }

    private var library: some View {
        let search = query.section.paginated ? "" : query.search
        let tiles = search.isEmpty ? catalog.tiles : catalog.tiles.filter { $0.matches(search) }
        let count = search.isEmpty ? catalog.total : tiles.count
        let includesSeries = query.grouped || tiles.contains { tile in
            if case .series = tile { return true }
            return false
        }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: query.filters.isEmpty ? 24 : 12) {
                if query.isLanding {
                    if !catalog.reading.isEmpty, connection.user.showHistory != false {
                        rail(String(localized: "history.continue"), books: catalog.reading.map(\.book), section: .reading)
                    }
                    if !catalog.recommended.isEmpty, connection.showsRecommendations {
                        rail(String(localized: "nav.recommended"), books: catalog.recommended.map(\.book), section: .recommended)
                    }
                }
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        if let active = query.section.ranking {
                            Menu {
                                ForEach(catalog.rankings) { ranking in
                                    Button { select(.ranking(ranking)) } label: {
                                        if ranking == active { Label(ranking.label, systemImage: "checkmark") }
                                        else { Text(ranking.label) }
                                    }
                                }
                            } label: {
                                HStack {
                                    Text(active.label).font(.title2.weight(.semibold))
                                    Image(systemName: "chevron.down").font(.footnote.bold())
                                }
                            }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("rankingPeriod")
                        } else {
                            Text(resultsTitle)
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(Theme.text)
                                .accessibilityAddTraits(.isHeader)
                        }
                        Text(catalog.loading && tiles.isEmpty
                             ? String(localized: "common.loading")
                             : L10n.count(includesSeries ? "library.itemCount" : "library.bookCount", count))
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                    if query.filters.count > 1 {
                        Button(String(localized: "library.clearAll")) { applyFilters(LibraryFilters()) }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("clearFilters")
                    }
                }
                .padding(.horizontal, 20)
                if !query.filters.isEmpty {
                    ActiveFilters(filters: query.filters, apply: applyFilters)
                        .padding(.horizontal, 20)
                }
                LazyVGrid(columns: [.init(.adaptive(minimum: minimumWidth), spacing: 16, alignment: .top)],
                          alignment: .leading, spacing: 18) {
                    ForEach(tiles) { tile in
                        switch tile {
                        case .book(let book, let rank):
                            BookCard(book: book, images: connection.images, progress: catalog.progress[book.id],
                                     open: { current = ReaderRequest(book: $0) }, filter: filter, rank: rank)
                        case .series(let card):
                            SeriesButton(card: card, images: connection.images, select: filter)
                        }
                    }
                }
                .padding(.horizontal, 20)

                if let error = catalog.error {
                    ContentUnavailableView {
                        Label(String(localized: "library.loadError"), systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(error)
                    } actions: {
                        Button(String(localized: "common.retry")) { Task { await refresh() } }
                    }
                } else if catalog.hasMore {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .task(id: catalog.tiles.last?.id) {
                            await catalog.more(connection.client, query: query)
                        }
                } else if tiles.isEmpty && !catalog.loading {
                    if !query.filters.isEmpty {
                        ContentUnavailableView(String(localized: "library.noMatchingComics"), systemImage: "line.3.horizontal.decrease",
                                               description: Text(String(localized: "library.emptyNoMatchHint")))
                    } else if !query.search.isEmpty {
                        ContentUnavailableView.search(text: query.search)
                    } else if selection == .history || selection == .reading {
                        ContentUnavailableView(selection == .history ? String(localized: "history.noHistory") : String(localized: "history.noneInProgress"),
                                               systemImage: selection.symbol)
                    } else {
                        ContentUnavailableView(String(localized: "library.noComics"), systemImage: "books.vertical",
                                               description: Text(String(localized: "library.cbzHint")))
                    }
                }
            }
            .padding(.top, query.isLanding ? 4 : 16)
            .padding(.bottom, 16)
        }
        .id(selection)
        .id(query.filters)
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background)
        .refreshable { await refresh() }
    }

    private func rail(_ title: String, books: [Book], section: LibrarySection) -> some View {
        LibraryRail(title: title, books: books, images: connection.images, progress: catalog.progress,
                    subtitle: { book in
                        guard section == .recommended else { return nil }
                        return catalog.recommended.first { $0.book.id == book.id }?.caption
                    }, showAll: { select(section) }, open: { current = ReaderRequest(book: $0) }, filter: filter)
    }

    private var resultsTitle: String {
        if !query.search.isEmpty { return String(localized: "library.searchResults") }
        if !query.filters.isEmpty { return String(localized: "library.filterResults") }
        return selection == .home ? String(localized: "nav.library") : String(localized: "library.allComics")
    }

    private func browse(_ facet: BookFacet) {
        select(.home)
        var filters = LibraryFilters()
        filters.select(facet)
        query.setFilters(filters)
    }

    private func select(_ section: LibrarySection) {
        selection = section
        query = Catalog.Query(section: section, site: connection.site, user: connection.user)
    }

    private func refreshPreferences() {
        if (selection == .recommended && !connection.showsRecommendations) ||
            (selection.ranking != nil && connection.site.rankings != true) {
            select(.home)
        } else {
            var refreshed = Catalog.Query(section: query.section, site: connection.site, user: connection.user)
            refreshed.search = query.search
            refreshed.setFilters(query.filters)
            query = refreshed
        }
    }

    private func filter(by series: Book.Series?) {
        guard let series else { return }
        // A series opened from history, a shelf or rankings returns there when cleared.
        if !query.allowsFilters {
            query = Catalog.Query(site: connection.site, user: connection.user)
        }
        var filters = LibraryFilters()
        filters.select(.series(series))
        query.search = ""
        query.setFilters(filters)
    }

    private func applyFilters(_ filters: LibraryFilters) {
        if filters.isEmpty && query.section != selection {
            select(selection)
        } else {
            query.setFilters(filters)
        }
    }

    private func refreshReading() {
        Task {
            async let discovery: Void = catalog.discover(connection)
            await catalog.refreshReading(connection.client)
            if [.reading, .history, .recommended].contains(query.section) {
                await catalog.reload(connection.client, query: query.request)
            }
            await discovery
        }
    }

    private func refresh() async {
        let client = connection.client
        async let site = try? client.site()
        async let user = try? client.me()
        async let reading: Void = catalog.refreshReading(client)
        let (config, profile) = await (site, user)
        guard !Task.isCancelled else { return }
        account.update(client, site: config, user: profile)
        if let latest = account.connection, latest.client === client {
            async let discovery: Void = catalog.discover(latest)
            if latest.site == connection.site, latest.user == connection.user {
                await catalog.reload(client, query: query.request)
            }
            await discovery
        }
        await reading
    }
}
