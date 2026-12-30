import Foundation

struct BookLayout: Hashable {
    enum Mode: String, CaseIterable {
        // These are persisted in reader.mode. Only title is presented to the user.
        case automatic = "自動", single = "単ページ", spread = "見開き"

        var title: String {
            switch self {
            case .automatic: String(localized: "reader.layoutAuto")
            case .single: String(localized: "reader.layoutSingle")
            case .spread: String(localized: "reader.layoutSpread")
            }
        }
    }

    let count: Int
    var spread: Bool
    let rightBound: Bool
    let coverAlone: Bool
    var fillThreeByFour = true
    var overview = false

    /// A temporary two-page view never changes the user's preferred reading mode.
    var asOverview: Self {
        var result = self
        result.spread = true
        result.overview = true
        result.fillThreeByFour = false
        return result
    }

    func artworkSize(_ image: CGSize, in page: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0, page.width > 0, page.height > 0 else { return .zero }
        // A decoded scan can be off by one pixel after resizing.
        let threeByFour = abs(image.width - image.height * 0.75) <= 1
        let horizontal = page.width / image.width
        let vertical = page.height / image.height
        // A portrait spread needs room for two whole pages side by side.
        let fill = fillThreeByFour && threeByFour && (!spread || page.width * 2 > page.height)
        let scale = fill ? max(horizontal, vertical) : min(horizontal, vertical)
        return CGSize(width: image.width * scale, height: image.height * scale)
    }

    func artworkOrigin(_ size: CGSize, in page: CGSize, slot: Int) -> CGPoint {
        let dx = page.width - size.width
        // Preserve the two adjoining edges of a spread, even when the outside edges overflow.
        let x = spread ? (slots(at: slot).first == slot ? dx : 0) : dx / 2
        return CGPoint(x: x, y: (page.height - size.height) / 2)
    }

    /// Only the paper belongs inside UIKit's curl. Keep the spine centered even
    /// for an unpaired cover or adjacent scans of slightly different sizes.
    func paperFrame(in bounds: CGRect, images: [CGSize]) -> CGRect {
        let columns: CGFloat = spread ? 2 : 1
        let page = CGSize(width: bounds.width / columns, height: bounds.height)
        var size = CGSize.zero
        for image in images {
            let artwork = artworkSize(image, in: page)
            size.width = max(size.width, min(artwork.width, page.width) * columns)
            size.height = max(size.height, min(artwork.height, page.height))
        }
        guard size.width > 0, size.height > 0 else { return bounds }
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    /// A division is a physical seam. In a rotated window it may run horizontally.
    static func usesSpread(_ mode: Mode, size: CGSize, division: CGRect?) -> Bool {
        switch mode {
        case .single: false
        case .spread: true
        case .automatic:
            if let division { division.height > division.width }
            else { size.width > size.height }
        }
    }

    var groupCount: Int { count > 0 ? groupIndex(for: count - 1) + 1 : 0 }

    func groupIndex(for page: Int) -> Int {
        spread ? (page + (coverAlone ? 1 : 0)) / 2 : page
    }

    private func firstSlot(in group: Int) -> Int {
        spread ? group * 2 - (coverAlone ? 1 : 0) : group
    }

    func firstPage(in group: Int) -> Int {
        max(0, firstSlot(in: group))
    }

    // A slot is a face of paper in reading order. -1 and count are blank
    // endpapers, so even the cover can turn on a real, centered spine.
    func slots(at page: Int) -> [Int] {
        guard count > 0 else { return [] }
        let index = min(max(0, page), count - 1)
        guard spread else { return [index] }
        let start = firstSlot(in: groupIndex(for: index))
        return rightBound ? [start + 1, start] : [start, start + 1]
    }

    /// Physical left-to-right order for thumbnails, without blank endpapers.
    func previewPages(at page: Int) -> [Int] {
        slots(at: page).filter { (0..<count).contains($0) }
    }

    func visible(at page: Int) -> [Int] {
        previewPages(at: page).sorted()
    }

    struct PrefetchGroup: Equatable {
        let pages: [Int]
        let adjacent: Bool
    }

    /// Follow reading order even when the spine or the unpaired cover changes sides.
    func prefetchGroups(at page: Int, forward: Bool) -> [PrefetchGroup] {
        guard (0..<count).contains(page) else { return [] }
        let current = groupIndex(for: page)
        let step = forward ? 1 : -1
        var groups: [PrefetchGroup] = []
        for direction in [step, -step] {
            for distance in 1...3 {
                let index = current + direction * distance
                guard (0..<groupCount).contains(index) else { break }
                groups.append(PrefetchGroup(pages: visible(at: firstPage(in: index)), adjacent: distance == 1))
            }
        }
        return groups
    }

    func pageRange(at page: Int) -> String {
        visible(at: page).map { String($0 + 1) }.joined(separator: "–")
    }

    func pageLabel(at page: Int) -> String {
        let range = pageRange(at: page)
        return visible(at: page).count > 1
            ? L10n.format("reader.pageRangeLabel", range)
            : L10n.format("reader.pageLabel", range)
    }

    func positionLabel(at page: Int) -> String {
        let range = pageRange(at: page)
        return visible(at: page).count > 1
            ? L10n.format("reader.pageRangePosition", range, count.formatted())
            : L10n.format("reader.pagePosition", range, count.formatted())
    }

    func savedPage(at page: Int) -> Int {
        if overview && (0..<count).contains(page) { return page }
        let pages = visible(at: page)
        return pages.last == count - 1 ? count - 1 : pages.first ?? 0
    }

    func destination(from page: Int, forward: Bool) -> Int? {
        let pages = visible(at: page)
        guard let first = pages.first, let last = pages.last else { return nil }
        let next = forward ? last + 1 : first - 1
        return (0..<count).contains(next) ? visible(at: next).first : nil
    }

    func neighbor(of slot: Int, before: Bool) -> Int? {
        let next = slot + (before == rightBound ? 1 : -1)
        let first = spread && coverAlone ? -1 : 0
        let end = spread && !(count - first).isMultiple(of: 2) ? count + 1 : count
        return (first..<end).contains(next) ? next : nil
    }
}
