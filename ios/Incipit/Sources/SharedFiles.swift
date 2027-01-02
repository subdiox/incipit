import Foundation
@preconcurrency import SMBClient

extension RemoteLibrary {
    private func smbConnection() async throws -> SMBClient {
        guard let host = server.url.host(), let share = server.url.path.split(separator: "/").first else {
            throw IncipitError.address
        }
        let client = SMBClient(host: host, port: server.url.port ?? 445)
        let user = server.user.split(separator: "\\", maxSplits: 1)
        try await client.login(username: user.last.map(String.init), password: server.password,
                               domain: user.count == 2 ? String(user[0]) : nil)
        try await client.connectShare(String(share))
        return client
    }

    private func smbPath(_ path: String) -> String {
        (server.url.path.split(separator: "/").dropFirst() + path.split(separator: "/")).joined(separator: "/")
    }

    func sharedFiles(in parent: RemoteEntry?) async throws -> [RemoteEntry] {
        let path: String
        if let parent, case .folder(let folder) = parent.target { path = folder } else { path = "" }
        let children: [(String, Bool)]
        if server.kind == .smb {
            let client = try await smbConnection()
            let files = try await client.listDirectory(path: smbPath(path))
            children = files.filter { !$0.isHidden }.map { ($0.name, $0.isDirectory) }
            _ = try? await client.logoff()
        } else {
            var request = request(path.isEmpty ? "" : path + "/")
            request.url = request.url?.appendingPathComponent("", isDirectory: true)
            request.httpMethod = "PROPFIND"
            request.setValue("1", forHTTPHeaderField: "Depth")
            request.setValue("application/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data("""
            <D:propfind xmlns:D="DAV:"><D:prop><D:resourcetype/></D:prop></D:propfind>
            """.utf8)
            let (data, response) = try await session.data(for: request)
            try validate(response)
            guard let url = request.url else { throw IncipitError.address }
            children = try WebDAVListing().children(data, at: url)
        }
        let entries = children.compactMap { (name, directory) -> RemoteEntry? in
            guard !name.isEmpty, !name.hasPrefix("."), !name.contains("/"), !name.contains("\\"),
                  directory || BookStore.extensions.contains((name as NSString).pathExtension.lowercased()) else { return nil }
            let child = path.isEmpty ? name : path + "/" + name
            return RemoteEntry(title: name, target: directory ? .folder(child) : .file(child))
        }
        return entries.sorted {
            if $0.folder != $1.folder { return $0.folder }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }

    func download(_ entry: RemoteEntry, store: BookStore = .shared) async throws -> DeviceBook {
        guard case .file(let path) = entry.target else { throw ImportError.unsupported }
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(component: entry.title)
        if server.kind == .smb {
            let client = try await smbConnection()
            try await client.download(path: smbPath(path), localPath: file)
            _ = try? await client.logoff()
        } else {
            let (temp, response) = try await session.download(for: request(path))
            try validate(response)
            try FileManager.default.moveItem(at: temp, to: file)
        }
        try Task.checkCancellation()
        return try await store.add(file)
    }
}

private final class WebDAVListing: NSObject, XMLParserDelegate {
    private var href = ""
    private var reading = false
    private var directory = false
    private var responses = [(String, Bool)]()
    private var multistatus = false

    func children(_ data: Data, at url: URL) throws -> [(String, Bool)] {
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = self
        guard parser.parse(), multistatus else { throw IncipitError.invalidResponse }
        let parent = url.path.split(separator: "/")
        return responses.compactMap { href, directory in
            // Only use a single child name. Never follow a server-provided URL
            // with the user's credentials.
            guard let resource = URL(string: href.trimmingCharacters(in: .whitespacesAndNewlines), relativeTo: url),
                  resource.host() == url.host(), resource.port == url.port, resource.scheme == url.scheme else { return nil }
            let parts = resource.path(percentEncoded: false).split(separator: "/")
            guard parts.dropLast().elementsEqual(parent), let name = parts.last else { return nil }
            return (String(name), directory)
        }
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes: [String: String]) {
        switch name {
        case "multistatus": multistatus = true
        case "response": href = ""; directory = false
        case "href": reading = true
        case "collection": directory = true
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if reading { href += string }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName qName: String?) {
        if name == "href" { reading = false }
        if name == "response" { responses.append((href, directory)) }
    }
}
