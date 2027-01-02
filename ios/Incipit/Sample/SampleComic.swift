import Foundation

/// The pages and source links follow the app language, independently of the server.
struct SampleComic: Sendable {
    static let current = SampleComic(language: Bundle.main.preferredLocalizations.first ?? "en")

    let language: String
    let pages: [String]

    init(language: String) {
        let edition = language == "ja" ? "ja" : "en"
        self.language = edition
        pages = ["Pepper-26-cover"] + (1...6).map { "Pepper-26-\($0)-\(edition)" }
            + ["Pepper-1-cover"] + (1...3).map { "Pepper-1-\($0)-\(edition)" }
    }

    func pageURL(at index: Int) -> URL? {
        guard pages.indices.contains(index) else { return nil }
        return Bundle.main.url(forResource: pages[index], withExtension: "jpg")
    }
}
