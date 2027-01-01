import XCTest

/// Opens every page on an iPad with the sample trip, taps through the panel, and saves pictures to the folder in SHOTS.
final class PadTests: XCTestCase {
    private let app = XCUIApplication()
    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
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

    private func row(_ start: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }

    func testSideways() {
        turn(.landscapeLeft)
        for screen in ["welcome", "trips", "first", "new", "trip", "today", "dates", "dateset", "places", "picked", "things", "ideas", "idea", "costs", "settle", "people", "photos", "bookings", "house", "packing",
                       "account", "notifications", "create", "ready", "join", "suggest", "cost", "answer", "matches", "chat", "booking", "age"] {
            open(screen, demo: screen != "welcome")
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
        app.buttons["All trips"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Your account"].waitForExistence(timeout: 5))
        app.buttons["Your account"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Close and show the map"].waitForExistence(timeout: 5))
        shoot("taps-account")
    }

    /// A small window has the layout of an iPhone, beside the window's own buttons
    func testWindow() {
        turn(.landscapeLeft)
        open("trips")
        // The handle at the corner of the window
        for (frame, inset) in [(app, 8.0), (board, 8.0), (app, 14.0), (board, 3.0), (app, 20.0)] where app.windows.firstMatch.frame.width > 1000 {
            let corner = frame.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -inset, dy: -inset))
            corner.press(forDuration: 0.15, thenDragTo: corner.withOffset(CGVector(dx: -720, dy: -60)), withVelocity: 400, thenHoldForDuration: 0.3)
            Thread.sleep(forTimeInterval: 2)
            print("WINDOW \(inset) \(app.windows.firstMatch.frame)")
        }
        shoot("window-trips")
        for screen in ["trip", "places", "costs"] {
            open(screen)
            shoot("window-\(screen)")
        }
        open("trip")
        print("WINDOW \(app.windows.firstMatch.frame)")
    }
}
