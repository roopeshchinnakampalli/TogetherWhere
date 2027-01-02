import AuthenticationServices
import Observation
import SwiftUI

@MainActor @Observable
final class Store {
    enum Access { case loading, signedOut, signedIn }

    private(set) var access = Access.loading
    private(set) var userId: String?
    private(set) var name = ""
    /// The picture and color you picked for yourself
    private(set) var look = Look()
    /// Nil until the first load.
    private(set) var trips: [Trip]?
    private(set) var sums: [String: TripSums] = [:]
    private(set) var blocked: Set<String> = []
    private(set) var loadFailed = false
    private(set) var busy = false

    /// A short message at the top of the screen.
    var notice: String?
    /// Something typed on the page that is open has a word we don't allow. The page says so under the box, with a WordNote.
    var wordRefused = false
    /// The widget was tapped to start a trip
    var startsTrip = false
    /// A code from an invite link or typed before signing in.
    var pendingCode: String?

    /// Whether to ask where they live and how old they are
    private(set) var needsAge = false
    /// Apple shared no name, so the server calls them "Traveler" until they're asked once what friends should call them
    private(set) var needsName = false
    private var home: Home?
    var usualCurrency: Currency { .usual(home: home) }
    /// Whether they said they're 18 or older, which the matchmaker needs
    private(set) var isAdult = false
    /// The phone says they're under 18, so nothing from the matchmaker is offered
    var phoneSaysMinor: Bool { range.flatMap { Home.india.tooYoung(from: $0.from, to: $0.to) } != nil }
    /// The age limit, when the phone says that someone is under it
    private(set) var phoneSaysUnder: Int?
    private var range: (from: Int?, to: Int?)?
    /// Goes up to ask the phone again
    private(set) var ageAsks = 0

    // A reload that started before a change was made would undo it on screen, so it's dropped.
    @ObservationIgnored private var changes = 0
    @ObservationIgnored private var saving = 0
    /// True once the server has said who you are, since the app was opened. Until then it can be from last time.
    @ObservationIgnored private var knowsMe = false
    @ObservationIgnored private var knowsHome = false
    /// The first load is on its way, so nothing else has to ask for the same
    @ObservationIgnored private var opening = false
    /// The trips as the server sent them, for the next time the app opens
    @ObservationIgnored private var answer: Data?
    @ObservationIgnored private(set) var isDemo = false

