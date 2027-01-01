import SwiftUI

extension Place {
    var removeNote: String { votes.isEmpty ? "It leaves the vote for everyone." : "It leaves the vote for everyone, with its \(plural(votes.count, "vote"))." }

    /// Maps finds the place by its name, which works better than a dot in the middle of it
    var mapsLink: URL {
        var link = URLComponents(string: "https://maps.apple.com/")!
        link.queryItems = [URLQueryItem(name: "q", value: (address ?? "").isEmpty ? [name, region].compactMap(\.self).joined(separator: ", ") : address)]
        return link.url!
    }

    func pin(in trip: Trip, number: Int? = nil, size: CGFloat, lead: Bool) -> MapPin? {
        guard let lat, let lon else { return nil }
        return MapPin(id: id, name: name, lat: lat, lon: lon, cover: .of(cover ?? trip.cover), number: number, size: size, lead: lead)
    }
}

struct PlacesView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    let trip: Trip
    let friends: Friends
    let me: Member
    let suggest: () -> Void
    let match: (MatchStep) -> Void
    let things: () -> Void
    /// Everyone sees these right away, so they are asked about first
    @State private var picking: Place?
    @State private var removing: Place?
    @State private var reopening = false
    /// A typed-in place that is being given a spot on the map
    @State private var locating: Place?
    @State private var choosing = false
    @Environment(\.isRoomy) private var isRoomy
    @Environment(\.dynamicTypeSize) private var textSize

    private var iOrganize: Bool { me.role == "organizer" }

    var body: some View {
        Group { if let place = trip.place { picked(place) } else { voting } }
            .alert("Go to \(picking?.name ?? "")?", isPresented: .init(get: { picking != nil }, set: { if !$0 { picking = nil } }), presenting: picking) { place in
                Button("Pick this place") { store.setPlace(trip, place) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in Text("This ends the vote for everyone on the trip. You can change it later.") }
            .alert("Remove \(removing?.name ?? "")?", isPresented: .init(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { place in
                Button("Remove", role: .destructive) { store.deletePlace(trip, place) }
                Button("Cancel", role: .cancel) {}
            } message: { place in Text(place.removeNote) }
            .alert("Change the place?", isPresented: $reopening) {
                Button("Go back to the vote") { store.setPlace(trip, nil) }
                Button("Cancel", role: .cancel) {}
            } message: { Text("The vote opens again for everyone, with the votes it had.") }
            .sheet(item: $locating) { SuggestView(trip: trip, locating: $0).asSheet() }
            #if DEBUG
            .onAppear { if UserDefaults.standard.string(forKey: "screen") == "where" { locating = trip.places.first(where: \.isNowhere) } }
            #endif
    }

    // MARK: Picked

    private func picked(_ place: Place) -> some View {
        let pins = [place.pin(in: trip, size: 78, lead: true)].compactMap(\.self)
        return MapPage(pins: pins, street: .places(pins, around: 60_000)) { _ in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(place.name) it is").heading()
                    if let region = place.whereabouts { Text(region).foregroundStyle(Color.muted) }
                }
                Spacer(minLength: 0)
                if iOrganize { SmallButton(title: "Change", look: .tint) { reopening = true } }
            }
        } content: { _ in
            HStack(spacing: 12) {
                if !place.votes.isEmpty { Avatars(friends: voters(place), size: 36, ring: .sheet) }
                Text(place.votes.isEmpty ? "\(trip.organizerName(friends)) picked the place" : "\(place.votes.count) of \(trip.people.count) voted for it").foregroundStyle(Color.muted)
            }
            BigButton(title: "Things to do", icon: "ticket", action: things)
            BigButton(title: "Open in Apple Maps", icon: "arrow.up.forward.square", look: .tint) { openURL(place.mapsLink) }
        }
    }

    // MARK: Voting

    private var voting: some View {
        let places = store.visiblePlaces(trip)
        let ranked = places.enumerated().sorted { ($1.element.votes.count, $0.offset) < ($0.element.votes.count, $1.offset) }.map(\.element)
        let tied = ranked.count > 1 && ranked[0].votes.count == ranked[1].votes.count
        let lead = tied || ranked.first?.votes.isEmpty != false ? nil : ranked.first
        let picks = iOrganize ? "You pick the final place." : "\(trip.organizerName(friends)) picks the final place."
        // The leader is drawn last, so it's on top
        let pins = ranked.reversed().compactMap { $0.pin(in: trip, number: $0.votes.isEmpty ? nil : $0.votes.count, size: $0 == lead ? 70 : 56, lead: $0 == lead) }
        return MapPage(pins: pins, zoom: 4.1, street: .places(pins, around: 400_000), foot: iOrganize && !ranked.isEmpty ? AnyView(pickBar) : nil) { _ in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Where to?").heading()
                    Group {
                        if places.isEmpty {
                            Text("No places yet. Suggest the first one.")
                        } else if let lead {
                            Text("\(lead.name) is ahead. \(picks)")
                        } else {
                            Text(tied && ranked[0].votes.count > 0 ? "It\u{2019}s a tie. \(picks)" : "Vote for every place you like. \(picks)")
                        }
                    }
                    .font(.subheadline).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 0)
            }
        } content: { _ in
            if !store.phoneSaysMinor { MatchCard(trip: trip, friends: friends, me: me, status: store.sums[trip.id]?.match ?? MatchStatus()) { match($0) } }
            ForEach(ranked) { row($0) }
            if places.isEmpty { BigButton(title: "Suggest a place", action: suggest) }
        }
        .sheet(isPresented: $choosing) {
            PickSheet(trip: trip, places: ranked, tied: tied) { store.setPlace(trip, $0) }.asSheet().presentationDetents([.medium, .large])
        }
    }

    /// Always in view for the one who decides, tie or not, so that nobody has to find it
    @ViewBuilder private var pickBar: some View {
        let note = Text("You\u{2019}re the organizer. Pick when the group has voted.").font(.footnote).foregroundStyle(Color.muted)
        let pick = BigButton(title: "Pick the final place") { choosing = true }
        if isRoomy, !textSize.isAccessibilitySize {
            HStack(spacing: 20) { note; Spacer(minLength: 0); pick.frame(width: 250) }.frame(maxWidth: 860)
        } else {
            VStack(spacing: 8) { note.multilineTextAlignment(.center); pick }
        }
    }

    private func voters(_ place: Place) -> [Friend] { place.votes.map { friends[$0.memberId] } }

    private func source(_ place: Place, _ by: Friend) -> String {
        if place.matched { return place.costCents.map { "Matched, about \(roughMoney($0, trip.currency)) each" } ?? "From the matchmaker" }
        return by.isMe ? "Your suggestion" : "\(by.name)'s suggestion"
    }

    private func row(_ place: Place) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            options(place)
            // A name that was only typed has no pin. The one who suggested it and the organizer can say where it is.
            if place.isNowhere, iOrganize || friends[place.suggestedBy].isMe {
                Button { locating = place } label: {
                    Label("Not on the map. Add where it is", systemImage: "mappin.slash").font(.footnote.weight(.semibold)).foregroundStyle(Color.onTint).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain).padding(.leading, 75).padding(.bottom, -10)
                .accessibilityLabel("\(place.name) is not on the map. Add where it is")
            }
        }
    }

    private func options(_ place: Place) -> some View {
        let voted = place.votes.contains { $0.memberId == me.id }
        let by = friends[place.suggestedBy]
        return HStack(spacing: 13) {
            Menu {
                Button("Open in Apple Maps", systemImage: "map") { openURL(place.mapsLink) }
                if place.isNowhere, iOrganize || by.isMe { Button("Add where it is", systemImage: "mappin.and.ellipse") { locating = place } }
                if iOrganize { Button("Make this the place", systemImage: "checkmark") { picking = place } }
                if iOrganize || by.isMe { Button("Remove suggestion", systemImage: "trash", role: .destructive) { removing = place } }
            } label: {
                HStack(spacing: 13) {
                    Thumb(cover: .of(place.cover ?? trip.cover), size: 62)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(place.name).font(.headline).lineLimit(2)
                        HStack(spacing: 8) {
                            if !place.votes.isEmpty { Avatars(friends: voters(place), size: 24, most: 4, ring: .sheet) }
                            Text(place.votes.isEmpty ? source(place, by) : plural(place.votes.count, "vote")).font(.footnote).foregroundStyle(Color.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows more options")
            Button { store.toggleVote(trip, place, me) } label: {
                Text(voted ? "Voted" : "Vote").font(.subheadline.weight(.semibold)).padding(.horizontal, 16).frame(minHeight: 44)
            }
            .pill(voted ? .hot : .tint)
            .accessibilityLabel(voted ? "Remove your vote for \(place.name)" : "Vote for \(place.name)")
            .sensoryFeedback(.selection, trigger: voted)
        }
    }
}

/// Finds a place for the vote: ideas and a search first, then a look at the place before it's suggested.
struct SuggestView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let trip: Trip
    /// Opens the matchmaker in place of this sheet. Nil where there's none to open.
    var matchmaker: (() -> Void)?
    /// A place that is already in the vote, when the sheet only says where it is
    var locating: Place?
    @State private var query = ""
    @State private var found: [Spot] = []
    @State private var chosen: Spot?
    /// Venues and street addresses, from Apple Maps
    @State private var venues = AddressSearch(most: 12)
    @State private var venue: AddressSearch.Suggestion?
    @State private var problem: String?
    @State private var searched = ""
    @FocusState private var typing: Bool

    private var clean: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Places many groups go to, to tap when nothing comes to mind. A tap looks the name up like typing it would.
    private static let starters: [(name: String, region: String, cover: Cover)] = [
        ("Cape May", "New Jersey", .beach), ("Asheville", "North Carolina", .mountains), ("Lake Placid", "New York", .lake),
        ("Nashville", "Tennessee", .city), ("Sedona", "Arizona", .desert), ("Key West", "Florida", .island),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    field
                    if clean.count > 1 { results.padding(.top, 10) } else if locating == nil { ideas }
                }
                .foregroundStyle(Color.ink).padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.sheet)
            .navigationTitle(locating == nil ? "Suggest a place" : "Where is it?").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() } } }
            .navigationDestination(item: $chosen) { spot in
                SpotPage(spot: spot, button: locating == nil ? "Suggest \(spot.name)" : "Use this place") {
                    if let locating { store.locatePlace(trip, locating, spot: spot) { dismiss() } } else { store.addPlace(trip, spot); dismiss() }
                }
            }
            .navigationDestination(item: $venue) { venue in
                VenuePage(venue: venue, button: locating == nil ? "Suggest this place" : "Use this place") {
                    if let locating { store.locatePlace(trip, locating, address: venue.full) { dismiss() } } else { store.addPlace(trip, venue.title, address: venue.full) { dismiss() } }
                }
            }
        }
        .overlay(alignment: .top) { SheetNotice() }
        .clearsWordNote(query)
        .task(id: clean) { await search() }
        .onChange(of: clean) { venues.look(clean, near: nil) }
        .onAppear {
            if let locating, query.isEmpty { query = locating.name }
            #if DEBUG
            let screen = UserDefaults.standard.string(forKey: "screen")
            if screen == "suggest" { query = "Cape M"; return }
            if screen == "suggestvenues" { query = "Live Casino"; return }
            if screen == "suggestvenue" { venue = .init(title: "Live! Casino & Hotel Maryland", subtitle: "7002 Arundel Mills Cir, Hanover, MD 21076, United States"); return }
            if screen == "suggestlost" { venue = .init(title: "Zzqxv Hall", subtitle: "99999 Qqzzx Vvkw, Xyzzqq"); return }
            if screen == "suggested" { (query, chosen) = ("Cape M", Demo.spots[0]); return }
            #endif
            if chosen == nil { typing = true }
        }
    }

    private var field: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.muted).accessibilityHidden(true)
            TextField("Search for a place", text: $query, prompt: .hint("City, park, beach, region")).textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.search).focused($typing)
                .onChange(of: query) { query = String(query.prefix(60)) }
            if !query.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { query = ""; typing = true }.labelStyle(.iconOnly).foregroundStyle(Color.muted)
                    .frame(width: 44, height: 44).contentShape(.rect).padding(.trailing, -12)
            }
        }
        .padding(.horizontal, 16).frame(minHeight: 48).background(Color.field, in: .capsule)
    }

    /// What the sheet opens with, before anything is typed
    private var ideas: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("IDEAS TO START WITH").font(.footnote.weight(.semibold)).foregroundStyle(Color.muted).padding(.top, 22).padding(.bottom, 10).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Self.starters, id: \.name) { idea in
                        Button { query = idea.name } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                Picture(cover: idea.cover).frame(width: 136, height: 112).clipShape(.rect(cornerRadius: 20))
                                Text(idea.name).font(.subheadline.weight(.semibold)).padding(.top, 6)
                                Text(idea.region).font(.footnote).foregroundStyle(Color.muted)
                            }
                            .frame(width: 136, alignment: .leading).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityLabel("\(idea.name), \(idea.region)").accessibilityHint("Looks it up")
                    }
                }
                .padding(.horizontal, 20)
            }
            // Not under the buttons at the side of a closed iPhone Duo
            .scrollIndicators(.hidden).padding(.horizontal, -20).clipped()
            if let matchmaker {
                Button { matchmaker() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "sparkles").font(.headline).foregroundStyle(Color.onGo).frame(width: 40, height: 40).background(Color.go, in: .circle).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Can\u{2019}t think of one?").font(.callout.weight(.semibold))
                            Text("Let the matchmaker find places for you all").font(.footnote).foregroundStyle(Color.muted).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.hint).accessibilityHidden(true)
                    }
                    .padding(14).background(Color.panel, in: .rect(cornerRadius: 22)).contentShape(.rect)
                }
                .buttonStyle(.plain).padding(.top, 22)
            }
        }
    }

    private func group(_ name: String) -> some View {
        Text(name).font(.footnote.weight(.semibold)).foregroundStyle(Color.muted).padding(.top, 14).padding(.bottom, 2).accessibilityAddTraits(.isHeader)
    }

    /// Our own towns come with a picture, so Apple's stay out while there are any
    private var places: [AddressSearch.Suggestion] { Array(venues.found.filter { found.isEmpty || !$0.isTown }.prefix(4)) }

    private var results: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !places.isEmpty {
                group("PLACES AND ADDRESSES")
                ForEach(places) { place in
                    Button { typing = false; venue = place } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "mappin").font(.title3).foregroundStyle(Color.onTint).frame(width: 48, height: 48).background(Color.tint, in: .rect(cornerRadius: 13)).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(place.title).font(.body.weight(.semibold))
                                if !place.subtitle.isEmpty { Text(place.subtitle).font(.footnote).foregroundStyle(Color.muted) }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.hint).accessibilityHidden(true)
                        }
                        .multilineTextAlignment(.leading).padding(.vertical, 7).frame(minHeight: 68).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(Color.line)
                }
                if !found.isEmpty { group("TOWNS AND REGIONS") }
            }
            ForEach(found) { spot in
                Button { typing = false; chosen = spot } label: {
                    HStack(spacing: 12) {
                        Thumb(cover: .of(spot.cover), size: 48)
                        VStack(alignment: .leading, spacing: 0) {
                            typed(spot.name).font(.body)
                            if !spot.region.isEmpty { Text(spot.region).font(.footnote).foregroundStyle(Color.muted) }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.hint).accessibilityHidden(true)
                    }
                    .frame(minHeight: 68).contentShape(.rect)
                }
                .buttonStyle(.plain)
                Divider().overlay(Color.line)
            }
            if let problem { Text(problem).font(.subheadline).foregroundStyle(Color.muted).padding(.vertical, 14) }
            // Any name can win the vote. Only a place that is found can be shown on the map.
            if locating == nil {
                Button { store.addPlace(trip, typed: clean) { dismiss() } } label: {
                    Text(found.isEmpty && places.isEmpty && searched == clean ? "Add \u{201C}\(clean)\u{201D} as typed" : "Not listed? Add \u{201C}\(clean)\u{201D} as typed")
                        .font(.callout.weight(.semibold)).foregroundStyle(Color.onTint).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain).disabled(store.busy)
            }
            if store.wordRefused { WordNote().font(.subheadline) }
        }
    }

    /// The name, with the letters that were typed in bold
    private func typed(_ name: String) -> Text {
        guard name.lowercased().hasPrefix(clean.lowercased()) else { return Text(name).fontWeight(.semibold) }
        return Text(name.prefix(clean.count)).fontWeight(.bold) + Text(name.dropFirst(clean.count))
    }

    private func search() async {
        guard clean.count > 1 else { (found, problem) = ([], nil); return }
        // Wait for a pause in the typing
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        do {
            let spots = try await store.searchSpots(clean)
            guard !Task.isCancelled else { return }
            (found, problem, searched) = (spots, nil, clean)
        } catch {
            if !Task.isCancelled { (found, problem) = ([], store.explain(error)) }
        }
    }
}

