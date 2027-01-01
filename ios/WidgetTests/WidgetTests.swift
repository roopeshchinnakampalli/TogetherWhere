import XCTest

/// Puts the widget on a simulator's Home Screen the way a person does, and takes pictures. Needs SHOTS, a folder for them.
final class WidgetTests: XCTestCase {
    private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private var folder: String? { ProcessInfo.processInfo.environment["SHOTS"] }

    override func setUp() { continueAfterFailure = false }

    private func shoot(_ name: String) {
        guard let folder else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("home-\(name).png"))
    }

    private func wait(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    /// Small, medium and large, one after the other
    func testOnTheHomeScreen() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-screen", "trips"]
        app.launch()
        wait(4)
        XCUIDevice.shared.press(.home)
        wait(2)
        for (i, size) in ["small", "medium", "large"].enumerated() {
            // Just after it was installed, the phone may not offer it yet
            var isAdded = add(size: i)
            for _ in 1...10 where !isAdded {
                XCUIDevice.shared.press(.home)
                wait(30)
                XCUIDevice.shared.press(.home)
                wait(2)
                isAdded = add(size: i)
            }
            if !isAdded { print(home.debugDescription) }
            XCTAssert(isAdded, "the \(size) widget can't be added")
            wait(4)
            shoot(size)
        }
        // A phone that was just started can take a while to ask the widget what it says
        for i in 1...4 where !home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'days to go'")).firstMatch.exists {
            wait(20)
            shoot("waited-\(i)")
        }
        XCTAssert(home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'days to go'")).firstMatch.exists, "the widget stays empty")
        // A tap opens the trip that the widget shows, and not just the app (whose icon has the same name)
        let widget = home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'days to go'")).allElementsBoundByIndex.last(where: \.isHittable)
        guard let widget else { return XCTFail("the widget can't be tapped") }
        print("Tapping \(widget.elementType.rawValue) \(widget.label) at \(widget.frame)")
        widget.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssert(app.wait(for: .runningForeground, timeout: 10), "the app doesn't open")
        wait(4)
        shoot("tapped")
        checkTrip(app, "tapped")
    }

    private func checkTrip(_ app: XCUIApplication, _ name: String) {
        // The next trip is only in the list. A simulator on a busy computer can take a while to draw the page.
        let list = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Holiday lights'")).firstMatch
        for i in 1...4 where list.exists {
            wait(5)
            shoot("\(name)-later-\(i)")
        }
        if list.exists { print(app.debugDescription) }
        XCTAssertFalse(list.exists, "the list of trips is showing, not the trip")
    }

    /// What a tap on the widget opens, without the widget
    func testLink() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-screen", "trips"]
        app.launch()
        wait(4)
        XCUIDevice.shared.press(.home)
        wait(2)
        XCUIDevice.shared.system.open(URL(string: "togetherwhere://trip/lake/trip")!)
        let allow = home.buttons["Open"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        XCTAssert(app.wait(for: .runningForeground, timeout: 10), "the app doesn't open")
        wait(4)
        shoot("link")
        checkTrip(app, "link")
    }

    /// False when a step of it isn't there
    private func add(size: Int) -> Bool {
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2.5)
        wait(1)
        shoot("step1-\(size)")
        let edit = home.buttons["Edit"]
        if edit.waitForExistence(timeout: 4) { edit.tap() }
        let add = home.buttons["Add Widget"]
        guard add.waitForExistence(timeout: 5) else { return false }
        add.tap()
        wait(3)
        let search = home.searchFields.firstMatch
        guard search.waitForExistence(timeout: 8) else { return false }
        search.tap()
        search.typeText("Together")
        wait(3)
        shoot("step2-\(size)")
        let found = home.cells.matching(NSPredicate(format: "label CONTAINS[c] 'Together'")).firstMatch
        let text = home.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'TogetherWR'")).firstMatch
        if found.waitForExistence(timeout: 5) { found.tap() } else if text.exists { text.tap() } else { return false }
        wait(3)
        for _ in 0..<size { home.swipeLeft(); wait(1.5) }
        shoot("gallery-\(size)")
        let place = home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
        guard place.waitForExistence(timeout: 5) else { return false }
        place.tap()
        wait(2)
        let done = home.buttons["Done"]
        if done.waitForExistence(timeout: 4) { done.tap() } else { XCUIDevice.shared.press(.home) }
        return true
    }
}
