import SwiftUI
import WidgetKit
import XCTest
@testable import Togetherwhere

final class TripCardTests: XCTestCase {
    private func trips() throws -> [Trip] { try XCTUnwrap(Demo.everything.2) }

    private func card(_ trip: Trip) throws -> TripCard {
        try XCTUnwrap(TripCard(trip, me: "u-you", places: trip.places, things: trip.thingsToDo, bookings: trip.bookings, packing: trip.packing))
    }

    private func at(_ day: String, _ hour: Int = 9, _ minute: Int = 0) throws -> Date {
        try XCTUnwrap(Day.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: Day.date(day)))
    }

    func testWhatTheWidgetSaysAsATripGoesOn() throws {
        var spring = try trips()[0]
        XCTAssertEqual(Glance([try card(spring)], now: try at("2027-04-01")).moment, .planning)
        XCTAssertEqual(try card(spring).before.map(\.title), ["Pick dates", "Packing", "5 people in"])
        (spring.startDate, spring.placeId) = ("2027-04-15", "2")
        let cards = [try card(spring)]
        func moment(_ day: String, _ hour: Int = 9, _ minute: Int = 0) throws -> Glance { Glance(cards, now: try at(day, hour, minute)) }

        XCTAssertEqual(try moment("2027-04-10").moment, .before(days: 5))
        XCTAssertEqual(try moment("2027-04-10").rows().map(\.title), ["Find things to do", "Packing", "Flight to Norfolk"], "the first booking is next")

        let early = try moment("2027-04-15", 7, 40)
        XCTAssertEqual(early.moment, .next(try XCTUnwrap(cards[0].stops.first { $0.id == "3" }), at: try at("2027-04-15", 8, 5)))
        XCTAssertEqual(early.today.map(\.short), ["Flight", "Car", "Check in"])
        XCTAssertEqual(try moment("2027-04-15", 8, 5).today.map(\.short), ["Car", "Check in"], "the flight has left")
        XCTAssertEqual(try moment("2027-04-15", 12).moment, .during(day: 1), "nothing left to count down to")
        XCTAssertEqual(try moment("2027-04-15", 12).rows(1).map(\.title), ["Check in to Nags Head house"])
        XCTAssertEqual(try moment("2027-04-16").rows(1).map(\.title), ["Find things to do"])
        XCTAssertEqual(try moment("2027-04-18").moment, .during(day: 4))
        XCTAssertEqual(try moment("2027-04-18").rows(1).map(\.title), ["Check out of Nags Head house"])
        XCTAssertEqual(try moment("2027-04-19").moment, .over)
        XCTAssertEqual(try moment("2027-04-19").step?.page, "settle")
    }

    func testWhichTripItShows() throws {
        func trip(_ id: String, _ start: String?, owes: Bool = false) -> TripCard {
            let step = TripCard.Step(title: "Settle up", note: "", icon: "receipt", page: "settle")
            return TripCard(id: id, name: id, cover: "lake", startDay: start, nights: 2, people: 2, after: owes ? [step] : [])
        }
        let ended = trip("ended", "2027-05-25", owes: true), near = trip("near", "2027-06-05"), far = trip("far", "2027-09-01"), someday = trip("someday", nil), old = trip("old", "2027-01-01")
        func shown(_ cards: [TripCard], chosen: String? = nil) throws -> String? { Glance(cards, chosen: chosen, now: try at("2027-06-01")).card?.id }
        XCTAssertEqual(try shown([ended, far, near, someday]), "near", "you leave this week")
        XCTAssertEqual(try shown([far, someday, ended]), "ended", "money from a trip that just ended")
        XCTAssertEqual(try shown([someday, far, old]), "far")
        XCTAssertEqual(try shown([old, someday]), "someday")
        XCTAssertEqual(try shown([near, far], chosen: "far"), "far")
        XCTAssertEqual(try shown([near, far], chosen: "deleted"), "near")
        XCTAssertEqual(Glance([old], now: try at("2027-06-01")).moment, .noTrip)
        XCTAssertEqual(Glance([], now: .now).moment, .noTrip)
        XCTAssertEqual(Glance(nil, now: .now).moment, .closed)
    }

    func testNoAmountsOrCodesOnTheWidget() throws {
        var lake = try trips()[1]
        lake.payments.removeAll { $0.from == "sofia" }
        XCTAssertEqual(try card(lake).after.first?.title, "Sofia owes you")
        lake.costs[0].paidBy = "maya"
        lake.payments = []
        XCTAssertEqual(try card(lake).after.first?.title, "Settle up with Maya")
        var spring = try trips()[0]
        spring.startDate = "2027-04-15"
        let words = String(decoding: try JSONEncoder().encode([try card(lake), try card(spring)]), as: UTF8.self)
        for secret in ["HMQ4TX", "7730182", "100", "250", "S Virginia Dare", "$"] { XCTAssertFalse(words.contains(secret), secret) }
    }

    func testItIsDrawnAgainWhenItChanges() throws {
        var spring = try trips()[0]
        spring.startDate = "2027-04-15"
        let changes = Glance.changes([try card(spring)], after: try at("2027-04-14", 20))
        XCTAssertEqual(changes.count, 11, "seven midnights, the flight and the van, and an hour before those")
        XCTAssertEqual(changes[0], try at("2027-04-15", 0))
        XCTAssertEqual(changes[2], try at("2027-04-15", 8, 5))
        XCTAssertEqual(changes, changes.sorted())
        XCTAssertEqual(Glance.changes([], after: .now), [])
    }

    func testKeepsTheCardsForTheWidget() throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString), cards = [try card(try trips()[0])]
        func settle(_ done: @escaping () -> Bool) { expectation(for: NSPredicate { _, _ in done() }, evaluatedWith: nil); waitForExpectations(timeout: 5) }
        XCTAssertNil(TripCards.read(file))
        TripCards.keep(cards, in: file)
        settle { TripCards.read(file) == cards }
        TripCards.forget(file)
        settle { TripCards.read(file) == nil }
    }

    func testATapOpensItsPage() throws {
        let id = "0b6e1c1e-0000-4000-8000-000000000001"
        XCTAssertEqual(PushTarget(TripLink.to(id))?.path, [.trip(id)])
        XCTAssertEqual(PushTarget(TripLink.to(id, "packing"))?.path, [.trip(id), .tool(id, .packing)])
        XCTAssertEqual(PushTarget(TripLink.to(id, "things"))?.path, [.trip(id), .part(id, .things)])
        XCTAssertEqual(PushTarget(TripLink.to(id, "settle"))?.isNews, false)
        XCTAssertNil(PushTarget(TripLink.new))
        XCTAssertNil(PushTarget(try XCTUnwrap(URL(string: "togetherwhere://join/ABC234"))))
        XCTAssertNil(InviteCode.find(in: TripLink.to(id)))
        XCTAssertNil(InviteCode.find(in: TripLink.new))
    }

    /// Pictures of every size at every stage, when a folder is given
    @MainActor func testPictures() throws {
        guard let folder = ProcessInfo.processInfo.environment["SHOTS"] else { throw XCTSkip("no folder for pictures") }
        var spring = try trips()[0], lake = try trips()[1]
        let planning = [try card(spring)]
        (spring.startDate, spring.placeId) = ("2027-04-15", "2")
        let set = [try card(spring)]
        lake.costs[0].paidBy = "maya"
        lake.payments = []
        // The countdown goes by the real clock
        let today = Day.string(.now), soon = Date.now.addingTimeInterval(25 * 60), later = Date.now.addingTimeInterval(170 * 60)
        func clock(_ date: Date) -> String { let p = Calendar.current.dateComponents([.hour, .minute], from: date); return String(format: "%02d:%02d:00", p.hour ?? 0, p.minute ?? 0) }
        var away = set[0]
        away = TripCard(id: away.id, name: away.name, cover: "beach", place: away.place, startDay: today, nights: 3, people: 5, before: away.before, during: away.during, after: [], stops: [
            .init(id: "1", title: "Flight to Norfolk", short: "Flight", icon: "airplane", day: today, time: clock(soon)),
            .init(id: "2", title: "Van from Norfolk airport", short: "Car", icon: "car.fill", day: today, time: clock(later)),
            .init(id: "3", title: "Check in to Nags Head house", short: "Check in", icon: "bed.double.fill", day: today),
        ])
        var long = set[0]
        long = TripCard(id: long.id, name: "Grandma and Grandpa's 50th anniversary", cover: "city", place: "San Francisco", startDay: "2027-12-28", nights: 9, people: 23, before: [.init(title: "Settle up with Sofia Montgomery-Castellanos", note: "See what you owe", icon: "receipt", page: "settle")] + long.before, stops: [])
        var early = away
        early.stops.removeFirst()
        let stages: [(String, Glance)] = [
            ("1-planning", Glance(planning, now: try at("2027-04-01"))), ("2-before", Glance([try card(try trips()[1])], now: try at("2027-06-06"))),
            ("3-today", Glance([away], now: .now)), ("4-during", Glance(set, now: try at("2027-04-16"))), ("5-over", Glance([try card(lake)], now: try at("2027-06-15"))),
            ("6-none", Glance([], now: .now)), ("7-closed", Glance(nil, now: .now)), ("9-hours", Glance([early], now: .now)), ("8-long", Glance([long], now: try at("2027-06-15"))),
        ]
        for look in ["", "-dark", "-clear"] {
            let dark = look != ""
            for (name, glance) in stages {
                let page = VStack(spacing: 14) {
                    HStack(spacing: 14) {
                        framed(glance, .systemSmall, 158, 158)
                        VStack(spacing: 8) {
                            framed(glance, .accessoryRectangular, 160, 72)
                            framed(glance, .accessoryCircular, 72, 72)
                        }
                        .environment(\.colorScheme, .dark)
                    }
                    framed(glance, .systemMedium, 338, 158)
                    framed(glance, .systemLarge, 338, 354)
                }
                .padding(20).background(dark ? Color(0x222B3A) : Color(0x7E93AE)).environment(\.colorScheme, dark ? .dark : .light)
                    .environment(\.widgetRenderingMode, look == "-clear" ? .accented : .fullColor)
                let renderer = ImageRenderer(content: page)
                renderer.scale = 2
                let picture = try XCTUnwrap(renderer.uiImage)
                try picture.pngData()?.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name)\(look).png"))
            }
        }
    }

    @MainActor private func framed(_ glance: Glance, _ family: WidgetFamily, _ width: CGFloat, _ height: CGFloat) -> some View {
        let isLock = family == .accessoryRectangular || family == .accessoryCircular
        return TripGlanceView(glance: glance, family: family)
            .frame(width: width, height: height)
            .background { if !isLock { Clear { TripBackground(glance: glance, family: family) } } }
            .clipShape(.rect(cornerRadius: isLock ? 0 : 24))
    }
}

/// The phone takes a widget's background away in its clear and tinted looks
private struct Clear<Background: View>: View {
    @Environment(\.widgetRenderingMode) private var mode
    @ViewBuilder let background: Background
    var body: some View { if mode == .fullColor { background } else { Color.white.opacity(0.14) } }
}