    func start() async {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") {
            isDemo = true
            (userId, name, trips, sums) = Demo.everything
            if UserDefaults.standard.string(forKey: "screen") == "first" { trips = [] }
            needsAge = ["age", "ageindia", "young"].contains(UserDefaults.standard.string(forKey: "screen") ?? "")
            needsName = UserDefaults.standard.string(forKey: "screen") == "name"
            access = .signedIn
            keepCards()
            // "-asksmaps YES" has Apple Maps find the sample venue, as it does for a real one
            if !UserDefaults.standard.bool(forKey: "asksmaps") { PlaceFinder.shared.useSamples() }
            trips = trips.map(located)
            locate()
            return
        }
        #endif
        guard API.isConfigured else { access = .signedOut; return }
        for await (_, session) in API.client.auth.authStateChanges {
            let id = session?.user.id.uuidString.lowercased()
            if id != userId {
                (userId, name, trips, sums, blocked, loadFailed) = (id, "", nil, [:], [], false)
                (needsAge, home, isAdult, phoneSaysUnder, range) = (false, nil, false, nil, nil)
                (knowsMe, knowsHome, opening, answer) = (false, false, false, nil)
                (look, needsName) = (Look(), false)
            }
            guard let id else { access = .signedOut; LastTime.forget(); TripCards.forget(); continue }
            if trips == nil, !opening {
                opening = true
                Task {
                    await load()
                    if id == userId { opening = false }
                }
                // What was there last time shows at once, and what's new takes its place a moment later
                if let (last, lastTrips) = await LastTime.read(for: id), trips == nil {
                    (name, look, blocked, home, trips) = (last.name, last.look, last.blocked, last.home, lastTrips)
                    locate()
                }
            }
            access = .signedIn
            ageAsks += 1
        }
    }

    func trip(_ id: String) -> Trip? { trips?.first { $0.id == id } }

    // MARK: Signing in and out

    func finishApple(_ authorization: ASAuthorization, nonce: String) {
        work { try await AppleSignIn.finish(authorization, nonce: nonce) }
    }

    #if DEBUG
    /// Needs anonymous sign-ins switched on in Supabase.
    func signInForTesting() { work { _ = try await API.client.auth.signInAnonymously() } }
    #endif

    func signOut() {
        work {
            await Push.shared.forgetPhone()
            try await API.client.auth.signOut(scope: .local)
        }
    }

    // MARK: Age

    func confirmAge(_ home: Home) {
        #if DEBUG
        if isDemo { needsAge = false; return }
        #endif
        work {
            try await API.confirmAge(home)
            (self.home, self.needsAge, self.knowsHome) = (home, false, true)
            if home == .india { self.isAdult = true }
            self.checkRange()
        }
    }

    /// Their answer goes with it, so that one tap does both
    func confirmAdult() async throws {
        guard !isAdult else { return }
        try await API.confirmAdult()
        isAdult = true
    }

    func askPhoneForAge() { ageAsks += 1 }

    /// The range isn't kept, only used while the app is open
    func phoneSaid(from: Int?, to: Int?) {
        range = (from, to)
        checkRange()
    }

    private func checkRange() { phoneSaysUnder = range.flatMap { (home ?? .other).tooYoung(from: $0.from, to: $0.to) } }

    func deleteAccount(appleCode: String?) { work { try await API.deleteAccount(appleCode: appleCode) } }

    // MARK: Loading

    func refresh(_ openTrip: String? = nil) async {
        if openTrip == nil, opening { return }
        await load(openTrip)
    }

    private func load(_ openTrip: String? = nil) async {
        guard !isDemo, let userId else { return }
        let before = changes
        do {
            try await API.checkSignIn()
            // Asked for together, so that opening the app waits for the slowest answer and not for all of them in a row
            let asksMe = !knowsMe, asksHome = !knowsHome && !needsAge
            async let all = API.trips()
            async let mine: (API.Profile, Set<String>)? = asksMe ? Self.me(userId) : nil
            // On its own, so that a problem with it never hides the trips
            async let checks: [API.AgeCheck]? = asksHome ? try? await API.ageChecks(userId) : nil
            let loaded = try await all
            var worked: TripSums?
            if let openTrip, loaded.trips.contains(where: { $0.id == openTrip }) { worked = try await API.sums(openTrip) }
            let me = try await mine, answers = await checks
            guard userId == self.userId else { return }
            if let (profile, blocks) = me {
                (name, look, blocked, knowsMe) = (profile.name, profile.look, blocks, true)
                needsName = profile.name == Self.noName && !UserDefaults.standard.bool(forKey: Self.askedName + userId)
            }
            if let answers {
                (home, isAdult, needsAge, knowsHome) = (answers.first?.country, answers.first?.adultAt != nil, answers.isEmpty, true)
                checkRange()
            }
            if before == changes, saving == 0 {
                answer = loaded.answer
                // Only when something is new, or every screen would be drawn again every 15 seconds
                if case let fresh = located(loaded.trips), fresh != trips { trips = fresh }
                locate()
                if let openTrip, let worked { sums[openTrip] = worked }
                keep()
            }
            loadFailed = false
        } catch {
            if !Task.isCancelled, userId == self.userId { loadFailed = true }
        }
    }

    /// For the next time the app opens. Not before the age question is answered, because the trips would show first then.
    private func keep() {
        guard let userId, let home, let answer, knowsMe, !needsAge else { return }
        LastTime(userId: userId, name: name, look: look, blocked: blocked, home: home, answer: answer).keep()
        keepCards()
    }

    /// For the widget, which shows the trips without the app being open
    private func keepCards() {
        guard let trips, let userId else { return }
        TripCards.keep(trips.compactMap { TripCard($0, me: userId, places: visiblePlaces($0), things: visibleThings($0), bookings: shown($0, $0.bookings), packing: shown($0, $0.packing)) })
    }

    private nonisolated static func me(_ userId: String) async throws -> (API.Profile, Set<String>) {
        await AppleSignIn.saveName(for: userId)
        async let me = API.profile(userId)
        async let blocked = API.blocked()
        return try await (me, blocked)
    }

    /// Reloads now and every 15 seconds, for as long as the screen that asked is showing.
    func keepFresh(_ tripId: String? = nil) async {
        while !Task.isCancelled {
            await refresh(tripId)
            try? await Task.sleep(for: .seconds(15))
        }
    }

    // MARK: Trips

    func createTrip(name: String, cover: String, nights: Int, currency: Currency, done: @escaping (String) -> Void) {
        work {
            let id = try await API.createTrip(name: name, cover: cover, nights: nights, currency: currency)
            await self.refresh(id)
            done(id)
        }
    }

    func editTrip(_ trip: Trip, name: String, cover: String, nights: Int, done: @escaping () -> Void) {
        work {
            try await API.editTrip(trip.id, name: name, cover: cover, nights: nights)
            await self.refresh(trip.id)
            done()
        }
    }

    func join(_ code: String, done: @escaping (String) -> Void) {
        work {
            let id = try await API.join(code)
            await self.refresh(id)
            done(id)
            self.notice = "You're in"
        }
    }

    func leave(_ trip: Trip, done: @escaping () -> Void) {
        work { try await API.leave(trip.id); done(); await self.refresh() }
    }

    func deleteTrip(_ trip: Trip, done: @escaping () -> Void) {
        work { try await API.delete("trips", trip.id); done(); await self.refresh() }
    }

    // MARK: Dates

    func toggleDay(_ trip: Trip, _ me: Member, _ day: String) {
        let free = !me.isFree(day)
        change(trip) { trip in
            guard let i = trip.everyone.firstIndex(where: { $0.id == me.id }) else { return }
            if free { trip.everyone[i].freeDays.append(FreeDay(day: day)) } else { trip.everyone[i].freeDays.removeAll { $0.day == day } }
        } save: { try await API.setFree(trip.id, me.id, day, free) }
    }

    func setStart(_ trip: Trip, _ day: String?) {
        change(trip) { $0.startDate = day } save: { try await API.setStart(trip.id, day) }
    }

    // MARK: Places

    func addPlace(_ trip: Trip, _ spot: Spot) {
        change(trip) { _ in } save: { try await API.addPlace(trip.id, spot.name, spot: spot.id) }
    }

    /// A name that isn't on our list. The server checks its words, so this waits for the answer.
    func addPlace(_ trip: Trip, typed name: String, done: @escaping () -> Void) {
        work { try await API.addPlace(trip.id, name, spot: nil); await self.refresh(trip.id); done() }
    }

    /// A venue or an address from Apple Maps. The server checks its words, so this waits for the answer.
    func addPlace(_ trip: Trip, _ name: String, address: String, done: @escaping () -> Void) {
        work { try await API.addPlace(trip.id, String(name.prefix(60)), spot: nil, address: address); await self.refresh(trip.id); done() }
    }

    /// Says where a typed-in place is. Its name and its votes stay.
    func locatePlace(_ trip: Trip, _ place: Place, spot: Spot? = nil, address: String? = nil, done: @escaping () -> Void) {
        work { try await API.locatePlace(place.id, spot: spot?.id, address: address); await self.refresh(trip.id); done() }
    }

    /// Places that have an address get their spot on the map from Apple Maps, on this phone and for as long as the app is open
    func located(_ trips: [Trip]) -> [Trip] {
        let finder = PlaceFinder.shared
        return trips.map { trip in
            var trip = trip
            for i in trip.places.indices where trip.places[i].lat == nil {
                guard let key = trip.places[i].spotKey, let spot = finder.spot(key) else { continue }
                (trip.places[i].lat, trip.places[i].lon) = (spot.latitude, spot.longitude)
            }
            return trip
        }
    }

    /// Asks Apple Maps about the addresses it hasn't been asked about, then puts the pins in
    private func locate() {
        let missing = (trips ?? []).flatMap(\.places).filter { $0.lat == nil }.compactMap { place in place.spotKey.map { ($0, place.address ?? "") } }
        guard !missing.isEmpty else { return }
        Task {
            for (key, address) in missing { await PlaceFinder.shared.find(venue: key, address) }
            if let trips, case let pinned = located(trips), pinned != trips { self.trips = pinned }
        }
    }

    func searchSpots(_ query: String) async throws -> [Spot] {
        #if DEBUG
        if isDemo { return Demo.spots.filter { $0.name.lowercased().hasPrefix(query.lowercased()) } }
        #endif
        return try await API.searchSpots(query)
    }

    func deletePlace(_ trip: Trip, _ place: Place) {
        change(trip) { trip in
            trip.places.removeAll { $0.id == place.id }
            if trip.placeId == place.id { trip.placeId = nil }
        } save: { try await API.delete("places", place.id) }
    }

    func toggleVote(_ trip: Trip, _ place: Place, _ me: Member) {
        let on = !place.votes.contains { $0.memberId == me.id }
        change(trip) { trip in
            guard let i = trip.places.firstIndex(where: { $0.id == place.id }) else { return }
            if on { trip.places[i].votes.append(Vote(memberId: me.id)) } else { trip.places[i].votes.removeAll { $0.memberId == me.id } }
        } save: { try await API.setVote(trip.id, place.id, me.id, on) }
    }

    func setPlace(_ trip: Trip, _ place: Place?) {
        change(trip) { $0.pick(place) } save: { try await API.setPlace(trip.id, place?.id, cover: place?.cover) }
    }

    /// Places from people you blocked are hidden, unless the organizer picked one.
    func visiblePlaces(_ trip: Trip) -> [Place] {
        trip.places
            .filter { $0.id == trip.placeId || !blocked.contains(trip.member($0.suggestedBy)?.userId ?? "") }
            .sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
    }

    // MARK: Costs

    func addCost(_ trip: Trip, what: String, cents: Int, paidBy: String, split: [String], done: @escaping () -> Void) {
        work {
            try await API.addCost(trip.id, what: what, cents: cents, paidBy: paidBy, split: split)
            await self.refresh(trip.id)
            done()
            self.notice = "Cost added"
        }
    }

    func deleteCost(_ trip: Trip, _ cost: Cost) { change(trip) { _ in } save: { try await API.delete("costs", cost.id) } }
    func undoPayment(_ trip: Trip, _ payment: Payment) { change(trip) { $0.payments.removeAll { $0.id == payment.id } } save: { try await API.delete("payments", payment.id) } }

    /// The person who was owed says whether the money arrived
    func answerPayment(_ trip: Trip, _ payment: Payment, arrived: Bool) {
        change(trip) { trip in
            guard let i = trip.payments.firstIndex(where: { $0.id == payment.id }) else { return }
            trip.payments[i].state = arrived ? .confirmed : .declined
        } save: { try await API.answerPayment(payment.id, arrived: arrived) }
    }

    /// Waits for the other person when you paid, and counts at once when you're the one who got the money
    func markPaid(_ trip: Trip, _ payment: Settlement, _ me: Member, cash: Bool = false) {
        // What's owed goes from the list at once, so a second tap can't record it twice
        guard let i = sums[trip.id]?.settlements.firstIndex(of: payment) else { return }
        if !isDemo { sums[trip.id]?.settlements.remove(at: i) }
        change(trip) { _ in } save: { try await API.addPayment(trip.id, payment, recordedBy: me.id, cash: cash) }
    }

    // MARK: People

    /// What the server calls someone whose name Apple didn't share
    private static let noName = "Traveler"
    private static let askedName = "askedName."

    /// Their answer to "What should friends call you?", asked once
    func chooseName(_ newName: String) {
        if isDemo { (name, needsName) = (newName, false) }
        guard let userId else { return }
        work {
            try await API.rename(userId, newName)
            UserDefaults.standard.set(true, forKey: Self.askedName + userId)
            (self.name, self.needsName) = (newName, false)
            self.keep()
        }
    }

    func saveAccount(name newName: String, look newLook: Look) {
        // Sample data has no server, so it only shows the change
        if isDemo { (name, look) = (newName, newLook) }
        guard let userId else { return }
        work {
            try await API.saveProfile(userId, name: newName, look: newLook)
            (self.name, self.look) = (newName, newLook)
            await self.refresh()
            self.notice = "Saved"
        }
    }

    func removeMember(_ trip: Trip, _ member: Member) {
        change(trip) { _ in } save: {
            try await API.removeMember(member.id)
            self.notice = "\(member.name) was removed"
        }
    }

    func block(_ member: Member) {
        guard let id = member.userId else { return }
        work { try await API.block(id); self.blocked.insert(id); self.keep(); self.notice = "\(member.name) is blocked" }
    }

    func unblock(_ id: String) { work { try await API.unblock(id); self.blocked.remove(id); self.keep() } }

    func report(_ trip: Trip, _ member: Member, _ reason: String) {
        guard let id = member.userId else { return }
        work { try await API.report(id, trip: trip.id, reason: reason); self.notice = "Report sent" }
    }

    // MARK: Plumbing

    /// One thing at a time, with the button waiting for it.
    /// `then` runs once the work is over and went well, so that it can start more work
    func work(then: (() -> Void)? = nil, _ block: @escaping () async throws -> Void) {
        guard !busy, !isDemo else { return }
        busy = true
        Task {
            var worked = false
            do { try await block(); worked = true } catch { fail(error) }
            busy = false
            if worked { then?() }
        }
    }

    /// A word we don't allow is said under the box it was typed in, and anything else at the top
    private func fail(_ error: Error) {
        guard isBlockedWord(error) else { notice = explain(error); return }
        wordRefused = true
        AccessibilityNotification.Announcement(explain(error)).post()
    }

    func isBlockedWord(_ error: Error) -> Bool { String(describing: error).contains("blocked_word") }

    /// Shows the change at once, saves in the background, then loads what the server has.
    func change(_ trip: Trip, preview: (inout Trip) -> Void, save: @escaping () async throws -> Void) {
        if let i = trips?.firstIndex(where: { $0.id == trip.id }) { preview(&trips![i]) }
        guard !isDemo else { return }
        changes += 1
        saving += 1
        Task {
            do { try await save() } catch { notice = explain(error) }
            saving -= 1
            if saving == 0 { await refresh(trip.id) }
        }
    }

    func explain(_ error: Error) -> String {
        if let friendly = error as? FriendlyError { return friendly.localizedDescription }
        let text = String(describing: error)
        if isBlockedWord(error) { return "That has a word we don't allow. Try different words." }
        if text.contains("invalid_code") { return "That code doesn't match a trip. Check it with your friend." }
        if text.contains("trip_full") { return "That trip is full. Trips hold up to 50 people." }
        if text.contains("too_many_places") { return "This trip already has 50 places. Remove one first." }
        if text.contains("already_settled") { return "That's already marked paid, or the costs just changed." }
        if text.contains("not_your_payment") { return "Only the person who was paid can confirm it." }
        if text.contains("already_answered") { return "That payment was already answered." }
        if text.contains("adults_only") { return "Matching is only for people 18 or older." }
        if text.contains("answer_first") { return "Say what you're in the mood for first." }
        if text.contains("matchmaker_paused") { return "Matching is taking a break. Try again tomorrow." }
        if text.contains("already_searching") { return "Someone else just started a search. It's on its way." }
        if text.contains("no_searches_left") { return "This trip has used all its searches." }
        if text.contains("too_many_today") { return "That's a lot of searches for one day. Try again tomorrow." }
        if text.contains("no_place") { return "Pick a place first." }
        if text.contains("too_many_activities") { return "This trip already has 100 things to do. Remove one first." }
        if text.contains("already_settled") { return "That's already settled. The list is up to date now." }
        if text.contains("too_many_items") { return "This list is full at 100. Remove something first." }
        if text.contains("has_costs") { return "This trip already has costs, so its currency can't change." }
        if text.contains("not_in_trip") { return "Someone in that split just left the trip. Check who's in and try again." }
        if text.contains("not_a_member") || text.contains("not_allowed") { return "You can't do that on this trip anymore." }
        if error is URLError { return "You're offline. Check your connection and try again." }
        return "That didn't work. Try again."
    }
}
