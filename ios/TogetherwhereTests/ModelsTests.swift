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

    func testAgeLimitsByCountry() {
        XCTAssertEqual(Home.us.tooYoung(from: nil, to: 13), 13)
        XCTAssertEqual(Home.us.tooYoung(from: 0, to: 12), 13)
        XCTAssertNil(Home.us.tooYoung(from: 13, to: 18))
        XCTAssertNil(Home.other.tooYoung(from: 18, to: nil))
        XCTAssertNil(Home.us.tooYoung(from: nil, to: nil), "not shared")
        XCTAssertEqual(Home.india.tooYoung(from: 13, to: 18), 18)
        XCTAssertEqual(Home.india.tooYoung(from: 16, to: 17), 18)
        XCTAssertNil(Home.india.tooYoung(from: 18, to: nil))
    }

    func testInvites() throws {
        XCTAssertEqual(InviteCode.link("ABC234").absoluteString, "https://www.togetherwhere.com/join/ABC234")
        for link in ["https://www.togetherwhere.com/join/ABC234", "https://togetherwhere.com/join/abc234?from=text", "togetherwhere://join/ABC234"] {
            XCTAssertEqual(InviteCode.find(in: try XCTUnwrap(URL(string: link))), "ABC234", link)
        }
        for link in ["https://www.togetherwhere.com/help", "https://www.togetherwhere.com/join", "https://example.com/join/ABC234", "togetherwhere://join/ABC", "togetherwhere://other/ABC234"] {
            XCTAssertNil(InviteCode.find(in: try XCTUnwrap(URL(string: link))), link)
        }
        XCTAssertEqual(InviteCode.clean(" abc-234 "), "ABC234")
        XCTAssertEqual(InviteCode.clean("Join my trip \"Lake\" on Togetherwhere: https://www.togetherwhere.com/join/ABC234"), "ABC234")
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
          "members":[{"id":"a","name":"Ana","role":"organizer","left_at":null,"removed":false,"trip_id":"t","user_id":"u","free_days":[{"day":"2030-04-10"}],"pay":{"venmo":"ana-1","paypal":null,"upi":"ana@okaxis"},"joined_at":"2026-12-25T11:44:29+00:00"}],
          "places":[{"id":"p","name":"Acadia","votes":[{"member_id":"a"}],"trip_id":"t","created_at":"2026-12-25T11:44:29+00:00","suggested_by":"a","region":"Maine, United States","lat":44.359,"lon":-68.24,"cover":"lake","matched":true,"cost_cents":41000},
                    {"id":"q","name":"Grandma's","votes":[],"trip_id":"t","created_at":"2026-12-25T11:44:29+00:00","suggested_by":"a","region":null,"lat":null,"lon":null,"cover":null,"matched":false,"cost_cents":null}],
          "costs":[{"id":"c","what":"Van","shares":[{"member_id":"a","share_cents":1001}],"paid_by":"a","trip_id":"t","added_by":"a","created_at":"2026-12-25T11:44:29+00:00","amount_cents":1001}],
          "payments":[],
          "answers":[{"moods":["Hiking"],"member_id":"a"}],
          "searches":[{"id":"s","kind":"places","status":"done","place_id":null,"created_at":"2026-12-28T16:22:26.278231+00:00"}],
          "ideas":[{"id":"i","lat":43.9,"lon":-69.8,"know":"Cold.","name":"Bath","cover":"lake","region":"Maine, United States","reasons":[{"text":"Trails","members":["a"]}],"trip_id":"t","place_id":null,"position":1,"search_id":"s","cost_cents":41000}],
          "activities":[{"id":"k","why":"","fits":[],"name":"Kayak","town":"","cover":"camping","price":"","votes":[{"member_id":"a"}],"trip_id":"t","website":null,"added_by":"a","duration":"","on_dates":"","place_id":"p","created_at":"2026-12-28T16:22:26.284223+00:00"}],
          "chat_url":"https://t.me/+x",
          "photos":[{"id":"h","url":"https://photos.app.goo.gl/x","name":"Beach","trip_id":"t","added_by":"a","created_at":"2026-12-29T01:00:00+00:00"}],
          "bookings":[{"id":"b","kind":"flight","name":"Flight","trip_id":"t","added_by":"a","everyone":false,"end_day":null,"start_day":"2030-04-10","start_time":"08:05:00","confirmation":"","created_at":"2026-12-29T01:00:00+00:00"}],
          "packing":[{"id":"g","name":"Cooler","trip_id":"t","added_by":"a","brought_by":null,"created_at":"2026-12-29T01:00:00+00:00"}]}]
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
        XCTAssertEqual(trip.people[0].pay, PayNames(venmo: "ana-1", upi: "ana@okaxis"))
        XCTAssertEqual(trip.chatUrl, "https://t.me/+x")
        XCTAssertEqual(trip.photos[0].name, "Beach")
        XCTAssertEqual(trip.bookings[0].kind, .flight)
        XCTAssertEqual(Booking.time(trip.bookings[0].start), "08:05:00")
        XCTAssertNil(trip.packing[0].broughtBy)
    }

    func testFindsLinks() {
        XCTAssertEqual(WebLink.find(in: "Open this link to join my WhatsApp Group: https://chat.whatsapp.com/Abc"), "https://chat.whatsapp.com/Abc")
        XCTAssertEqual(WebLink.find(in: "See photos.Then go: https://t.me/+x"), "https://t.me/+x")
        XCTAssertEqual(WebLink.find(in: " photos.app.goo.gl/b3 "), "https://photos.app.goo.gl/b3")
        XCTAssertEqual(WebLink.find(in: "HTTP://a.example/x"), "https://a.example/x")
        for bad in ["", "hello", "javascript:alert(1)", "whatsapp://send", "https://", "https://localhost"] { XCTAssertNil(WebLink.find(in: bad), bad) }
        XCTAssertEqual(WebLink.service("https://chat.whatsapp.com/Abc"), "WhatsApp")
        XCTAssertEqual(WebLink.service("https://www.example.com/x"), "example.com")
        XCTAssertEqual(WebLink.service("https://noticloud.com/x"), "noticloud.com")
    }

    func testPaying() {
        XCTAssertEqual(PayNames.clean(" @maya-r "), "maya-r")
        XCTAssertEqual(PayNames.clean("https://paypal.me/mayar?x=1"), "mayar")
        XCTAssertNil(PayNames.clean(" @ "))
        let maya = PayNames(venmo: "maya-r", paypal: "mayar", upi: "98765@okaxis")
        XCTAssertNil(maya.problem)
        XCTAssertNotNil(PayNames(venmo: "maya r").problem)
        XCTAssertNotNil(PayNames(upi: "maya").problem)
        XCTAssertEqual(maya.venmoLink(1805, note: "Beach & sun")?.absoluteString, "https://venmo.com/maya-r?txn=pay&amount=18.05&note=Beach%20%26%20sun")
        XCTAssertEqual(maya.paypalLink(1805)?.absoluteString, "https://paypal.me/mayar/18.05USD")
        XCTAssertFalse(PayNames(venmo: "maya-r").works(for: "INR"))
        XCTAssertTrue(maya.works(for: "INR"))
    }

    func testRemindsOnlyFriendsWithoutDays() throws {
        var trip = try XCTUnwrap(Demo.everything.2?.first)
        let me = trip.people[0]
        XCTAssertEqual(trip.waitingFor(me), [])
        for i in trip.everyone.indices { trip.everyone[i].freeDays = [] }
        XCTAssertEqual(trip.waitingFor(me).map(\.name), ["Maya", "Dev", "Sofia", "Mia"])
        trip.startDate = "2027-04-15"
        XCTAssertEqual(trip.waitingFor(me), [], "the dates are set")
    }

    func testAPaymentCountsOnceConfirmed() throws {
        func read(_ more: String) throws -> Payment.State {
            let row = #"{"id":"p","from_member":"a","to_member":"b","amount_cents":5,"recorded_by":"a","created_at":"1""# + more + "}"
            return try JSONDecoder().decode(Payment.self, from: Data(row.utf8)).state
        }
        XCTAssertEqual(try read(#","confirmed_at":null,"declined_at":null"#), .waiting)
        XCTAssertEqual(try read(#","confirmed_at":"2","declined_at":null"#), .confirmed)
        XCTAssertEqual(try read(#","confirmed_at":null,"declined_at":"2""#), .declined)
        XCTAssertEqual(try read(#","confirmed_at":null,"cash":true"#), .waiting)
        XCTAssertEqual(try read(""), .confirmed, "an older database counts every payment")

        var lake = try XCTUnwrap(Demo.everything.2)[1]
        XCTAssertTrue(lake.costsSet)
        lake.payments[0].state = .waiting
        XCTAssertFalse(lake.costsSet, "still owed until it's confirmed")
        let you = try XCTUnwrap(lake.member("you")), maya = try XCTUnwrap(lake.member("maya"))
        XCTAssertTrue(lake.mayConfirm(maya, to: "maya"))
        XCTAssertFalse(lake.mayConfirm(you, to: "maya"), "the organizer can't answer for a friend")
        lake.everyone[1].leftAt = "2"
        XCTAssertTrue(lake.mayConfirm(you, to: "maya"), "unless that friend left")
    }

    func testATripCountsWhatIsSet() throws {
        let trips = try XCTUnwrap(Demo.everything.2)
        XCTAssertEqual(trips.map(\.setCount), [1, 5])
        var lake = trips[1]
        lake.payments.removeLast()
        XCTAssertFalse(lake.costsSet, "someone still owes")
        let mine = lake.costs[0].paidBy
        lake.costs = [lake.costs[0]]
        lake.costs[0].shares = [Share(memberId: mine, cents: lake.costs[0].amountCents)]
        lake.payments = []
        XCTAssertFalse(lake.costsSet, "a cost that's all yours has nothing to settle")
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
