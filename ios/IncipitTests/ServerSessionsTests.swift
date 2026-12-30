import Foundation
import Testing
@testable import Incipit

struct ServerSessionsTests {
    @Test func originalSingleLoginRemainsActive() throws {
        let data = Data(#"{"origin":"https://Library.example.com:443/comics/","value":"fixture","expires":3000000000}"#.utf8)
        let sessions = try ServerSessions.decode(data)
        let key = try #require(sessions.keys.first)
        #expect(sessions.active == key.origin)
        #expect(key.origin.absoluteString == "https://library.example.com/comics")
        #expect(key.username == nil)
        #expect(key.isValid)
    }

    @Test func lastServerRestoresAndLogoutLeavesOtherServersSignedIn() throws {
        let one = try IncipitClient.serverURL("https://reading.example.com/a")
        let two = try IncipitClient.serverURL("https://reading.example.com/b")
        let first = SessionKey(origin: one, value: "fixture-a", expires: .distantFuture, username: "sora")
        let second = SessionKey(origin: two, value: "fixture-b", expires: .distantFuture, username: "nagi")
        var sessions = ServerSessions()
        sessions.activate(first)
        sessions.activate(second)
        sessions.activate(first)
        var restored = try ServerSessions.decode(JSONEncoder().encode(sessions))
        #expect(restored.active == one)
        #expect(restored.keys.map(\.origin) == [one, two])
        restored.remove(one)
        #expect(restored.active == nil)
        #expect(restored.keys.map(\.origin) == [two])
        #expect(restored.keys.first?.value == second.value)
    }

    @Test func distinctEndpointsAndExpiredCredentials() throws {
        let one = try IncipitClient.serverURL("https://example.org:8443/reader/")
        let two = try IncipitClient.serverURL("https://example.org/reader")
        #expect(one != two)
        var saved = ServerSessions()
        saved.activate(SessionKey(origin: one, value: "fixture", expires: .distantFuture))
        saved.updateTitle("本の森", for: one)
        saved.updateTitle("未登録", for: two)
        let restored = try ServerSessions.decode(JSONEncoder().encode(saved))
        #expect(restored.keys.map(\.siteTitle) == ["本の森"])
        #expect(restored.active == one)
        #expect(try IncipitClient.serverURL("https://EXAMPLE.org/reader/") == two)
        #expect(try IncipitClient.serverURL("http://example.org/reader") != two)
        #expect(!SessionKey(origin: one, value: "fixture", expires: .distantPast).isValid)
    }
}
