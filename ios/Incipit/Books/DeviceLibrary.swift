import SwiftUI

struct DeviceLibrary: View {
    @Environment(Account.self) private var account
    @State private var books = [DeviceBook]()
    @State private var search = ""
    @State private var favorites = false
    @State private var selecting = false
    @State private var importing = false
    @State private var reading: DeviceBook?
    @State private var deleting: DeviceBook?
    @State private var error: String?
    @State private var showingLicenses = false
    @ScaledMetric private var minimumWidth: CGFloat = 132

    private var filtered: [DeviceBook] {
        books.filter { (!favorites || $0.favorite) && (search.isEmpty || $0.title.localizedStandardContains(search)) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if books.isEmpty {
                    welcome
                } else {
                    grid
                        .searchable(text: $search, prompt: String(localized: "library.search"))
                        .navigationTitle(favorites ? String(localized: "shelves.favorites") : String(localized: "device.title"))
                }
            }
            .background(Theme.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .navigationDestination(isPresented: $showingLicenses) { LicenseView() }
        }
        .tint(Theme.link)
        .fileImporter(isPresented: $selecting, allowedContentTypes: BookStore.types, allowsMultipleSelection: true) { result in
            do { account.incoming.append(contentsOf: try result.get()) }
            catch { self.error = error.localizedDescription }
        }
        .task { await reload() }
        .onChange(of: account.incoming, initial: true) { _, files in
            if !files.isEmpty && !importing { Task { await importBooks() } }
        }
        .fullScreenCover(item: $reading, onDismiss: { Task { await reload() } }) { item in
            ReaderView(deviceBook: item)
        }
        .confirmationDialog(String(localized: "device.delete"), isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible, presenting: deleting) { item in
            Button(String(localized: "common.delete"), role: .destructive) {
                Task {
                    do { try await BookStore.shared.delete(item); await reload() }
                    catch { self.error = error.localizedDescription }
                }
            }
        } message: { item in Text(item.title) }
        .alert(String(localized: "library.loadError"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } }
        )) { Button(String(localized: "common.close"), role: .cancel) {} } message: { Text(error ?? "") }
        .disabled(importing || account.busy)
        .overlay {
            if importing || account.busy {
                ProgressView(String(localized: "common.loading"))
                    .padding(28)
                    .background(.regularMaterial, in: .rect(cornerRadius: 22))
            }
        }
    }

    private var welcome: some View {
        ScrollView {
            VStack(spacing: 20) {
                BrandMark()
                Text(verbatim: "Incipit").font(.largeTitle.bold()).foregroundStyle(Theme.text)
                Text(String(localized: "device.welcome"))
                    .font(.body).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                VStack(spacing: 12) {
                    importButton
                        .buttonStyle(.glassProminent)
                        .tint(Theme.action)
                    Menu { AddServerOptions() } label: {
                        Label(String(localized: "device.connect"), systemImage: "server.rack").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .accessibilityIdentifier("connectServer")
                }
                .controlSize(.large)
                .padding(.top, 8)
                Text(verbatim: "CBZ · ZIP · CBR · RAR · PDF · EPUB")
                    .font(.caption).foregroundStyle(.secondary)
                if let message = account.message { Text(message).font(.footnote).foregroundStyle(.red) }
                PrivacyPolicyLink().font(.footnote).padding(.top, 12)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 34)
            .frame(maxWidth: 400)
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical) { length, _ in max(length, 490) }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(RadialGradient(colors: [Theme.purple.opacity(0.14), .clear], center: .top, startRadius: 0, endRadius: 480)
            .ignoresSafeArea())
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: min(220, minimumWidth)), spacing: 18, alignment: .top)],
                      spacing: 24) {
                ForEach(filtered) { item in
                    Button { reading = item } label: { DeviceCard(item: item) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                Task {
                                    do { try await BookStore.shared.update(item.id, favorite: !item.favorite); await reload() }
                                    catch { self.error = error.localizedDescription }
                                }
                            } label: {
                                Label(item.favorite ? String(localized: "addToShelf.unfavorite") : String(localized: "addToShelf.favorite"),
                                      systemImage: item.favorite ? "heart.slash" : "heart")
                            }
                            Button(role: .destructive) { deleting = item } label: {
                                Label(String(localized: "common.delete"), systemImage: "trash")
                            }
                        }
                }
            }.padding(20)
        }
        .overlay {
            if filtered.isEmpty {
                if search.isEmpty { ContentUnavailableView(String(localized: "shelves.favorites"), systemImage: "heart") }
                else { ContentUnavailableView.search(text: search) }
            }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if !books.isEmpty || !account.servers.isEmpty || !account.sources.isEmpty {
            ToolbarItem(placement: .principal) {
                LibrarySwitcher(title: favorites ? String(localized: "shelves.favorites") : String(localized: "device.title"))
            }
        }
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                if !books.isEmpty {
                    Button { favorites.toggle() } label: {
                        Label(favorites ? String(localized: "device.title") : String(localized: "shelves.favorites"),
                              systemImage: favorites ? "books.vertical" : "heart")
                    }
                }
                Section {
                    PrivacyPolicyLink()
                    Button { showingLicenses = true } label: {
                        Label(String(localized: "device.licenses"), systemImage: "doc.text")
                    }
                }
            } label: {
                Label(String(localized: "nav.menu"), systemImage: books.isEmpty ? "info.circle" : "sidebar.left")
            }
        }
        if !books.isEmpty {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    importButton
                    Menu { AddServerOptions() } label: { Label(String(localized: "device.connect"), systemImage: "server.rack") }
                } label: { Label(String(localized: "device.import"), systemImage: "plus") }
            }
        }
    }

    private var importButton: some View {
        Button { selecting = true } label: {
            Label(String(localized: "device.import"), systemImage: "folder").frame(maxWidth: .infinity)
        }.accessibilityIdentifier("importBooks")
    }

    private func reload() async {
        do { books = try await BookStore.shared.list() }
        catch { self.error = error.localizedDescription }
        if books.isEmpty { favorites = false }
    }

    private func importBooks() async {
        guard !importing else { return }
        importing = true
        defer { importing = false }
        var added = [DeviceBook]()
        var failures = [String]()
        while let file = account.incoming.first {
            do { added.append(try await BookStore.shared.add(file)) }
            catch { failures.append(file.lastPathComponent + "\n" + error.localizedDescription) }
            account.incoming.removeFirst()
        }
        favorites = false
        search = ""
        await reload()
        if !failures.isEmpty { error = failures.joined(separator: "\n\n") }
        else if added.count == 1 { reading = added.first }
    }
}

private struct DeviceCard: View {
    let item: DeviceBook

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            BookCover(book: item.book, images: Images(client: DeviceSource(item)),
                      progress: item.page > 0 ? .init(bookId: 0, page: item.page, totalPages: item.pages.count) : nil)
            Text(item.title).font(.subheadline.weight(.medium)).lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
            HStack {
                Text(verbatim: "\(item.format) · \(item.page + 1)/\(item.pages.count)")
                if item.favorite { Image(systemName: "heart.fill").foregroundStyle(Theme.link) }
            }
            .font(.caption).foregroundStyle(.secondary)
        }.accessibilityElement(children: .combine)
    }
}

private struct LicenseView: View {
    var body: some View {
        ScrollView {
            if let url = Bundle.main.url(forResource: "Licenses", withExtension: "txt"),
               let text = try? String(contentsOf: url, encoding: .utf8) {
                Text(verbatim: text).font(.footnote).textSelection(.enabled).padding()
            }
        }.navigationTitle(String(localized: "device.licenses")).navigationBarTitleDisplayMode(.inline)
    }
}
