import Foundation
import WidgetKit

/// One trip as the widget shows it. The app works these out and keeps them where the widget can read them, so the widget needs no network.
/// Amounts and confirmation codes are left out, because other people can see a phone's screen.
struct TripCard: Codable, Identifiable, Hashable {
    /// Something to do, and the page of the trip it's on
    struct Step: Codable, Hashable {
        let title: String
        let note: String
        let icon: String
        let page: String
    }

    /// Something that's booked on one day
    struct Stop: Codable, Hashable, Identifiable {
        let id: String
        let title: String
        /// "Flight", where there's hardly any room
        let short: String
        let icon: String
        let day: String
        /// "08:05:00", as printed on the booking. A stay has none.
        var time: String?
        /// Checking out, which comes first that day
        var leaves = false

        var start: Date? {
            let parts = (time ?? "").split(separator: ":").compactMap { Int($0) }
            guard parts.count >= 2 else { return nil }
            return Day.calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: Day.date(day))
        }
        var clock: String? { start?.formatted(date: .omitted, time: .shortened) }
    }

    let id: String
    let name: String
    let cover: String
    var place: String?
    var startDay: String?
    let nights: Int
    let people: Int
    /// What to do before the trip, during it and once it's over. The first is the one thing to do next.
    var before: [Step] = []
    var during: [Step] = []
    var after: [Step] = []
    var stops: [Stop] = []

    var lastDay: String? { startDay.map { Day.adding(nights, to: $0) } }
}

/// Where the cards are kept, which both the app and the widget can open
enum TripCards {
    static var file: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.roopesh.togetherwhere")?.appending(path: "Trips.json") }

    private static let line = DispatchQueue(label: "TripCards", qos: .utility)

    /// Nil when nobody is signed in, or the app wasn't opened yet
    static func read(_ file: URL? = file) -> [TripCard]? {
        file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([TripCard].self, from: $0) }
    }

    /// The widget is drawn again only when something on it changed
    static func keep(_ cards: [TripCard], in file: URL? = file) {
        guard let file else { return }
        line.async {
            guard read(file) != cards, let data = try? JSONEncoder().encode(cards) else { return }
            // The Lock Screen needs it too, so it can be read from the first time the phone is unlocked
            try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    static func forget(_ file: URL? = file) {
        guard let file else { return }
        line.async {
            guard FileManager.default.fileExists(atPath: file.path()) else { return }
            try? FileManager.default.removeItem(at: file)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}

/// What a tap on the widget opens: togetherwhere://trip/ID/PAGE
enum TripLink {
    static let new = URL(string: "togetherwhere://new")!

    static func to(_ trip: String, _ page: String = "trip") -> URL { URL(string: "togetherwhere://trip/\(trip)/\(page)") ?? new }

    static func read(_ url: URL) -> (trip: String, page: String)? {
        let parts = url.pathComponents.dropFirst()
        guard url.scheme == "togetherwhere", url.host() == "trip", let trip = parts.first, trip.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) else { return nil }
        return (trip.lowercased(), parts.dropFirst().first ?? "trip")
    }
}

/// What the widget says at one moment
struct Glance: Equatable {
    enum Moment: Equatable {
        /// Nothing to read: signed out, or the app wasn't opened yet
        case closed
        case noTrip, planning, before(days: Int), during(day: Int), over
        /// The next thing today that has a time, whether or not the trip itself has started
        case next(TripCard.Stop, at: Date)
    }

    let moment: Moment
    let card: TripCard?
    /// What's booked today, in order, and what isn't over yet
    var today: [TripCard.Stop] = []
    private var later: [TripCard.Stop] = []
    /// It starts within the hour, so the countdown is short
    private(set) var isSoon = false
    /// The trip has started
    private var isAway = false

    init(_ cards: [TripCard]?, chosen: String? = nil, now: Date) {
        guard let cards else { (moment, card) = (.closed, nil); return }
        let day = Day.string(now)
        guard let card = cards.first(where: { $0.id == chosen }) ?? Self.pick(cards, on: day) else { (moment, card) = (.noTrip, nil); return }
        self.card = card
        isAway = card.startDay.map { $0 <= day } ?? false
        func order(_ stop: TripCard.Stop) -> Date { stop.start ?? (stop.leaves ? .distantPast : .distantFuture) }
        today = card.stops.filter { $0.day == day && ($0.start ?? .distantFuture) > now }.sorted { (order($0), $0.id) < (order($1), $1.id) }
        later = card.stops.filter { $0.day > day }.sorted { ($0.day, order($0), $0.id) < ($1.day, order($1), $1.id) }
        if let next = today.first(where: { $0.start != nil }), let start = next.start {
            moment = .next(next, at: start)
            isSoon = start.timeIntervalSince(now) <= 3600
        } else if let first = card.startDay {
            let days = Day.between(day, first)
            moment = days > 0 ? .before(days: days) : -days <= card.nights ? .during(day: 1 - days) : .over
        } else {
            moment = .planning
        }
    }

    /// The trip you're on or about to leave for, then money from one that just ended, then the soonest, then one still being planned
    private static func pick(_ cards: [TripCard], on day: String) -> TripCard? {
        func rank(_ card: TripCard) -> (Int, String)? {
            guard let first = card.startDay, let last = card.lastDay else { return (3, "") }
            if last < day { return card.after.isEmpty ? nil : (Day.between(last, day) <= 14 ? 1 : 4, first) }
            return (Day.between(day, first) <= 7 ? 0 : 2, first)
        }
        return cards.compactMap { card in rank(card).map { (card, $0) } }.min { $0.1 < $1.1 }?.0
    }

    /// The one thing to do next
    var step: TripCard.Step? { steps.first }

    private var steps: [TripCard.Step] {
        guard let card else { return [] }
        switch moment {
        case .over: return card.after
        case .during: return card.during
        case .next: return isAway ? card.during : card.before
        default: return card.before
        }
    }

    /// The large widget's list
    func rows(_ most: Int = 3) -> [TripCard.Step] {
        func step(_ stop: TripCard.Stop, _ note: String) -> TripCard.Step { .init(title: stop.title, note: note, icon: stop.icon, page: "bookings") }
        let booked = today.map { step($0, $0.clock ?? "Today") }
        switch moment {
        case .during, .next: return Array((booked + steps).prefix(most))
        case .over: return Array(steps.prefix(most))
        default:
            // The next booking goes second, or last when there's packing to do
            var all = steps
            if let stop = later.first {
                let day = Day.date(stop.day).formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
                all.insert(step(stop, stop.clock.map { "\(day), \($0)" } ?? day), at: min(all.count, all.count > 1 && all[1].page == "packing" ? 2 : 1))
            }
            return Array(all.prefix(most))
        }
    }

    /// The moments in the next week when it says something else
    static func changes(_ cards: [TripCard]?, after now: Date) -> [Date] {
        guard let cards, !cards.isEmpty else { return [] }
        let today = Calendar.current.startOfDay(for: now)
        let midnights = (1...7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
        let starts = cards.flatMap(\.stops).compactMap(\.start).flatMap { [$0, $0.addingTimeInterval(-3600)] }.filter { $0 > now && $0 < midnights.last! }
        return Array(Set(midnights + starts)).sorted()
    }
}
