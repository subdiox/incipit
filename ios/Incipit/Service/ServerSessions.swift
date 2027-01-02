import Foundation
import Security

/// Keep the active server and its alternatives in a single atomic Keychain update.
/// No passwords or cookies are written to user defaults.
struct ServerSessions: Codable {
    private(set) var keys: [SessionKey] = []
    private(set) var active: URL?

    var sources: [RemoteServer]?
    private(set) var selectedSource: UUID?

    mutating func select(_ source: RemoteServer?) {
        active = nil
        selectedSource = source?.id
    }

    mutating func connect(_ source: RemoteServer) {
        let others = (sources ?? []).filter {
            $0.kind != source.kind || $0.url != source.url || $0.user != source.user
        }
        sources = [source] + others
        select(source)
    }

    mutating func activate(_ key: SessionKey) {
        keys.removeAll { $0.origin == key.origin }
        keys.insert(key, at: 0)
        selectedSource = nil
        active = key.origin
    }

    mutating func updateTitle(_ title: String, for origin: URL) {
        guard let index = keys.firstIndex(where: { $0.origin == origin }) else { return }
        keys[index].siteTitle = title
    }

    mutating func remove(_ origin: URL) {
        keys.removeAll { $0.origin == origin }
        if active == origin { active = nil }
    }

    static func decode(_ data: Data) throws -> Self {
        let decoder = JSONDecoder()
        if let sessions = try? decoder.decode(Self.self, from: data) { return sessions }
        // The original app stored a single SessionKey at this same address.
        let old = try decoder.decode(SessionKey.self, from: data)
        let origin = try IncipitClient.serverURL(old.origin.absoluteString)
        var sessions = Self()
        sessions.activate(SessionKey(origin: origin, value: old.value, expires: old.expires, username: old.username,
                                     siteTitle: old.siteTitle))
        return sessions
    }

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.subdiox.Incipit",
         kSecAttrAccount as String: "session"]
    }

    static func read() throws -> Self {
        var request = query
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        let result = SecItemCopyMatching(request as CFDictionary, &item)
        if result == errSecItemNotFound { return Self() }
        guard result == errSecSuccess, let data = item as? Data else { throw IncipitError.keychain }
        return try decode(data)
    }

    func save() throws {
        if keys.isEmpty && (sources ?? []).isEmpty {
            let result = SecItemDelete(Self.query as CFDictionary)
            guard result == errSecSuccess || result == errSecItemNotFound else { throw IncipitError.keychain }
            return
        }
        let fields: [String: Any] = [
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: try JSONEncoder().encode(self)
        ]
        let result = SecItemUpdate(Self.query as CFDictionary, fields as CFDictionary)
        if result == errSecItemNotFound {
            let request = Self.query.merging(fields) { _, new in new }
            guard SecItemAdd(request as CFDictionary, nil) == errSecSuccess else { throw IncipitError.keychain }
        } else if result != errSecSuccess {
            throw IncipitError.keychain
        }
    }
}
