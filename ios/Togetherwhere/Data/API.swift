import Foundation
import Supabase

/// Every request the app makes. The database decides what each person may see and change.
enum API {
    private static func setting(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }
    static let isConfigured = !setting("SupabaseHost").isEmpty && !setting("SupabaseKey").isEmpty

    static let client = SupabaseClient(
        supabaseURL: URL(string: "https://\(setting("SupabaseHost").isEmpty ? "not-set-up.invalid" : setting("SupabaseHost"))")!,
        supabaseKey: setting("SupabaseKey").isEmpty ? "not-set-up" : setting("SupabaseKey"),
        options: .init(auth: .init(emitLocalSessionAsInitialSession: true))
    )

    static var userId: String? { client.auth.currentUser?.id.uuidString.lowercased() }

    /// Makes sure there's a sign-in that still counts, and renews it if needed. When that fails, a request would go out
    /// without one, and the server would turn it away.
    static func checkSignIn() async throws { _ = try await client.auth.session }

    // "places" needs its link named, because a trip also points at the place that was picked.
    private static let tripColumns = "*,members:trip_members(*,free_days(day),look:profiles!trip_members_user_id_fkey(avatar,avatar_color)),places!places_trip_id_fkey(*,votes:place_votes(member_id)),costs(*,shares:cost_shares(member_id,share_cents)),payments(*),"
        + "answers:match_answers(member_id,moods),searches:match_searches(id,kind,place_id,status,created_at),ideas:place_ideas(*),activities(*,votes:activity_votes(member_id)),photos:photo_links(*),bookings(*),packing:packing_items(*)"

    /// The trips, and the server's own words for them, which are kept for the next time the app opens
    static func trips() async throws -> (trips: [Trip], answer: Data) {
        let answer = try await client.from("trips").select(tripColumns).order("created_at", ascending: true).execute().data
        return (try JSONDecoder().decode([Trip].self, from: answer), answer)
    }

    static func sums(_ tripId: String) async throws -> TripSums {
        async let balances: [Balance] = client.rpc("trip_balances", params: ["p_trip": tripId]).execute().value
        async let settlements: [Settlement] = client.rpc("trip_settlements", params: ["p_trip": tripId]).execute().value
        async let dates: [DateOption] = client.rpc("trip_best_dates", params: ["p_trip": tripId]).execute().value
        async let match = matchStatus(tripId)
        return try await TripSums(balances: balances, settlements: settlements, bestDates: dates, match: match)
    }

    // MARK: Trips

    private struct Created: Decodable { let id: String }

    static func createTrip(name: String, cover: String, nights: Int, currency: Currency) async throws -> String {
        let params: [String: AnyJSON] = ["p_name": .string(name), "p_cover": .string(cover), "p_nights": .integer(nights), "p_currency": .string(currency.rawValue)]
        let trip: Created = try await client.rpc("create_trip", params: params).execute().value
        return trip.id
    }

    static func editTrip(_ id: String, name: String, cover: String, nights: Int) async throws {
        try await updateTrip(id, ["name": .string(name), "cover": .string(cover), "nights": .integer(nights)])
    }

    static func setStart(_ id: String, _ day: String?) async throws {
        try await updateTrip(id, ["start_date": day.map { .string($0) } ?? .null])
    }

    /// The trip takes the picture of the place that is picked
    static func setPlace(_ id: String, _ placeId: String?, cover: String?) async throws {
        var values: [String: AnyJSON] = ["place_id": placeId.map { .string($0) } ?? .null]
        if let cover { values["cover"] = .string(cover) }
        try await updateTrip(id, values)
    }

    private static func updateTrip(_ id: String, _ values: [String: AnyJSON]) async throws {
        try await client.from("trips").update(values, returning: .minimal).eq("id", value: id).execute()
    }

    static func preview(_ code: String) async throws -> TripPreview? {
        let found: [TripPreview] = try await client.rpc("preview_trip", params: ["p_code": code]).execute().value
        return found.first
    }

