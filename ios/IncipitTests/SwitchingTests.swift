import Foundation
import Testing
@testable import Incipit

struct SwitchingTests {
    @Test func switchBetweenDeviceAndServersWithoutEndingSessions() throws {
        let origin = try IncipitClient.serverURL("https://books.example")
        let key = SessionKey(origin: origin, value: "fixture", expires: .distantFuture, username: "reader")
        let komga = try RemoteServer(kind: .komga, address: "https://komga.example", user: "reader", password: "fixture")
        let kavita = try RemoteServer(kind: .kavita, address: "https://kavita.example", user: "reader", password: "fixture")
        var sessions = ServerSessions()
        sessions.activate(key)
        sessions.connect(komga)
        sessions.connect(kavita)
        sessions.select(komga)
        let restored = try ServerSessions.decode(JSONEncoder().encode(sessions))
        #expect(restored.selectedSource == komga.id)
        #expect(restored.active == nil)
        #expect(restored.keys.first?.isValid == true)
        sessions.activate(key)
        #expect(sessions.selectedSource == nil)
        sessions.select(nil)
        #expect(sessions.active == nil && sessions.selectedSource == nil)
        #expect(sessions.sources?.count == 2)
        #expect(sessions.keys.count == 1)
    }

    @Test func requireShareAndSeparateCredentials() throws {
        for invalid in ["smb://nas.local", "smb://user:pass@nas.local/Books", "smb://nas.local/../Books"] {
            #expect(throws: IncipitError.self) {
                try RemoteServer(kind: .smb, address: invalid, user: "", password: "")
            }
        }
    }
}
