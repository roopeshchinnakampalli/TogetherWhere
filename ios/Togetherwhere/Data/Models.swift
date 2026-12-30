import Foundation

struct Trip: Decodable, Identifiable, Hashable {
    let id: String
    var name: String
    var cover: String
    var nights: Int
    var currency: String
    var inviteCode: String
    var startDate: String?
    var placeId: String?
    var everyone: [Member]
    var places: [Place]
    var costs: [Cost]
    var payments: [Payment]
    var answers: [MatchAnswer] = []
    var searches: [MatchSearch] = []
    var ideas: [PlaceIdea] = []
    var activities: [Activity] = []
    /// Where the group chats, once someone has added it
    var chatUrl: String?
    var photos: [PhotoLink] = []
    var bookings: [Booking] = []
    var packing: [PackingItem] = []

    enum CodingKeys: String, CodingKey {
        case id, name, cover, nights, currency, places, costs, payments, answers, searches, ideas, activities, photos, bookings, packing
        case chatUrl = "chat_url"
        case inviteCode = "invite_code"
        case startDate = "start_date"
        case placeId = "place_id"
        case everyone = "members"
    }

    /// The people on the trip now, longest-standing first. `everyone` also has those who left.
    var people: [Member] { everyone.filter { $0.leftAt == nil }.sorted { ($0.joinedAt, $0.id) < ($1.joinedAt, $1.id) } }
    var organizer: Member? { people.first { $0.role == "organizer" } }
    var place: Place? { places.first { $0.id == placeId } }

    /// Picking a place gives the trip that place's picture, so a beach trip shows a beach. The cover can still be changed afterwards.
    mutating func pick(_ place: Place?) {
        placeId = place?.id
        if let picture = place?.cover { cover = picture }
    }

    /// What's decided: who's coming, the dates, the place, what to do there and the costs
    var peopleSet: Bool { people.count > 1 }
    var datesSet: Bool { startDate != nil }
    var placeSet: Bool { place != nil }
    /// More than one person paid or shares a cost. A cost that's all yours has nothing to settle.
    var costsShared: Bool { Set(costs.flatMap { [$0.paidBy] + $0.shares.map(\.memberId) }).count > 1 }
    /// People split costs, and nobody owes anybody
    var costsSet: Bool { costsShared && net.values.allSatisfy { $0 == 0 } }
    /// What each person is owed, or owes when it's below zero. Only confirmed payments count.
    var net: [String: Int] {
        var net: [String: Int] = [:]
        for cost in costs {
            net[cost.paidBy, default: 0] += cost.amountCents
            for share in cost.shares { net[share.memberId, default: 0] -= share.cents }
        }
        for payment in payments where payment.state == .confirmed {
            net[payment.from, default: 0] += payment.amountCents
            net[payment.to, default: 0] -= payment.amountCents
        }
        return net
    }
    var setCount: Int { [peopleSet, datesSet, placeSet, todoSet, costsSet].count { $0 } }

    func me(_ userId: String?) -> Member? { people.first { $0.userId == userId } }
    /// "3 nights", or "Day trip" when nobody stays over
    var length: String { nights == 0 ? "Day trip" : plural(nights, "night") }

    func member(_ id: String) -> Member? { everyone.first { $0.id == id } }

    /// Who can say that a payment arrived: the person it's for, or the organizer once that person has left
    func mayConfirm(_ me: Member, to: String) -> Bool { me.id == to || me.role == "organizer" && member(to)?.leftAt != nil }
}

struct Member: Codable, Identifiable, Hashable {
    let id: String
    var userId: String?
    var name: String
    var role: String
    var joinedAt: String
    var leftAt: String?
    var freeDays: [FreeDay]
    /// Nil for deleted accounts, and until someone picks one
    var look: Look?

    enum CodingKeys: String, CodingKey {
        case id, name, role, look
        case userId = "user_id"
        case joinedAt = "joined_at"
        case leftAt = "left_at"
        case freeDays = "free_days"
    }

