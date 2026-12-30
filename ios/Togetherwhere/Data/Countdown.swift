import Foundation

// How long until a trip, the one thing to do next, and what's booked today

enum Clock {
    /// The time now. The sample trips can set their own.
    static var now: Date {
        #if DEBUG
        Demo.now ?? .now
        #else
        .now
        #endif
    }
}

/// Where today is compared with a trip's dates
enum TripTime: Equatable {
    case undated, before(days: Int), during(day: Int), past
}

extension Trip {
    func time(on today: String) -> TripTime {
        guard let startDate else { return .undated }
        let days = Day.between(today, startDate)
        return days > 0 ? .before(days: days) : -days <= nights ? .during(day: 1 - days) : .past
    }

    /// What's left to do first, in the order of the trip's stops: "vote for a place". Nil when everything is done.
    /// It uses only what comes with the list of trips, so it's right for trips that weren't opened yet.
    func nextThing(_ friends: Friends, me: Member, places: [Place], on today: String) -> String? {
        // Once it's over only the money matters
        if time(on: today) == .past { return costsShared && !costsSet ? moneyLeft(friends, me: me) : nil }
        if !peopleSet { return "invite your friends" }
        if !datesSet {
            if me.freeDays.isEmpty { return "mark your days" }
            let waiting = waitingFor(me)
            return waiting.isEmpty ? "pick dates" : "\(waiting.count == 1 ? friends.shortName(waiting[0].id) : "\(waiting.count) friends") to mark their days"
        }
        if !placeSet {
            return places.isEmpty ? "find a place" : places.contains { $0.votes.contains { $0.memberId == me.id } } ? "pick a place" : "vote for a place"
        }
        if !todoSet { return thingsToDo.isEmpty ? "find things to do" : "vote on things to do" }
        if costs.isEmpty { return "add costs" }
        if !costsShared { return "split the costs" }
        return costsSet ? nil : moneyLeft(friends, me: me)
    }

    private func moneyLeft(_ friends: Friends, me: Member) -> String {
        let waiting = payments.filter { $0.state == .waiting }
        if waiting.contains(where: { mayConfirm(me, to: $0.to) }) { return "confirm a payment" }
        // Payments on their way don't need to be made again
        var left = net
        for payment in waiting {
            left[payment.from, default: 0] += payment.amountCents
            left[payment.to, default: 0] -= payment.amountCents
        }
        let mine = left[me.id] ?? 0, owing = left.filter { $0.value < 0 }
        if mine < 0 { return "you owe \(money(-mine, currency))" }
        if mine > 0 {
            if owing.count == 1, let one = owing.first, -one.value == mine { return "\(friends.shortName(one.key)) owes \(money(mine, currency))" }
            return "you're owed \(money(mine, currency))"
        }
        return owing.isEmpty ? "a payment to be confirmed" : "friends to settle up"
    }
}

extension [Trip] {
    /// The soonest trip first, then the ones without dates, then the ones that are over
    func soonestFirst(on today: String) -> [Trip] {
        func group(_ trip: Trip) -> Int { switch trip.time(on: today) { case .before, .during: 0; case .undated: 1; case .past: 2 } }
        return enumerated().sorted { a, b in
            let (x, y) = (group(a.element), group(b.element))
            if x != y { return x < y }
            let (from, to) = (a.element.startDate ?? "", b.element.startDate ?? "")
            return from == to ? a.offset < b.offset : x == 2 ? from > to : from < to
        }.map(\.element)
    }
}

/// What's booked on one day, in order
struct DayPlan: Equatable {
    struct Item: Identifiable, Equatable {
        let booking: Booking
        let checksOut: Bool
        /// Nil when the booking has no time, as with a stay
        let time: Date?
        let done: Bool

        var id: String { booking.id + (checksOut ? "-out" : "") }
        var title: String { booking.kind != .stay ? booking.name : checksOut ? "Check out of \(booking.name)" : "Check in to \(booking.name)" }
        var timeWords: String? { time?.formatted(date: .omitted, time: .shortened) }
    }

    let items: [Item]
    /// The first one still ahead that has a time
    let next: Item?

    /// Nil when nothing is booked on that day
    init?(_ bookings: [Booking], now: Date) {
        let today = Day.string(now)
        let found = bookings.flatMap { booking -> [Item] in
            var items: [Item] = []
            if booking.startDay == today {
                let time = booking.startTime == nil ? nil : booking.start
                items.append(Item(booking: booking, checksOut: false, time: time, done: time.map { $0 <= now } ?? false))
            }
            if booking.kind == .stay, let end = booking.endDay, end == today, end != booking.startDay {
                items.append(Item(booking: booking, checksOut: true, time: nil, done: false))
            }
            return items
        }
        guard !found.isEmpty else { return nil }
        // You leave a stay in the morning, and reach the next one at the end of the day
        func order(_ item: Item) -> Date { item.time ?? (item.checksOut ? .distantPast : .distantFuture) }
        items = found.sorted { (order($0), $0.id) < (order($1), $1.id) }
        next = items.first { $0.time != nil && !$0.done }
    }

    /// Whole minutes until a time, so that it says 1 until the minute it starts
    static func minutes(to time: Date, from now: Date) -> Int { max(Int((time.timeIntervalSince(now) / 60).rounded(.up)), 0) }

    /// "2 h 50 min"
    static func countdown(_ minutes: Int) -> String {
        let (hours, rest) = (minutes / 60, minutes % 60)
        return hours == 0 ? "\(rest) min" : rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    /// The same in full, for VoiceOver
    static func spoken(_ minutes: Int) -> String {
        let (hours, rest) = (minutes / 60, minutes % 60)
        return [hours > 0 ? plural(hours, "hour") : nil, rest > 0 || hours == 0 ? plural(rest, "minute") : nil].compactMap(\.self).joined(separator: " ")
    }
}
