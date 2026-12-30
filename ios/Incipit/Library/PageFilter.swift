import Foundation

struct PageFilter: Hashable {
    var lower = ""
    var upper = ""

    var minimum: Int? { Self.pages(lower) }
    var maximum: Int? { Self.pages(upper) }
    var isEmpty: Bool { lower.isEmpty && upper.isEmpty }

    var error: String? {
        if (!lower.isEmpty && minimum == nil) || (!upper.isEmpty && maximum == nil) {
            return String(localized: "library.invalidPages")
        }
        if let minimum, let maximum, minimum > maximum {
            return String(localized: "library.invalidPageRange")
        }
        return nil
    }

    var title: String {
        switch (minimum, maximum) {
        case let (min?, max?) where min == max: L10n.count("library.exactPages", min)
        case let (min?, max?): L10n.format("library.pageRange", min.formatted(), max.formatted())
        case let (min?, nil): L10n.format("library.atLeastPages", min.formatted())
        case let (nil, max?): L10n.format("library.atMostPages", max.formatted())
        default: String(localized: "library.pagesUnset")
        }
    }

    private static func pages(_ text: String) -> Int? {
        let digits = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: .widthInsensitive, locale: nil)
        guard digits.allSatisfy(\.isNumber), let value = Int(digits), value > 0 else { return nil }
        return value
    }
}
