import SwiftUI

/// The trip at a glance: a map with the places, and a card you can pull. The card is one list of everything to plan and share, the same at every stage.
/// Until a place is picked it opens full; after that it opens half, over the map.
struct TripView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.pane) private var pane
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
            // Inviting is with the group's things, so the steps start at the dates
            let steps = stops.filter { $0.icon != "person.2.fill" }
            let done = steps.count { $0.done }
            let next = steps.first { !$0.done }
            // Only on a day with something booked
            let plan = DayPlan(store.shown(trip, trip.bookings), now: now)
            // Nothing is hidden while the trip is still being planned: the map has little to show until there's a place
            let planning = trip.place == nil && plan == nil
            MapPage(pins: pins, zoom: trip.place == nil ? 4.1 : 4.8, tap: { _ in path.append(.part(trip.id, .places)) }, street: street, unfolds: !planning, opens: planning ? .full : .half) { height in
                VStack(alignment: .leading, spacing: 0) {
                    if pane == .panel {
                        PanelBar {
                            Button("All trips", systemImage: "chevron.left") { path = [] }.glassEffect(.regular.interactive(), in: .circle)
                            Spacer(minLength: 0)
                            HStack(spacing: 0) { buttons(me, plan != nil) }.glassEffect(.regular.interactive(), in: .capsule)
                        }
                        .padding(.horizontal, -6).padding(.bottom, 12)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trip.name).font(.system(.title, weight: .bold)).tracking(-0.6).lineLimit(2).accessibilityAddTraits(.isHeader)
                        Text(plan.map { soon($0, lowered: height == .low) } ?? summary(next, done: done, of: steps.count, lowered: height == .low))
                            .foregroundStyle(Color.muted).id(height == .low).transition(.takesOver)
                    }
                }
            } content: { _ in
                if let plan { TravelDay(plan: plan, friends: friends, now: now) { path.append(.tool(trip.id, .bookings)) } }
                // The same list at every stage: what's decided is checked, what's next is marked
                Planner(trip: trip, stops: stops, friends: friends, people: { path.append(.people(trip.id)) }) { tool in
                    // Chat goes straight to the group once its link is there
                    if tool != .chat { path.append(.tool(trip.id, tool)) } else if let link = trip.chatUrl.flatMap(URL.init) { openURL(link) } else { chatting = true }
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) { buttons(me, plan != nil) }
            }
            // On an iPad the panel has them
            .toolbar(pane == .map ? .hidden : .automatic, for: .navigationBar)
            .pageName(trip.name)
            .eachMinute($now)
            .sheet(isPresented: $editing) { TripForm(trip: trip).asSheet().modifier(RoomyForm()) }
            .sheet(isPresented: $adding) { AddCostView(trip: trip, friends: friends, me: me).asSheet() }
            .sheet(isPresented: $chatting) { ChatSheet(trip: trip) }
            #if DEBUG
            .onAppear { if UserDefaults.standard.string(forKey: "screen")?.hasPrefix("chat") == true, pane != .map { chatting = true } }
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

    /// At the top of the page, or of the panel on an iPad
    @ViewBuilder private func buttons(_ me: Member, _ travels: Bool) -> some View {
        if travels {
            Button("Group chat", systemImage: "ellipsis.bubble") {
                if let link = trip.chatUrl.flatMap(URL.init) { openURL(link) } else { chatting = true }
            }
        } else {
            Button("Invite friends", systemImage: "person.badge.plus") { path.append(.people(trip.id)) }
        }
        Menu("More", systemImage: "ellipsis") {
            if travels { Button("Invite friends", systemImage: "person.badge.plus") { path.append(.people(trip.id)) } }
            if me.role == "organizer" { Button("Edit trip", systemImage: "pencil") { editing = true } }
            if trip.chatUrl != nil { Button("Change chat link", systemImage: "ellipsis.bubble") { chatting = true } }
            Button("Leave trip", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { leaving = true }
            if me.role == "organizer" { Button("Delete trip", systemImage: "trash", role: .destructive) { deleting = true } }
        }
    }

    /// Where the trip is going, or the places in the vote with the one ahead in the trail's color
    private var pins: [MapPin] {
        if let place = trip.place { return [named(place.pin(in: trip, size: 76, lead: true))].compactMap(\.self) }
        let ranked = store.visiblePlaces(trip).sorted { $0.votes.count > $1.votes.count }
        let lead = ranked.count > 1 && ranked[0].votes.count == ranked[1].votes.count ? nil : ranked.first.flatMap { $0.votes.isEmpty ? nil : $0 }
        return ranked.reversed().compactMap { named($0.pin(in: trip, number: $0.votes.isEmpty ? nil : $0.votes.count, size: $0 == lead ? 70 : 58, lead: $0 == lead)) }
    }

    /// The same pins on Apple Maps, which needs a connection. Without one the page shows our own map, which is in the app.
    private var street: StreetPlan? {
        guard Connection.shared.isOnline else { return nil }
        return StreetPlan(pins: pins.map {
            StreetPin(id: $0.id, name: $0.name, lat: $0.lat, lon: $0.lon, cover: $0.cover, icons: ["mappin"], hearts: $0.number ?? 0, lead: $0.lead, named: true)
        })
    }

    private func named(_ pin: MapPin?) -> MapPin? {
        var pin = pin
        pin?.named = true
        return pin
    }

    /// Under the trip's name: how far along it is, or what's next when the card is lowered
    private func summary(_ next: Stop?, done: Int, of count: Int, lowered: Bool) -> String {
        if lowered { return next.map { "Next: \($0.next)" } ?? "Ready to go" }
        return "\(trip.length) · \(done == 0 ? "\(count) steps to go" : done == count ? "every step done" : "\(done) of \(count) steps done")"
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

// MARK: Steps

/// One step of the plan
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

/// A trip as one list in two groups like the iPhone's Settings: what to decide, then what the group shares
private struct Planner: View {
    @Environment(Store.self) private var store
    @Environment(\.pane) private var pane
    @Environment(\.pageBeside) private var pageBeside
    @Environment(\.panelWhole) private var panelWhole
    let trip: Trip
    let stops: [Stop]
    let friends: Friends
    let people: () -> Void
    let tool: (Tool) -> Void

    var body: some View {
        // Inviting is with the group's things, so the plan starts at the dates
        let plan = stops.filter { $0.icon != "person.2.fill" }
        let next = plan.first { !$0.done }?.id
        let needed = store.shown(trip, trip.packing).count { $0.broughtBy == nil }
        VStack(alignment: .leading, spacing: 0) {
            group("Plan the trip") {
                ForEach(Array(plan.enumerated()), id: \.element.id) { i, stop in
                    if i > 0 { Divider().padding(.leading, 62) }
                    row(stop.done ? "checkmark" : stop.icon, stop.title, (stop.id == next ? "Next: " : "") + clean(pane != nil && stop.icon == "calendar" ? String(stop.note.prefix { $0 != "." }) : stop.note), mark: stop.done ? .done : stop.id == next ? .next : .plain, on: isOpen(stop), action: stop.open) {
                        StopExtra(stop: stop, friends: friends)
                    }
                    .accessibilityValue(stop.done ? "Done" : "")
                }
            }
            group("For the group") {
                row("person.2.fill", "People", trip.peopleSet ? "\(friends.here.count) people in" : "Just you so far. Invite friends", on: isOpen(.people(trip.id)), action: people) {
                    // Your own picture too, even while it's just you
                    Avatars(friends: friends.here, size: 30, most: pane == .panel && panelWhole < SidePanel.whole ? 2 : 4, ring: .panel)
                }
                Divider().padding(.leading, 62)
                row("ellipsis.bubble", "Group chat", trip.chatUrl == nil ? "Add your WhatsApp or other group" : "Open the group") { tool(.chat) } extra: { EmptyView() }
                Divider().padding(.leading, 62)
                row("photo", "Photos", trip.photos.isEmpty ? "Share album links" : plural(trip.photos.count, "album"), on: isOpen(.tool(trip.id, .photos))) { tool(.photos) } extra: { EmptyView() }
                Divider().padding(.leading, 62)
                row("airplane", "Bookings", trip.bookings.isEmpty ? "Flights, stays and cars" : plural(store.shown(trip, trip.bookings).count, "booking"), on: isOpen(.tool(trip.id, .bookings))) { tool(.bookings) } extra: { EmptyView() }
                Divider().padding(.leading, 62)
                row("backpack", "Packing", needed > 0 ? "\(needed) still needed" : "Who brings what", on: isOpen(.tool(trip.id, .packing))) { tool(.packing) } extra: { EmptyView() }
            }
        }
    }

    /// True for the row whose page is open beside the panel, on an iPad
    private func isOpen(_ page: Route) -> Bool { pane == .panel && pageBeside == page }

    private func isOpen(_ stop: Stop) -> Bool {
        switch stop.icon {
        case "calendar": isOpen(.part(trip.id, .dates))
        case "mappin.and.ellipse": isOpen(.part(trip.id, .places))
        case "ticket": isOpen(.part(trip.id, .things))
        case "receipt": isOpen(.part(trip.id, .costs)) || isOpen(.settle(trip.id))
        default: false
        }
    }

    private enum Mark { case plain, next, done }

    private func clean(_ note: String) -> String {
        let note = note.hasSuffix(".") ? String(note.dropLast()) : note
        return note.isEmpty ? note : note.prefix(1).lowercased() + note.dropFirst()
    }

    private func group(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased()).font(.footnote.weight(.semibold)).foregroundStyle(Color.muted).padding(.leading, 6).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { rows() }.padding(.horizontal, 14).panel(22)
        }
        .padding(.top, 14)
    }

    private func row(_ icon: String, _ title: String, _ note: String, mark: Mark = .plain, on: Bool = false, action: @escaping () -> Void, @ViewBuilder extra: () -> some View) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 16, weight: mark == .done ? .bold : .semibold))
                    .foregroundStyle(mark == .done ? Color.onTrail : mark == .next ? .onGo : .onTint)
                    .frame(width: 36, height: 36)
                    .background(mark == .done ? Color.trail : mark == .next ? .go : .tint, in: .rect(cornerRadius: 11))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.headline)
                    if !note.isEmpty { Text(note.prefix(1).uppercased() + note.dropFirst()).font(.subheadline).foregroundStyle(Color.muted) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                extra()
                // On an iPad the page opens beside the list, and the row is marked instead
                if pane == nil { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted).accessibilityHidden(true) }
            }
            .multilineTextAlignment(.leading).padding(.vertical, 9).frame(minHeight: 58).contentShape(.rect)
            .background { if on { RoundedRectangle(cornerRadius: 16).fill(Color.picked).padding(.horizontal, -9).padding(.vertical, 2) } }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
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