    func isFree(_ day: String) -> Bool { freeDays.contains { $0.day == day } }
}

struct FreeDay: Codable, Hashable { let day: String }

struct Place: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var suggestedBy: String
    var createdAt: String
    var votes: [Vote]
    /// Only places picked from the search have these
    var region: String?
    var lat: Double?
    var lon: Double?
    var cover: String?
    /// From the matchmaker, with a rough price for each person
    var costCents: Int?
    var matched = false

    enum CodingKeys: String, CodingKey {
        case id, name, votes, region, lat, lon, cover, matched
        case costCents = "cost_cents"
        case suggestedBy = "suggested_by"
        case createdAt = "created_at"
    }
}

/// A place from the search
struct Spot: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let region: String
    let lat: Double
    let lon: Double
    let cover: String
}

struct Vote: Codable, Hashable {
    let memberId: String
    enum CodingKeys: String, CodingKey { case memberId = "member_id" }
}

struct Cost: Codable, Identifiable, Hashable {
    let id: String
    var what: String
    var amountCents: Int
    var paidBy: String
    var addedBy: String
    var createdAt: String
    var shares: [Share]

    enum CodingKeys: String, CodingKey {
        case id, what, shares
        case amountCents = "amount_cents"
        case paidBy = "paid_by"
        case addedBy = "added_by"
        case createdAt = "created_at"
    }
}

struct Share: Codable, Hashable {
    let memberId: String
    let cents: Int
    enum CodingKeys: String, CodingKey {
        case memberId = "member_id"
        case cents = "share_cents"
    }
}

struct Payment: Decodable, Identifiable, Hashable {
    let id: String
    var from: String
    var to: String
    var amountCents: Int
    var recordedBy: String
    var createdAt: String
    /// Only a confirmed payment changes what people owe. The person who was owed confirms it.
    var state = State.confirmed
    /// Handed over in person
    var cash = false

    enum State { case waiting, confirmed, declined }

    enum CodingKeys: String, CodingKey {
        case id, cash
        case from = "from_member"
        case to = "to_member"
        case amountCents = "amount_cents"
        case recordedBy = "recorded_by"
        case createdAt = "created_at"
        case confirmedAt = "confirmed_at"
        case declinedAt = "declined_at"
    }
}

extension Payment {
    init(from decoder: Decoder) throws {
        let row = try decoder.container(keyedBy: CodingKeys.self)
        id = try row.decode(String.self, forKey: .id)
        from = try row.decode(String.self, forKey: .from)
        to = try row.decode(String.self, forKey: .to)
        amountCents = try row.decode(Int.self, forKey: .amountCents)
        recordedBy = try row.decode(String.self, forKey: .recordedBy)
        createdAt = try row.decode(String.self, forKey: .createdAt)
        cash = try row.decodeIfPresent(Bool.self, forKey: .cash) ?? false
        // Before the database knew about confirming, every payment counted at once
        let answered = { (key: CodingKeys) in try row.decodeIfPresent(String.self, forKey: key) != nil }
        state = try !row.contains(.confirmedAt) || answered(.confirmedAt) ? .confirmed : answered(.declinedAt) ? .declined : .waiting
    }
}

struct Balance: Codable, Hashable {
    let memberId: String
    let name: String
    let cents: Int
    enum CodingKeys: String, CodingKey {
        case name
        case memberId = "member_id"
        case cents = "net_cents"
    }
}

struct Settlement: Codable, Hashable {
    let from: String
    let to: String
    let amountCents: Int
    enum CodingKeys: String, CodingKey {
        case from = "from_member"
        case to = "to_member"
        case amountCents = "amount_cents"
    }
}

struct DateOption: Codable, Hashable {
    let start: String
    let end: String
    let freeMembers: [String]
    enum CodingKeys: String, CodingKey {
        case start = "start_date"
        case end = "end_date"
        case freeMembers = "free_members"
    }
}

