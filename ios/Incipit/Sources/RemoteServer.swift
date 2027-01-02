import Foundation

struct RemoteServer: Codable, Identifiable, Sendable {
    enum Kind: String, CaseIterable, Codable, Identifiable {
        var id: Self { self }
        case komga = "Komga", kavita = "Kavita", smb = "SMB", webDAV = "WebDAV"

        var isShare: Bool { self == .smb || self == .webDAV }
        var icon: String { isShare ? "externaldrive.connected.to.line.below" : "books.vertical" }
    }

    let id: UUID
    let kind: Kind
    let url: URL
    let user: String
    let password: String

    init(kind: Kind, address: String, user: String, password: String) throws {
        id = UUID()
        self.kind = kind
        self.user = user.trimmingCharacters(in: .whitespacesAndNewlines)
        self.password = password
        if kind == .smb {
            let raw = address.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let url = URL(string: raw.contains("://") ? raw : "smb://" + raw),
                  url.scheme?.lowercased() == "smb", let host = url.host(), !host.isEmpty,
                  url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
                  (1...65535).contains(url.port ?? 445), !url.path.split(separator: "/").isEmpty,
                  !url.pathComponents.contains("..") else { throw IncipitError.address }
            self.url = url
        } else {
            url = try IncipitClient.serverURL(address)
        }
    }

    var subtitle: String {
        let location = (url.host() ?? "") + (url.port.map { ":" + String($0) } ?? "") + url.path
        return user.isEmpty ? location : user + " · " + location
    }

    var name: String { "\(kind.rawValue) · \(url.host() ?? "")" }
}

struct RemoteEntry: Hashable, Identifiable, Sendable {
    enum Target: Hashable {
        case folder(String)
        case file(String)
        case series(id: Int, library: Int)
        case komga(id: String, pages: Int)
        case kavita(id: Int, pages: Int, volume: Int, series: Int, library: Int)
    }

    let title: String
    let target: Target
    var id: Target { target }
    var folder: Bool {
        switch target {
        case .folder, .series: true
        default: false
        }
    }
    var book: Book { Book(id: 0, title: title, authors: nil, series: nil, lastModified: nil, formats: nil) }
}

struct RemoteReader: ReaderSource {
    let library: RemoteLibrary
    let entry: RemoteEntry
    func open(_ id: Int) async throws -> IncipitClient.Position {
        try await library.progress(for: entry.target)
    }
    func save(_ position: IncipitClient.Position, book id: Int) async throws {
        try await library.save(position, for: entry.target)
    }
    func image(_ book: Book, page: Int?, preview: Bool) async throws -> Data {
        try await library.image(for: entry.target, page: page, preview: preview)
    }
}
