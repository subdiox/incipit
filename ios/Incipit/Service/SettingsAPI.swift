import Foundation

extension IncipitClient {
    func read<T: Decodable>(_ path: String, query: [String: String] = [:]) async throws -> T {
        try await decode(request(path, query: query))
    }

    func write<T: Decodable>(_ path: String, _ value: some Encodable, method: String = "PUT") async throws -> T {
        try await decode(request(path, method: method, body: JSONEncoder().encode(value)))
    }

    func submit(_ path: String, _ value: some Encodable, method: String = "PUT") async throws {
        _ = try await request(path, method: method, body: JSONEncoder().encode(value))
    }

    func delete(_ path: String) async throws {
        _ = try await request(path, method: "DELETE")
    }
}
