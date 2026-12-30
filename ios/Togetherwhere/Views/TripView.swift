import SwiftUI

/// The trip at a glance: a map with the places, and a card you can pull. Half open it has the next step, all the way up every stop.
struct TripView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    let trip: Trip
    @Binding var path: [Route]
    @State private var editing = false
    @State private var adding = false
    @State private var leaving = false
    @State private var deleting = false
    @State private var chatting = false
    @State private var now = Clock.now

    var body: some View {
        let friends = Friends(trip, me: store.userId)
        if let me = trip.me(store.userId) {
            let stops = self.stops(store.sums[trip.id] ?? TripSums(), friends, me)
            let done = stops.count { $0.done }
            let next = stops.first { !$0.done }
            // Only on a day with something booked
            let plan = DayPlan(store.shown(trip, trip.bookings), now: now)
            MapPage(pins: pins, zoom: trip.place == nil ? 4.1 : 4.8, tap: { _ in path.append(.part(trip.id, .places)) }, unfolds: true) { height in
                VStack(alignment: .leading, spacing: 2) {
                    Text(trip.name).font(.system(.title, weight: .bold)).tracking(-0.6).lineLimit(2).accessibilityAddTraits(.isHeader)
                    Text(plan.map { soon($0, lowered: height == .low) } ?? summary(next, done: done, of: stops.count, lowered: height == .low))
                        .foregroundStyle(Color.muted).id(height == .low).transition(.takesOver)
                }
            } content: { height in
                if let plan { TravelDay(plan: plan, friends: friends, now: now) { path.append(.tool(trip.id, .bookings)) } }
                // On a travel day the rest waits until the card is pulled all the way up
                if plan == nil || height == .full {
                    ToolTiles(trip: trip) { if $0 == .chat { chatting = true } else { path.append(.tool(trip.id, $0)) } }.transition(.takesOver)
                }
                if plan != nil, height != .full {
                    EmptyView()
                } else if height == .full {
                    Trail(stops: stops, friends: friends, invite: trip.invite).transition(.takesOver)
                } else if let next {
                    NextStop(stop: next, friends: friends, invite: trip.invite).transition(.takesOver)
                } else {
                    HStack(spacing: 14) {
                        Image(systemName: "flag.fill").font(.title2.weight(.semibold)).foregroundStyle(Color.trail).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ready to go").font(.title3.bold())
                            Text([trip.startDate.map { Day.range($0, nights: trip.nights) }, trip.place?.name].compactMap(\.self).joined(separator: ", ")).font(.subheadline).foregroundStyle(Color.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16).panel().transition(.takesOver)
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if plan != nil {
                        Button("Group chat", systemImage: "ellipsis.bubble") {
                            if let link = trip.chatUrl.flatMap(URL.init) { openURL(link) } else { chatting = true }
                        }
                    } else {
                        Button("Invite friends", systemImage: "person.badge.plus") { path.append(.people(trip.id)) }
                    }
                    Menu("More", systemImage: "ellipsis") {
                        if plan != nil { Button("Invite friends", systemImage: "person.badge.plus") { path.append(.people(trip.id)) } }
                        if me.role == "organizer" { Button("Edit trip", systemImage: "pencil") { editing = true } }
                        if trip.chatUrl != nil { Button("Change chat link", systemImage: "ellipsis.bubble") { chatting = true } }
                        Button("Leave trip", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { leaving = true }
                        if me.role == "organizer" { Button("Delete trip", systemImage: "trash", role: .destructive) { deleting = true } }
                    }
                }
            }
            .pageName(trip.name)
            .eachMinute($now)
            .sheet(isPresented: $editing) { TripForm(trip: trip).asSheet() }
            .sheet(isPresented: $adding) { AddCostView(trip: trip, friends: friends, me: me).asSheet() }
            .sheet(isPresented: $chatting) { ChatSheet(trip: trip) }
            #if DEBUG
            .onAppear { if UserDefaults.standard.string(forKey: "screen")?.hasPrefix("chat") == true { chatting = true } }
            #endif
            .alert("Leave \(trip.name)?", isPresented: $leaving) {
                Button("Leave", role: .destructive) { store.leave(trip) { path = [] } }
                Button("Cancel", role: .cancel) {}
            } message: { Text(leaveNote(me)) }
            .alert("Delete \(trip.name)?", isPresented: $deleting) {
                Button("Delete", role: .destructive) { store.deleteTrip(trip) { path = [] } }
                Button("Cancel", role: .cancel) {}
            } message: { Text("The trip and everything in it are deleted for everyone. This can't be undone.") }
        }
    }

    /// Where the trip is going, or the places in the vote with the one ahead in the trail's color
    private var pins: [MapPin] {
        if let place = trip.place { return [named(place.pin(in: trip, size: 76, lead: true))].compactMap(\.self) }
        let ranked = store.visiblePlaces(trip).sorted { $0.votes.count > $1.votes.count }
        let lead = ranked.count > 1 && ranked[0].votes.count == ranked[1].votes.count ? nil : ranked.first.flatMap { $0.votes.isEmpty ? nil : $0 }
        return ranked.reversed().compactMap { named($0.pin(in: trip, number: $0.votes.isEmpty ? nil : $0.votes.count, size: $0 == lead ? 70 : 58, lead: $0 == lead)) }
    }

    private func named(_ pin: MapPin?) -> MapPin? {
        var pin = pin
        pin?.named = true
        return pin
    }

    /// Under the trip's name: how far along it is, or what's next when the card is lowered
    private func summary(_ next: Stop?, done: Int, of count: Int, lowered: Bool) -> String {
        if lowered { return next.map { "Next: \($0.next)" } ?? "Ready to go" }
        return "\(trip.length), \(done == 0 ? "\(count) stops to go" : done == count ? "every stop done" : "\(done) of \(count) stops done")"
    }

    /// The same on a travel day: the date, or the next booking when the card is lowered
    private func soon(_ plan: DayPlan, lowered: Bool) -> String {
        if lowered, let next = plan.next, let time = next.timeWords { return "\(time), \(next.title)" }
        return "Today, \(now.formatted(.dateTime.weekday(.wide).month(.wide).day()))"
    }

    private func leaveNote(_ me: Member) -> String {
        guard let next = trip.people.first(where: { $0.id != me.id }) else { return "You're the only one here, so the trip is deleted." }
        return me.role == "organizer"
            ? "\(next.name) becomes the organizer. Your votes, free days and private bookings are deleted. Costs you're part of and things you shared stay."
            : "Your votes, free days and private bookings are deleted. Costs you're part of and things you shared stay, so everyone's sums still add up."
    }

    // MARK: Stops

    private func stops(_ sums: TripSums, _ friends: Friends, _ me: Member) -> [Stop] {
        [peopleStop(friends), datesStop(sums, friends), placeStop, thingsStop, costsStop(sums, me)]
    }

    private func peopleStop(_ friends: Friends) -> Stop {
        Stop(icon: "person.2.fill", done: trip.peopleSet,
             title: trip.peopleSet ? "\(friends.here.count) people in" : "Invite your friends",
             note: trip.peopleSet ? "" : "It's just you so far. Send them the code and plan it together.",
             extra: trip.peopleSet ? .people : .none, action: .invite) { path.append(.people(trip.id)) }
    }

    private func datesStop(_ sums: TripSums, _ friends: Friends) -> Stop {
        let open = { path.append(.part(trip.id, .dates)) }
        if let start = trip.startDate {
            return Stop(icon: "calendar", done: true, title: Day.range(start, nights: trip.nights), note: "Dates are set", open: open)
        }
        let best = sums.bestDates.first?.start
        return Stop(icon: "calendar", done: false, title: "Pick dates",
                    note: best.map { "Best so far: \(Day.range($0, nights: trip.nights)). \(trip.datesNote(sums, friends))." } ?? "Mark the days that work for you.",
                    action: .go(best == nil ? "Mark your days" : "See the calendar", open), open: open)
    }

    private var placeStop: Stop {
        let open = { path.append(.part(trip.id, .places)) }
        if let place = trip.place {
            return Stop(icon: "mappin.and.ellipse", done: true, title: place.name, note: "You're going", extra: .pictures([.of(place.cover ?? trip.cover)]), open: open)
        }
        let ranked = store.visiblePlaces(trip).sorted { $0.votes.count > $1.votes.count }
        let most = ranked.first?.votes.count ?? 0
        let ahead = ranked.filter { $0.votes.count == most }
        let tied = most > 0 && ahead.count > 1
        let note = ranked.isEmpty ? "Suggest the first one."
            : most == 0 ? "\(plural(ranked.count, "idea")) so far. Vote for the ones you like."
            : !tied ? "\(ahead[0].name) is ahead with \(plural(most, "vote"))."
            : ahead.count == 2 ? "\(ahead[0].name) and \(ahead[1].name) have \(plural(most, "vote")) each."
            : "\(ahead.count) places have \(plural(most, "vote")) each."
        return Stop(icon: "mappin.and.ellipse", done: false, title: tied ? "Break the tie" : "Pick a place", note: note,
                    extra: ranked.isEmpty ? .none : .pictures((tied ? ahead : ranked).prefix(2).map { .of($0.cover ?? trip.cover) }),
                    action: .go(ranked.isEmpty ? "Find a place" : most == 0 || tied ? "Vote" : "See the places", open), open: open)
    }

    private var thingsStop: Stop {
        let open = { path.append(.part(trip.id, .things)) }
        let things = store.visibleThings(trip), wanted = things.count { !$0.votes.isEmpty }
        return Stop(icon: "ticket", done: trip.todoSet, title: "Things to do",
                    note: !trip.placeSet ? "After you pick a place" : wanted > 0 ? "\(plural(wanted, "idea")) with someone in"
                        : things.isEmpty ? "Find some for your dates." : "\(plural(things.count, "idea")) for your dates. Tap the ones you'd join.",
                    action: .go(things.isEmpty ? "Find things to do" : "See the ideas", open), open: open)
    }

    private func costsStop(_ sums: TripSums, _ me: Member) -> Stop {
        let mine = sums.balances.first { $0.memberId == me.id }?.cents ?? 0
        let count = sums.settlements.count
        let open = { path.append(.part(trip.id, .costs)) }
        guard !trip.costs.isEmpty else {
            return Stop(icon: "receipt", done: false, title: "Add costs", note: "Nothing to split yet", action: .go("Add a cost", { adding = true }), open: open)
        }
        guard trip.costsShared else {
            return Stop(icon: "receipt", done: false, title: "\(money(trip.costs.reduce(0) { $0 + $1.amountCents }, trip.currency)) so far",
                        note: trip.peopleSet ? "Not split with anyone yet" : "Split it when your friends join", action: .go("See the costs", open), open: open)
        }
        return Stop(icon: "receipt", done: trip.costsSet,
                    title: trip.costsSet ? "All settled up" : mine == 0 ? "You're all square" : "\(trip.balanceWords(mine)) \(money(abs(mine), trip.currency))",
                    note: trip.costsSet ? "Nobody owes anybody" : count == 0 ? "Waiting for a payment to be confirmed" : "\(plural(count, "payment")) \(count == 1 ? "settles" : "settle") it all",
                    action: .go("Settle up", { path.append(.settle(trip.id)) }), open: open)
    }
}

// MARK: Wording

extension Trip {
    var invite: String { "Join my trip \"\(name)\" on Togetherwhere: \(InviteCode.link(inviteCode))" }

    func organizerName(_ friends: Friends) -> String { organizer.map { friends[$0.id].name } ?? "The organizer" }

    func datesNote(_ sums: TripSums, _ friends: Friends) -> String {
        if startDate != nil { return "\(organizerName(friends)) set the dates" }
        guard let best = sums.bestDates.first else { return nights == 0 ? "Tap every day that works for you" : "Tap \(nights + 1) days in a row that work for you" }
        if best.freeMembers.count == people.count { return people.count == 1 ? "You're free the whole time" : "Everyone is free" }
        return "\(best.freeMembers.count) of \(people.count) free the whole time"
    }

    func balanceWords(_ cents: Int) -> String {
        cents > 0 ? "You're owed" : cents < 0 ? "You owe" : costs.isEmpty ? "No costs yet" : "You're all square"
    }
}

// MARK: Trail

/// One stop on the trail
struct Stop: Identifiable {
    enum Extra { case none, people, pictures([Cover]) }
    enum Action { case none, invite, go(String, () -> Void) }

    /// Different for every stop
    let icon: String
    let done: Bool
    let title: String
    let note: String
    var extra = Extra.none
    /// The button on the stop when it's next
    var action = Action.none
    let open: () -> Void
    var id: String { icon }

    /// For the lowered card: "pick a place"
    var next: String {
        let words = if case .go(let title, _) = action { title } else { title }
        return words.prefix(1).lowercased() + words.dropFirst()
    }
}

/// The stops in order on a straight line that ends at a flag. The first one left to do is opened up. It takes any number of stops.
private struct Trail: View {
    let stops: [Stop]
    let friends: Friends
    let invite: String

    private let column: CGFloat = 46

    var body: some View {
        let next = stops.firstIndex { !$0.done }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(stops.enumerated()), id: \.element.id) { i, stop in
                Group {
                    if i == next { NextStop(stop: stop, friends: friends, invite: invite) } else { Button(action: stop.open) { row(stop) }.buttonStyle(.plain) }
                }
                .padding(.leading, column + 14).padding(.vertical, 10)
                .background(alignment: .topLeading) { line(i, stop, isNext: i == next) }
            }
            HStack(spacing: 14) {
                Image(systemName: "flag.fill").font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.trail).frame(width: column)
                Text("Ready to go").font(.headline).foregroundStyle(next == nil ? Color.ink : .muted)
            }
            .padding(.top, 4)
            .accessibilityHidden(next != nil)
        }
    }

    /// The mark, with the line from the stop before and to the one after. It is orange once a stop is behind you.
    private func line(_ i: Int, _ stop: Stop, isNext: Bool) -> some View {
        VStack(spacing: 4) {
            bar(i == 0 ? .clear : stops[i - 1].done ? .trail : .track)
                .frame(maxHeight: isNext ? 18 : .infinity)
            Image(systemName: stop.done ? "checkmark" : stop.icon).font(.system(size: isNext ? 19 : 16, weight: stop.done ? .bold : .semibold))
                .foregroundStyle(stop.done ? Color.onTrail : isNext ? .onGo : .muted)
                .frame(width: isNext ? column : 38, height: isNext ? column : 38)
                .background(stop.done ? Color.trail : isNext ? .go : .panel, in: .circle)
            bar(stop.done ? .trail : .track)
        }
        .frame(width: column)
        .accessibilityHidden(true)
    }

    private func bar(_ color: Color) -> some View { Rectangle().fill(color).frame(width: 4) }

    private func row(_ stop: Stop) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(stop.title).font(.headline)
                if !stop.note.isEmpty { Text(stop.note.hasSuffix(".") ? String(stop.note.dropLast()) : stop.note).font(.subheadline).foregroundStyle(Color.muted) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            StopExtra(stop: stop, friends: friends)
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted)
        }
        .multilineTextAlignment(.leading).frame(minHeight: 46).contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityValue(stop.done ? "Done" : "")
    }
}

/// The first stop left to do, with its button
private struct NextStop: View {
    let stop: Stop
    let friends: Friends
    let invite: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: stop.open) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(stop.title).font(.title3.bold())
                        Text(stop.note).font(.subheadline).foregroundStyle(Color.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    StopExtra(stop: stop, friends: friends)
                }
                .multilineTextAlignment(.leading).contentShape(.rect)
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            switch stop.action {
            case .none: EmptyView()
            case .invite: ShareLink(item: invite) { BigLabel(title: "Share invite", icon: "square.and.arrow.up") }.pill(.go)
            case .go(let title, let action): BigButton(title: title, action: action)
            }
        }
        .padding(16).panel()
    }
}

private struct StopExtra: View {
    let stop: Stop
    let friends: Friends

    var body: some View {
        switch stop.extra {
        case .none: EmptyView()
        case .people: Avatars(friends: friends.here, size: 32, most: 5, ring: .sheet)
        case .pictures(let covers):
            HStack(spacing: -14) {
                ForEach(Array(covers.enumerated()), id: \.offset) { _, cover in
                    Thumb(cover: cover, size: 44).padding(2).background(Color.sheet, in: .rect(cornerRadius: 14))
                }
            }
        }
    }
}
