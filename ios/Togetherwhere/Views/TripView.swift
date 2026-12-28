import SwiftUI

enum Part: String, Hashable { case trip, dates, places, costs }

struct TripView: View {
    @Environment(Store.self) private var store
    let trip: Trip
    @Binding var path: [Route]
    @State private var part = Part.trip
    @State private var editing = false
    @State private var adding = false
    @State private var suggesting = false
    @State private var matching: Matching?
    @State private var leaving = false
    @State private var deleting = false

    var body: some View {
        let friends = Friends(trip, me: store.userId)
        let sums = store.sums[trip.id] ?? TripSums()
        if let me = trip.me(store.userId) {
            TabView(selection: $part) {
                Tab("Trip", systemImage: "suitcase.fill", value: Part.trip) {
                    Overview(trip: trip, sums: sums, friends: friends, me: me, part: $part) { path.append(.people(trip.id)) }
                }
                Tab("Dates", systemImage: "calendar", value: Part.dates) { DatesView(trip: trip, sums: sums, friends: friends, me: me) }
                Tab("Place", systemImage: "mappin.and.ellipse", value: Part.places) { PlacesView(trip: trip, friends: friends, me: me, suggest: { suggesting = true }, match: { matching = Matching(kind: $0, start: $1, search: $2) }) }
                Tab("Costs", systemImage: "receipt.fill", value: Part.costs) {
                    CostsView(trip: trip, sums: sums, friends: friends, me: me, add: { adding = true }, settle: { path.append(.settle(trip.id)) })
                }
            }
            .toolbar {
                if part == .trip {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button("Invite friends", systemImage: "person.badge.plus") { path.append(.people(trip.id)) }
                        Menu("More", systemImage: "ellipsis") {
                            if me.role == "organizer" { Button("Edit trip", systemImage: "pencil") { editing = true } }
                            Button("Leave trip", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) { leaving = true }
                            if me.role == "organizer" { Button("Delete trip", systemImage: "trash", role: .destructive) { deleting = true } }
                        }
                    }
                }
                if part == .costs {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Add a cost", systemImage: "plus") { adding = true }.buttonStyle(.glassProminent)
                    }
                }
                if part == .dates {
                    ToolbarItem(placement: .topBarTrailing) { Button("Invite friends", systemImage: "person.badge.plus") { path.append(.people(trip.id)) } }
                }
                if part == .places, trip.place == nil {
                    ToolbarItem(placement: .topBarTrailing) { Button("Suggest a place", systemImage: "plus") { suggesting = true } }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .fullScreenCover(isPresented: $editing) { TripForm(trip: trip) }
            .fullScreenCover(isPresented: $adding) { AddCostView(trip: trip, friends: friends, me: me) }
            .fullScreenCover(isPresented: $suggesting) { SuggestView(trip: trip) }
            .fullScreenCover(item: $matching) { MatchView(trip: trip, friends: friends, me: me, kind: $0.kind, start: $0.start, search: $0.search) }
            .alert("Leave \(trip.name)?", isPresented: $leaving) {
                Button("Leave", role: .destructive) { store.leave(trip) { path = [] } }
                Button("Cancel", role: .cancel) {}
            } message: { Text(leaveNote(me)) }
            .alert("Delete \(trip.name)?", isPresented: $deleting) {
                Button("Delete", role: .destructive) { store.deleteTrip(trip) { path = [] } }
                Button("Cancel", role: .cancel) {}
            } message: { Text("The trip and its costs are deleted for everyone. This can't be undone.") }
            #if DEBUG
            .onAppear {
                let screen = UserDefaults.standard.string(forKey: "screen") ?? ""
                if let wanted = Part(rawValue: screen) { part = wanted }
                if screen == "cost" { part = .costs; adding = true }
                if screen == "suggest" { part = .places; suggesting = true }
                if ["picked", "vote", "paused", "ideas", "idea"].contains(screen) { part = .places }
                if let step = MatchStep(rawValue: screen) { part = .places; matching = Matching(kind: .places, start: step, search: nil) }
                if screen == "square" { part = .costs }
            }
            #endif
        }
    }

    private struct Matching: Identifiable {
        let kind: MatchSearch.Kind
        let start: MatchStep
        let search: String?
        var id: String { kind.rawValue + start.rawValue }
    }

    private func leaveNote(_ me: Member) -> String {
        guard let next = trip.people.first(where: { $0.id != me.id }) else { return "You're the only one here, so the trip is deleted." }
        return me.role == "organizer"
            ? "\(next.name) becomes the organizer. Your votes and free days are deleted, and costs you're part of stay."
            : "Your votes and free days are deleted. Costs you're part of stay, so everyone's sums still add up."
    }
}

