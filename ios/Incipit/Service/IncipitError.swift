import Foundation

enum IncipitError: LocalizedError {
    case address, login, expired, invalidResponse, noPages, invalidImage, keychain
    case server(Int)

    var errorDescription: String {
        switch self {
        case .address: String(localized: "error.address")
        case .login: String(localized: "error.login")
        case .expired: String(localized: "error.expired")
        case .invalidResponse: String(localized: "error.invalidResponse")
        case .noPages: String(localized: "error.noPages")
        case .invalidImage: String(localized: "error.invalidImage")
        case .keychain: String(localized: "error.keychain")
        case .server(400): String(localized: "error.invalidInput")
        case .server(403): String(localized: "error.forbidden")
        case .server(409): String(localized: "error.conflict")
        case .server(429): String(localized: "error.rateLimited")
        case .server(let code): L10n.format("error.connection", String(code))
        }
    }
}
