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
        PanelPage {
            VStack(alignment: .leading, spacing: 2) {
                Text("Things to do").heading()
                Text(trip.place.map { "In \($0.name). Tap the heart on anything you'd join." } ?? "Pick a place first, then find things to do there.").foregroundStyle(Color.muted)
            }
            if trip.place != nil { ThingsToDo(trip: trip, friends: friends, me: me, find: find) } else { BigButton(title: "Pick a place", action: pickPlace) }
        }
    }

    private func find() {
        if trip.lastSearch(.activities)?.isRunning == true {
            match(.searching, nil)
        } else if trip.answer(me.id) == nil {
            match(.answer, nil)
        } else {
            store.startSearch(trip, .activities) { match(.searching, $0) }
        }
    }
}

private struct ThingsToDo: View {
    @Environment(Store.self) private var store
    let trip: Trip
    let friends: Friends
    let me: Member
    let find: () -> Void
    @State private var own = ""
    @State private var open: Activity?

    var body: some View {
        let things = store.visibleThings(trip)
        let status = store.sums[trip.id]?.match ?? MatchStatus()
        let running = trip.lastSearch(.activities)?.isRunning == true
        let canFind = running || (status.activitiesLeft > 0 && !status.paused)
        VStack(alignment: .leading, spacing: 16) {
            if things.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("What will you do there?").font(.title3.bold())
                        Text(running ? "Claude is looking for things that suit you all."
                            : canFind ? "AI suggests things that fit your moods and are open on your dates. Everyone taps the ones they'd join."
                            : status.paused ? "AI suggestions are taking a break. You can still add your own ideas."
                            : "Add your own ideas, and everyone taps the ones they'd join.")
                            .font(.subheadline).foregroundStyle(Color.muted)
                    }
                    if canFind { BigButton(title: running ? "Watch" : "Find things to do", busy: store.busy, action: find) }
                }
                .padding(18).panel()
            } else {
                ForEach(things) { row($0) }
            }
            HStack(spacing: 8) {
                TextField("Add your own idea", text: $own, prompt: .hint("Add your own idea")).submitLabel(.done).onSubmit(add)
                    .onChange(of: own) { own = String(own.prefix(60)) }
                Button("Add this idea", systemImage: "plus", action: add).labelStyle(.iconOnly).font(.headline).foregroundStyle(Color.onTint)
                    .frame(width: 44, height: 44).disabled(own.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .modifier(Field())
            if !things.isEmpty {
                if canFind { BigButton(title: running ? "Claude is looking" : "Find more ideas", look: .tint, busy: store.busy, action: find) }
                if things.contains(where: { $0.addedBy == nil }) {
                    Text("\(status.paused ? "" : "\(plural(status.activitiesLeft, "search", "searches")) left for this place. ")Some ideas are suggested by AI, so check times and prices before you go.")
                        .font(.footnote).foregroundStyle(Color.muted)
                }
            }
        }
        .sheet(item: $open) { thing in
            // The newest version, so that hearts from friends show up
            ThingSheet(trip: trip, friends: friends, me: me, thing: trip.activities.first { $0.id == thing.id } ?? thing)
        }
        #if DEBUG
        .onAppear { if UserDefaults.standard.string(forKey: "screen") == "idea" { open = things.first { !$0.onDates.isEmpty } } }
        #endif
    }

    private func add() {
        let clean = own.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        store.addActivity(trip, clean)
        own = ""
    }

    private func row(_ thing: Activity) -> some View {
        let joined = thing.votes.contains { $0.memberId == me.id }
        return HStack(spacing: 12) {
            Button { open = thing } label: {
                HStack(spacing: 13) {
                    Thumb(cover: .of(thing.cover), size: 66)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(thing.name).font(.headline).lineLimit(2)
                        Text(thing.summary(friends)).font(.footnote).foregroundStyle(Color.muted)
                        if !thing.town.isEmpty { Label(thing.town, systemImage: "mappin").labelStyle(.titleAndIcon).font(.footnote).foregroundStyle(Color.muted) }
                        HStack(spacing: 8) {
                            if !thing.votes.isEmpty { Avatars(friends: thing.votes.map { friends[$0.memberId] }, size: 24, most: 4, ring: .sheet) }
                            Text(thing.votes.isEmpty ? "Nobody in yet" : "\(thing.votes.count) in").font(.footnote.weight(.semibold)).foregroundStyle(Color.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("Shows more about it")
            Button { store.toggleJoined(trip, thing, me) } label: { Image(systemName: joined ? "heart.fill" : "heart").font(.title3).frame(width: 48, height: 48) }
                .pill(joined ? .hot : .tint)
                .accessibilityLabel(joined ? "You're in for \(thing.name)" : "Say you're in for \(thing.name)").accessibilityAddTraits(joined ? .isSelected : [])
                .sensoryFeedback(.selection, trigger: joined)
        }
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

/// One idea up close
private struct ThingSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let trip: Trip
    let friends: Friends
    let me: Member
    let thing: Activity

    var body: some View {
        let joined = thing.votes.contains { $0.memberId == me.id }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picture(cover: .of(thing.cover)).frame(height: 170).clipShape(.rect(cornerRadius: 24))
                VStack(alignment: .leading, spacing: 3) {
                    Text(thing.name).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    Text([thing.town, thing.summary(friends)].filter { !$0.isEmpty }.joined(separator: ". ")).foregroundStyle(Color.muted)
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
                BigButton(title: joined ? "You're in" : "I'm in", icon: joined ? "heart.fill" : "heart", look: joined ? .hot : .go) { store.toggleJoined(trip, thing, me) }
                HStack(spacing: 18) {
                    Button("Open in Maps") { openURL(thing.mapsLink(near: trip.place)) }.foregroundStyle(Color.onTint)
                    if let website = thing.website, let link = URL(string: website) { Button("Website") { openURL(link) }.foregroundStyle(Color.onTint) }
                    Spacer(minLength: 0)
                    if thing.addedBy == nil { Button("Report") { store.reportSuggestion(thing.id); dismiss() }.foregroundStyle(Color.muted) }
                    if thing.addedBy == me.id || me.role == "organizer" { Button("Remove") { store.deleteActivity(trip, thing); dismiss() }.foregroundStyle(Color.danger) }
                }
                .font(.subheadline.weight(.semibold)).buttonStyle(TallText())
                if thing.addedBy == nil { Text("Suggested by AI. Check times and prices before you go.").font(.footnote).foregroundStyle(Color.muted) }
            }
            .foregroundStyle(Color.ink).padding(20).padding(.top, 8)
        }
        .background(Color.sheet)
        .presentationDetents([.large]).presentationDragIndicator(.visible)
    }
}

/// Words to tap, with room around them for a finger
private struct TallText: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(minWidth: 44, minHeight: 44).contentShape(.rect).opacity(configuration.isPressed ? 0.5 : 1)
    }
}
