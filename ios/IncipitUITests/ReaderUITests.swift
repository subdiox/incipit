import XCTest

@MainActor
final class ReaderUITests: XCTestCase {
    private let app = XCUIApplication()

    private func launchInJapanese() {
        app.launchArguments += ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
    }

    private func point(_ x: CGFloat, _ y: CGFloat = 0.5) -> XCUICoordinate {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    private func page(_ index: Int) -> XCUIElement { app.images["page-\(index)"] }

    func testSignInRequiresServer() throws {
        continueAfterFailure = false
        #if targetEnvironment(simulator)
        app.launchArguments = ["-IncipitUITests", "-server", ""]
        #endif
        launchInJapanese()
        let connect = app.buttons["connectServer"]
        XCTAssertTrue(connect.waitForExistence(timeout: 5))
        connect.tap()
        app.buttons["Incipit"].tap()
        let signIn = app.buttons["signIn"]
        #if targetEnvironment(simulator)
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        #else
        try XCTSkipUnless(signIn.waitForExistence(timeout: 4), "Test on a signed-out device")
        #endif
        XCTAssertTrue(app.textFields["address"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["privacyPolicy"].exists)
        XCTAssertFalse(app.buttons["sample"].exists)
        XCTAssertFalse(app.buttons["sampleCredits"].exists)
        capture("Sign in")
    }

    #if targetEnvironment(simulator)
    private func launchCover() {
        continueAfterFailure = false
        app.launchArguments = ["-IncipitReaderPreview", "-IncipitPreviewCover", "-reader.mode", "自動",
                               "-reader.cover", "YES", "-reader.rtl", "YES", "-reader.fillThreeByFour", "YES"]
        launchInJapanese()
    }

    func testCoverAndScrubbing() {
        launchCover()
        XCTAssertTrue(page(0).waitForExistence(timeout: 5))
        capture("Cover")
        page(0).coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.4)).tap()
        XCTAssertTrue(page(1).waitForExistence(timeout: 5))
        capture("First turn")
        point(0.5).tap()
        XCTAssertTrue(app.buttons["close"].waitForExistence(timeout: 5))
        capture("Controls")
        let strip = app.descendants(matching: .any).matching(identifier: "filmstrip").firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: 4))
        let start = strip.coordinate(withNormalizedOffset: .init(dx: 0.78, dy: 0.5))
        let end = strip.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: 0.5))
        start.press(forDuration: 0.4, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.6)
        XCTAssertTrue(page(10).waitForExistence(timeout: 4))
        capture("After scrub")
        strip.coordinate(withNormalizedOffset: .init(dx: 0.98, dy: 0.5)).tap()
        XCTAssertTrue(page(0).waitForExistence(timeout: 4))
        app.buttons["close"].tap()
        XCTAssertTrue(app.buttons["connectServer"].waitForExistence(timeout: 5))
    }

    func testZoomAndCancelledTurn() async throws {
        launchCover()
        let cover = page(0)
        XCTAssertTrue(cover.waitForExistence(timeout: 5))
        let middle = point(0.25, 0.45)
        let width = cover.frame.width
        middle.doubleTap()
        for _ in 0..<20 {
            if cover.frame.width > width * 1.5 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertGreaterThan(cover.frame.width, width * 1.5)
        capture("Zoom")
        middle.press(forDuration: 0.1, thenDragTo: middle.withOffset(.init(dx: 120, dy: 25)))
        XCTAssertTrue(cover.exists)
        point(0.75).doubleTap()
        for _ in 0..<20 {
            if abs(cover.frame.width - width) < 1 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(cover.frame.width, width, accuracy: 1)
        let edge = cover.coordinate(withNormalizedOffset: .init(dx: 0.06, dy: 0.87))
        edge.press(forDuration: 0.12, thenDragTo: edge.withOffset(.init(dx: 42, dy: -6)),
                   withVelocity: .slow, thenHoldForDuration: 0.55)
        XCTAssertTrue(cover.waitForExistence(timeout: 4))
        XCTAssertFalse(page(1).exists)
    }

    func testEdgeDoubleTapTurnsTwice() {
        continueAfterFailure = false
        for (mode, rtl, destination) in [("単ページ", true, 3), ("見開き", false, 5)] {
            app.launchArguments = ["-IncipitReaderPreview", "-reader.mode", mode,
                                   "-reader.rtl", rtl ? "YES" : "NO", "-reader.cover", "YES"]
            launchInJapanese()
            XCTAssertTrue(page(1).waitForExistence(timeout: 5))
            point(0.5).tap()
            XCTAssertTrue(app.buttons["close"].waitForNonExistence(timeout: 3))
            point(rtl ? 0.19 : 0.81).doubleTap()
            XCTAssertTrue(page(destination).waitForExistence(timeout: 5))
            point(rtl ? 0.81 : 0.19).doubleTap()
            XCTAssertTrue(page(1).waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["close"].exists)
            app.terminate()
        }
    }

    func testLocalizedReaderSettings() {
        continueAfterFailure = false
        for (language, locale, single) in [("de", "de_DE", "1 Seite"), ("zh-Hant", "zh_TW", "單頁")] {
            app.launchArguments = ["-IncipitReaderPreview", "-AppleLanguages", "(\(language))",
                                   "-AppleLocale", locale, "-reader.mode", "自動"]
            app.launch()
            let settings = app.buttons["settings"]
            XCTAssertTrue(settings.waitForExistence(timeout: 5))
            settings.tap()
            XCTAssertTrue(app.buttons[single].waitForExistence(timeout: 3))
            capture("Reader settings \(language)")
            app.terminate()
        }
    }

    func testSettingsAppearance() throws {
        continueAfterFailure = false
        // Launch arguments for reader.* would override changes made in the panel.
        app.launchArguments = ["-IncipitReaderPreview"]
        launchInJapanese()
        let settings = app.buttons["settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        let fullScreen = app.switches["fillThreeByFour"].firstMatch
        XCTAssertTrue(fullScreen.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["restartReading"].exists)
        capture("Reader settings")

        let mode = try XCTUnwrap(["自動", "単ページ", "見開き"].first { app.buttons[$0].isSelected })
        let direction = try XCTUnwrap(["右から左", "左から右"].first { app.buttons[$0].isSelected })
        for name in ["単ページ", "見開き", "左から右", "右から左"] {
            let button = app.buttons[name]
            if !button.isSelected { button.tap() }
            XCTAssertTrue(button.isSelected)
        }
        let cover = app.switches["coverAlone"].firstMatch
        let coverValue = try XCTUnwrap(cover.value as? String)
        let fillValue = try XCTUnwrap(fullScreen.value as? String)
        let coverPoint = cover.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: 0.5))
        let fillPoint = fullScreen.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: 0.5))
        coverPoint.tap()
        fillPoint.tap()
        XCTAssertNotEqual(cover.value as? String, coverValue)
        XCTAssertNotEqual(fullScreen.value as? String, fillValue)
        capture("Changed settings")

        fillPoint.tap()
        coverPoint.tap()
        app.buttons[direction].tap()
        app.buttons[mode].tap()
        point(0.08, 0.07).tap()
        XCTAssertTrue(fullScreen.waitForNonExistence(timeout: 3))
        XCTAssertTrue(page(1).waitForExistence(timeout: 4))
    }

    @available(iOS 27.1, *)
    func testSettingsCompact() throws {
        continueAfterFailure = false
        guard let hinge = XCUIDevice.shared.hinge else { throw XCTSkip("Duo only") }
        let initial = hinge.angle
        let orientation = XCUIDevice.shared.orientation
        defer { hinge.angle = initial; XCUIDevice.shared.orientation = orientation }
        XCUIDevice.shared.orientation = .portrait
        hinge.angle = 0
        app.launchArguments = ["-IncipitReaderPreview", "-reader.mode", "自動", "-reader.cover", "YES",
                               "-reader.rtl", "YES", "-reader.fillThreeByFour", "YES"]
        launchInJapanese()
        let settings = app.buttons["settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        let fullScreen = app.switches["fillThreeByFour"].firstMatch
        XCTAssertTrue(fullScreen.waitForExistence(timeout: 3))
        capture("Outer settings")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(fullScreen.waitForExistence(timeout: 3))
        capture("Side settings")
    }

    func testSettingsAccessibility() {
        continueAfterFailure = false
        app.launchArguments = ["-IncipitReaderPreview", "-reader.mode", "自動", "-reader.cover", "YES",
                               "-reader.rtl", "YES", "-reader.fillThreeByFour", "YES",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        launchInJapanese()
        let settings = app.buttons["settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        let fullScreen = app.switches["fillThreeByFour"].firstMatch
        XCTAssertTrue(fullScreen.waitForExistence(timeout: 3))
        capture("Large settings")
        let scroll = app.scrollViews["readerSettingsScroll"]
        let start = scroll.coordinate(withNormalizedOffset: .init(dx: 0.55, dy: 0.85))
        let end = scroll.coordinate(withNormalizedOffset: .init(dx: 0.55, dy: 0.15))
        for _ in 0..<3 where !fullScreen.isHittable {
            start.press(forDuration: 0.1, thenDragTo: end)
        }
        XCTAssertTrue(fullScreen.isHittable)
        capture("Large settings end")
    }

    func testReaderPreview() {
        app.launchArguments = ["-IncipitReaderPreview", "-reader.mode", "自動", "-reader.cover", "YES"]
        launchInJapanese()
        XCTAssertTrue(page(1).waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["close"].waitForExistence(timeout: 5))
        for identifier in ["close", "settings"] {
            let button = app.buttons[identifier]
            XCTAssertTrue(button.exists)
            XCTAssertEqual(button.frame.width, button.frame.height, accuracy: 1)
        }
        XCTAssertTrue(app.staticTexts["pageLabel"].exists)
        capture("Reader preview")
    }

    func testSpreadPreviewsAndNavigation() {
        continueAfterFailure = false
        app.launchArguments = ["-IncipitReaderPreview", "-reader.mode", "見開き", "-reader.cover", "YES",
                               "-reader.rtl", "YES"]
        launchInJapanese()
        XCTAssertTrue(page(2).waitForExistence(timeout: 5))
        let strip = app.descendants(matching: .any).matching(identifier: "filmstrip").firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: 4))
        XCTAssertTrue(strip.label.contains("2–3 ページ"))
        capture("Spread controls")
        let start = strip.coordinate(withNormalizedOffset: .init(dx: 0.75, dy: 0.5))
        let end = strip.coordinate(withNormalizedOffset: .init(dx: 0.58, dy: 0.5))
        start.press(forDuration: 0.45, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 1)
        XCTAssertTrue(page(3).waitForExistence(timeout: 5))
        XCTAssertTrue(page(4).exists)
        XCTAssertTrue(strip.label.contains("4–5 ページ"))
        capture("Scrubbed spread")
        app.buttons["switchBook"].tap()
        let pair = app.buttons["preview-1"]
        XCTAssertTrue(pair.waitForExistence(timeout: 4))
        XCTAssertEqual(pair.label, "2–3 ページ")
        XCTAssertEqual(app.buttons["preview-0"].label, "1 ページ")
        XCTAssertFalse(app.buttons["preview-2"].exists)
        capture("Spread list")
        pair.tap()
        XCTAssertTrue(page(1).waitForExistence(timeout: 5))
        XCTAssertTrue(page(2).exists)
    }

    @available(iOS 27.1, *)
    func testTopAndBottomMarginsTurnPortraitSpreads() throws {
        continueAfterFailure = false
        let device = XCUIDevice.shared
        guard let hinge = device.hinge else { throw XCTSkip("Duo only") }
        let initial = hinge.angle
        let orientation = device.orientation
        defer { hinge.angle = initial; device.orientation = orientation }
        device.orientation = .portrait
        hinge.angle = 0
        app.launchArguments = ["-IncipitReaderPreview", "-reader.mode", "自動", "-reader.cover", "YES",
                               "-reader.rtl", "YES", "-reader.fillThreeByFour", "YES"]
        launchInJapanese()
        XCTAssertTrue(page(1).waitForExistence(timeout: 5))
        point(0.5).tap()
        XCTAssertTrue(app.buttons["close"].waitForNonExistence(timeout: 3))
        app.windows.firstMatch.pinch(withScale: 0.55, velocity: -1)
        XCTAssertTrue(page(2).waitForExistence(timeout: 4))
        let paper = page(2).frame
        XCTAssertGreaterThan(paper.minY, app.windows.firstMatch.frame.height * 0.15)
        point(0.25, 0.15).tap()
        XCTAssertTrue(app.buttons["close"].waitForExistence(timeout: 3))
        point(0.25, 0.15).tap()
        XCTAssertTrue(app.buttons["close"].waitForNonExistence(timeout: 3))
        XCTAssertTrue(page(1).exists)
        XCTAssertEqual(page(2).frame, paper)
        point(0.03, 0.15).press(forDuration: 0.1, thenDragTo: point(0.9, 0.15))
        XCTAssertTrue(page(4).waitForExistence(timeout: 5))
        XCTAssertTrue(page(3).exists)
        XCTAssertEqual(page(4).frame, paper)
        point(0.95, 0.85).press(forDuration: 0.1, thenDragTo: point(0.1, 0.85))
        XCTAssertTrue(page(2).waitForExistence(timeout: 5))
        XCTAssertFalse(page(3).exists)
        capture("Before paper turn")
        point(0.03, 0.65).press(forDuration: 0.2, thenDragTo: point(0.93, 0.49),
                                withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(page(4).waitForExistence(timeout: 5))
        XCTAssertTrue(page(3).exists)
        XCTAssertEqual(page(4).frame, paper)
        capture("After paper turn")
    }

    @available(iOS 27.1, *)
    func testSinglePageWithSideMargins() throws {
        continueAfterFailure = false
        let device = XCUIDevice.shared
        guard let hinge = device.hinge else { throw XCTSkip("Duo only") }
        let initial = hinge.angle
        let orientation = device.orientation
        defer { hinge.angle = initial; device.orientation = orientation }
        device.orientation = .portrait
        hinge.angle = .pi
        app.launchArguments = ["-IncipitReaderPreview", "-reader.mode", "単ページ", "-reader.rtl", "YES",
                               "-reader.fillThreeByFour", "NO"]
        launchInJapanese()
        XCTAssertTrue(page(1).waitForExistence(timeout: 5))
        let strip = app.descendants(matching: .any).matching(identifier: "filmstrip").firstMatch
        XCTAssertTrue(strip.label.contains("、2 ページ、"))
        point(0.5).tap()
        XCTAssertTrue(app.buttons["close"].waitForNonExistence(timeout: 3))
        let paper = page(1).frame
        XCTAssertGreaterThan(paper.minX, app.windows.firstMatch.frame.width * 0.15)
        capture("Single with side margins")
        point(0.05).press(forDuration: 0.1, thenDragTo: point(0.9))
        XCTAssertTrue(page(2).waitForExistence(timeout: 5))
        XCTAssertEqual(page(2).frame, paper)
        point(0.95).press(forDuration: 0.1, thenDragTo: point(0.1))
        XCTAssertTrue(page(1).waitForExistence(timeout: 5))
        point(0.05).tap()
        XCTAssertTrue(page(2).waitForExistence(timeout: 5))
        point(0.95).tap()
        XCTAssertTrue(page(1).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["close"].exists)
        // Even with wide margins, the boundaries follow the paper, not the window.
        page(1).coordinate(withNormalizedOffset: .init(dx: 0.21, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["close"].waitForExistence(timeout: 3))
        page(1).coordinate(withNormalizedOffset: .init(dx: 0.79, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["close"].waitForNonExistence(timeout: 3))
        page(1).coordinate(withNormalizedOffset: .init(dx: 0.19, dy: 0.5)).tap()
        XCTAssertTrue(page(2).waitForExistence(timeout: 5))
        XCTAssertEqual(page(2).frame, paper)
        capture("After single turn")
        page(2).coordinate(withNormalizedOffset: .init(dx: 0.81, dy: 0.5)).tap()
        XCTAssertTrue(page(1).waitForExistence(timeout: 5))
    }

    @available(iOS 27.1, *)
    func testPinchFromSingleToSpread() throws {
        continueAfterFailure = false
        guard let hinge = XCUIDevice.shared.hinge else { throw XCTSkip("Duo only") }
        let initial = hinge.angle
        defer { hinge.angle = initial }
        hinge.angle = 0
        app.launchArguments = ["-IncipitReaderPreview", "-reader.mode", "自動", "-reader.cover", "YES",
                               "-reader.rtl", "YES", "-reader.fillThreeByFour", "YES"]
        launchInJapanese()
        XCTAssertTrue(page(1).waitForExistence(timeout: 5))
        XCTAssertFalse(page(2).exists)
        point(0.5).tap()
        XCTAssertTrue(app.buttons["close"].waitForNonExistence(timeout: 3))
        let window = app.windows.firstMatch
        let original = page(1).frame
        window.pinch(withScale: 0.93, velocity: -0.4)
        XCTAssertTrue(page(1).wait(for: \.frame, toEqual: original, timeout: 3))
        XCTAssertFalse(page(2).exists)
        window.pinch(withScale: 0.55, velocity: -1)
        XCTAssertTrue(page(2).waitForExistence(timeout: 4))
        capture("Portrait spread")
        XCTAssertEqual(page(1).frame.width, window.frame.width / 2, accuracy: 1)
        XCTAssertEqual(page(2).frame.maxX, page(1).frame.minX, accuracy: 1)
        point(0.25).tap()
        XCTAssertTrue(page(1).waitForNonExistence(timeout: 4))
        XCTAssertEqual(page(2).frame.width, original.width, accuracy: 1)
        capture("Selected left page")
        window.pinch(withScale: 0.6, velocity: -1)
        XCTAssertTrue(page(1).waitForExistence(timeout: 4))
        window.pinch(withScale: 2.4, velocity: 2)
        XCTAssertTrue(page(1).waitForNonExistence(timeout: 4))
        XCTAssertEqual(page(2).frame.width, original.width, accuracy: 1)
        window.pinch(withScale: 0.55, velocity: -1)
        XCTAssertTrue(page(1).waitForExistence(timeout: 4))
        hinge.angle = .pi
        XCTAssertTrue(page(2).waitForExistence(timeout: 5))
        hinge.angle = 0
        XCTAssertTrue(page(1).waitForNonExistence(timeout: 5))
        XCTAssertTrue(page(2).exists)
    }

    @available(iOS 27.1, *)
    func testPinchAcrossSpineAndRotate() throws {
        continueAfterFailure = false
        let device = XCUIDevice.shared
        guard let hinge = device.hinge else { throw XCTSkip("Duo only") }
        let angle = hinge.angle
        let orientation = device.orientation
        defer {
            device.orientation = orientation
            hinge.angle = angle
        }
        device.orientation = .portrait
        hinge.angle = .pi
        app.launchArguments = ["-IncipitReaderPreview", "-reader.mode", "自動", "-reader.cover", "YES",
                               "-reader.rtl", "YES", "-reader.fillThreeByFour", "YES"]
        launchInJapanese()
        XCTAssertTrue(page(2).waitForExistence(timeout: 5))
        point(0.5).tap()
        XCTAssertTrue(app.buttons["close"].waitForNonExistence(timeout: 3))
        let window = app.windows.firstMatch
        let original = page(1).frame
        window.pinch(withScale: 1.75, velocity: 1.2)
        XCTAssertGreaterThan(page(1).frame.width, original.width * 1.2)
        XCTAssertEqual(page(1).frame.width, page(2).frame.width, accuracy: 1)
        XCTAssertEqual(page(2).frame.maxX, page(1).frame.minX, accuracy: 1)
        capture("Pinch across spine")
        device.orientation = .landscapeLeft
        XCTAssertTrue(page(2).waitForNonExistence(timeout: 5))
        XCTAssertTrue(page(1).exists)
        capture("Rotated single")
        device.orientation = .portrait
        XCTAssertTrue(page(2).waitForExistence(timeout: 5))
        XCTAssertTrue(page(1).wait(for: \.frame, toEqual: original, timeout: 3))
    }

    @available(iOS 27.1, *)
    func testDuo() async throws {
        continueAfterFailure = false
        let device = XCUIDevice.shared
        guard let hinge = device.hinge else { throw XCTSkip("Duo only") }
        let initial = hinge.angle
        defer { hinge.angle = initial }
        hinge.angle = .pi
        launchCover()
        XCTAssertTrue(page(0).waitForExistence(timeout: 5))
        capture("Inner cover")
        page(0).coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.4)).tap()
        XCTAssertTrue(page(1).waitForExistence(timeout: 5))
        capture("Inner spread")
        XCTAssertTrue(page(2).waitForExistence(timeout: 5))
        let inner = app.windows.firstMatch.frame
        let storyAspect: CGFloat = 1200.0 / 1660
        let spreadHeight = min(inner.height, inner.width / (2 * storyAspect))
        for frame in [page(1).frame, page(2).frame] {
            XCTAssertEqual(frame.height, spreadHeight, accuracy: 1)
            XCTAssertEqual(frame.width, spreadHeight * storyAspect, accuracy: 1)
            XCTAssertEqual(frame.midY, inner.midY, accuracy: 1)
        }
        XCTAssertEqual(page(2).frame.maxX, inner.midX, accuracy: 1)
        XCTAssertEqual(page(1).frame.minX, inner.midX, accuracy: 1)
        let original = page(2).frame
        point(0.4).doubleTap()
        for _ in 0..<20 {
            if page(2).frame.width > original.width * 1.5 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertGreaterThan(page(2).frame.width, original.width * 1.5)
        XCTAssertEqual(page(1).frame.width, page(2).frame.width, accuracy: 1)
        XCTAssertEqual(page(2).frame.maxX, page(1).frame.minX, accuracy: 1)
        capture("Shared zoom")
        let spine = page(1).frame.minX
        point(0.8).press(forDuration: 0.1, thenDragTo: point(0.2))
        XCTAssertLessThan(page(1).frame.minX, spine - 50)
        XCTAssertEqual(page(2).frame.maxX, page(1).frame.minX, accuracy: 1)
        capture("Panned across spine")
        point(0.4).doubleTap()
        XCTAssertTrue(page(2).wait(for: \.frame, toEqual: original, timeout: 3))
        let left = page(2).coordinate(withNormalizedOffset: .init(dx: 0.08, dy: 0.8))
        let right = page(1).coordinate(withNormalizedOffset: .init(dx: 0.86, dy: 0.7))
        left.press(forDuration: 0.1, thenDragTo: right)
        XCTAssertTrue(page(3).waitForExistence(timeout: 5))
        capture("After drag")
        hinge.angle = 0
        XCTAssertTrue(page(4).waitForNonExistence(timeout: 6))
        XCTAssertTrue(page(3).waitForExistence(timeout: 6))
        capture("Outer page")
        let single = page(3)
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(single.frame.midX, window.midX, accuracy: 1)
        let width = min(window.width, window.height * storyAspect)
        XCTAssertEqual(single.frame.height, width / storyAspect, accuracy: 1)
        XCTAssertEqual(single.frame.width, width, accuracy: 1)
        let start = single.coordinate(withNormalizedOffset: .init(dx: 0.07, dy: 0.8))
        let end = single.coordinate(withNormalizedOffset: .init(dx: 0.95, dy: 0.6))
        start.press(forDuration: 0.15, thenDragTo: end)
        XCTAssertTrue(page(4).waitForExistence(timeout: 5))
        capture("Single turn")
        hinge.angle = .pi
        XCTAssertTrue(page(3).waitForExistence(timeout: 6))
        XCTAssertTrue(page(4).waitForExistence(timeout: 6))
        XCTAssertEqual(page(3).frame.height, spreadHeight, accuracy: 1)
        capture("Reopened")
    }
    #endif
}
