import Foundation

actor RemoteLibrary {
    nonisolated let server: RemoteServer
    let session: URLSession
    private var kavitaSession: KavitaSession?

    private struct KavitaSession: Decodable {
        let token: String
        let apiKey: String
    }

    init(_ server: RemoteServer) {
        self.server = server
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 30
        session = URLSession(configuration: configuration, delegate: IncipitClient.RedirectPolicy(), delegateQueue: nil)
    }

    deinit { session.invalidateAndCancel() }

    private func signIn() async throws {
        let body = try JSONEncoder().encode(["username": server.user, "password": server.password])
        let data = try await send("api/Account/login", body: body, needsLogin: false)
        kavitaSession = try JSONDecoder().decode(KavitaSession.self, from: data)
    }

    func request(_ path: String) -> URLRequest {
        var request = URLRequest(url: server.url.appending(path: path))
        if let kavitaSession {
            request.setValue("Bearer " + kavitaSession.token, forHTTPHeaderField: "Authorization")
        } else if !server.user.isEmpty && server.kind != .kavita {
            let credentials = Data("\(server.user):\(server.password)".utf8).base64EncodedString()
            request.setValue("Basic " + credentials, forHTTPHeaderField: "Authorization")
        }
        return request
    }

    func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw IncipitError.invalidResponse }
        if http.statusCode == 401 { throw IncipitError.login }
        guard (200..<300).contains(http.statusCode) else { throw IncipitError.server(http.statusCode) }
    }

    private func send(_ path: String, _ query: [String: String] = [:], body: Data? = nil,
                      needsLogin: Bool = true, apiKey: Bool = false) async throws -> Data {
        if needsLogin, server.kind == .kavita, kavitaSession == nil { try await signIn() }
        var request = request(path)
        var fields = query
        if apiKey { fields["apiKey"] = kavitaSession?.apiKey }
        if !fields.isEmpty { request.url?.append(queryItems: fields.map { URLQueryItem(name: $0.key, value: $0.value) }) }
        if let body {
            request.httpMethod = server.kind == .komga ? "PATCH" : "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        let (data, response) = try await session.data(for: request)
        if (response as? HTTPURLResponse)?.statusCode == 401, needsLogin, server.kind == .kavita {
            try await signIn()
            return try await send(path, query, body: body, needsLogin: false, apiKey: apiKey)
        }
        try validate(response)
        return data
    }

    func entries(in parent: RemoteEntry? = nil) async throws -> [RemoteEntry] {
        switch server.kind {
        case .smb, .webDAV: return try await sharedFiles(in: parent)
        case .komga: return try await komgaBooks()
        case .kavita:
            if let parent, case let .series(id, library) = parent.target {
                return try await chapters(series: id, library: library, name: parent.title)
            }
            return try await series()
        }
    }

    private struct KomgaBook: Decodable {
        struct Media: Decodable { let pagesCount: Int }
        struct Metadata: Decodable { let title: String? }
        struct Progress: Decodable { let page: Int }
        let id: String
        let name: String
        let media: Media
        let metadata: Metadata?
        let readProgress: Progress?
    }

    private func komgaBooks() async throws -> [RemoteEntry] {
        struct Listing: Decodable { let content: [KomgaBook]; let last: Bool }
        var page = 0
        var result = [RemoteEntry]()
        repeat {
            try Task.checkCancellation()
            let data = try await send("api/v1/books", ["page": String(page), "size": "100", "deleted": "false"])
            let list = try JSONDecoder().decode(Listing.self, from: data)
            for book in list.content where book.media.pagesCount > 0 {
                result.append(RemoteEntry(title: book.metadata?.title ?? book.name,
                                          target: .komga(id: book.id, pages: book.media.pagesCount)))
            }
            if list.last || list.content.isEmpty { break }
            page += 1
        } while true
        return result
    }

    private func series() async throws -> [RemoteEntry] {
        struct Series: Decodable { let id: Int; let name: String; let libraryId: Int }
        var result = [RemoteEntry]()
        var page = 1
        repeat {
            try Task.checkCancellation()
            let data = try await send("api/Series/all-v2", ["pageNumber": String(page), "pageSize": "100"], body: Data("{}".utf8))
            let list = try JSONDecoder().decode([Series].self, from: data)
            result += list.map { RemoteEntry(title: $0.name, target: .series(id: $0.id, library: $0.libraryId)) }
            if list.count < 100 { break }
            page += 1
        } while true
        return result
    }

    private func chapters(series: Int, library: Int, name: String) async throws -> [RemoteEntry] {
        struct Volume: Decodable {
            struct Chapter: Decodable {
                struct File: Decodable { let filePath: String? }
                let id: Int
                let pages: Int
                let files: [File]?
                let titleName: String?
                let range: String
            }
            let id: Int
            let name: String
            let chapters: [Chapter]
        }
        let data = try await send("api/Series/volumes", ["seriesId": String(series)])
        let volumes = try JSONDecoder().decode([Volume].self, from: data)
        var result = [RemoteEntry]()
        for volume in volumes {
            for chapter in volume.chapters where chapter.pages > 0 {
                let fallback = [name, volume.name, chapter.range].filter { $0 != "-100000" }.joined(separator: " ")
                let file = chapter.files?.first?.filePath.map { URL(filePath: $0).deletingPathExtension().lastPathComponent }
                let title = [chapter.titleName, file].compactMap { $0 }.first { !$0.isEmpty } ?? fallback
                result.append(RemoteEntry(title: title, target: .kavita(id: chapter.id, pages: chapter.pages,
                                                                       volume: volume.id, series: series, library: library)))
            }
        }
        return result
    }

    func image(for target: RemoteEntry.Target, page: Int? = nil, preview: Bool = false) async throws -> Data {
        switch target {
        case .komga(let id, _):
            let resource = page.map { "pages/\($0 + 1)" + (preview ? "/thumbnail" : "") } ?? "thumbnail"
            return try await send("api/v1/books/\(id)/\(resource)")
        case .series(let id, _):
            return try await send("api/Image/series-cover", ["seriesId": String(id)])
        case .kavita(let id, _, _, _, _):
            if let page {
                if preview {
                    return try await send("api/Reader/thumbnail", ["chapterId": String(id), "pageNum": String(page)], apiKey: true)
                }
                return try await send("api/Reader/image", ["chapterId": String(id), "page": String(page),
                                                            "extractPdf": "true"], apiKey: true)
            }
            return try await send("api/Image/chapter-cover", ["chapterId": String(id)])
        default: throw IncipitError.noPages
        }
    }

    func progress(for target: RemoteEntry.Target) async throws -> IncipitClient.Position {
        switch target {
        case .komga(let id, let count):
            let data = try await send("api/v1/books/\(id)")
            let book = try JSONDecoder().decode(KomgaBook.self, from: data)
            return .init(page: min(max(0, (book.readProgress?.page ?? 1) - 1), count - 1), totalPages: count)
        case .kavita(let id, let count, _, _, _):
            struct Progress: Decodable { let pageNum: Int }
            let data = try await send("api/Reader/get-progress", ["chapterId": String(id)])
            let saved = try JSONDecoder().decode(Progress.self, from: data)
            return .init(page: min(max(0, saved.pageNum), count - 1), totalPages: count)
        default: throw IncipitError.noPages
        }
    }

    func save(_ position: IncipitClient.Position, for target: RemoteEntry.Target) async throws {
        switch target {
        case .komga(let id, _):
            let body = try JSONEncoder().encode(["page": position.page + 1])
            _ = try await send("api/v1/books/\(id)/read-progress", body: body)
        case .kavita(let id, let count, let volume, let series, let library):
            let body = try JSONEncoder().encode(["chapterId": id, "volumeId": volume, "seriesId": series,
                                                "libraryId": library, "pageNum": position.finished ? count : position.page])
            _ = try await send("api/Reader/progress", body: body)
        default: throw IncipitError.noPages
        }
    }
}