    static func join(_ code: String) async throws -> String {
        let trip: Created = try await client.rpc("join_trip", params: ["p_code": code]).execute().value
        return trip.id
    }

    static func leave(_ id: String) async throws { try await client.rpc("leave_trip", params: ["p_trip": id]).execute() }
    static func removeMember(_ id: String) async throws { try await client.rpc("remove_member", params: ["p_member": id]).execute() }

    // MARK: Dates and places

    static func setFree(_ trip: String, _ member: String, _ day: String, _ free: Bool) async throws {
        if free {
            try await insert("free_days", ["trip_id": .string(trip), "member_id": .string(member), "day": .string(day)])
        } else {
            try await client.from("free_days").delete(returning: .minimal).eq("member_id", value: member).eq("day", value: day).execute()
        }
    }

    static func searchSpots(_ query: String) async throws -> [Spot] {
        try await client.rpc("search_spots", params: ["p_query": query]).execute().value
    }

    static func addPlace(_ trip: String, _ name: String, spot: Int?, address: String? = nil) async throws {
        var params: [String: AnyJSON] = ["p_trip": .string(trip), "p_name": .string(name), "p_spot": spot.map { .integer($0) } ?? .null]
        if let address { params["p_address"] = .string(address) }
        try await client.rpc("add_place", params: params).execute()
    }

    /// Says where a place is that was only typed in: a place from our list, or an address
    static func locatePlace(_ place: String, spot: Int?, address: String?) async throws {
        let params: [String: AnyJSON] = ["p_place": .string(place), "p_spot": spot.map { .integer($0) } ?? .null, "p_address": address.map { .string($0) } ?? .null]
        try await client.rpc("locate_place", params: params).execute()
    }

    static func setVote(_ trip: String, _ place: String, _ member: String, _ on: Bool) async throws {
        if on {
            try await insert("place_votes", ["trip_id": .string(trip), "place_id": .string(place), "member_id": .string(member)])
        } else {
            try await client.from("place_votes").delete(returning: .minimal).eq("place_id", value: place).eq("member_id", value: member).execute()
        }
    }

    // MARK: Costs

    static func addCost(_ trip: String, what: String, cents: Int, paidBy: String, split: [String]) async throws {
        let params: [String: AnyJSON] = [
            "p_trip": .string(trip), "p_what": .string(what), "p_amount_cents": .integer(cents),
            "p_paid_by": .string(paidBy), "p_split": .array(split.map { .string($0) }),
        ]
        try await client.rpc("add_cost", params: params).execute()
    }

    static func answerPayment(_ id: String, arrived: Bool) async throws {
        try await client.rpc("answer_payment", params: ["p_payment": AnyJSON.string(id), "p_arrived": .bool(arrived)]).execute()
    }

    static func addPayment(_ trip: String, _ payment: Settlement, recordedBy: String, cash: Bool) async throws {
        var row: [String: AnyJSON] = [
            "trip_id": .string(trip), "from_member": .string(payment.from), "to_member": .string(payment.to),
            "amount_cents": .integer(payment.amountCents), "recorded_by": .string(recordedBy),
        ]
        if cash { row["cash"] = .bool(true) }
        try await insert("payments", row)
    }

    // MARK: People

    struct Profile: Decodable {
        let name: String
        let avatar: String?
        let avatarColor: String?
        var look: Look { Look(picture: avatar, color: avatarColor) }
        enum CodingKeys: String, CodingKey { case avatar, name = "display_name", avatarColor = "avatar_color" }
    }

    private struct Block: Decodable {
        let id: String
        enum CodingKeys: String, CodingKey { case id = "blocked_id" }
    }

    static func profile(_ userId: String) async throws -> Profile {
        try await client.from("profiles").select("display_name,avatar,avatar_color").eq("id", value: userId).single().execute().value
    }

