import Foundation

/// Resolve references only against the files read from this container. Nothing
/// in an EPUB can cause a network request or open a file outside its archive.
struct EPUB {
    let archive: BookArchive

    private func parse(_ path: String) throws -> EPUBMarkup {
        guard let data = archive.documents[path] else { throw ImportError.unsupported }
        let parser = XMLParser(data: data)
        let markup = EPUBMarkup()
        parser.delegate = markup
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        guard parser.parse() else { throw ImportError.unsupported }
        return markup
    }

    static func resolve(_ reference: String, from path: String) -> String {
        let raw = String(reference.prefix { $0 != "#" && $0 != "?" })
        let decoded = raw.removingPercentEncoding ?? raw
        let directory = (path as NSString).deletingLastPathComponent
        let base = URL(fileURLWithPath: "/" + directory, isDirectory: true)
        return String(URL(fileURLWithPath: decoded, relativeTo: base).standardizedFileURL.path.dropFirst())
    }

    func read(into item: inout DeviceBook) throws {
        let container = try parse("META-INF/container.xml")
        guard let opf = container.rootfile else { throw ImportError.unsupported }
        let package = try parse(opf)
        if !package.title.isEmpty { item.title = package.title }
        item.rightBound = package.rightBound
        for id in package.spine {
            try Task.checkCancellation()
            guard let href = package.manifest[id] else { throw ImportError.unsupported }
            let path = Self.resolve(href, from: opf)
            if let image = archive.images[path] {
                item.pages.append(.image(image))
                continue
            }
            let content = try parse(path)
            let css = content.stylesheets.compactMap { reference -> String? in
                guard let file = archive.documents[Self.resolve(reference, from: path)] else { return nil }
                return String(data: file, encoding: .utf8)
            }.joined(separator: "\n") + "\n" + content.style
            let vertical = content.isVertical(css)
            if item.rightBound == nil { item.rightBound = vertical }
            for part in content.parts {
                switch part {
                case .image(let reference):
                    let target = Self.resolve(reference, from: path)
                    if let image = archive.images[target] {
                        item.pages.append(.image(image))
                    } else if target.lowercased().hasSuffix(".svg") {
                        let svg = try parse(target)
                        for case .image(let href) in svg.parts {
                            if let image = archive.images[Self.resolve(href, from: target)] { item.pages.append(.image(image)) }
                        }
                    }
                case .text(var chapter):
                    chapter.vertical = vertical
                    let file = "chapter-\(item.pages.count)"
                    let starts = try TypesetChapter(chapter).offsets()
                    try JSONEncoder().encode(chapter).write(to: archive.folder.appending(path: file))
                    item.pages.append(contentsOf: starts.map { .text(file, $0) })
                }
            }
        }
    }
}