/// One place from the search: what it looks like, where it is, and the button that puts it in the vote
private struct SpotPage: View {
    @Environment(\.openURL) private var openURL
    let spot: Spot
    let button: String
    let suggest: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Picture(cover: .of(spot.cover)).frame(height: 210).clipShape(.rect(cornerRadius: 26))
                Text(spot.name).heading().padding(.top, 16)
                if !spot.region.isEmpty { Text(spot.region).font(.callout).foregroundStyle(Color.muted) }
                map.frame(height: 190).clipShape(.rect(cornerRadius: 26)).padding(.top, 16)
                    .overlay(alignment: .bottomTrailing) {
                        Button {
                            openURL(Place(id: "", name: spot.name, suggestedBy: "", createdAt: "", votes: [], region: spot.region.isEmpty ? nil : spot.region).mapsLink)
                        } label: {
                            Text("Open in Maps").font(.footnote.weight(.semibold)).foregroundStyle(Color.onTint).padding(.horizontal, 14).frame(minHeight: 44)
                                .background(Color.sheet.opacity(0.92), in: .capsule).contentShape(.capsule)
                        }
                        .buttonStyle(.plain).padding(10)
                    }
                Text("Everyone in the trip can vote on it.").font(.footnote).foregroundStyle(Color.muted).padding(.top, 12)
            }
            .foregroundStyle(Color.ink).padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
        }
        .background(Color.sheet)
        .safeAreaInset(edge: .bottom) { BigButton(title: button, action: suggest).padding(.horizontal, 20).padding(.bottom, 8).background(Color.sheet) }
        .pageName(spot.name)
    }

    /// Where it is. A picture to look at: moving around is what Maps is for.
    @ViewBuilder private var map: some View {
        let pins = [MapPin(id: "\(spot.id)", name: spot.name, lat: spot.lat, lon: spot.lon, cover: .of(spot.cover), size: 48, lead: true)]
        Group {
            if let plan = StreetPlan.places(pins, around: 300_000) { StreetMap(plan: plan) } else { WorldMap(pins: pins, zoom: 5.4) }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The places in the vote, most votes first, for the organizer to end the vote with one of them
private struct PickSheet: View {
    @Environment(\.dismiss) private var dismiss
    let trip: Trip
    let places: [Place]
    let tied: Bool
    let pick: (Place) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("This ends the vote for everyone. You can change it later.").font(.subheadline).foregroundStyle(Color.muted).padding(.bottom, 6)
                    ForEach(places) { place in
                        HStack(spacing: 12) {
                            Thumb(cover: .of(place.cover ?? trip.cover), size: 48)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(place.name).font(.headline).lineLimit(2)
                                Text(note(place)).font(.footnote).foregroundStyle(Color.muted)
                            }
                            Spacer(minLength: 0)
                            Button { pick(place); dismiss() } label: { Text("Pick").font(.subheadline.weight(.semibold)).padding(.horizontal, 18).frame(minHeight: 44) }
                                .pill(.go).accessibilityLabel("Pick \(place.name)")
                        }
                        .frame(minHeight: 72)
                        if place != places.last { Divider().overlay(Color.line) }
                    }
                }
                .foregroundStyle(Color.ink).padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
            }
            .background(Color.sheet)
            .navigationTitle("Pick the final place").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
    }

    private func note(_ place: Place) -> String {
        let votes = place.votes.isEmpty ? "No votes yet" : plural(place.votes.count, "vote")
        return tied && place.votes.count == places.first?.votes.count && !place.votes.isEmpty ? "\(votes), tied" : votes
    }
}

