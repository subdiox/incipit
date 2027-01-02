import SwiftUI

@MainActor @Observable
final class Account {
    struct Connection {
        var user: IncipitClient.User
        var site: Site
        var showsRecommendations: Bool { site.recommendations == true && user.showRecommended != false }
        let client: IncipitClient
        let images: Images
        let shelves: ShelfDirectory
    }

    struct LoginRequest: Identifiable {
        let id = UUID()
        var address = ""
        var name = ""
    }

    private var sessions = ServerSessions()
    private(set) var connection: Connection?
    private(set) var busy = false
    private(set) var restoring = true
    var loginRequest: LoginRequest?
    var message: String?
    var switchError: String?
    var showsSwitchError: Bool {
        get { switchError != nil }
        set { if !newValue { switchError = nil } }
    }

    var address: String { UserDefaults.standard.string(forKey: "server") ?? "" }

    var servers: [ServerProfile] {
        sessions.keys.map { key in
            let title = key.siteTitle ?? "Incipit"
            let matches = sessions.keys.filter { ($0.siteTitle ?? "Incipit") == title && $0.username == key.username }
                .map(\.origin.absoluteString).sorted()
            var name = title
            if matches.count > 1, let index = matches.firstIndex(of: key.origin.absoluteString) {
                name += " (\(index + 1))"
            }
            return ServerProfile(origin: key.origin, username: key.username ?? "", needsLogin: !key.isValid, name: name)
        }
    }

    var sources: [RemoteServer] { sessions.sources ?? [] }
    var incoming: [URL] = []

    var addingSource: RemoteServer.Kind?
    var currentSource: RemoteServer? { sources.first { $0.id == sessions.selectedSource } }

    func useDevice() { select(nil) }

    func select(_ source: RemoteServer?) {
        var updated = sessions
        updated.select(source)
        apply(updated)
    }

    func remove(_ source: RemoteServer) {
        var updated = sessions
        updated.sources?.removeAll { $0.id == source.id }
        updated.select(nil)
        apply(updated)
    }

    func add(_ source: RemoteServer) throws {
        var updated = sessions
        updated.connect(source)
        try updated.save()
        sessions = updated
        connection = nil
        addingSource = nil
    }

    private func apply(_ updated: ServerSessions) {
        do {
            try updated.save()
            sessions = updated
            connection = nil
            loginRequest = nil
            addingSource = nil
            message = nil
        } catch { switchError = error.localizedDescription }
    }

    func restore() async {
        defer { restoring = false }
        do {
            sessions = try ServerSessions.read()
            if !incoming.isEmpty { useDevice(); return }
            guard let active = sessions.active,
                  let key = sessions.keys.first(where: { $0.origin == active }), key.isValid else { return }
            try await resume(key)
            if !incoming.isEmpty { useDevice() }
        } catch {
            message = error.localizedDescription
        }
    }

    func requestLogin(for server: ServerProfile? = nil) {
        guard !busy else { return }
        message = nil
        loginRequest = LoginRequest(address: server?.origin.absoluteString ?? "", name: server?.username ?? "")
    }

    func login(address: String, name: String, password: String) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        message = nil
        do {
            let client = IncipitClient(origin: try IncipitClient.serverURL(address))
            let (user, key) = try await client.login(username: name.trimmingCharacters(in: .whitespaces), password: password)
            try await connect(user, client, key: key)
        } catch {
            message = error.localizedDescription
        }
    }

    func switchServer(to server: ServerProfile) async {
        guard !busy, connection?.client.origin != server.origin,
              let key = sessions.keys.first(where: { $0.origin == server.origin }) else { return }
        guard key.isValid else {
            requestLogin(for: server)
            return
        }
        busy = true
        defer { busy = false }
        do {
            try await resume(key)
        } catch IncipitError.expired {
            loginRequest = LoginRequest(address: server.origin.absoluteString, name: server.username)
            message = IncipitError.expired.localizedDescription
        } catch {
            switchError = L10n.format("servers.switchFailed", server.name, error.localizedDescription)
        }
    }

    private func resume(_ key: SessionKey) async throws {
        // Verify the destination before replacing the visible library.
        let client = IncipitClient(origin: key.origin, key: key)
        let user = try await client.me()
        var refreshed = key
        refreshed.username = user.username
        try await connect(user, client, key: refreshed)
    }

    private func connect(_ user: IncipitClient.User, _ client: IncipitClient, key: SessionKey) async throws {
        let config = try? await client.site()
        try Task.checkCancellation()
        var updated = try ServerSessions.read()
        var saved = key
        saved.siteTitle = config?.displayName ?? key.siteTitle ?? updated.keys.first { $0.origin == client.origin }?.siteTitle
        let site = config ?? Site(title: saved.siteTitle ?? "Incipit")
        updated.activate(saved)
        try updated.save()
        sessions = updated
        UserDefaults.standard.set(client.origin.absoluteString, forKey: "server")
        connection = Connection(user: user, site: site, client: client, images: Images(client: client),
                                shelves: ShelfDirectory())
        loginRequest = nil
        message = nil
    }

    // Resolve saved names without opening sessions on any other server.
    func refreshSavedNames() async {
        let origins = sessions.keys.map(\.origin).filter { $0 != connection?.client.origin }
        await withTaskGroup(of: (URL, String?).self) { group in
            for origin in origins {
                group.addTask {
                    let site = try? await IncipitClient(origin: origin).site()
                    return (origin, site?.displayName)
                }
            }
            for await (origin, title) in group {
                guard let title, !Task.isCancelled, origin != connection?.client.origin else { continue }
                cacheTitle(title, for: origin)
            }
        }
    }

    private func cacheTitle(_ title: String, for origin: URL) {
        guard let key = sessions.keys.first(where: { $0.origin == origin }), key.siteTitle != title else { return }
        sessions.updateTitle(title, for: origin)
        // A failed cache write is retried from the server on next launch.
        try? sessions.save()
    }

    func update(_ client: IncipitClient, site: Site? = nil, user: IncipitClient.User? = nil) {
        guard connection?.client === client else { return }
        if let site, site != connection?.site {
            connection?.site = site
            cacheTitle(site.displayName, for: client.origin)
        }
        if let user, user != connection?.user { connection?.user = user }
    }

    func libraryChanged(_ client: IncipitClient) {
        guard let current = connection, current.client === client else { return }
        // A different Calibre database may reuse the same book IDs.
        connection = Connection(user: current.user, site: current.site, client: client, images: Images(client: client),
                                shelves: ShelfDirectory())
    }

    func logout(from client: IncipitClient) async {
        guard !busy, connection?.client === client else { return }
        busy = true
        defer { busy = false }
        do {
            var updated = sessions
            updated.remove(client.origin)
            try updated.save()
            sessions = updated
        } catch {
            switchError = error.localizedDescription
            return
        }
        connection = nil
        message = nil
        do { try await client.logout() }
        catch IncipitError.expired { return } // The server session has already ended.
        catch { message = String(localized: "servers.signOutPartial") }
    }
}
