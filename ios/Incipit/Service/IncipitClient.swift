import Foundation

/// An isolated cookie jar and cache per connection. A redirect must never forward
/// a password, session cookie or CSRF header to another service.
final class IncipitClient: Sendable {
    struct Progress: Decodable {
        let bookId: Int
        let page: Int
        let totalPages: Int
    }
    struct Listing: Decodable {
        struct Unit: Decodable {
            let book: Book?
            let series: SeriesCard?
        }
        let units: [Unit]?
        let books: [Book]?
        let total: Int
    }
    struct Reading: Decodable {
        let book: Book
        let page: Int
        let totalPages: Int
    }
    struct Shelf: Decodable, Hashable, Identifiable {
        let id: Int
        let name: String
        let isDefault: Bool
        let isPublic: Bool
        let ownerName: String?
        let userId: Int
    }
    struct ShelfContents: Decodable {
        let series: [SeriesCard]
        let books: [Book]
    }
    struct Position: Codable, Equatable {
        let page: Int
        let totalPages: Int

        var finished: Bool { totalPages > 0 && page >= totalPages - 1 }
        var resumePage: Int { finished ? 0 : page }
    }

    private final class RedirectPolicy: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? { nil }
    }

    let origin: URL
    private let session: URLSession

    static func serverURL(_ address: String) throws -> URL {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: raw, encodingInvalidCharacters: false),
              let host = url.host(), !host.isEmpty, ["https", "http"].contains(url.scheme?.lowercased()),
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else {
            throw IncipitError.address
        }
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { throw IncipitError.address }
        parts.scheme = url.scheme?.lowercased()
        parts.host = host.lowercased()
        if (parts.scheme == "https" && parts.port == 443) || (parts.scheme == "http" && parts.port == 80) {
            parts.port = nil
        }
        while parts.percentEncodedPath.hasSuffix("/") { parts.percentEncodedPath.removeLast() }
        guard let normalized = parts.url else { throw IncipitError.address }
        return normalized
    }

    init(origin: URL, key: SessionKey? = nil) {
        self.origin = origin
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.timeoutIntervalForRequest = 25
        config.urlCredentialStorage = nil
        if let key, key.origin == origin, let host = origin.host() {
            var properties: [HTTPCookiePropertyKey: Any] = [
                .domain: host, .path: "/", .name: "incipit_session", .value: key.value, .expires: key.expires
            ]
            if origin.scheme == "https" { properties[.secure] = "TRUE" }
            if let cookie = HTTPCookie(properties: properties) {
                config.httpCookieStorage?.setCookie(cookie)
            }
        }
        session = URLSession(configuration: config, delegate: RedirectPolicy(), delegateQueue: nil)
    }

    deinit { session.invalidateAndCancel() }

    private func cookie(_ name: String) -> HTTPCookie? {
        session.configuration.httpCookieStorage?.cookies(for: origin.appending(path: "api/"))?.first { $0.name == name }
    }

    func login(username: String, password: String) async throws -> (User, SessionKey) {
        let body = try JSONEncoder().encode(["username": username, "password": password])
        let data = try await request("auth/login", method: "POST", body: body)
        let user: User = try decode(data)
        guard let token = cookie("incipit_session"), let expires = token.expiresDate else {
            throw IncipitError.invalidResponse
        }
        let key = SessionKey(origin: origin, value: token.value, expires: expires, username: user.username)
        return (user, key)
    }

    func me() async throws -> User { try await decode(request("auth/me")) }

    func logout() async throws {
        _ = try await request("auth/logout", method: "POST")
    }

    func progress() async throws -> [Progress] {
        try await decode(request("me/progress"))
    }

    func reading(includingFinished: Bool = false, limit: Int? = 20) async throws -> [Reading] {
        var query = ["status": includingFinished ? "all" : "in-progress"]
        if let limit { query["limit"] = String(limit) }
        return try await decode(request("me/reading", query: query))
    }

    func shelves() async throws -> [Shelf] {
        try await decode(request("shelves"))
    }

    func contents(of shelf: Shelf) async throws -> ShelfContents {
        try await decode(request("shelves/\(shelf.id)/contents"))
    }

    func open(_ id: Int) async throws -> Position {
        struct Manifest: Decodable { let count: Int }
        async let manifest: Manifest = decode(request("books/\(id)/pages"))
        async let saved: Position = decode(request("books/\(id)/progress"))
        let (pages, position) = try await (manifest, saved)
        guard pages.count > 0 else { throw IncipitError.noPages }
        return Position(page: min(max(position.page, 0), pages.count - 1), totalPages: pages.count)
    }

    func recordView(_ id: Int) async throws {
        _ = try await request("books/\(id)/views", method: "POST")
    }

    func save(_ position: Position, book id: Int) async throws {
        _ = try await request("books/\(id)/progress", method: "PUT", body: JSONEncoder().encode(position))
    }

    func image(_ book: Book, page: Int?, preview: Bool = false) async throws -> Data {
        let path = page.map { "pages/\($0)" } ?? "thumbnail"
        var query = ["v": book.lastModified ?? ""]
        if page == nil { query["w"] = "420" }
        else if preview { query["w"] = "200" }
        return try await request("books/\(book.id)/\(path)", query: query)
    }

    func decode<T: Decodable>(_ data: Data) throws -> T {
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw IncipitError.invalidResponse }
    }

    func request(_ path: String, method: String = "GET", query: [String: String] = [:],
                 items: [URLQueryItem] = [], body: Data? = nil) async throws -> Data {
        var url = origin.appending(path: "api").appending(path: path)
        if !query.isEmpty || !items.isEmpty {
            url.append(queryItems: items + query.map { URLQueryItem(name: $0.key, value: $0.value) })
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if method != "GET", let csrf = cookie("incipit_csrf") {
            request.setValue(csrf.value, forHTTPHeaderField: "X-CSRF-Token")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw IncipitError.invalidResponse }
        switch http.statusCode {
        case 200..<300: return data
        case 401: throw path == "auth/login" ? IncipitError.login : IncipitError.expired
        default: throw IncipitError.server(http.statusCode)
        }
    }
}
