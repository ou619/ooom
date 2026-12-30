import XCTest

#if targetEnvironment(simulator)
final class VantaJourneyTests: XCTestCase {
    @MainActor
    func testHomeSettingsChat() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-launchScreen", "3", "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "--vanta-ui-fixture"]
        app.launch()
        defer { capture("last-state") }

        let settings = app.buttons["vanta.home.settings"].firstMatch
        let tools = app.buttons["vanta.settings.tools"].firstMatch
        let browser = app.switches["vanta.tool.browser_use"].firstMatch
        let providers = app.buttons["vanta.settings.providers"].firstMatch
        let done = app.buttons["vanta.settings.done"].firstMatch
        let composer = app.textViews["composerTextView"].firstMatch
        let plain = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "V6 Plain")).firstMatch
        let cards = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "V6 Cards")).firstMatch
        show(cards)
        show(plain)
        dismissSystemAlert()
        capture("home")
        tap(app.buttons["vanta.home.soul"].firstMatch)
        let icon = app.buttons["Change icon"].firstMatch
        show(icon)
        capture("soul")
        back(app)
        show(providers)
        XCTAssertTrue(icon.waitForNonExistence(timeout: 6))
        tap(done)
        show(cards)
        tap(settings)
        show(providers)
        show(tools)
        XCTAssertFalse(browser.exists)
        capture("settings")
        tap(tools)
        show(browser)
        capture("tools")
        // Artwork is 96x48: tap outside the old 71x30 box on all four sides.
        let row = browser.frame
        print("VANTA_SWITCH \(row)")
        let centerX = row.width > 120 ? row.maxX - 35.5 : row.midX
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for (dx, dy) in [(-42.0, 0.0), (42.0, 0.0), (0.0, -20.0), (0.0, 20.0)] {
            let before = browser.value as? String
            XCTAssertNotNil(before)
            origin.withOffset(CGVector(dx: centerX + dx, dy: row.midY + dy)).tap()
            let flipped = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value != %@", before ?? ""), object: browser)
            XCTAssertEqual(XCTWaiter.wait(for: [flipped], timeout: 4), .completed, "switch edge \(dx),\(dy)")
        }
        back(app)
        show(providers)
        XCTAssertTrue(browser.waitForNonExistence(timeout: 6))
        tap(providers)
        show(app.staticTexts["No providers configured"].firstMatch)
        capture("providers")
        back(app)
        show(tools)
        tap(done)
        show(cards)
        tap(plain)
        show(composer)
        let marker = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "Plain response marker", "Plain response marker")
        show(app.descendants(matching: .any).matching(marker).firstMatch)
        capture("plain")
        back(app)
        show(cards)
        XCTAssertTrue(composer.waitForNonExistence(timeout: 6))
        tap(cards)
        show(composer)
        let prompt = "展开工具调用"
        let followQuery = app.buttons.matching(NSPredicate(format: "label == %@", prompt))
        show(followQuery.firstMatch)
        for title in ["本周更新", "逐项对比", "Token 用量（示例）"] {
            show(app.staticTexts[title].firstMatch)
        }
        capture("cards")
        app.swipeDown()
        capture("scrolled")
        app.swipeUp()
        // Re-resolve after cell reuse. An offscreen copy can still exist in AX.
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "followtree-debug"
        tree.lifetime = .keepAlways
        add(tree)
        let follow = followQuery.firstMatch
        show(follow)
        XCTAssertEqual(followQuery.count, 1, "ambiguous follow-up after scrolling")
        show(composer)
        let before = composer.value as? String
        XCTAssertNotEqual(before, prompt)
        tapVisible(follow, in: app, above: composer)
        let filled = app.textViews.matching(NSPredicate(format: "identifier == %@ AND value == %@", "composerTextView", prompt)).firstMatch
        show(filled)
        capture("prefill")
        // Four edges. The neighbor button rewrites the text first, so a
        // missed edge tap cannot pass on the previous value.
        let other = app.buttons["记忆改了哪里"].firstMatch
        func holds(_ text: String) -> XCUIElement {
            app.textViews.matching(NSPredicate(format: "identifier == %@ AND value == %@", "composerTextView", text)).firstMatch
        }
        for (x, y) in [(0.5, 0.1), (0.5, 0.9), (0.06, 0.5), (0.94, 0.5)] {
            other.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            show(holds("记忆改了哪里"))
            follow.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
            XCTAssertTrue(holds(prompt).waitForExistence(timeout: 6), "edge miss \(x),\(y)")
        }
        back(app)
        show(plain)
        XCTAssertTrue(composer.waitForNonExistence(timeout: 6))
        capture("return")
        // Settings and chat-layer sampling paused while the canvas A/B runs.
        sampleLongChatScroll(app, tag: "warm", sync: false)
        sampleLongChatScroll(app, tag: "a1", sync: false)
        sampleLongChatScroll(app, tag: "b1", sync: true)
        sampleLongChatScroll(app, tag: "b2", sync: true)
        sampleLongChatScroll(app, tag: "a2", sync: false)
    }

    /// Log only: scroll the card chat once per switched-off layer.
    @MainActor private func sampleChatScroll(_ app: XCUIApplication) {
        let base = app.launchArguments.filter { $0 != "--vanta-no-panel-layer" }
        for name in ["none", "all"] {
            app.terminate()
            app.launchArguments = base + ["--vanta-off-\(name)", "--vanta-scroll-dump=scroll-\(name).json"]
            app.launch()
            dismissSystemAlert()
            tap(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "V6 Cards")).firstMatch)
            show(app.textViews["composerTextView"].firstMatch)
            for _ in 0..<6 {
                app.swipeDown(velocity: .fast)
                app.swipeUp(velocity: .fast)
            }
            let probe = app.staticTexts["fpsData"].firstMatch
            let reading = probe.waitForExistence(timeout: 3) ? probe.label : "unreadable"
            print("VANTA_FPS page=chat off=\(name) \(reading)")
            Thread.sleep(forTimeInterval: 12)
        }
    }

    /// Scroll the 60-message chat for the canvas A/B; sync draws canvases synchronously. Fails if the chat cannot be opened.
    @MainActor private func sampleLongChatScroll(_ app: XCUIApplication, tag: String, sync: Bool) {
        let mark = "VANTA_AB_\(tag)"
        app.terminate()
        app.launchArguments = app.launchArguments.filter {
            !$0.hasPrefix("--vanta-off-") && $0 != "--vanta-no-panel-layer" && !$0.hasPrefix("--vanta-scroll-dump=")
                && $0 != "--vanta-long-fixture" && $0 != "--vanta-sync-canvas"
        } + ["--vanta-long-fixture", "--vanta-scroll-dump=scroll-\(tag).json"] + (sync ? ["--vanta-sync-canvas"] : [])
        app.launch()
        dismissSystemAlert()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "V6 Long")).firstMatch
        guard row.waitForExistence(timeout: 20), row.wait(for: \.isHittable, toEqual: true, timeout: 6) else {
            XCTFail("\(mark) skip: row not hittable")
            return
        }
        row.tap()
        guard app.textViews["composerTextView"].firstMatch.waitForExistence(timeout: 20) else {
            XCTFail("\(mark) skip: composer missing")
            return
        }
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS Z"
        let beginAt = Date()
        print("\(mark) begin \(clock.string(from: beginAt))")
        for _ in 0..<8 { app.swipeDown(velocity: .fast) }
        for _ in 0..<8 { app.swipeUp(velocity: .fast) }
        for _ in 0..<8 {
            app.swipeDown(velocity: .fast)
            app.swipeUp(velocity: .fast)
        }
        let pad = 18 - Date().timeIntervalSince(beginAt)
        if pad > 0 { Thread.sleep(forTimeInterval: pad) }
        let endAt = Date()
        print("\(mark) end \(clock.string(from: endAt))")
        print("\(mark) window \(String(format: "%.1f", endAt.timeIntervalSince(beginAt)))")
        let probe = app.staticTexts["fpsData"].firstMatch
        let reading = probe.waitForExistence(timeout: 3) ? probe.label : "unreadable"
        print("VANTA_FPS page=\(tag) off=none \(reading)")
        Thread.sleep(forTimeInterval: 12)
    }

    /// Log only: settings scroll with the panel layer on and off, two rounds each.
    @MainActor private func sampleSettingsScroll(_ app: XCUIApplication) {
        let base = app.launchArguments
        for off in [false, true, false, true] {
            app.terminate()
            app.launchArguments = off ? base + ["--vanta-no-panel-layer"] : base
            app.launch()
            dismissSystemAlert()
            tap(app.buttons["vanta.home.settings"].firstMatch)
            show(app.buttons["vanta.settings.tools"].firstMatch)
            for _ in 0..<6 {
                app.swipeUp(velocity: .fast)
                app.swipeDown(velocity: .fast)
            }
            let probe = app.staticTexts["fpsData"].firstMatch
            let reading = probe.waitForExistence(timeout: 3) ? probe.label : "unreadable"
            print("VANTA_FPS layer=\(off ? "off" : "on") \(reading)")
        }
    }

    @MainActor private func show(_ e: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: 20), "missing \(e)", file: file, line: line)
    }
    @MainActor private func tap(_ e: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        show(e, file: file, line: line)
        XCTAssertTrue(e.wait(for: \.isHittable, toEqual: true, timeout: 6), file: file, line: line)
        e.tap()
    }
    @MainActor private func tapVisible(_ button: XCUIElement, in app: XCUIApplication,
                                       above composer: XCUIElement) {
        let rect = button.frame
        print("VANTA_FOLLOW \(rect) composer=\(composer.frame)")
        XCTAssertFalse(rect.isEmpty)
        XCTAssertTrue(app.frame.contains(rect), "follow-up outside viewport")
        XCTAssertLessThanOrEqual(rect.maxY, composer.frame.minY, "follow-up hidden under composer")
        // AX can't resolve an activation point here; send a real touch at the
        // center. The caller still requires the exact prefilled text.
        show(button)
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
    @MainActor private func back(_ app: XCUIApplication) {
        let candidates = app.navigationBars.buttons.matching(identifier: "BackButton")
        let barBack = candidates.firstMatch
        show(barBack)
        for (i, e) in candidates.allElementsBoundByIndex.enumerated() {
            print("VANTA_BACK \(i) \(e.frame)")
        }
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "backtree-debug"
        tree.lifetime = .keepAlways
        add(tree)
        XCTAssertEqual(candidates.count, 1, "ambiguous navigation back button")
        // Real touch at the center: AX can fail to resolve an activation
        // point here. Callers still check that the page changed.
        barBack.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
    @MainActor private func capture(_ name: String) {
        let item = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        item.name = "vanta-" + name
        item.lifetime = .keepAlways
        add(item)
        XCTAssertFalse(systemAlert.exists, "system alert covers \(name)")
    }

    @MainActor private var systemAlert: XCUIElement {
        XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
    }

    @MainActor private func dismissSystemAlert() {
        guard systemAlert.waitForExistence(timeout: 8) else { return }
        tap(systemAlert.buttons["Don’t Allow"].firstMatch)
        XCTAssertTrue(systemAlert.waitForNonExistence(timeout: 6))
    }
}
#endif
