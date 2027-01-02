import Foundation
import Testing
import UIKit
@testable import Incipit

struct BookLayoutTests {
    @MainActor @Test func samplePreservesBothCoverAndStoryAspectRatios() async throws {
        let reader = ReaderModel(book: .sample, client: nil)
        await reader.open()
        #expect(reader.count == 11)
        for page in 0..<reader.count {
            let image = try await reader.images.image(.sample, page: page)
            let expected: CGFloat = switch page {
            case 0: 3093.0 / 4200
            case 7: 3200.0 / 4624
            default: 1200.0 / 1660
            }
            // ImageIO rounds the two high-resolution covers to whole pixels.
            #expect(abs(image.size.width - image.size.height * expected) <= 1)
        }
    }

    @Test func allFacesAreReachableInBothDirections() throws {
        for count in 1...24 {
            for spread in [false, true] {
                for cover in [false, true] {
                    for rtl in [false, true] {
                        let layout = BookLayout(count: count, spread: spread, rightBound: rtl, coverAlone: cover)
                        var pages: [Int] = []
                        var anchor = 0
                        while true {
                            let slots = layout.slots(at: anchor)
                            let visible = layout.visible(at: anchor)
                            #expect(visible.first == anchor)
                            for index in visible {
                                #expect(layout.visible(at: index) == visible)
                            }
                            pages += visible
                            let outer = try #require(rtl ? slots.first : slots.last)
                            guard let next = layout.destination(from: anchor, forward: true) else {
                                #expect(layout.neighbor(of: outer, before: rtl) == nil)
                                #expect(layout.savedPage(at: anchor) == count - 1)
                                break
                            }
                            #expect(next > anchor)
                            #expect(layout.neighbor(of: outer, before: rtl) == next)
                            #expect(layout.destination(from: next, forward: false) == anchor)
                            anchor = next
                        }
                        #expect(pages == Array(0..<count))
                    }
                }
            }
        }
    }

    @Test func mangaBindingAndCompletion() {
        let layout = BookLayout(count: 5, spread: true, rightBound: true, coverAlone: true)
        #expect(layout.slots(at: 0) == [0, -1])
        #expect(layout.slots(at: 2) == [2, 1])
        #expect(layout.savedPage(at: 2) == 1)
        #expect(layout.savedPage(at: 3) == 4)
        #expect(layout.destination(from: 4, forward: true) == nil)
    }

