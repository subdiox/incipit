import Foundation

final class EPUBMarkup: NSObject, XMLParserDelegate {
    enum Part {
        case text(EPUBChapter)
        case image(String)
    }

    var rootfile: String?
    var manifest = [String: String]()
    var spine = [String]()
    var rightBound: Bool?
    var title = ""
    var stylesheets = [String]()
    var style = ""
    var parts = [Part]()
    private var selectors: Set<String> = ["html", "body", ":root", "*"]
    private var inline = ""
    private var tags = [String]()
    private var chapter = EPUBChapter()
    private var rubyStart = 0
    private var reading = ""
    private var inBody = false
    private let blocks: Set<String> = ["p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "li", "section", "blockquote"]

    private func tag(_ name: String) -> String { name.split(separator: ":").last?.lowercased() ?? name }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes a: [String: String]) {
        let name = tag(elementName)
        tags.append(name)
        guard tags.count < 128 else { parser.abortParsing(); return }
        switch name {
        case "rootfile": if rootfile == nil { rootfile = a["full-path"] }
        case "item": if let id = a["id"] { manifest[id] = a["href"] }
        case "spine":
            if let direction = a["page-progression-direction"], direction != "default" { rightBound = direction == "rtl" }
        case "itemref": if let id = a["idref"], a["linear"] != "no" { spine.append(id) }
        case "link": if let href = a["href"], a["rel"] == "stylesheet" { stylesheets.append(href) }
        case "body": inBody = true
        case "img", "image", "object":
            if let src = a["src"] ?? a["xlink:href"] ?? a["href"] ?? a["data"] {
                flush()
                parts.append(.image(src))
            }
        case "ruby": rubyStart = chapter.text.utf16.count
        case "rt": reading = ""
        case "br": chapter.text += "\n"
        default: break
        }
        if ["html", "body", "div", "section", "p"].contains(name) {
            if let id = a["id"] { selectors.insert("#" + id) }
            for entry in (a["class"] ?? "").split(whereSeparator: \.isWhitespace) {
                selectors.insert("." + entry)
                selectors.insert(name + "." + entry)
            }
            if let s = a["style"] { inline += ";" + s }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if tags.last == "style" { style += string; return }
        if tags.last == "title", !inBody { title += string; return }
        guard inBody, !tags.contains("script"), !tags.contains("rp") else { return }
        if tags.contains("rt") { reading += string; return }
        if string.allSatisfy({ $0.isWhitespace }), string.contains("\n") || chapter.text.isEmpty { return }
        chapter.text += string.replacing("\n", with: "").replacing("\t", with: "")
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let value = String(data: CDATABlock, encoding: .utf8) { self.parser(parser, foundCharacters: value) }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = tag(elementName)
        if name == "rt" {
            let length = chapter.text.utf16.count - rubyStart
            if length > 0, !reading.isEmpty {
                chapter.ruby.append(.init(start: rubyStart, length: length, reading: reading))
                rubyStart += length
            }
        }
        if blocks.contains(name), !chapter.text.isEmpty, !chapter.text.hasSuffix("\n") { chapter.text += "\n" }
        if name == "body" { flush(); inBody = false }
        _ = tags.popLast()
    }

    private func flush() {
        while chapter.text.last?.isWhitespace == true { chapter.text.removeLast() }
        if !chapter.text.isEmpty { parts.append(.text(chapter)) }
        chapter = EPUBChapter()
    }

    func isVertical(_ css: String) -> Bool {
        var declarations = ""
        let stripped = css.replacingOccurrences(of: #"(?s)/\*.*?\*/"#, with: "", options: .regularExpression)
        for rule in stripped.split(separator: "}") {
            let pair = rule.split(separator: "{")
            guard pair.count >= 2 else { continue }
            let names = pair[pair.count - 2].split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            if !selectors.isDisjoint(with: names) { declarations += ";" + pair[pair.count - 1] }
        }
        for rule in (declarations + inline).lowercased().split(separator: ";").reversed() {
            let field = rule.filter { !$0.isWhitespace }
            if field.contains("writing-mode:") { return field.contains("vertical-rl") || field.contains("tb-rl") }
        }
        return false
    }
}
