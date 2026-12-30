import Foundation

enum L10n {
    // Use the same BCP 47 tags as the account API. The native UI uses the
    // language selected in iOS Settings, independently of the web preference.
    static let languages = [
        "en", "ja", "zh-Hant", "zh-Hans", "ko", "fr", "es", "de", "pt-BR", "it", "id", "th", "ru"
    ]

    static func languageName(_ tag: String) -> String {
        let locale = Locale(identifier: tag)
        return locale.localizedString(forIdentifier: tag)?.capitalized(with: locale) ?? tag
    }

    /// Catalog arguments are numbered so translators can change their order.
    static func format(_ key: String.LocalizationValue, _ values: String...) -> String {
        String(format: String(localized: key), locale: .current, arguments: values)
    }

    static func count(_ key: String.LocalizationValue, _ number: Int) -> String {
        String.localizedStringWithFormat(String(localized: key), Int64(number))
    }
}
