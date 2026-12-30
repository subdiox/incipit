import Foundation

struct SessionKey: Codable {
    let origin: URL
    let value: String
    let expires: Date
    var username: String?
    var siteTitle: String?

    var isValid: Bool { !value.isEmpty && expires > .now }
}
