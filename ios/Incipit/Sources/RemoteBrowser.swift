import SwiftUI

struct RemoteBrowser: View {
    @State private var library: RemoteLibrary

    init(server: RemoteServer) {
        _library = State(initialValue: RemoteLibrary(server))
    }

    var body: some View {
        NavigationStack {
            RemoteFolder(library: library, parent: nil)
                .navigationDestination(for: RemoteEntry.self) { folder in
                    RemoteFolder(library: library, parent: folder)
                }
        }
        .tint(Theme.link)
    }
}

private struct RemoteFolder: View {
    let library: RemoteLibrary
    let parent: RemoteEntry?
    @State private var entries = [RemoteEntry]()
    @State private var loading = true
    @State private var search = ""
    @State private var error: String?
    @State private var downloading = false
    @State private var reading: RemoteEntry?
    @State private var local: DeviceBook?
    @ScaledMetric private var coverWidth: CGFloat = 52

    private var filtered: [RemoteEntry] {
        entries.filter { search.isEmpty || $0.title.localizedStandardContains(search) }
    }

    var body: some View {
        List(filtered) { entry in
            if entry.folder {
                NavigationLink(value: entry) { row(entry) }
            } else {
                Button { open(entry) } label: {
                    HStack {
                        row(entry)
                        if library.server.kind.isShare {
                            Spacer()
                            Image(systemName: "square.and.arrow.down").foregroundStyle(Theme.link)
                        }
                    }
                    .contentShape(.rect)
                }.buttonStyle(.plain)
            }
        }
        .disabled(downloading)
        .listStyle(.plain)
        .overlay {
            if loading || downloading {
                ProgressView(String(localized: "common.loading")).padding(24)
                    .background(.regularMaterial, in: .rect(cornerRadius: 20))
            } else if let error {
                ContentUnavailableView {
                    Label(String(localized: "library.loadError"), systemImage: "exclamationmark.triangle")
                } description: { Text(error) } actions: {
                    Button(String(localized: "common.retry")) { Task { await load() } }
                }
            } else if filtered.isEmpty {
                if search.isEmpty { ContentUnavailableView(String(localized: "library.noComics"), systemImage: "books.vertical") }
                else { ContentUnavailableView.search(text: search) }
            }
        }
        .navigationTitle(parent?.title ?? library.server.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                LibrarySwitcher(title: parent?.title ?? library.server.name)
            }
        }
        .searchable(text: $search)
        .task { await load() }
        .refreshable { await load() }
        .fullScreenCover(item: $reading) { entry in
            ReaderView(book: entry.book, client: RemoteReader(library: library, entry: entry))
        }
        .fullScreenCover(item: $local) { item in ReaderView(deviceBook: item) }
    }

    private func row(_ entry: RemoteEntry) -> some View {
        HStack(spacing: 14) {
            if library.server.kind.isShare {
                Image(systemName: entry.folder ? "folder.fill" : "doc").foregroundStyle(Theme.link)
            } else {
                BookCover(book: entry.book, images: Images(client: RemoteReader(library: library, entry: entry)))
                    .frame(width: min(90, coverWidth))
            }
            Text(entry.title).font(.body).multilineTextAlignment(.leading)
        }
    }

    private func open(_ entry: RemoteEntry) {
        if !library.server.kind.isShare { reading = entry; return }
        downloading = true
        Task {
            defer { downloading = false }
            do { local = try await library.download(entry) }
            catch { self.error = error.localizedDescription }
        }
    }

    private func load() async {
        defer { loading = false }
        error = nil
        do { entries = try await library.entries(in: parent) }
        catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
