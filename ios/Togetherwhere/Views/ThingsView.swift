import MapKit
import SwiftUI

/// Things to do at the place that was picked
struct ThingsView: View {
    @Environment(Store.self) private var store
    let trip: Trip
    let friends: Friends
    let me: Member
    /// Opens the matchmaker at a step, with the search to watch if one was just started
    let match: (MatchStep, String?) -> Void
    let pickPlace: () -> Void

    var body: some View {
        if let place = trip.place {
            ThingsMap(trip: trip, friends: friends, me: me, place: place, find: find)
        } else {
            PanelPage(spots: store.spots(trip)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Things to do").heading()
                    Text("Pick a place first, then find things to do there.").foregroundStyle(Color.muted)
                }
                BigButton(title: "Pick a place", action: pickPlace)
            }
        }
    }

    private func find() {
        if trip.lastSearch(.activities)?.isRunning == true {
            match(.searching, nil)
        } else if trip.answer(me.id) == nil {
            match(.answer, nil)
        } else if !store.isAdult {
            match(.consent, nil)
        } else {
            store.startSearch(trip, .activities) { match(.searching, $0) }
        }
    }
}

/// The ideas on a street map of the place, with a card that lists them or shows the one that was tapped
private struct ThingsMap: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    let trip: Trip
    let friends: Friends
    let me: Member
    let place: Place
    let find: () -> Void
    @Environment(\.isBeside) private var isBeside
    @State private var open: String?
    @State private var adding = false
    @State private var own = ""
    private let finder = PlaceFinder.shared

    var body: some View {
        let things = store.visibleThings(trip)
        let thing = things.first { $0.id == open }
        let stay = store.shown(trip, trip.bookings).first { $0.kind == .stay && finder.spot(of: $0) != nil }
        MapPage(pins: [], tap: { id in if things.contains(where: { $0.id == id }) { open = id } }, street: plan(things, stay)) { _ in
            if let thing {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(thing.name).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Text([thing.town, thing.summary(friends)].filter { !$0.isEmpty }.joined(separator: ". ")).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 0)
                    Button("Close", systemImage: "xmark") { open = nil }.labelStyle(.iconOnly).font(.body.weight(.bold)).foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44).background(Color.field, in: .circle)
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Things to do").heading()
                    Text(things.isEmpty ? "In \(place.name)." : "In \(place.name). Orange pins are the ones you're in for.").foregroundStyle(Color.muted)
                }
            }
        } content: { _ in
            if let thing { detail(thing, from: stay) } else { list(things, from: stay) }
        }
        // The card has its own way back to the list
        .navigationBarBackButtonHidden(thing != nil || isBeside)
        .toolbar {
            if thing == nil { ToolbarItem(placement: .topBarTrailing) { Button("Add your own idea", systemImage: "plus") { adding = true } } }
        }
        .alert("Add your own idea", isPresented: $adding) {
            TextField("Sunset picnic", text: $own)
            Button("Add", action: add)
            Button("Cancel", role: .cancel) { own = "" }
        } message: { Text("Everyone on the trip sees it and can say they're in.") }
        .task(id: things.map(\.id) + store.shown(trip, trip.bookings).compactMap(\.spotKey)) { await locate(things) }
        #if DEBUG
        .onAppear { if UserDefaults.standard.string(forKey: "screen") == "idea" { open = things.first { !$0.onDates.isEmpty }?.id } }
        #endif
    }

    private func plan(_ things: [Activity], _ stay: Booking?) -> StreetPlan {
        var pins = things.compactMap { thing -> StreetPin? in
            guard let spot = finder.spot("idea:\(thing.id)") else { return nil }
            return StreetPin(id: thing.id, name: thing.name, lat: spot.latitude, lon: spot.longitude, cover: .of(thing.cover), hearts: thing.votes.count,
                             lead: thing.votes.contains { $0.memberId == me.id })
        }
        if let stay, let spot = finder.spot(of: stay) {
            pins.append(StreetPin(id: "stay", name: stay.name, lat: spot.latitude, lon: spot.longitude, icons: [stay.kind.icon], named: true))
        }
        return StreetPlan(pins: pins, focus: pins.contains { $0.id == open } ? open : nil, lat: place.lat, lon: place.lon)
    }

    /// Asks Apple Maps where the ideas that AI suggested are, and how far from where the group stays. Its answers aren't kept.
    private func locate(_ things: [Activity]) async {
        #if DEBUG
        if store.isDemo { return finder.useSamples() }
        #endif
        guard let center = place.center else { return }
        let stay = store.shown(trip, trip.bookings).first { $0.kind == .stay && $0.spotKey != nil }
        if let stay, let key = stay.spotKey { await finder.find(key, stay.address ?? "", near: center) }
        let suggested = things.filter { !$0.town.isEmpty }.prefix(12)
        for thing in suggested {
            let words = [IdeaSpot.place(in: thing.name), thing.town, place.region].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: ", ")
            await finder.find("idea:\(thing.id)", words, near: center) { found in
                IdeaSpot.matches(thing.name, found.name ?? "", town: thing.town) && found.location.distance(from: center) < 80_000
            }
        }
        let from = stay?.spotKey.flatMap { finder.items[$0] } ?? MKMapItem(location: center, address: nil)
        for thing in suggested {
            if let to = finder.items["idea:\(thing.id)"] { await finder.measure("idea:\(thing.id)", from: from, to: to) }
        }
    }

    private func add() {
        let clean = String(own.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        own = ""
        // What was typed is there again the next time, if the server didn't take it
        if !clean.isEmpty { store.addActivity(trip, clean) { if own.isEmpty { own = clean } } }
    }

    /// "1.7 mi from Cabin"
    private func far(_ thing: Activity, from stay: Booking?, time: Bool = false) -> String? {
        finder.legs["idea:\(thing.id)"].map { "\(time ? "\($0.summary) by car" : $0.distance) from \(stay?.name ?? place.name)" }
    }

    // MARK: The list

    @ViewBuilder private func list(_ things: [Activity], from stay: Booking?) -> some View {
        let status = store.sums[trip.id]?.match ?? MatchStatus()
        let running = trip.lastSearch(.activities)?.isRunning == true
        let canFind = !store.phoneSaysMinor && (running || (status.activitiesLeft > 0 && !status.paused))
        if things.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("What will you do there?").font(.title3.bold())
                Text(running ? "Claude is looking for things that suit you all."
                    : canFind ? "AI suggests things that fit your moods and are open on your dates. Everyone taps the ones they'd join."
                    : status.paused ? "AI suggestions are taking a break. You can still add your own ideas."
                    : "Add your own ideas, and everyone taps the ones they'd join.")
                    .font(.subheadline).foregroundStyle(Color.muted)
            }
            if canFind { BigButton(title: running ? "Watch" : "Find things to do", busy: store.busy, action: find) }
            BigButton(title: "Add your own idea", icon: "plus", look: .tint) { adding = true }
        } else {
            ForEach(things) { row($0, from: stay) }
            if canFind { BigButton(title: running ? "Claude is looking" : "Find more ideas", look: .tint, busy: store.busy, action: find) }
            if things.contains(where: { $0.addedBy == nil }) {
                Text("\(status.paused ? "" : "\(plural(status.activitiesLeft, "search", "searches")) left for this place. ")Some ideas are suggested by AI, so check times and prices before you go.")
                    .font(.footnote).foregroundStyle(Color.muted)
            }
        }
    }

    private func row(_ thing: Activity, from stay: Booking?) -> some View {
        let joined = thing.votes.contains { $0.memberId == me.id }
        let onMap = finder.spot("idea:\(thing.id)") != nil
        return HStack(spacing: 12) {
            Button { open = thing.id } label: {
                HStack(spacing: 13) {
                    Thumb(cover: .of(thing.cover), size: 66)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(thing.name).font(.headline).lineLimit(2)
                        Text(thing.summary(friends)).font(.footnote).foregroundStyle(Color.muted)
                        if onMap || !thing.town.isEmpty {
                            Label(far(thing, from: stay) ?? thing.town, systemImage: "mappin").labelStyle(.titleAndIcon).font(.footnote).foregroundStyle(Color.muted)
                        }
                        HStack(spacing: 8) {
                            if !thing.votes.isEmpty { Avatars(friends: thing.votes.map { friends[$0.memberId] }, size: 24, most: 4, ring: .sheet) }
                            Text(thing.votes.isEmpty ? "Nobody in yet" : "\(thing.votes.count) in").font(.footnote.weight(.semibold)).foregroundStyle(Color.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint(onMap ? "Shows it on the map" : "Shows more about it")
            Button { store.toggleJoined(trip, thing, me) } label: { Image(systemName: joined ? "heart.fill" : "heart").font(.title3).frame(width: 48, height: 48) }
                .pill(joined ? .hot : .tint)
                .accessibilityLabel(joined ? "You're in for \(thing.name)" : "Say you're in for \(thing.name)").accessibilityAddTraits(joined ? .isSelected : [])
                .sensoryFeedback(.selection, trigger: joined)
        }
    }

    // MARK: One idea

    @ViewBuilder private func detail(_ thing: Activity, from stay: Booking?) -> some View {
        let joined = thing.votes.contains { $0.memberId == me.id }
        let spot = finder.items["idea:\(thing.id)"]
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                BigButton(title: joined ? "You're in" : "I'm in", icon: joined ? "heart.fill" : "heart", look: joined ? .hot : .go) { store.toggleJoined(trip, thing, me) }
                BigButton(title: "Directions", icon: "arrow.triangle.turn.up.right.diamond", look: .tint) {
                    if let spot { spot.showWay() } else { openURL(thing.mapsLink(near: place)) }
                }
                .accessibilityHint("Opens in Maps")
            }
            Text([far(thing, from: stay, time: true), "Directions open in Maps."].compactMap(\.self).joined(separator: ". "))
                .font(.footnote).foregroundStyle(Color.muted)
        }
        if !thing.votes.isEmpty {
            HStack(spacing: 10) {
                Avatars(friends: thing.votes.map { friends[$0.memberId] }, size: 32, ring: .sheet)
                Text("In so far: \(nameList(thing.votes.map { friends[$0.memberId].name }))").font(.subheadline).foregroundStyle(Color.muted)
            }
            .accessibilityElement(children: .combine)
        }
        if !thing.why.isEmpty { Text(thing.why) }
        if !thing.onDates.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("On your dates").font(.headline)
                Text(thing.onDates).foregroundStyle(Color.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(18).panel()
        }
        if !thing.fits.isEmpty {
            HStack(spacing: 10) {
                Avatars(friends: thing.fits.map { friends[$0] }, size: 32, ring: .sheet)
                Text("A good fit for \(nameList(thing.fits.map { friends[$0].name }))").font(.subheadline).foregroundStyle(Color.muted)
            }
            .accessibilityElement(children: .combine)
        }
        HStack(spacing: 18) {
            if let website = thing.website, let link = URL(string: website) { Button("Website") { openURL(link) }.foregroundStyle(Color.onTint) }
            Spacer(minLength: 0)
            if thing.addedBy == nil { Button("Report") { store.reportSuggestion(thing.id); open = nil }.foregroundStyle(Color.muted) }
            if thing.addedBy == me.id || me.role == "organizer" { Button("Remove") { store.deleteActivity(trip, thing); open = nil }.foregroundStyle(Color.danger) }
        }
        .font(.subheadline.weight(.semibold)).buttonStyle(TallText())
        if thing.addedBy == nil { Text("Suggested by AI. Check times and prices before you go.").font(.footnote).foregroundStyle(Color.muted) }
    }
}

extension Activity {
    /// "2 to 3 hours, $25 each", or whose idea it was
    func summary(_ friends: Friends) -> String {
        guard addedBy == nil else { let by = friends[addedBy]; return by.isMe ? "Your idea" : "\(by.name)'s idea" }
        return [duration, price.prefix(1).lowercased() + price.dropFirst()].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    func mapsLink(near place: Place?) -> URL {
        var link = URLComponents(string: "https://maps.apple.com/")!
        link.queryItems = [URLQueryItem(name: "q", value: [name, town.isEmpty ? place?.name : town, place?.region].compactMap(\.self).joined(separator: ", "))]
        return link.url!
    }
}

/// Words to tap, with room around them for a finger
private struct TallText: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(minWidth: 44, minHeight: 44).contentShape(.rect).opacity(configuration.isPressed ? 0.5 : 1)
    }
}
