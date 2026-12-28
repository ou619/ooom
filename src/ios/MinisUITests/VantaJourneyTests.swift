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
        let follow = app.buttons["展开工具调用"].firstMatch
        show(follow)
        for title in ["本周更新", "逐项对比", "Token 用量（示例）"] {
            show(app.staticTexts[title].firstMatch)
        }
        capture("cards")
        app.swipeDown()
        capture("scrolled")
        app.swipeUp()
        let before = composer.value as? String
        XCTAssertNotEqual(before, "展开工具调用")
        tap(follow)
        let filled = app.textViews.matching(NSPredicate(format: "identifier == %@ AND value == %@", "composerTextView", "展开工具调用")).firstMatch
        show(filled)
        capture("prefill")
        back(app)
        show(plain)
        XCTAssertTrue(composer.waitForNonExistence(timeout: 6))
        capture("return")
    }

    @MainActor private func show(_ e: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: 20), "missing \(e)", file: file, line: line)
    }
    @MainActor private func tap(_ e: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        show(e, file: file, line: line)
        XCTAssertTrue(e.wait(for: \.isHittable, toEqual: true, timeout: 6), file: file, line: line)
        e.tap()
    }
    @MainActor private func back(_ app: XCUIApplication) {
        let barBack = app.buttons["BackButton"].firstMatch
        for (i, e) in app.buttons.matching(identifier: "BackButton").allElementsBoundByIndex.enumerated() {
            print("VANTA_BACK \(i) \(e.frame)")
        }
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "backtree-debug"
        tree.lifetime = .keepAlways
        add(tree)
        tap(barBack.exists ? barBack : app.navigationBars.buttons.element(boundBy: 0))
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
