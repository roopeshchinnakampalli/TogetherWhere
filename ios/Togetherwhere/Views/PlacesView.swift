import SwiftUI

extension Place {
    var removeNote: String { votes.isEmpty ? "It leaves the vote for everyone." : "It leaves the vote for everyone, with its \(plural(votes.count, "vote"))." }

    /// Maps finds the place by its name, which works better than a dot in the middle of it
    var mapsLink: URL {
        var link = URLComponents(string: "https://maps.apple.com/")!
        link.queryItems = [URLQueryItem(name: "q", value: [name, region].compactMap(\.self).joined(separator: ", "))]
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
    }

    // MARK: Picked

    private func picked(_ place: Place) -> some View {
        let pins = [place.pin(in: trip, size: 78, lead: true)].compactMap(\.self)
        return MapPage(pins: pins, street: .places(pins, around: 60_000)) { _ in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(place.name) it is").heading()
                    if let region = place.region { Text(region).foregroundStyle(Color.muted) }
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
        let who = trip.organizerName(friends)
        // The leader is drawn last, so it's on top
        let pins = ranked.reversed().compactMap { $0.pin(in: trip, number: $0.votes.isEmpty ? nil : $0.votes.count, size: $0 == lead ? 70 : 56, lead: $0 == lead) }
        return MapPage(pins: pins, zoom: 4.1, street: .places(pins, around: 400_000)) { _ in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Where to?").heading()
                    Group {
                        if places.isEmpty {
                            Text("No places yet. Suggest the first one.")
                        } else if let lead {
                            Text(iOrganize ? "\(lead.name) is ahead" : "\(lead.name) is ahead. \(who) picks the final place.")
                        } else {
                            Text(tied && ranked[0].votes.count > 0 ? "It's a tie. Vote for every place you like." : "Vote for every place you like.")
                        }
                    }
                    .font(.subheadline).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 0)
                if iOrganize, let lead { SmallButton(title: lead.name.count > 12 ? "Pick this" : "Pick \(lead.name)") { picking = lead } }
            }
        } content: { _ in
            MatchCard(trip: trip, friends: friends, me: me, status: store.sums[trip.id]?.match ?? MatchStatus()) { match($0) }
            ForEach(ranked) { row($0) }
            if places.isEmpty { BigButton(title: "Suggest a place", action: suggest) }
        }
    }

    private func voters(_ place: Place) -> [Friend] { place.votes.map { friends[$0.memberId] } }

    private func source(_ place: Place, _ by: Friend) -> String {
        if place.matched { return place.costCents.map { "Matched, about \(roughMoney($0, trip.currency)) each" } ?? "From the matchmaker" }
        return by.isMe ? "Your suggestion" : "\(by.name)'s suggestion"
    }

    private func row(_ place: Place) -> some View {
        let voted = place.votes.contains { $0.memberId == me.id }
        let by = friends[place.suggestedBy]
        return HStack(spacing: 13) {
            Menu {
                Button("Open in Apple Maps", systemImage: "map") { openURL(place.mapsLink) }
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

/// Finds a place and shows where it is before it joins the vote.
struct SuggestView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let trip: Trip
    @State private var query = ""
    @State private var found: [Spot] = []
    @State private var chosen: Spot?
    @State private var problem: String?
    @State private var searched = ""
    @FocusState private var typing: Bool

    private var clean: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ZStack(alignment: .top) {
            map
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).frame(width: 46, height: 46).contentShape(.circle) }
                        .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel("Close")
                    HStack(spacing: 9) {
                        Image(systemName: "magnifyingglass").accessibilityHidden(true)
                        TextField("Suggest a place", text: $query, prompt: .hint("Suggest a place")).textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.search).focused($typing)
                            .onChange(of: query) { query = String(query.prefix(60)) }
                        if !query.isEmpty {
                            Button("Clear", systemImage: "xmark.circle.fill") { query = ""; typing = true }.labelStyle(.iconOnly).foregroundStyle(Color.muted)
                        }
                    }
                    .padding(.horizontal, 16).frame(height: 46).glassEffect(.regular, in: .capsule)
                }
                if !clean.isEmpty, chosen == nil || typing { results }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.ink).padding(.horizontal, 16).padding(.top, 4)
        }
        .overlay(alignment: .bottom) { if let chosen, !typing { sheet(chosen) } }
        .overlay(alignment: .top) { SheetNotice() }
        .task(id: clean) { await search() }
        .onAppear {
            #if DEBUG
            if UserDefaults.standard.string(forKey: "screen") == "suggest" { (query, chosen) = ("Cape M", Demo.spots[0]); return }
            #endif
            typing = true
        }
    }

    @ViewBuilder private var map: some View {
        let pins = chosen.map { [MapPin(id: "\($0.id)", name: $0.name, lat: $0.lat, lon: $0.lon, cover: .of($0.cover), size: 62, lead: true)] } ?? []
        let bottom: CGFloat = chosen == nil ? 0 : 220
        if let plan = StreetPlan.places(pins, around: 400_000) {
            StreetMap(plan: plan, top: 80, bottom: bottom).ignoresSafeArea()
        } else {
            WorldMap(pins: pins, top: 150, bottom: bottom, zoom: 5.4).ignoresSafeArea()
        }
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(found) { spot in
                Button { chosen = spot; typing = false } label: {
                    HStack(spacing: 13) {
                        Image(systemName: "mappin").font(.title3).foregroundStyle(spot == chosen ? Color.trail : .muted).frame(width: 24)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(spot.name).font(.headline)
                            if !spot.region.isEmpty { Text(spot.region).font(.footnote).foregroundStyle(Color.muted) }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14).frame(minHeight: 56).background(spot == chosen ? Color.tint : .clear, in: .rect(cornerRadius: 18)).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if let problem { Text(problem).font(.subheadline).foregroundStyle(Color.muted).padding(14) }
            // Any name can win the vote. Only a place from the list can be shown on the map.
            Button { store.addPlace(trip, clean); dismiss() } label: {
                Text(found.isEmpty && searched == clean ? "Add \u{201C}\(clean)\u{201D} without a pin" : "Not listed? Add \u{201C}\(clean)\u{201D} without a pin")
                    .font(.callout.weight(.semibold)).foregroundStyle(Color.onTint).multilineTextAlignment(.leading)
                    .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(8).card()
    }

    private func sheet(_ spot: Spot) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(spot.name).heading()
                    if !spot.region.isEmpty { Text(spot.region).font(.subheadline).foregroundStyle(Color.muted) }
                }
                Spacer(minLength: 0)
                SmallButton(title: "Maps", look: .tint) {
                    openURL(Place(id: "", name: spot.name, suggestedBy: "", createdAt: "", votes: [], region: spot.region.isEmpty ? nil : spot.region).mapsLink)
                }
                .accessibilityLabel("Open in Apple Maps")
            }
            BigButton(title: "Suggest \(spot.name)") { store.addPlace(trip, spot.name, spot: spot); dismiss() }
        }
        .foregroundStyle(Color.ink).padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 12)
        .background { UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34).fill(Color.sheet).shadow(color: .black.opacity(0.16), radius: 14, y: -6).ignoresSafeArea(edges: .bottom) }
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
