import SwiftUI

/// The pages that a trip's stops open
enum Part: String, Hashable {
    case dates, places, things, costs

    var name: String { self == .things ? "Things to do" : rawValue.capitalized }
}

struct PartView: View {
    @Environment(Store.self) private var store
    let trip: Trip
    let part: Part
    @Binding var path: [Route]
    @State private var adding = false
    @State private var suggesting = false
    @State private var matching: Matching?
    /// The matchmaker, waiting for the Suggest a place sheet to close
    @State private var matchNext: Matching?

    /// Where the matchmaker opens, as its card on the Place page does
    private func matchStep(_ me: Member) -> MatchStep {
        if trip.lastSearch(.places)?.isRunning == true { return .searching }
        if !trip.newestIdeas.isEmpty { return .matches }
        return trip.answer(me.id) == nil ? .answer : .group
    }

    var body: some View {
        let friends = Friends(trip, me: store.userId)
        let sums = store.sums[trip.id] ?? TripSums()
        if let me = trip.me(store.userId) {
            Group {
                switch part {
                case .dates: DatesView(trip: trip, sums: sums, friends: friends, me: me)
                case .places:
                    PlacesView(trip: trip, friends: friends, me: me, suggest: { suggesting = true }, match: { matching = Matching(kind: .places, start: $0, search: nil) }, things: { path.append(.part(trip.id, .things)) })
                case .things:
                    ThingsView(trip: trip, friends: friends, me: me, match: { matching = Matching(kind: .activities, start: $0, search: $1) }, pickPlace: { path.append(.part(trip.id, .places)) })
                case .costs: CostsView(trip: trip, sums: sums, friends: friends, me: me, add: { adding = true }, settle: { path.append(.settle(trip.id)) })
                }
            }
            .toolbar {
                if part == .dates {
                    ToolbarItem(placement: .topBarTrailing) { Button("Invite friends", systemImage: "person.badge.plus") { path.append(.people(trip.id)) } }
                }
                if part == .places, trip.place == nil {
                    ToolbarItem(placement: .topBarTrailing) { Button("Suggest a place", systemImage: "plus") { suggesting = true } }
                }
                if part == .costs {
                    ToolbarItem(placement: .topBarTrailing) {
                        if Device.isPad { Button("Add a cost", systemImage: "plus") { adding = true } } else { Button("Add a cost", systemImage: "plus") { adding = true }.buttonStyle(.glassProminent) }
                    }
                }
            }
            .pageName(part.name)
            .sheet(isPresented: $adding) { AddCostView(trip: trip, friends: friends, me: me).asSheet() }
            .sheet(isPresented: $suggesting, onDismiss: { (matching, matchNext) = (matchNext ?? matching, nil) }) {
                SuggestView(trip: trip, matchmaker: store.sums[trip.id]?.match.paused == true || store.phoneSaysMinor ? nil : { (matchNext, suggesting) = (Matching(kind: .places, start: matchStep(me), search: nil), false) }).asSheet()
            }
            .sheet(item: $matching) { MatchView(trip: trip, friends: friends, me: me, kind: $0.kind, start: $0.start, search: $0.search).asSheet() }
            #if DEBUG
            .onAppear {
                let screen = UserDefaults.standard.string(forKey: "screen") ?? ""
                if screen == "cost" { adding = true }
                if screen.hasPrefix("suggest") { suggesting = true }
                if let step = MatchStep(rawValue: screen) { matching = Matching(kind: .places, start: step, search: nil) }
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
}
