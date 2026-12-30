import SwiftUI

struct Filmstrip: View {
    let model: ReaderModel
    let layout: BookLayout
    @GestureState private var finger: CGFloat?
    @State private var images: [Int: UIImage] = [:]
    @State private var selected: [Int: UIImage] = [:]

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let samples = Self.samples(count: layout.groupCount, width: layout.spread ? width / 2 : width,
                                       rtl: layout.rightBound)
            let groups = samples.map { layout.previewPages(at: layout.firstPage(in: $0)) }
            let page = finger.map { targetPage(at: $0, width: width) } ?? model.page
            let pages = layout.previewPages(at: page)
            let markerWidth = min(width, 26 * CGFloat(pages.count))
            let center = xPosition(page: page, width: width, markerWidth: markerWidth)
            ZStack(alignment: .leading) {
                HStack(spacing: 1) {
                    ForEach(groups, id: \.self) { group in
                        PagePreview(pages: group, contentMode: .fill) { images[$0] }
                    }
                }
                .frame(height: 26)
                .opacity(0.78)

                PagePreview(pages: pages, contentMode: .fill, image: thumbnail)
                    .frame(width: markerWidth, height: 36)
                    .overlay { Rectangle().stroke(.white, lineWidth: 2) }
                    .shadow(color: .black.opacity(0.7), radius: 4)
                    .offset(x: center - markerWidth / 2)
            }
            .frame(width: width, height: 50)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0)
                .updating($finger) { value, state, _ in state = value.location.x }
                .onEnded { value in model.page = targetPage(at: value.location.x, width: width) })
            .overlay(alignment: .bottomLeading) {
                if finger != nil {
                    let previewWidth = 105 * CGFloat(pages.count)
                    let cardWidth = previewWidth + 16
                    let inset = min(-12, (width - cardWidth) / 2)
                    VStack(spacing: 6) {
                        PagePreview(pages: pages, image: thumbnail)
                            .frame(width: previewWidth, height: 140)
                            .overlay {
                                if pages.allSatisfy({ thumbnail($0) == nil }) { ProgressView() }
                            }
                        Text(layout.pageLabel(at: page)).font(.footnote.monospacedDigit())
                    }
                    .padding(8)
                    .background(Theme.card, in: .rect(cornerRadius: 12))
                    .shadow(radius: 5)
                    .offset(x: max(inset, min(width - inset - cardWidth, center - cardWidth / 2)), y: -60)
                    .allowsHitTesting(false)
                }
            }
            .task(id: groups) { await load(groups.flatMap { $0 }) }
            .task(id: pages) { await loadSelection(pages) }
        }
        .environment(\.layoutDirection, .leftToRight)
        .frame(height: 50)
        .padding(.horizontal, 16)
        .frame(maxWidth: CGFloat(layout.count) * 28 + 32)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(layout.positionLabel(at: model.page))
        .accessibilityIdentifier("filmstrip")
        .accessibilityAction(named: String(localized: "reader.firstPage")) { model.page = 0 }
        .accessibilityAdjustableAction { direction in
            if let next = layout.destination(from: model.page, forward: direction == .increment) {
                model.page = next
            }
        }
    }

    static func samples(count: Int, width: CGFloat, rtl: Bool) -> [Int] {
        guard count > 1 else { return count == 1 ? [0] : [] }
        let slots = min(count, max(Int(width / 15), 2))
        let stride = Double(count - 1) / Double(slots - 1)
        let pages = (0..<slots).map { Int((Double($0) * stride).rounded()) }
        return rtl ? pages.reversed() : pages
    }

    private func targetPage(at x: CGFloat, width: CGFloat) -> Int {
        let relative = min(max(x / width, 0), 1)
        let fraction = layout.rightBound ? 1 - relative : relative
        let group = min(layout.groupCount - 1, Int(fraction * CGFloat(layout.groupCount)))
        return layout.firstPage(in: group)
    }

    private func xPosition(page: Int, width: CGFloat, markerWidth: CGFloat) -> CGFloat {
        let fraction = (CGFloat(layout.groupIndex(for: page)) + 0.5) / CGFloat(layout.groupCount)
        let x = width * (layout.rightBound ? 1 - fraction : fraction)
        return max(markerWidth / 2, min(width - markerWidth / 2, x))
    }

    private func thumbnail(_ page: Int) -> UIImage? {
        selected[page] ?? images[page]
    }

    private func loadSelection(_ pages: [Int]) async {
        selected = [:]
        for page in pages where images[page] == nil {
            selected[page] = model.images.cached(model.book, page: page)
        }
        guard pages.contains(where: { thumbnail($0) == nil }) else { return }
        do {
            try await Task.sleep(for: .milliseconds(65))
            for page in pages where thumbnail(page) == nil {
                let image = try? await model.images.preview(model.book, page: page)
                try Task.checkCancellation()
                selected[page] = image
            }
        } catch { /* Scrubbing past a spread cancels its pending previews. */ }
    }

    // Restrict simultaneous thumbnails so a long volume doesn't starve the
    // full-size pages. Closing the bar or folding cancels unfinished requests.
    private func load(_ pages: [Int]) async {
        let store = model.images
        let book = model.book
        await withTaskGroup(of: (Int, UIImage?).self) { group in
            var pending = pages.filter { images[$0] == nil }.makeIterator()
            for _ in 0..<3 {
                guard let page = pending.next() else { break }
                group.addTask { (page, try? await store.preview(book, page: page)) }
            }
            for await (page, image) in group {
                guard !Task.isCancelled else { return }
                images[page] = image
                if let next = pending.next() {
                    group.addTask { (next, try? await store.preview(book, page: next)) }
                }
            }
        }
    }
}
