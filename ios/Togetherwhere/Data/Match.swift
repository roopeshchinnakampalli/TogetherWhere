import Foundation
import Supabase

// The trip matchmaker and things to do. Claude does the suggesting on our server, never from the app.

/// What someone is in the mood for. Their city and what they avoid stay out of this: only they can read those.
struct MatchAnswer: Codable, Hashable {
    let memberId: String
    var moods: [String]
    enum CodingKeys: String, CodingKey { case moods, memberId = "member_id" }

    static let moods = ["Beach", "Hiking", "Good food", "City", "Slow days", "Nightlife", "Nature", "Adventure"]
}

/// Your own answer, in full
struct MyAnswer: Codable, Hashable {
    var moods: [String] = []
    var from = ""
    var avoid = ""
    enum CodingKeys: String, CodingKey { case moods, avoid, from = "leaving_from" }
}

struct MatchSearch: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case places, activities }

    let id: String
    let kind: Kind
    var placeId: String?
    var status: String
    var createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, kind, status
        case placeId = "place_id"
        case createdAt = "created_at"
    }

    /// The server gives up after five minutes, even when it couldn't say so
    var isRunning: Bool {
        guard status == "running" else { return false }
        guard let start = try? Date(createdAt.prefix(19) + "Z", strategy: .iso8601) else { return true }
        return start.timeIntervalSinceNow > -300
    }
}

enum SearchProgress { case looking, worked, failed }

struct PlaceIdea: Codable, Identifiable, Hashable {
    struct Reason: Codable, Hashable { let text: String; let members: [String] }

    let id: String
    let searchId: String
    let name: String
    let region: String
    let cover: String
    var costCents: Int?
    let know: String
    var reasons: [Reason]
    var lat: Double?
    var lon: Double?
    let position: Int
    /// Set once it's in the vote
    var placeId: String?

    enum CodingKeys: String, CodingKey {
        case id, name, region, cover, know, reasons, lat, lon, position
        case searchId = "search_id"
        case costCents = "cost_cents"
        case placeId = "place_id"
    }
}

struct Activity: Codable, Identifiable, Hashable {
    let id: String
    let placeId: String
    /// Empty when AI suggested it
    var addedBy: String?
    let name: String
    var town = ""
    var duration = ""
    var price = ""
    var why = ""
    var onDates = ""
    var website: String?
    var cover = "camping"
    var fits: [String] = []
    var createdAt: String
    var votes: [Vote]

    enum CodingKeys: String, CodingKey {
        case id, name, town, duration, price, why, website, cover, fits, votes
        case placeId = "place_id"
        case addedBy = "added_by"
        case onDates = "on_dates"
        case createdAt = "created_at"
    }
}

struct MatchStatus: Codable, Hashable {
    var paused = false
    var placesLeft = 3
    var activitiesLeft = 2

    enum CodingKeys: String, CodingKey {
        case paused
        case placesLeft = "places_left"
        case activitiesLeft = "activities_left"
    }

    func left(_ kind: MatchSearch.Kind) -> Int { kind == .places ? placesLeft : activitiesLeft }
}

extension Trip {
    /// The people here now who have answered
    var answered: [Member] { people.filter { person in answers.contains { $0.memberId == person.id } } }
    func answer(_ memberId: String) -> MatchAnswer? { answers.first { $0.memberId == memberId } }

    /// The newest search of this kind. For things to do, only searches for the place that is picked now.
    func lastSearch(_ kind: MatchSearch.Kind) -> MatchSearch? {
        searches.filter { $0.kind == kind && (kind == .places || $0.placeId == placeId) }.max { $0.createdAt < $1.createdAt }
    }

    /// How one search is going. A search this trip doesn't list yet has only just started, so it is never taken for a failed one.
    func progress(_ searchId: String?) -> SearchProgress {
        guard let search = searches.first(where: { $0.id == searchId }), !search.isRunning else { return .looking }
        return search.status == "done" ? .worked : .failed
    }

    /// The three places from the newest search that worked
    var newestIdeas: [PlaceIdea] {
        let done = searches.filter { $0.kind == .places && $0.status == "done" }.max { $0.createdAt < $1.createdAt }
        return ideas.filter { $0.searchId == done?.id }.sorted { $0.position < $1.position }
    }

    /// Things to do at the place that was picked, the ones most people want first
    var thingsToDo: [Activity] {
        activities.filter { $0.placeId == placeId }.sorted { (-$0.votes.count, $0.createdAt, $0.id) < (-$1.votes.count, $1.createdAt, $1.id) }
    }

    /// Someone is in for at least one thing
    var todoSet: Bool { placeSet && thingsToDo.contains { !$0.votes.isEmpty } }
}

/// "$410", for amounts that are rough anyway
func roughMoney(_ cents: Int, _ currency: String) -> String {
    (Decimal(cents) / 100).formatted(.currency(code: currency).precision(.fractionLength(0)))
}

/// "Maya, Dev and you"
func nameList(_ names: [String]) -> String {
    let names = names.map { $0 == "You" ? "you" : $0 }
    guard let last = names.last, names.count > 1 else { return names.first ?? "" }
    return names.dropLast().joined(separator: ", ") + " and " + last
}

// MARK: Requests

extension API {
    /// Why the server said no, such as "no_searches_left"
    private struct Refusal: Error, Decodable { let error: String }