struct TripPreview: Codable, Hashable {
    let name: String
    let cover: String
    let nights: Int
    let memberNames: [String]
    enum CodingKeys: String, CodingKey {
        case name, cover, nights
        case memberNames = "member_names"
    }
}

/// Where someone lives, which decides how old they need to be
enum Home: String, Codable, CaseIterable {
    case us = "US", india = "IN", other

    var name: String { self == .us ? "United States" : self == .india ? "India" : "Somewhere else" }
    var ageLimit: Int { self == .india ? 18 : 13 }

    /// The age limit that a range from the phone falls under, or nothing if it doesn't rule them out
    func tooYoung(from: Int?, to: Int?) -> Int? {
        if let from, from >= ageLimit { return nil }
        // For someone under 13, Apple's range ends at 13 and Google's at 12
        guard let to else { return nil }
        return to <= ageLimit ? ageLimit : nil
    }
}

/// What the database works out for one trip.
struct TripSums {
    var balances: [Balance] = []
    var settlements: [Settlement] = []
    var bestDates: [DateOption] = []
    var match = MatchStatus()
}

/// Calendar days, kept as "2027-04-15" so that time zones can't move them.
enum Day {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .current
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }()

    static func date(_ day: String) -> Date {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return .now }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? .now
    }

    static func string(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func adding(_ days: Int, to day: String) -> String {
        string(calendar.date(byAdding: .day, value: days, to: date(day)) ?? .now)
    }

    /// Days from one day to another, below zero when the other is earlier
    static func between(_ from: String, _ to: String) -> Int { calendar.dateComponents([.day], from: date(from), to: date(to)).day ?? 0 }

    static func number(_ day: String) -> Int { calendar.component(.day, from: date(day)) }

    static func range(_ start: String, nights: Int) -> String {
        let first = date(start), last = date(adding(nights, to: start))
        let short = Date.FormatStyle.dateTime.month(.abbreviated).day()
        // A day trip is one day
        if nights <= 0 { return first.formatted(short) }
        return calendar.isDate(first, equalTo: last, toGranularity: .month)
            ? "\(first.formatted(short)) to \(calendar.component(.day, from: last))"
            : "\(first.formatted(short)) to \(last.formatted(short))"
    }
}

// Wording and sums shared by the screens

func plural(_ count: Int, _ word: String, _ many: String? = nil) -> String { "\(count) \(count == 1 ? word : many ?? word + "s")" }

func money(_ cents: Int, _ currency: String) -> String {
    (Decimal(cents) / 100).formatted(.currency(code: currency))
}

/// "12.5" or "12,50" in cents, or nil when it isn't an amount between one cent and 999,999.99.
func parseCents(_ text: String) -> Int? {
    let clean = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
    guard clean.wholeMatch(of: /\d{0,6}(\.\d{0,2})?/) != nil else { return nil }
    let parts = clean.split(separator: ".", omittingEmptySubsequences: false)
    let whole = Int(parts.first ?? "") ?? 0
    let rest = parts.count > 1 ? Int(parts[1].padding(toLength: 2, withPad: "0", startingAt: 0)) ?? 0 : 0
    let cents = whole * 100 + rest
    return cents > 0 ? cents : nil
}

/// An even split. Leftover cents go to the first people, one each, exactly as the database does it.
func evenShares(_ cents: Int, _ count: Int) -> [Int] {
    (0..<count).map { cents / count + ($0 < cents % count ? 1 : 0) }
}

/// Just enough letters of each name to tell people apart: Maya and Mia are "Ma" and "Mi", not both "M".
/// Stops at three letters, which is what fits in a circle.
func initials(_ names: [String]) -> [String] {
    names.enumerated().map { index, name in
        let others = names.enumerated().filter { $0.offset != index }.map { $0.element.lowercased() }
        let length = (1...3).first { n in !others.contains { $0.prefix(n) == name.lowercased().prefix(n) } } ?? 3
        let letters = name.prefix(length).trimmingCharacters(in: .whitespaces)
        return letters.prefix(1).uppercased() + letters.dropFirst()
    }
}
