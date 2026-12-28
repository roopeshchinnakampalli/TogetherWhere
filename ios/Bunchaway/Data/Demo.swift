#if DEBUG
import Foundation

/// A made-up trip for checking the screens without a server. Debug builds only: launch with "-demo".
enum Demo {
    static var everything: (String?, String, [Trip]?, [String: TripSums]) {
        func days(_ month: Int, _ days: [Int]) -> [FreeDay] { days.map { FreeDay(day: String(format: "2027-%02d-%02d", month, $0)) } }
        func member(_ id: String, _ name: String, _ order: Int, _ free: [Int]) -> Member {
            Member(id: id, userId: "u-\(id)", name: name, role: order == 1 ? "organizer" : "member", joinedAt: "\(order)", leftAt: nil, freeDays: days(4, free))
        }
        func place(_ id: String, _ name: String, _ by: String, _ votes: [String], _ region: String, _ lat: Double, _ lon: Double, _ cover: String) -> Place {
            Place(id: id, name: name, suggestedBy: by, createdAt: id, votes: votes.map(Vote.init), region: region + ", United States", lat: lat, lon: lon, cover: cover)
        }
        func cost(_ id: String, _ what: String, _ cents: Int, _ by: String, _ split: [String]) -> Cost {
            Cost(id: id, what: what, amountCents: cents, paidBy: by, addedBy: by, createdAt: id,
                 shares: zip(split, evenShares(cents, split.count)).map { Share(memberId: $0, cents: $1) })
        }
        let all = ["you", "maya", "dev", "sofia", "mia"]
        let trip = Trip(
            id: "demo", name: "Spring getaway", cover: "countryside", nights: 3, currency: "USD", inviteCode: "SPRNG7",
            startDate: nil, placeId: nil,
            everyone: [
                member("you", "Ana", 1, [16, 17, 18]),
                member("maya", "Maya", 2, Array(8...12) + Array(15...20) + Array(22...26)),
                member("dev", "Dev", 3, Array(9...11) + Array(14...19) + Array(23...25)),
                member("sofia", "Sofia", 4, Array(1...4) + Array(15...18) + Array(22...30)),
                member("mia", "Mia", 5, Array(10...18) + [24, 25]),
            ],
            places: [
                place("1", "Acadia", "maya", ["maya", "sofia", "mia"], "Maine", 44.36, -68.24, "lake"),
                place("2", "Outer Banks", "dev", ["dev", "mia"], "North Carolina", 35.6, -75.47, "beach"),
                place("3", "Shenandoah", "you", ["you"], "Virginia", 38.5, -78.52, "mountains"),
            ],
            costs: [
                cost("1", "Van deposit", 25000, "maya", all),
                cost("2", "Planning dinner", 14000, "you", all),
                cost("3", "Park passes", 6000, "dev", ["you", "dev", "sofia", "mia"]),
            ],
            payments: []
        )
        let lake = Trip(
            id: "lake", name: "Lake weekend", cover: "camping", nights: 2, currency: "USD", inviteCode: "LAKE24",
            startDate: "2027-06-11", placeId: "4", everyone: trip.everyone,
            places: [place("4", "Lake Placid", "dev", ["you", "maya", "dev", "sofia"], "New York", 44.28, -73.98, "camping")],
            costs: [cost("4", "Cabin", 50000, "you", all)],
            payments: ["maya", "dev", "sofia", "mia"].map { Payment(id: "p-\($0)", from: $0, to: "you", amountCents: 10000, recordedBy: $0, createdAt: "1") }
        )
        let sums = TripSums(
            balances: [("you", 4700), ("maya", 17200), ("dev", -3300), ("sofia", -9300), ("mia", -9300)].map { Balance(memberId: $0.0, name: $0.0, cents: $0.1) },
            settlements: [
                Settlement(from: "mia", to: "maya", amountCents: 9300), Settlement(from: "sofia", to: "maya", amountCents: 7900),
                Settlement(from: "dev", to: "you", amountCents: 3300), Settlement(from: "sofia", to: "you", amountCents: 1400),
            ],
            bestDates: [DateOption(start: "2027-04-15", end: "2027-04-18", freeMembers: ["maya", "dev", "sofia", "mia"])]
        )
        let square = TripSums(balances: all.map { Balance(memberId: $0, name: $0, cents: 0) })
        return ("u-you", "Ana", [trip, lake], ["demo": sums, "lake": square])
    }

    static let spots = [
        Spot(id: 1, name: "Cape May", region: "New Jersey, United States", lat: 38.935, lon: -74.906, cover: "beach"),
        Spot(id: 2, name: "Cape Mendocino", region: "California, United States", lat: 40.44, lon: -124.41, cover: "beach"),
        Spot(id: 3, name: "Cape Meares", region: "Oregon, United States", lat: 45.49, lon: -123.96, cover: "beach"),
    ]
}
#endif
