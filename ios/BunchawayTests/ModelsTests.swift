import SwiftUI
import XCTest
@testable import Bunchaway

final class ModelsTests: XCTestCase {
    func testInitialsUseJustEnoughLetters() {
        XCTAssertEqual(initials(["Maya", "Dev", "Mia", "Sofia"]), ["Ma", "D", "Mi", "S"])
        XCTAssertEqual(initials(["Sam", "Sam"]), ["Sam", "Sam"])
        XCTAssertEqual(initials(["ana"]), ["A"])
    }

    func testAmountsAreReadInCents() {
        XCTAssertEqual(parseCents("12.5"), 1250)
        XCTAssertEqual(parseCents("12,50"), 1250)
        XCTAssertEqual(parseCents(".05"), 5)
        XCTAssertEqual(parseCents("7."), 700)
        for bad in ["", ".", "0", "0.00", "abc", "-5", "1.234", "1234567"] { XCTAssertNil(parseCents(bad), bad) }
    }

    func testAnUnevenSplitLosesNothing() {
        XCTAssertEqual(evenShares(10000, 3), [3334, 3333, 3333])
        XCTAssertEqual(evenShares(1, 4).reduce(0, +), 1)
    }

    func testDays() {
        XCTAssertEqual(Day.adding(3, to: "2027-04-29"), "2027-05-02")
        XCTAssertEqual(Day.string(Day.date("2028-02-29")), "2028-02-29")
        XCTAssertEqual(Day.number("2027-04-15"), 15)
    }

    /// The shape the database sends, taken from a real response
    func testReadsATripFromTheServer() throws {
        let json = #"""
        [{"id":"t","name":"Test","cover":"lake","nights":2,"currency":"USD","invite_code":"AUGKFU","start_date":"2030-04-10","place_id":"p","created_at":"2026-12-25T11:44:29+00:00",
          "members":[{"id":"a","name":"Ana","role":"organizer","left_at":null,"removed":false,"trip_id":"t","user_id":"u","free_days":[{"day":"2030-04-10"}],"joined_at":"2026-12-25T11:44:29+00:00"}],
          "places":[{"id":"p","name":"Acadia","votes":[{"member_id":"a"}],"trip_id":"t","created_at":"2026-12-25T11:44:29+00:00","suggested_by":"a","region":"Maine, United States","lat":44.359,"lon":-68.24,"cover":"lake"},
                    {"id":"q","name":"Grandma's","votes":[],"trip_id":"t","created_at":"2026-12-25T11:44:29+00:00","suggested_by":"a","region":null,"lat":null,"lon":null,"cover":null}],
          "costs":[{"id":"c","what":"Van","shares":[{"member_id":"a","share_cents":1001}],"paid_by":"a","trip_id":"t","added_by":"a","created_at":"2026-12-25T11:44:29+00:00","amount_cents":1001}],
          "payments":[]}]
        """#
        let trip = try XCTUnwrap(JSONDecoder().decode([Trip].self, from: Data(json.utf8)).first)
        XCTAssertEqual(trip.place?.name, "Acadia")
        XCTAssertEqual(trip.place?.lat, 44.359)
        XCTAssertNil(trip.places[1].lat)
        XCTAssertEqual(trip.organizer?.name, "Ana")
        XCTAssertTrue(trip.people[0].isFree("2030-04-10"))
        XCTAssertEqual(trip.costs[0].shares[0].cents, 1001)
    }

    func testATripCountsWhatIsSet() throws {
        let trips = try XCTUnwrap(Demo.everything.2)
        XCTAssertEqual(trips.map(\.setCount), [1, 4])
        var lake = trips[1]
        lake.payments.removeLast()
        XCTAssertFalse(lake.costsSet, "someone still owes")
        lake.costs = []
        lake.payments = []
        XCTAssertFalse(lake.costsSet, "no costs yet")
    }

    /// The map needs both files, and every color filled in
    func testTheMapIsInTheApp() throws {
        XCTAssertNotNil(Bundle.main.url(forResource: "world", withExtension: "pmtiles"))
        for scheme in [ColorScheme.light, .dark] {
            let text = try String(contentsOf: try XCTUnwrap(WorldMap.style(scheme)), encoding: .utf8)
            XCTAssertNoThrow(try JSONSerialization.jsonObject(with: Data(text.utf8)))
            XCTAssertNil(text.firstMatch(of: /\{[a-z]+\}/), "a color is missing")
        }
    }
}
