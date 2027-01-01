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
          "members":[{"id":"a","name":"Ana","role":"organizer","left_at":null,"removed":false,"trip_id":"t","user_id":"u","free_days":[{"day":"2030-04-10"}],"look":{"avatar":"owl","avatar_color":"sky"},"joined_at":"2026-12-25T11:44:29+00:00"}],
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
        XCTAssertEqual(trip.people[0].look, Look(picture: "owl", color: "sky"))
        XCTAssertEqual(Friends(trip, me: "u")["a"].picture, "🦉")
        XCTAssertNil(Look(picture: "dragon", color: "neon").emoji, "a word this app doesn't know falls back to the letter")
        XCTAssertNil(Look(picture: "dragon", color: "neon").hex)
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

    func testADayTripIsOneDay() throws {
        var trip = try XCTUnwrap(Demo.everything.2?.first)
        trip.nights = 0
        XCTAssertEqual(trip.length, "Day trip")
        XCTAssertFalse(Day.range("2030-04-10", nights: 0).contains("to"))
        XCTAssertTrue(Day.range("2030-04-10", nights: 1).contains("to"))
        trip.nights = 1
        XCTAssertEqual(trip.length, "1 night")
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

    func testDaysToGo() throws {
        var lake = try XCTUnwrap(Demo.everything.2)[1]   // June 11, 2 nights
        XCTAssertEqual(lake.time(on: "2027-06-06"), .before(days: 5))
        XCTAssertEqual(lake.time(on: "2027-06-10"), .before(days: 1))
        XCTAssertEqual(lake.time(on: "2027-06-11"), .during(day: 1))
        XCTAssertEqual(lake.time(on: "2027-06-13"), .during(day: 3), "the day you go home")
        XCTAssertEqual(lake.time(on: "2027-06-14"), .past)
        XCTAssertEqual(lake.time(on: "2026-12-29"), .before(days: 164), "over New Year and the change to summer time")
        lake.startDate = nil
        XCTAssertEqual(lake.time(on: "2027-06-06"), .undated)
    }

    func testTheSoonestTripComesFirst() throws {
        let lake = try XCTUnwrap(Demo.everything.2)[1]
        let trips = ["2027-05-01", nil, "2027-08-01", "2027-06-11", "2027-04-01"].map { day in var trip = lake; trip.startDate = day; return trip }
        XCTAssertEqual(trips.soonestFirst(on: "2027-06-12").map(\.startDate), ["2027-06-11", "2027-08-01", nil, "2027-05-01", "2027-04-01"])
    }

    func testTheNextThing() throws {
        let trips = try XCTUnwrap(Demo.everything.2)
        func next(_ trip: Trip, on today: String = "2027-01-01") throws -> String? {
            trip.nextThing(Friends(trip, me: "u-you"), me: try XCTUnwrap(trip.me("u-you")), places: trip.places, on: today)
        }
        var spring = trips[0]
        XCTAssertEqual(try next(spring), "pick dates")
        spring.everyone[3].freeDays = []
        XCTAssertEqual(try next(spring), "Sofia to mark their days")
        spring.everyone[4].freeDays = []
        XCTAssertEqual(try next(spring), "2 friends to mark their days")
        spring.everyone[0].freeDays = []
        XCTAssertEqual(try next(spring), "mark your days")
        spring.startDate = "2027-04-15"
        XCTAssertEqual(try next(spring), "pick a place", "you voted")
        spring.places.removeLast()
        XCTAssertEqual(try next(spring), "vote for a place")
        spring.places = []
        XCTAssertEqual(try next(spring), "find a place")
        spring.everyone = [spring.everyone[0]]
        XCTAssertEqual(try next(spring), "invite your friends")

        var lake = trips[1]
        XCTAssertNil(try next(lake), "all done")
        lake.payments.removeAll { $0.from == "sofia" }
        XCTAssertEqual(try next(lake), "Sofia owes \(money(10000, "USD"))")
        XCTAssertEqual(try next(lake, on: "2027-07-01"), "Sofia owes \(money(10000, "USD"))", "money still matters when it's over")
        // A long name would push out the amount
        let sofia = try XCTUnwrap(lake.everyone.firstIndex { $0.id == "sofia" }), mia = try XCTUnwrap(lake.everyone.firstIndex { $0.id == "mia" })
        lake.everyone[sofia].name = "Sofia Montgomery-Castellanos"
        XCTAssertEqual(try next(lake), "Sofia owes \(money(10000, "USD"))")
        lake.everyone[mia].name = "Sofia Reyes"
        XCTAssertEqual(try next(lake), "Sofia Montgomery-Castellanos owes \(money(10000, "USD"))", "two people called Sofia")
        lake.payments.removeAll { $0.from == "mia" }
        XCTAssertEqual(try next(lake), "you're owed \(money(20000, "USD"))")
        lake.payments[0].state = .waiting
        XCTAssertEqual(try next(lake), "confirm a payment")
        lake.costs[0].paidBy = "maya"
        lake.payments = []
        XCTAssertEqual(try next(lake), "you owe \(money(10000, "USD"))")
        lake.payments = ["you", "dev", "sofia", "mia"].map { Payment(id: $0, from: $0, to: "maya", amountCents: 10000, recordedBy: $0, createdAt: "1", state: .waiting) }
        XCTAssertEqual(try next(lake), "a payment to be confirmed")
        lake.costs = []
        lake.payments = []
        XCTAssertEqual(try next(lake), "add costs")
        XCTAssertNil(try next(lake, on: "2027-07-01"), "nothing to plan once it's over")
    }

    func testTheCurrencyGoesByWhereYouLive() {
        XCTAssertEqual(Currency.usual(home: .india), .rupees)
        XCTAssertEqual(Currency.usual(home: .us), .dollars)
        XCTAssertEqual(Currency.usual(home: .other), Currency.usual, "by the phone's region")
        XCTAssertEqual(Currency.usual(home: nil), Currency.usual)
    }

    func testTheTripShowsItsPlace() throws {
        var trip = try XCTUnwrap(Demo.everything.2?.first)
        trip.cover = "desert"
        trip.places[0].cover = "beach"
        trip.pick(trip.places[0])
        XCTAssertEqual(trip.placeId, trip.places[0].id)
        XCTAssertEqual(trip.cover, "beach", "a beach trip shows a beach")
        trip.cover = "road_trip"
        XCTAssertEqual(trip.cover, "road_trip", "a cover chosen afterwards stays")
        trip.places[0].cover = nil
        trip.pick(trip.places[0])
        XCTAssertEqual(trip.cover, "road_trip", "a place without a picture changes nothing")
        trip.pick(nil)
        XCTAssertNil(trip.placeId)
        XCTAssertEqual(trip.cover, "road_trip")
    }

    func testThePlanForToday() throws {
        let bookings = try XCTUnwrap(Demo.everything.2?.first).bookings
        func at(_ day: String, _ hour: Int, _ minute: Int) throws -> Date {
            try XCTUnwrap(Day.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: Day.date(day)))
        }
        let morning = try at("2027-04-15", 8, 40)
        let plan = try XCTUnwrap(DayPlan(bookings, now: morning))
        XCTAssertEqual(plan.items.map(\.title), ["Flight to Norfolk", "Van from Norfolk airport", "Check in to Nags Head house"])
        XCTAssertEqual(plan.items.map(\.done), [true, false, false])
        XCTAssertNil(plan.items[2].time, "a stay has no time, so there's none to count down to")
        let next = try XCTUnwrap(plan.next)
        XCTAssertEqual(next.booking.id, "2")
        XCTAssertEqual(DayPlan.minutes(to: try XCTUnwrap(next.time), from: morning), 170)
        XCTAssertNil(try XCTUnwrap(DayPlan(bookings, now: at("2027-04-15", 11, 30))).next)
        XCTAssertNil(DayPlan(bookings, now: try at("2027-04-14", 23, 59)))
        XCTAssertNil(DayPlan(bookings, now: try at("2027-04-16", 9, 0)), "in the middle of a stay")
        XCTAssertEqual(DayPlan(bookings, now: try at("2027-04-18", 9, 0))?.items.map(\.title), ["Check out of Nags Head house"])

        XCTAssertEqual([170, 50, 120, 0].map(DayPlan.countdown), ["2 h 50 min", "50 min", "2 h", "0 min"])
        XCTAssertEqual([170, 61, 120, 0].map(DayPlan.spoken), ["2 hours 50 minutes", "1 hour 1 minute", "2 hours", "0 minutes"])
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

    func testRoomForTwoPages() {
        XCTAssertTrue(Device.isWide(1210, 834, pad: true))
        XCTAssertTrue(Device.isWide(834, 1210, pad: true), "an iPad has the panel upright too")
        XCTAssertTrue(Device.isWide(744, 1133, pad: true), "iPad mini")
        XCTAssertFalse(Device.isWide(600, 800, pad: true), "a small window is like an iPhone")
        XCTAssertTrue(Device.isWide(951, 669, pad: false), "an open iPhone Duo")
        XCTAssertFalse(Device.isWide(669, 951, pad: false), "the same upright")
        XCTAssertFalse(Device.isWide(874, 402, pad: false), "an iPhone on its side")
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

    /// Apple Maps is asked for the place in an idea, and its answer has to be that place
    func testFindsTheSpotOfAnIdea() {
        XCTAssertEqual(IdeaSpot.place(in: "Walk around Mirror Lake"), "Mirror Lake")
        XCTAssertEqual(IdeaSpot.place(in: "Visit the High Falls Gorge"), "High Falls Gorge")
        XCTAssertTrue(IdeaSpot.matches("Walk around Mirror Lake", "Mirror Lake", town: "Lake Placid"))
        XCTAssertTrue(IdeaSpot.matches("Dinner at Jack’s Oyster House", "Jack's Oyster House", town: "Albany"))
        XCTAssertFalse(IdeaSpot.matches("Walk around Mirror Lake", "Lake Placid Marina", town: "Lake Placid"), "only the town is the same")
        XCTAssertFalse(IdeaSpot.matches("Hike a High Peak", "High Peaks Resort", town: "Keene"), "only words that many places have")
        XCTAssertFalse(IdeaSpot.matches("Take a boat tour", "Boat Tours Inc", town: "Lake Placid"), "only what you do there")
    }

    /// An older server sends no address, and then none is sent back
    func testABookingCanHaveAnAddress() throws {
        func booking(_ more: String) throws -> Booking {
            try JSONDecoder().decode(Booking.self, from: Data(#"{"id":"b","kind":"stay","name":"Cabin","added_by":"a","everyone":true,"end_day":"2030-04-12","start_day":"2030-04-10","start_time":null,"confirmation":""\#(more)}"#.utf8))
        }
        let old = try booking("")
        XCTAssertNil(old.address)
        XCTAssertNil(old.spotKey)
        let new = try booking(#","address":" 12 Lake Rd, Lake Placid, NY ""#)
        XCTAssertEqual(new.spotKey, "at:12 lake rd, lake placid, ny")
        XCTAssertNil(try booking(#","address":"""#).spotKey)
    }

    func testADriveReadsShort() {
        XCTAssertEqual(Leg(meters: 1000, seconds: 6290).time, Duration.seconds(6300).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
        XCTAssertEqual(Leg(meters: 1000, seconds: 20).time, Duration.seconds(60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
    }

    /// What the app opens with: the trips from last time, only for the same person, and nothing after signing out
    func testKeepsTheTripsForNextTime() async throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let answer = Data(#"[{"id":"t","name":"Test","cover":"lake","nights":2,"currency":"USD","invite_code":"AUGKFU","start_date":null,"place_id":null,"members":[],"places":[],"costs":[],"payments":[{"id":"y","from_member":"a","to_member":"b","amount_cents":500,"recorded_by":"a","created_at":"2026-12-25T11:44:29+00:00","confirmed_at":null,"declined_at":null}],"answers":[],"searches":[],"ideas":[],"activities":[],"photos":[],"bookings":[],"packing":[]}]"#.utf8)
        LastTime(userId: "u", name: "Ana", look: Look(picture: "owl"), blocked: ["x"], home: .india, answer: answer).keep(in: file)
        let read = await LastTime.read(for: "u", in: file)
        let (last, trips) = try XCTUnwrap(read)
        XCTAssertEqual(trips.map(\.id), ["t"])
        XCTAssertEqual(trips[0].payments[0].state, .waiting)
        XCTAssertEqual(last.name, "Ana")
        XCTAssertEqual(last.look.picture, "owl")
        XCTAssertEqual(last.blocked, ["x"])
        XCTAssertEqual(last.home, .india)
        let other = await LastTime.read(for: "someone else", in: file)
        XCTAssertNil(other)
        LastTime.forget(in: file)
        let gone = await LastTime.read(for: "u", in: file)
        XCTAssertNil(gone)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path()))
    }

    func testATappedNotificationOpensItsPage() throws {
        let id = "0B6E1C1E-0000-4000-8000-000000000001", trip = id.lowercased()
        XCTAssertEqual(try XCTUnwrap(PushTarget(["trip": id, "page": "settle"])).path, [.trip(trip), .settle(trip)])
        XCTAssertEqual(try XCTUnwrap(PushTarget(["trip": id, "page": "dates"])).path, [.trip(trip), .part(trip, .dates)])
        XCTAssertEqual(try XCTUnwrap(PushTarget(["trip": id, "page": "from a newer server"])).path, [.trip(trip)])
        XCTAssertNil(PushTarget(["trip": "../x"]))
        XCTAssertNil(PushTarget(["aps": "someone else's"]))
    }

    func testEveryNotificationIsOnAtFirst() throws {
        let some = try JSONDecoder().decode(PushChoices.self, from: Data(#"{"plans":true,"people":false,"money":true,"reminder":true}"#.utf8))
        XCTAssertNotEqual(some, PushChoices())
        XCTAssertTrue(PushChoices().plans && PushChoices().people && PushChoices().money && PushChoices().reminder)
    }

    @MainActor func testAVenueGetsItsPinFromAppleMaps() {
        PlaceFinder.shared.useSamples()
        var trip = Trip(id: "t", name: "", cover: "", nights: 1, currency: "USD", inviteCode: "", everyone: [], places: [], costs: [], payments: [])
        func place(_ id: String, _ address: String?) -> Place { Place(id: id, name: "Dinner", suggestedBy: "m1", createdAt: "", votes: [], address: address) }
        trip.places = [place("found", "Saranac Ave, Lake Placid, NY"), place("unknown", "Nowhere that Maps knows"), place("typed", nil)]
        let store = Store(), once = store.located([trip])
        XCTAssertEqual(once[0].places[0].lat ?? 0, 44.2876, accuracy: 0.0001)
        XCTAssertNil(once[0].places[1].lat)
        XCTAssertNil(once[0].places[2].lat)
        // What the server sends again 15 seconds later comes out the same, so the screens aren't drawn again
        XCTAssertEqual(store.located([trip]), once)
    }

    func testOnlyAnAnswerThatIsThePlaceGetsAPin() {
        let casino = "Live! Casino & Hotel Maryland, 7002 Arundel Mills Cir, Hanover, MD 21076, United States"
        XCTAssertTrue(AddressMatch.fits(casino, "Live! Casino & Hotel 7002 Arundel Mills Cir, Hanover, MD 21076, United States"))
        XCTAssertTrue(AddressMatch.fits(casino, "लाइव कैसीनो 7002 अरुंडेल मिल्स, 21076"))
        XCTAssertTrue(AddressMatch.fits("Goa, India", "Goa"))
        XCTAssertFalse(AddressMatch.fits("Zzqxv Hall, 99999 Qqzzx Vvkw, Xyzzqq, United States", "Anchorage, AK 99999, United States"))
        XCTAssertFalse(AddressMatch.fits("", "Anywhere"))
        typealias Found = AddressSearch.Suggestion
        XCTAssertTrue(Found(title: "Cape May, NJ", subtitle: "United States").isTown)
        XCTAssertFalse(Found(title: "Live Casino Blvd", subtitle: "Bossier City, LA, United States").isTown)
    }

    func testAPlaceCanBeAVenueWithAnAddress() throws {
        let json = #"{"id":"p1","name":"Live! Casino","suggested_by":"m1","created_at":"2027-01-01","votes":[],"matched":false,"address":"Live! Casino, 7002 Arundel Mills Cir, Hanover, MD"}"#
        let venue = try JSONDecoder().decode(Place.self, from: Data(json.utf8))
        XCTAssertEqual(venue.whereabouts, "7002 Arundel Mills Cir, Hanover, MD")
        XCTAssertEqual(venue.spotKey, "at:live! casino, 7002 arundel mills cir, hanover, md")
        XCTAssertFalse(venue.isNowhere)
        let typed = Place(id: "p2", name: "Live Casino", suggestedBy: "m1", createdAt: "", votes: [])
        XCTAssertTrue(typed.isNowhere)
        XCTAssertNil(typed.whereabouts)
        XCTAssertNil(typed.spotKey)
        let town = Place(id: "p3", name: "Cape May", suggestedBy: "m1", createdAt: "", votes: [], region: "New Jersey", lat: 38.9, lon: -74.9)
        XCTAssertEqual(town.whereabouts, "New Jersey")
        XCTAssertFalse(town.isNowhere)
    }
}
