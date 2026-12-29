import XCTest

/// Review only: Apple's own accessibility audit on each screen with sample trips, and a walk through the app.
final class AuditTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    func testAudit() throws {
        for screen in ["welcome", "first", "trips", "create", "join", "people", "trip", "dates", "dateset", "places", "suggest", "picked", "answer", "consent", "group", "matches", "things", "ideas", "idea", "costs", "cost", "settle", "pay", "square", "account", "allset"] {
            let app = XCUIApplication()
            app.launchArguments = (screen == "welcome" ? [] : ["-demo"]) + ["-screen", screen]
            app.launch()
            sleep(4)
            do {
                try app.performAccessibilityAudit { issue in
                    let e = issue.element
                    print("AUDIT|\(screen)|\(issue.auditType.rawValue)|\(issue.compactDescription)|\(e?.elementType.rawValue ?? 0)|\(e?.label ?? "-")|\(e.map { "\($0.frame)" } ?? "-")")
                    return true
                }
                print("AUDITED|\(screen)")
            } catch { print("AUDITERR|\(screen)|\(error)") }
        }
    }

    func testWalk() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        sleep(3)
        func say(_ what: String, _ good: Bool) { print("WALK|\(good ? "ok" : "NO")|\(what)") }
        app.buttons["Start a trip"].firstMatch.tap(); sleep(1)
        say("Start a trip opens", app.staticTexts["Name your trip"].exists)
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); sleep(1)
        say("Start a trip closes by swiping down", !app.staticTexts["Name your trip"].exists)
        if app.buttons["Close"].exists { app.buttons["Close"].tap(); sleep(1) }
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Spring getaway'")).firstMatch.tap(); sleep(1)
        say("Trip opens", app.staticTexts["Spring getaway"].exists)
        let title = app.staticTexts["Spring getaway"].firstMatch
        let before = title.frame.minY
        title.press(forDuration: 0.1, thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.9)).referencedElement); sleep(1)
        title.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: title.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 14))); sleep(1)
        say("Trip card stays down after dragging it (from \(before) to \(title.frame.minY))", title.frame.minY > before + 40)
        for (stop, expect) in [("5 people in", "Invite friends"), ("Pick a place", "Where to?"), ("Things to do", "Things to do"), ("owed", "Shared costs")] {
            let b = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", stop)).firstMatch
            if b.exists { b.tap(); sleep(1); say("\(stop) opens \(expect)", app.staticTexts[expect].firstMatch.exists)
                app.navigationBars.buttons.firstMatch.tap(); sleep(1); say("Back from \(stop)", app.staticTexts["Pick dates"].exists)
            } else { say("\(stop) found", false) }
        }
        app.buttons["See the calendar"].tap(); sleep(1)
        app.buttons["Set dates"].tap(); sleep(1)
        say("Set dates sheet opens", app.navigationBars["Set the dates"].exists)
        app.navigationBars["Set the dates"].buttons["Close"].tap(); sleep(1)
        app.navigationBars.buttons.firstMatch.tap(); sleep(1)
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'owed'")).firstMatch.tap(); sleep(1)
        app.buttons["Add a cost"].tap(); sleep(1)
        app.buttons["Add cost"].tap(); sleep(1)
        say("Empty cost is refused with a reason", app.staticTexts["Enter an amount first."].exists)
        app.buttons["Close"].tap(); sleep(1)
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Park passes'")).firstMatch.tap(); sleep(1)
        app.buttons["Delete cost"].tap(); sleep(1)
        say("Deleting a cost asks first", app.alerts.count > 0 || app.sheets.count > 0)
    }
}