    static func matchStatus(_ trip: String) async throws -> MatchStatus {
        let found: [MatchStatus] = try await client.rpc("matchmaker_status", params: ["p_trip": trip]).execute().value
        return found.first ?? MatchStatus()
    }

    static func myAnswer(_ trip: String) async throws -> MyAnswer? {
        let found: [MyAnswer] = try await client.rpc("my_match_answer", params: ["p_trip": trip]).execute().value
        return found.first
    }

    static func saveAnswer(_ trip: String, _ answer: MyAnswer) async throws {
        let params: [String: AnyJSON] = [
            "p_trip": .string(trip), "p_moods": .array(answer.moods.map { .string($0) }), "p_from": .string(answer.from), "p_avoid": .string(answer.avoid),
        ]
        try await client.rpc("save_match_answer", params: params).execute()
    }

    static func deleteAnswer(_ trip: String) async throws { try await client.rpc("delete_match_answer", params: ["p_trip": trip]).execute() }

    private struct Started: Decodable { let search: String }

    /// The new search's id
    static func startSearch(_ trip: String, _ kind: MatchSearch.Kind) async throws -> String {
        do {
            let started: Started = try await client.functions.invoke("matchmaker", options: FunctionInvokeOptions(body: ["trip": trip, "kind": kind.rawValue]))
            return started.search
        } catch let FunctionsError.httpError(_, data) {
            throw (try? JSONDecoder().decode(Refusal.self, from: data)) ?? Refusal(error: "failed")
        }
    }

    static func addIdea(_ id: String) async throws { try await client.rpc("add_place_idea", params: ["p_idea": id]).execute() }
    static func reportSuggestion(_ id: String) async throws {
        try await client.rpc("report_suggestion", params: ["p_id": id]).execute()
        await alertUs()
    }
    static func addActivity(_ trip: String, _ name: String) async throws { try await client.rpc("add_activity", params: ["p_trip": trip, "p_name": name]).execute() }

    static func setJoined(_ trip: String, _ activity: String, _ member: String, _ on: Bool) async throws {
        if on {
            try await client.from("activity_votes").insert(["trip_id": trip, "activity_id": activity, "member_id": member], returning: .minimal).execute()
        } else {
            try await client.from("activity_votes").delete(returning: .minimal).eq("activity_id", value: activity).eq("member_id", value: member).execute()
        }
    }
}

// MARK: Actions

extension Store {
    func myAnswer(_ trip: Trip) async throws -> MyAnswer? {
        #if DEBUG
        if isDemo, UserDefaults.standard.string(forKey: "screen") == "consent" { return MyAnswer(moods: ["Good food", "Nature"], from: "Boston", avoid: "Long drives") }
        if isDemo { return trip.answer("you").map { MyAnswer(moods: $0.moods, from: "Boston") } }
        #endif
        return try await API.myAnswer(trip.id)
    }

    /// Only called once you have agreed to share it with Claude: the server takes a saved answer as that agreement.
    func saveAnswer(_ trip: Trip, _ answer: MyAnswer, done: @escaping () -> Void) {
        // `done` can start a search, which would be dropped while this is still busy
        work(then: done) { try await self.confirmAdult(); try await API.saveAnswer(trip.id, answer); await self.refresh(trip.id) }
    }

    func deleteAnswer(_ trip: Trip, done: @escaping () -> Void) {
        work { try await API.deleteAnswer(trip.id); await self.refresh(trip.id); done(); self.notice = "Your answer was deleted" }
    }

    func startSearch(_ trip: Trip, _ kind: MatchSearch.Kind, done: @escaping (String) -> Void) {
        work {
            let search: String
            do { search = try await API.startSearch(trip.id, kind) } catch { await self.refresh(trip.id); throw error }
            await self.refresh(trip.id)
            done(search)
        }
    }

    func addIdeas(_ trip: Trip, _ ideas: [PlaceIdea]) {
        change(trip) { _ in } save: { for idea in ideas { try await API.addIdea(idea.id) } }
    }

    func reportSuggestion(_ id: String) { work { try await API.reportSuggestion(id); self.notice = "Thanks, we'll look at it" } }

    /// "refused" runs when it didn't work, before the message shows
    func addActivity(_ trip: Trip, _ name: String, refused: @escaping () -> Void) {
        change(trip) { _ in } save: {
            do { try await API.addActivity(trip.id, name) } catch { refused(); throw error }
        }
    }

    func deleteActivity(_ trip: Trip, _ activity: Activity) {
        change(trip) { $0.activities.removeAll { $0.id == activity.id } } save: { try await API.delete("activities", activity.id) }
    }

    func toggleJoined(_ trip: Trip, _ activity: Activity, _ me: Member) {
        let on = !activity.votes.contains { $0.memberId == me.id }
        change(trip) { trip in
            guard let i = trip.activities.firstIndex(where: { $0.id == activity.id }) else { return }
            if on { trip.activities[i].votes.append(Vote(memberId: me.id)) } else { trip.activities[i].votes.removeAll { $0.memberId == me.id } }
        } save: { try await API.setJoined(trip.id, activity.id, me.id, on) }
    }

    /// Ideas from people you blocked are hidden, as their places are
    func visibleThings(_ trip: Trip) -> [Activity] {
        trip.thingsToDo.filter { !blocked.contains(trip.member($0.addedBy ?? "")?.userId ?? "") }
    }
}
