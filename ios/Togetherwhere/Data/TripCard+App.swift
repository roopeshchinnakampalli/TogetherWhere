import Foundation

// What the app tells the widget about a trip

extension TripCard {
    init?(_ trip: Trip, me userId: String, places: [Place], things: [Activity], bookings: [Booking], packing: [PackingItem]) {
        guard let me = trip.me(userId) else { return nil }
        self.init(id: trip.id, name: trip.name, cover: trip.cover, place: trip.place?.name, startDay: trip.startDate, nights: trip.nights, people: trip.people.count)

        let friends = Friends(trip, me: userId)
        /// As it is on a day before the trip, or after it
        func next(on day: String) -> Step? { trip.nextStep(friends, me: me, places: places, on: day).map { Step($0, places: places.count, things: things.count) } }

        let needed = packing.count { $0.broughtBy == nil }
        let toPack = Step(title: "Packing", note: needed == 1 ? "1 thing nobody is bringing yet" : "\(needed) things nobody is bringing yet", icon: "backpack", page: "packing")
        let toDo = Step(title: things.isEmpty ? "Find things to do" : "See things to do", note: things.isEmpty ? "For your dates" : "\(plural(things.count, "idea")) so far", icon: "ticket", page: "things")
        let everyone = Step(title: "\(trip.people.count) people in", note: "See who's coming", icon: "person.2.fill", page: "people")

        let first = next(on: trip.startDate.map { Day.adding(-1, to: $0) } ?? "")
        before = [first ?? Step(title: "Ready to go", note: "Everything is planned", icon: "checkmark", page: "trip")]
        if needed > 0 { before.append(toPack) }
        if trip.placeSet, first?.page != "things" { before.append(toDo) }
        if trip.peopleSet { before.append(everyone) }

        during = trip.placeSet ? [toDo] : []
        during.append(Step(title: "Add a cost", note: "Split what you paid", icon: "receipt", page: "costs"))
        during.append(Step(title: "Photos", note: "Share an album with everyone", icon: "photo.on.rectangle", page: "photos"))

        if let last = lastDay, let money = next(on: Day.adding(1, to: last)) {
            after = [money, Step(title: "Photos", note: "Share an album with everyone", icon: "photo.on.rectangle", page: "photos")]
        }

        stops = bookings.flatMap { booking -> [Stop] in
            let stay = booking.kind == .stay
            let short = switch booking.kind { case .stay: "Check in"; case .flight: "Flight"; case .car: "Car"; case .other: booking.name }
            var found = [Stop(id: booking.id, title: stay ? "Check in to \(booking.name)" : booking.name, short: short, icon: booking.kind.icon, day: booking.startDay, time: booking.startTime)]
            if stay, let end = booking.endDay, end != booking.startDay {
                found.append(Stop(id: booking.id + "-out", title: "Check out of \(booking.name)", short: "Check out", icon: booking.kind.icon, day: end, leaves: true))
            }
            return found
        }
    }
}

extension TripCard.Step {
    /// The same next thing as on the Trips page, without the amount
    init(_ step: NextStep, places: Int, things: Int) {
        let (title, note, icon, page) = switch step {
        case .invite: ("Invite your friends", "It's just you so far", "person.2.fill", "people")
        case .markDays: ("Mark your days", "So friends see what works for you", "calendar", "dates")
        case .waitForDays(let who): ("Waiting for \(who)", "To mark their days", "calendar", "dates")
        case .pickDates: ("Pick dates", "Everyone marked their days", "calendar", "dates")
        case .findPlace: ("Find a place", "Suggest the first one", "mappin.and.ellipse", "places")
        case .pickPlace: ("Pick a place", "\(plural(places, "place")) in the running", "mappin.and.ellipse", "places")
        case .votePlace: ("Vote for a place", "\(plural(places, "place")) in the running", "mappin.and.ellipse", "places")
        case .findThings: ("Find things to do", "For your dates", "ticket", "things")
        case .voteThings: ("Vote on things to do", "\(plural(things, "idea")) so far", "ticket", "things")
        case .addCosts: ("Add costs", "Nothing to split yet", "receipt", "costs")
        case .splitCosts: ("Split the costs", "Not split with anyone yet", "receipt", "costs")
        case .confirmPayment: ("Confirm a payment", "A friend says they paid you", "receipt", "settle")
        case .owe(_, let who): (who.map { "Settle up with \($0)" } ?? "Settle up", "See what you owe", "receipt", "settle")
        case .owed(_, let who): (who.map { "\($0) owes you" } ?? "Friends owe you", "See what's left", "receipt", "settle")
        case .waitForConfirming: ("Payment on its way", "Waiting to be confirmed", "receipt", "settle")
        case .waitForFriends: ("Friends are settling up", "You're all square", "receipt", "settle")
        }
        self.init(title: title, note: note, icon: icon, page: page)
    }
}