    static func rename(_ userId: String, _ name: String) async throws {
        try await client.from("profiles").update(["display_name": name], returning: .minimal).eq("id", value: userId).execute()
    }

    static func saveProfile(_ userId: String, name: String, look: Look) async throws {
        func value(_ text: String?) -> AnyJSON { text.map { .string($0) } ?? .null }
        let values: [String: AnyJSON] = ["display_name": .string(name), "avatar": value(look.picture), "avatar_color": value(look.color)]
        try await client.from("profiles").update(values, returning: .minimal).eq("id", value: userId).execute()
    }

    struct AgeCheck: Decodable {
        let country: Home
        let adultAt: String?
        enum CodingKeys: String, CodingKey { case country, adultAt = "adult_at" }
    }

    /// Where someone said they live when they confirmed their age and whether they said they're 18, or an empty list if they haven't
    static func ageChecks(_ userId: String) async throws -> [AgeCheck] {
        try await client.from("age_checks").select("country, adult_at").eq("user_id", value: userId).execute().value
    }

    static func confirmAge(_ home: Home) async throws {
        try await client.rpc("confirm_age", params: ["p_country": home.rawValue]).execute()
    }

    static func confirmAdult() async throws { try await client.rpc("confirm_adult").execute() }

    static func blocked() async throws -> Set<String> {
        let blocks: [Block] = try await client.from("blocks").select("blocked_id").execute().value
        return Set(blocks.map(\.id))
    }

    static func block(_ userId: String) async throws { try await insert("blocks", ["blocked_id": .string(userId)]) }

    static func unblock(_ userId: String) async throws {
        try await client.from("blocks").delete(returning: .minimal).eq("blocked_id", value: userId).execute()
    }

    static func report(_ userId: String, trip: String, reason: String) async throws {
        try await insert("reports", ["reported_id": .string(userId), "trip_id": .string(trip), "reason": .string(reason)])
        await alertUs()
    }

    /// Emails us about new reports. The report itself is already saved, so a failure here is not the person's problem.
    static func alertUs() async { try? await client.functions.invoke("report-alert") }

    /// The code is from a fresh Sign in with Apple. It ends our access there first, because that needs the account.
    /// Apple wants the account deleted even if that part fails.
    static func deleteAccount(appleCode: String?) async throws {
        if let appleCode {
            do { try await client.functions.invoke("revoke-apple", options: FunctionInvokeOptions(body: ["code": appleCode])) }
            catch { print("Apple wasn't told: \(error)") }
        }
        try await client.rpc("delete_my_account").execute()
        try? await client.auth.signOut(scope: .local)
    }

    // MARK: Notifications

    static func registerDevice(_ token: String) async throws {
        try await client.rpc("register_device", params: ["p_token": token, "p_platform": "ios", "p_tz": TimeZone.current.identifier]).execute()
    }

    static func forgetDevice(_ token: String) async throws {
        try await client.from("devices").delete(returning: .minimal).eq("token", value: token).execute()
    }

    /// Everything is on until someone switches something off
    static func pushChoices() async throws -> PushChoices {
        let saved: [PushChoices] = try await client.from("notification_choices").select("plans,people,money,reminder").execute().value
        return saved.first ?? PushChoices()
    }

    static func savePushChoices(_ choices: PushChoices) async throws {
        guard let userId else { return }
        let row: [String: AnyJSON] = ["user_id": .string(userId), "plans": .bool(choices.plans), "people": .bool(choices.people),
                                      "money": .bool(choices.money), "reminder": .bool(choices.reminder)]
        try await client.from("notification_choices").upsert(row, onConflict: "user_id", returning: .minimal).execute()
    }

    // MARK: Helpers

    static func insert(_ table: String, _ values: [String: AnyJSON]) async throws {
        try await client.from(table).insert(values, returning: .minimal).execute()
    }

    static func delete(_ table: String, _ id: String) async throws {
        try await client.from(table).delete(returning: .minimal).eq("id", value: id).execute()
    }
}
