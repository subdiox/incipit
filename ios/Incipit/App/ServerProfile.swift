import Foundation

/// Only non-secret display information is passed to SwiftUI.
struct ServerProfile: Identifiable {
    let origin: URL
    let username: String
    let needsLogin: Bool
    let name: String

    var id: URL { origin }

    var subtitle: String { needsLogin ? String(localized: "login.signInAgain") : username }
}
