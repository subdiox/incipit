import Foundation
import Testing
@testable import Incipit

struct LocalizationTests {
    @Test(arguments: L10n.languages)
    func bundledLanguage(_ tag: String) throws {
        let path = try #require(Bundle.main.path(forResource: tag, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        for key in ["nav.library", "book.read", "reading.finished", "reader.layoutSpread", "account.webLanguage", "app.privacyPolicy"] {
            let value = bundle.localizedString(forKey: key, value: nil, table: nil)
            #expect(!value.isEmpty && value != key)
        }
        let title = "100% $1"
        let sample = bundle.localizedString(forKey: "login.sample", value: nil, table: nil)
        #expect(String(format: sample, title).contains(title))
        let permission = "NSLocalNetworkUsageDescription"
        #expect(bundle.localizedString(forKey: permission, value: nil, table: "InfoPlist") != permission)
    }

    @Test func webLanguageCanBeChangedAndCleared() {
        let initial = Preferences(LibraryQueryTests.reader, site: Site(title: "Incipit"))
        var changed = initial
        changed.language = "zh-Hant"
        #expect(changed.changes(from: initial).language == "zh-Hant")
        #expect(initial.changes(from: changed).language == "")
    }

    @Test func readingPreferencesRemainStable() {
        #expect(BookLayout.Mode(rawValue: "見開き") == .spread)
        #expect(BookLayout.Mode.spread.title == String(localized: "reader.layoutSpread"))
        #expect(L10n.count("library.bookCount", 2).contains("2"))
    }
}