// MARK: Wording

extension Trip {
    func organizerName(_ friends: Friends) -> String { organizer.map { friends[$0.id].name } ?? "The organizer" }

    func datesNote(_ sums: TripSums, _ friends: Friends) -> String {
        if startDate != nil { return "\(organizerName(friends)) set the dates" }
        guard let best = sums.bestDates.first else { return "Tap \(nights + 1) days in a row that work for you" }
        if best.freeMembers.count == people.count { return people.count == 1 ? "You're free the whole time" : "Everyone is free" }
        return "\(best.freeMembers.count) of \(people.count) free the whole time"
    }

    func balanceWords(_ cents: Int) -> String {
        cents > 0 ? "You're owed" : cents < 0 ? "You owe" : costs.isEmpty ? "No costs yet" : "You're all square"
    }
}

// MARK: Overview

/// One stop on the trail
struct Stop: Identifiable {
    enum Extra { case none, people, days(String), picture(Cover) }

    /// Different for every stop
    let icon: String
    let done: Bool
    let title: String
    let note: String
    var extra = Extra.none
    let open: () -> Void
    var id: String { icon }
}

private struct Overview: View {
    @Environment(Store.self) private var store
    let trip: Trip
    let sums: TripSums
    let friends: Friends
    let me: Member
    @Binding var part: Part
    let openPeople: () -> Void

    var body: some View {
        let stops = self.stops
        let left = stops.count { !$0.done }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(trip.name).font(.system(size: 38, weight: .bold)).tracking(-1.1).accessibilityAddTraits(.isHeader)
                Text("\(plural(trip.nights, "night")), \(left == 0 ? "every stop done" : "\(plural(left, "stop")) to go")").font(.body.weight(.medium))
                Trail(stops: stops, friends: friends, trip: trip).padding(.top, 34)
            }
            .foregroundStyle(Color.ink).padding(.horizontal, 16).padding(.bottom, 24)
        }
        .background { Terrain().ignoresSafeArea() }
    }

    private var stops: [Stop] {
        let start = trip.startDate ?? sums.bestDates.first?.start
        let ranked = store.visiblePlaces(trip).sorted { $0.votes.count > $1.votes.count }
        let top = trip.place ?? ranked.first
        let tied = trip.place == nil && ranked.count > 1 && ranked[0].votes.count == ranked[1].votes.count
        let mine = sums.balances.first { $0.memberId == me.id }?.cents ?? 0
        let count = sums.settlements.count
        let things = store.visibleThings(trip), wanted = things.count { !$0.votes.isEmpty }
        return [
            Stop(icon: "person.2.fill", done: trip.peopleSet,
                 title: friends.here.count == 1 ? "Just you so far" : "\(friends.here.count) people in",
                 note: friends.here.count == 1 ? "Invite your friends" : "Invite more anytime", extra: .people, open: openPeople),
            Stop(icon: "calendar", done: trip.datesSet,
                 title: start.map { Day.range($0, nights: trip.nights) } ?? "No dates yet",
                 note: trip.datesSet ? "Dates are set" : trip.datesNote(sums, friends), extra: start.map { .days($0) } ?? .none) { part = .dates },
            Stop(icon: "mappin.and.ellipse", done: trip.placeSet,
                 title: top == nil ? "No place yet" : tied ? "Tied vote" : top?.name ?? "",
                 note: trip.placeSet ? "You're going" : top == nil ? "Suggest the first one" : tied ? "Break the tie" : "Ahead with \(plural(top?.votes.count ?? 0, "vote"))",
                 extra: top.map { .picture(.of($0.cover ?? trip.cover)) } ?? .none) { part = .places },
            Stop(icon: "ticket", done: trip.todoSet, title: "Things to do",
                 note: !trip.placeSet ? "After you pick a place" : wanted > 0 ? "\(plural(wanted, "idea")) with someone in" : things.isEmpty ? "Find some for your dates" : "Tap the ones you'd join") { part = .places },
            Stop(icon: "receipt", done: trip.costsSet,
                 title: trip.costs.isEmpty ? "No costs yet" : trip.costsSet ? "All settled up" : mine == 0 ? "You're all square" : "\(trip.balanceWords(mine)) \(money(abs(mine), trip.currency))",
                 note: trip.costs.isEmpty ? "Add the first one" : trip.costsSet || count == 0 ? "Nobody owes anybody" : "\(plural(count, "payment")) \(count == 1 ? "settles" : "settle") it all") { part = .costs },
        ]
    }
}

