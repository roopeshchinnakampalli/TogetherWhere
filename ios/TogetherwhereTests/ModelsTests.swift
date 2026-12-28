import SwiftUI
import XCTest
@testable import Togetherwhere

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
          "places":[{"id":"p","name":"Acadia","votes":[{"member_id":"a"}],"trip_id":"t","created_at":"2026-12-25T11:44:29+00:00","suggested_by":"a","region":"Maine, United States","lat":44.359,"lon":-68.24,"cover":"lake","matched":true,"cost_cents":41000},
                    {"id":"q","name":"Grandma's","votes":[],"trip_id":"t","created_at":"2026-12-25T11:44:29+00:00","suggested_by":"a","region":null,"lat":null,"lon":null,"cover":null,"matched":false,"cost_cents":null}],
          "costs":[{"id":"c","what":"Van","shares":[{"member_id":"a","share_cents":1001}],"paid_by":"a","trip_id":"t","added_by":"a","created_at":"2026-12-25T11:44:29+00:00","amount_cents":1001}],
          "payments":[],
          "answers":[{"moods":["Hiking"],"member_id":"a"}],
          "searches":[{"id":"s","kind":"places","status":"done","place_id":null,"created_at":"2026-12-28T16:22:26.278231+00:00"}],
          "ideas":[{"id":"i","lat":43.9,"lon":-69.8,"know":"Cold.","name":"Bath","cover":"lake","region":"Maine, United States","reasons":[{"text":"Trails","members":["a"]}],"trip_id":"t","place_id":null,"position":1,"search_id":"s","cost_cents":41000}],
          "activities":[{"id":"k","why":"","fits":[],"name":"Kayak","town":"","cover":"camping","price":"","votes":[{"member_id":"a"}],"trip_id":"t","website":null,"added_by":"a","duration":"","on_dates":"","place_id":"p","created_at":"2026-12-28T16:22:26.284223+00:00"}]}]
        """#
        let trip = try XCTUnwrap(JSONDecoder().decode([Trip].self, from: Data(json.utf8)).first)
        XCTAssertEqual(trip.place?.name, "Acadia")
        XCTAssertEqual(trip.place?.lat, 44.359)
        XCTAssertNil(trip.places[1].lat)
        XCTAssertEqual(trip.organizer?.name, "Ana")
        XCTAssertTrue(trip.people[0].isFree("2030-04-10"))
        XCTAssertEqual(trip.costs[0].shares[0].cents, 1001)
        XCTAssertEqual(trip.newestIdeas.map(\.name), ["Bath"])
        XCTAssertEqual(trip.newestIdeas[0].reasons[0].members, ["a"])
        XCTAssertEqual(trip.answered.map(\.name), ["Ana"])
        XCTAssertTrue(trip.todoSet)
    }

    func testATripCountsWhatIsSet() throws {
        let trips = try XCTUnwrap(Demo.everything.2)
        XCTAssertEqual(trips.map(\.setCount), [1, 5])
        var lake = trips[1]
        lake.payments.removeLast()
        XCTAssertFalse(lake.costsSet, "someone still owes")
        lake.costs = []
        lake.payments = []
        XCTAssertFalse(lake.costsSet, "no costs yet")
    }

    func testSearches() throws {
        func search(_ status: String, _ secondsAgo: Double) -> MatchSearch {
            MatchSearch(id: "s", kind: .places, status: status, createdAt: Date(timeIntervalSinceNow: -secondsAgo).ISO8601Format().replacingOccurrences(of: "Z", with: ".278231+00:00"))
        }
        XCTAssertTrue(search("running", 60).isRunning)
        XCTAssertFalse(search("running", 400).isRunning, "the server gave up")
        XCTAssertFalse(search("done", 1).isRunning)

        // Right after a search starts, the trip on screen can be older than the search
        var trip = try XCTUnwrap(Demo.everything.2?.first)
        trip.searches = []
        XCTAssertEqual(trip.progress("s"), .looking, "a search we haven't loaded yet didn't fail")
        trip.searches = [MatchSearch(id: "older", kind: .places, status: "done", createdAt: "2026-12-01T10:00:00+00:00")]
        XCTAssertEqual(trip.progress("s"), .looking, "an older search isn't the answer")
        trip.searches = [search("running", 5)]
        XCTAssertEqual(trip.progress("s"), .looking)
        trip.searches = [search("done", 5)]
        XCTAssertEqual(trip.progress("s"), .worked)
        trip.searches = [search("failed", 5)]
        XCTAssertEqual(trip.progress("s"), .failed)
        trip.searches = [search("running", 400)]
        XCTAssertEqual(trip.progress("s"), .failed, "the server gave up")
    }

    func testWording() {
        XCTAssertEqual(nameList(["You"]), "you")
        XCTAssertEqual(nameList(["Maya", "Dev", "You"]), "Maya, Dev and you")
        XCTAssertEqual(plural(1, "search", "searches"), "1 search")
        XCTAssertEqual(plural(2, "search", "searches"), "2 searches")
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
