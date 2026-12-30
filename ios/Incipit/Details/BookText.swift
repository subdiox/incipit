import Foundation

enum BookText {
    // Calibre descriptions are HTML fragments. Treat them as inert text, including
    // embedded links and images, without loading a web document or remote resources.
    static func summary(_ input: String) -> String {
        let plain = input
            .replacingOccurrences(of: #"(?is)<(script|style)\b[^>]*>.*?</\1\s*>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)<(?:br\b[^>]*|/(?:p|div|li|h[1-6]|blockquote)\s*)>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"<[/!a-zA-Z][^>]*>"#, with: "", options: .regularExpression)
        let decoded = plain.replacing(/&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);/) { match in
            let key = match.1
            switch key {
            case "nbsp": return " "
            case "quot": return "\""
            case "apos": return "'"
            case "lt": return "<"
            case "gt": return ">"
            case "amp": return "&"
            case "hellip": return "…"
            case "mdash": return "—"
            case "ndash": return "–"
            default:
                let hex = key.hasPrefix("#x")
                if key.hasPrefix("#"), let value = UInt32(key.dropFirst(hex ? 2 : 1), radix: hex ? 16 : 10),
                   let scalar = Unicode.Scalar(value) { return String(scalar) }
                return String(match.0)
            }
        }
        return decoded.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }

    static func date(_ raw: String?) -> String? {
        guard let raw, let date = try? Date(String(raw.prefix(10)), strategy: .iso8601.year().month().day()),
              raw.prefix(4) > "0101" else { return nil }
        var style = Date.FormatStyle.dateTime.year().month().day()
        style.timeZone = .gmt
        return date.formatted(style)
    }

    static func language(_ code: String) -> String {
        Locale.current.localizedString(forLanguageCode: code) ?? code
    }
}