/// A venue or an address from Apple Maps: where it is at street level, and the button that puts it in the vote
private struct VenuePage: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    let venue: AddressSearch.Suggestion
    let button: String
    let suggest: () -> Void
    @State private var asked = false

    private var key: String { "at:" + venue.full.lowercased() }

    var body: some View {
        let spot = PlaceFinder.shared.spot(key)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if let spot, Connection.shared.isOnline {
                        StreetMap(plan: StreetPlan(pins: [StreetPin(id: key, name: venue.title, lat: spot.latitude, lon: spot.longitude, icons: ["mappin"], lead: true)], around: 1500))
                            .allowsHitTesting(false).accessibilityHidden(true)
                    } else {
                        Color.panel.overlay {
                            if asked || !Connection.shared.isOnline { Text("Apple Maps can\u{2019}t show where this is right now.").font(.footnote).foregroundStyle(Color.muted).multilineTextAlignment(.center).padding() } else { ProgressView() }
                        }
                    }
                }
                .frame(height: 300).clipShape(.rect(cornerRadius: 26))
                .overlay(alignment: .bottomTrailing) {
                    Button {
                        var link = URLComponents(string: "https://maps.apple.com/")!
                        link.queryItems = [URLQueryItem(name: "q", value: venue.full)]
                        if let url = link.url { openURL(url) }
                    } label: {
                        Text("Open in Maps").font(.footnote.weight(.semibold)).foregroundStyle(Color.onTint).padding(.horizontal, 14).frame(minHeight: 44)
                            .background(Color.sheet.opacity(0.92), in: .capsule).contentShape(.capsule)
                    }
                    .buttonStyle(.plain).padding(10)
                }
                Text(venue.title).heading().padding(.top, 16)
                if !venue.subtitle.isEmpty { Text(venue.subtitle).font(.callout).foregroundStyle(Color.muted) }
                Text("Everyone in the trip can vote on it.").font(.footnote).foregroundStyle(Color.muted).padding(.top, 12)
                if store.wordRefused { WordNote().font(.subheadline).padding(.top, 8) }
            }
            .foregroundStyle(Color.ink).padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
        }
        .background(Color.sheet)
        .safeAreaInset(edge: .bottom) { BigButton(title: button, busy: store.busy, action: suggest).padding(.horizontal, 20).padding(.bottom, 8).background(Color.sheet) }
        .pageName(venue.title)
        // Asked again when the connection comes back
        .task(id: Connection.shared.isOnline) {
            await PlaceFinder.shared.find(venue: key, venue.full)
            asked = true
        }
    }
}
