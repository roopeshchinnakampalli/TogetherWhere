import XCTest

/// Opens every page on an iPad with the sample trip, taps through the panel, and saves pictures to the folder in SHOTS.
final class PadTests: XCTestCase {
    private let app = XCUIApplication()
    private let folder = ProcessInfo.processInfo.environment["SHOTS"]

    override func setUp() { continueAfterFailure = true }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    private func open(_ screen: String, demo: Bool = true, wait: Double = 3) {
        app.launchArguments = (demo ? ["-demo"] : []) + ["-screen", screen]
        app.launch()
        // Apple Maps loads its map from the network
        Thread.sleep(forTimeInterval: wait)
    }

    private func shoot(_ name: String) {
        guard let folder else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).png"))
    }

    private func turn(_ way: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = way
        Thread.sleep(forTimeInterval: 1)
    }

    /// Every picture to pick from is there, in two rows of the same size
    private func checkCovers() {
        let first = app.buttons["Beach"].firstMatch.frame, last = app.buttons["Countryside"].firstMatch.frame
        XCTAssertGreaterThan(last.width, 50)
        XCTAssertEqual(first.width, last.width, accuracy: 2)
        XCTAssertGreaterThan(last.minY, first.maxY)
    }

    /// The largest and the smallest iPad. The name of the one it runs on is in SIZE.
    func testSizes() {
        let size = ProcessInfo.processInfo.environment["SIZE"] ?? "size"
        for (way, name) in [(UIDeviceOrientation.portrait, "tall"), (.landscapeLeft, "wide")] {
            turn(way)
            for screen in ["trips", "trip", "dates", "places", "costs", "bookings", "create"] {
                open(screen)
                if screen == "create" { checkCovers() }
                shoot("\(size)-\(name)-\(screen)")
            }
        }
    }

    private func row(_ start: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }

    func testSideways() {
        turn(.landscapeLeft)
        for screen in ["welcome", "trips", "first", "new", "trip", "today", "dates", "dateset", "places", "picked", "things", "ideas", "idea", "costs", "settle", "people", "photos", "bookings", "house", "packing",
                       "account", "notifications", "create", "ready", "join", "suggest", "cost", "answer", "matches", "chat", "booking", "age"] {
            open(screen, demo: screen != "welcome")
            if screen == "create" { checkCovers() }
            shoot("wide-\(screen)")
        }
    }

    func testUpright() {
        turn(.portrait)
        for screen in ["welcome", "trips", "trip", "dates", "places", "costs", "people", "ideas", "bookings", "account", "create", "settle"] {
            open(screen, demo: screen != "welcome")
            shoot("tall-\(screen)")
        }
    }

    /// The simulator is set to dark before this one
    func testDark() {
        turn(.landscapeLeft)
        for screen in ["trips", "trip", "dates", "places", "costs", "create"] {
            open(screen)
            shoot("dark-\(screen)")
        }
    }

    /// The panel stays while its pages open beside it
    func testPanel() {
        turn(.landscapeLeft)
        open("trips")
        row("Spring getaway").exists ? row("Spring getaway").tap() : app.staticTexts["Spring getaway"].firstMatch.tap()
        XCTAssertTrue(row("Pick dates").waitForExistence(timeout: 5))
        row("Pick dates").tap()
        XCTAssertTrue(app.staticTexts["When are you free?"].waitForExistence(timeout: 5))
        XCTAssertTrue(row("Pick dates").isSelected)
        row("Packing").tap()
        XCTAssertTrue(app.navigationBars["Packing"].waitForExistence(timeout: 5))
        XCTAssertTrue(row("Packing").isSelected)
        XCTAssertFalse(row("Pick dates").isSelected)
        shoot("taps-packing")
        app.buttons["Close and show the map"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertFalse(row("Packing").isSelected)
        XCTAssertFalse(app.buttons["Close and show the map"].exists)
        shoot("taps-closed")
        row("Pick dates").tap()
        Thread.sleep(forTimeInterval: 1)
        turn(.portrait)
        XCTAssertTrue(app.staticTexts["When are you free?"].exists, "turning keeps the page")
        Thread.sleep(forTimeInterval: 1.5)
        shoot("taps-turned")
        app.buttons["All trips"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Your account"].waitForExistence(timeout: 5))
        shoot("taps-back")
        app.buttons["Your account"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Close and show the map"].waitForExistence(timeout: 5))
        shoot("taps-account")
    }

    /// Makes the window smaller by its corner. It stays in the middle, so its other side moves too. Only works once after opening the app.
    private func shrink(to width: CGFloat) {
        let corner = app.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -8, dy: -8))
        corner.press(forDuration: 0.15, thenDragTo: corner.withOffset(CGVector(dx: (width - app.windows.firstMatch.frame.width) / 2, dy: -60)), withVelocity: 400, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 2)
        print("WINDOW \(app.windows.firstMatch.frame)")
    }

    private func openTrip() {
        row("Spring getaway").exists ? row("Spring getaway").tap() : app.staticTexts["Spring getaway"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 2)
    }

    /// Still large enough for the panel, which makes room for the window's buttons
    func testLargeWindow() {
        turn(.landscapeLeft)
        open("trips")
        shrink(to: 900)
        XCTAssertGreaterThan(app.windows.firstMatch.frame.width, 700)
        shoot("window-large")
        XCTAssertTrue(app.buttons["Your account"].isHittable)
        openTrip()
        shoot("window-large-trip")
        XCTAssertTrue(app.buttons["All trips"].isHittable)
        row("Pick a place").tap()
        Thread.sleep(forTimeInterval: 2)
        shoot("window-large-places")
    }

    /// The layout of an iPhone, beside the window's own buttons
    func testSmallWindow() {
        turn(.landscapeLeft)
        open("trips")
        shrink(to: 400)
        XCTAssertLessThan(app.windows.firstMatch.frame.width, 700)
        shoot("window-trips")
        openTrip()
        shoot("window-trip")
        row("Pick a place").tap()
        Thread.sleep(forTimeInterval: 2)
        shoot("window-places")
    }
}