    @Test func prefetchUsesThreeWholeGroupsPerSideInReadingOrder() {
        for rtl in [true, false] {
            let single = BookLayout(count: 19, spread: false, rightBound: rtl, coverAlone: true)
            let spread = single.asOverview
            let forward = spread.prefetchGroups(at: 8, forward: true)
            #expect(forward.map(\.pages) == [[9, 10], [11, 12], [13, 14], [5, 6], [3, 4], [1, 2]])
            #expect(forward.filter(\.adjacent).map(\.pages) == [[9, 10], [5, 6]])
            #expect(spread.prefetchGroups(at: 7, forward: false).map(\.pages)
                    == [[5, 6], [3, 4], [1, 2], [9, 10], [11, 12], [13, 14]])
            #expect(single.prefetchGroups(at: 8, forward: true).map(\.pages)
                    == [[9], [10], [11], [7], [6], [5]])
        }
    }

    @Test func prefetchSkipsBlankFacesAndStopsAtBookEnds() {
        let layout = BookLayout(count: 8, spread: true, rightBound: true, coverAlone: true)
        #expect(layout.prefetchGroups(at: 0, forward: false).map(\.pages) == [[1, 2], [3, 4], [5, 6]])
        #expect(layout.prefetchGroups(at: 4, forward: true).map(\.pages) == [[5, 6], [7], [1, 2], [0]])
        let paired = BookLayout(count: 8, spread: true, rightBound: true, coverAlone: false)
        #expect(paired.prefetchGroups(at: 7, forward: true).map(\.pages) == [[4, 5], [2, 3], [0, 1]])
        let empty = BookLayout(count: 0, spread: true, rightBound: true, coverAlone: false)
        #expect(empty.prefetchGroups(at: 0, forward: true).isEmpty)
    }

    @MainActor @Test func prefetchDirectionTracksTheLastPageChange() {
        let model = ReaderModel(book: .sample, client: nil)
        #expect(model.readingForward)
        model.page = 5
        model.page = 3
        #expect(!model.readingForward)
        model.page = 3
        #expect(!model.readingForward)
        model.page = 5
        #expect(model.readingForward)
    }

    @Test func previewGroupsMatchEachTurnInReadingOrder() {
        for count in 0...10 {
            for spread in [false, true] {
                for cover in [false, true] {
                    for rtl in [false, true] {
                        let layout = BookLayout(count: count, spread: spread, rightBound: rtl, coverAlone: cover)
                        var seen: [Int] = []
                        for group in 0..<layout.groupCount {
                            let anchor = layout.firstPage(in: group)
                            let pages = layout.previewPages(at: anchor)
                            let expected = layout.visible(at: anchor)
                            #expect(anchor == seen.count)
                            #expect(pages == (rtl ? Array(expected.reversed()) : expected))
                            #expect(pages.allSatisfy { layout.groupIndex(for: $0) == group })
                            seen += expected
                        }
                        #expect(seen == Array(0..<count))
                    }
                }
            }
        }
        let layout = BookLayout(count: 6, spread: true, rightBound: true, coverAlone: true)
        #expect(layout.previewPages(at: 0) == [0])
        #expect(layout.previewPages(at: 1) == [2, 1])
        #expect(layout.pageRange(at: 2) == "2–3")
        #expect(layout.previewPages(at: 5) == [5])
    }

    @MainActor @Test func curlCanExtendIntoMarginsWithoutEnlargingThePaper() throws {
        let layout = BookLayout(count: 7, spread: false, rightBound: true, coverAlone: true)
        let pages = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal)
        let host = BookZoomController(pages: pages, layout: layout, model: ReaderModel(book: .sample, client: nil))
        host.loadViewIfNeeded()
        let paper = try #require(pages.viewIfLoaded)
        #expect(!paper.clipsToBounds)
        #expect(paper.hitTest(CGPoint(x: paper.bounds.midX, y: -1), with: nil) == nil)
        #expect(paper.hitTest(CGPoint(x: paper.bounds.maxX + 1, y: paper.bounds.midY), with: nil) == nil)
    }

    @Test func curlExcludesLetterboxingWithoutCroppingOrShiftingTheSpine() {
        let image = CGSize(width: 768, height: 1024)
        let portrait = CGRect(x: 0, y: 0, width: 450, height: 680)
        let single = BookLayout(count: 7, spread: false, rightBound: true, coverAlone: true)
        #expect(single.paperFrame(in: portrait, images: []) == portrait)
        #expect(single.paperFrame(in: portrait, images: [image]) == portrait)
        #expect(single.asOverview.paperFrame(in: portrait, images: [image, image])
                == CGRect(x: 0, y: 190, width: 450, height: 300))
        let narrow = CGSize(width: 500, height: 1000)
        #expect(single.paperFrame(in: portrait, images: [narrow])
                == CGRect(x: 55, y: 0, width: 340, height: 680))
        let inner = CGRect(x: 0, y: 0, width: 950, height: 660)
        var spread = single
        spread.spread = true
        #expect(spread.paperFrame(in: inner, images: [image, image]) == inner)
        #expect(spread.paperFrame(in: inner, images: [narrow])
                == CGRect(x: 145, y: 0, width: 660, height: 660))
        #expect(spread.paperFrame(in: inner, images: [narrow, image]) == inner)
    }

    @Test func automaticLayoutUsesFoldAndFallsBackToSize() {
        let inner = CGSize(width: 951, height: 669)
        let outer = CGSize(width: 396, height: 850)
        let vertical = CGRect(x: 470, y: 0, width: 11, height: 669)
        let horizontal = CGRect(x: 0, y: 468, width: 669, height: 15)
        #expect(BookLayout.usesSpread(.automatic, size: inner, division: vertical))
        #expect(!BookLayout.usesSpread(.automatic, size: inner, division: horizontal))
        #expect(!BookLayout.usesSpread(.automatic, size: outer, division: nil))
        #expect(BookLayout.usesSpread(.automatic, size: inner, division: nil))
        #expect(BookLayout.usesSpread(.automatic, size: CGSize(width: 520, height: 500), division: nil))
        #expect(!BookLayout.usesSpread(.automatic, size: CGSize(width: 820, height: 1180), division: nil))
        #expect(!BookLayout.usesSpread(.single, size: inner, division: vertical))
        #expect(BookLayout.usesSpread(.spread, size: outer, division: nil))
    }

    @Test func portraitOverviewKeepsAnchorAndFitsBothPages() {
        let page = CGSize(width: 233, height: 678)
        let image = CGSize(width: 768, height: 1024)
        for rtl in [false, true] {
            let single = BookLayout(count: 7, spread: false, rightBound: rtl, coverAlone: true)
            let pair = single.asOverview
            #expect(pair.slots(at: 2) == (rtl ? [2, 1] : [1, 2]))
            #expect(pair.visible(at: 0) == [0])
            #expect(pair.visible(at: 2) == [1, 2])
            #expect(pair.savedPage(at: 2) == 2)
            #expect(pair.destination(from: 2, forward: true) == 3)
            let size = pair.artworkSize(image, in: page)
            #expect(size.width == page.width)
            #expect(size.height < page.height)
            #expect(!single.spread)
            #expect(single.visible(at: 2) == [2])
        }
    }

    @Test func threeByFourSpreadsReachBothEdgesAndMeetAtTheSpine() {
        let page = CGSize(width: 475.5, height: 669)
        for rtl in [false, true] {
            let layout = BookLayout(count: 7, spread: true, rightBound: rtl, coverAlone: true)
            let size = layout.artworkSize(CGSize(width: 768, height: 1024), in: page)
            #expect(size == CGSize(width: 501.75, height: page.height))
            let slots = layout.slots(at: 1)
            let left = layout.artworkOrigin(size, in: page, slot: slots[0])
            let right = layout.artworkOrigin(size, in: page, slot: slots[1])
            #expect(left == CGPoint(x: page.width - size.width, y: 0))
            #expect(right == .zero)
        }
    }

    @Test func singlePageCentersOverflowAndPreservesOtherFormats() {
        var layout = BookLayout(count: 7, spread: false, rightBound: true, coverAlone: true)
        let outer = CGSize(width: 466, height: 678)
        let image = CGSize(width: 768, height: 1024)
        let filled = layout.artworkSize(image, in: outer)
        #expect(filled == CGSize(width: 508.5, height: 678))
        #expect(layout.artworkOrigin(filled, in: outer, slot: 1) == CGPoint(x: -21.25, y: 0))
        let wide = CGSize(width: 800, height: 1000)
        let taller = layout.artworkSize(image, in: wide)
        #expect(taller.width == wide.width)
        #expect(layout.artworkOrigin(taller, in: wide, slot: 1).y == (wide.height - taller.height) / 2)
        #expect(layout.artworkSize(CGSize(width: 1000, height: 1500), in: outer).width == 452)
        #expect(layout.artworkSize(CGSize(width: 767, height: 1024), in: outer).height == outer.height)
        layout.fillThreeByFour = false
        let fitted = layout.artworkSize(image, in: outer)
        #expect(fitted.width == outer.width)
        #expect(fitted.height < outer.height)
    }

    @Test @MainActor func filmstripRespectsDirectionAndSamplesBothEnds() {
        #expect(Filmstrip.samples(count: 0, width: 400, rtl: true).isEmpty)
        #expect(Filmstrip.samples(count: 1, width: 0, rtl: false) == [0])
        #expect(Filmstrip.samples(count: 3, width: 400, rtl: true) == [2, 1, 0])
        let samples = Filmstrip.samples(count: 201, width: 150, rtl: false)
        #expect(samples.count == 10)
        #expect(samples.first == 0)
        #expect(samples.last == 200)
        #expect(samples == samples.sorted())
    }

    @Test func addressesPreserveBasePathAndRejectCredentials() throws {
        #expect(try IncipitClient.serverURL(" example.com/reader ").absoluteString == "https://example.com/reader")
        #expect(try IncipitClient.serverURL("http://localhost:8080").port == 8080)
        for input in ["", "https://", "file:///tmp/books", "https://name:secret@example.com", "https://host/?a=2"] {
            #expect(throws: IncipitError.self) { try IncipitClient.serverURL(input) }
        }
    }
}