/// The stops, with a trail that winds from one to the next and ends at a flag. It takes any number of stops.
private struct Trail: View {
    let stops: [Stop]
    let friends: Friends
    let trip: Trip

    private struct Marks: PreferenceKey {
        static let defaultValue: [Int: Anchor<CGPoint>] = [:]
        static func reduce(value: inout [Int: Anchor<CGPoint>], nextValue: () -> [Int: Anchor<CGPoint>]) { value.merge(nextValue()) { $1 } }
    }

    var body: some View {
        VStack(spacing: 16) {
            ForEach(Array(stops.enumerated()), id: \.element.id) { i, stop in
                HStack(spacing: 10) {
                    if i % 2 == 1 { mark(i, stop) ; Spacer(minLength: 0) }
                    Button(action: stop.open) { card(stop) }.buttonStyle(.plain).frame(maxWidth: 270)
                    if i % 2 == 0 { Spacer(minLength: 0); mark(i, stop) }
                }
            }
            HStack(spacing: 6) {
                TripFlag().anchorPreference(key: Marks.self, value: .bottomLeading) { [stops.count: $0] }
                if stops.allSatisfy(\.done) { Text("Ready to go").font(.headline) }
            }
            .frame(maxWidth: .infinity).padding(.top, 6)
            .accessibilityHidden(!stops.allSatisfy(\.done))
        }
        .backgroundPreferenceValue(Marks.self) { marks in
            GeometryReader { area in
                let points = [CGPoint(x: area.size.width * 0.5, y: -24)] + (0...stops.count).compactMap { marks[$0].map { area[$0] } }
                ZStack {
                    line(points, upTo: points.count).stroke(Color.road, style: StrokeStyle(lineWidth: 15, lineCap: .round))
                    line(points, upTo: points.count).stroke(Color.trail, style: StrokeStyle(lineWidth: 7, lineCap: .round, dash: [0.5, 14]))
                    line(points, upTo: walked).stroke(Color.trail, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                }
            }
            .accessibilityHidden(true)
        }
    }

    /// How many points of the trail are behind you
    private var walked: Int {
        let first = stops.firstIndex { !$0.done } ?? stops.count
        return first == stops.count ? first + 2 : first + 1
    }

    private func line(_ points: [CGPoint], upTo count: Int) -> Path {
        Path { path in
            for (i, point) in points.prefix(count).enumerated() {
                guard i > 0 else { path.move(to: point); continue }
                let before = points[i - 1], half = (point.y - before.y) * 0.5
                path.addCurve(to: point, control1: CGPoint(x: before.x, y: before.y + half), control2: CGPoint(x: point.x, y: point.y - half))
            }
        }
    }

    private func mark(_ i: Int, _ stop: Stop) -> some View {
        Image(systemName: stop.done ? "checkmark" : stop.icon).font(.system(size: 20, weight: stop.done ? .bold : .semibold))
            .foregroundStyle(stop.done ? Color.onTrail : .ink)
            .frame(width: 52, height: 52)
            .background(stop.done ? Color.trail : .card, in: .circle)
            .overlay { Circle().strokeBorder(stop.done ? Color.card : .trail, lineWidth: 4) }
            .shadow(color: .black.opacity(0.16), radius: 7, y: 4)
            .anchorPreference(key: Marks.self, value: .center) { [i: $0] }
            .accessibilityHidden(true)
    }

    private func card(_ stop: Stop) -> some View {
        HStack(spacing: 14) {
            if case .picture(let cover) = stop.extra { Thumb(cover: cover, size: 76) }
            VStack(alignment: .leading, spacing: 3) {
                Text(stop.title).font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
                Text(stop.note).font(.subheadline).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
                if case .people = stop.extra { Avatars(friends: friends.here, size: 32).padding(.top, 8) }
                if case .days(let start) = stop.extra {
                    let days = (0...min(trip.nights, 3)).map { Day.adding($0, to: start) }
                    // Dates can be set before anyone marks a free day
                    let marked = trip.people.contains { person in days.contains { person.isFree($0) } }
                    HStack(spacing: 10) {
                        ForEach(days, id: \.self) { day in
                            VStack(spacing: 4) {
                                Text("\(Day.number(day))").font(.headline)
                                if marked { Strap(friends: friends.here, on: { trip.member($0.id)?.isFree(day) == true }, gap: 1).frame(height: 8) }
                            }
                        }
                    }
                    .padding(.top, 8).accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading).padding(.horizontal, 16).padding(.vertical, 14).card().contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint(stop.done ? "Done" : "")
    }
}
