#if DEBUG
import Foundation

/// A made-up trip for checking the screens without a server. Debug builds only: launch with "-demo".
enum Demo {
    /// The day some screens are looked at: the morning the trip starts, and a few days before another one
    static var now: Date? {
        let day: (String, Int, Int)? = switch UserDefaults.standard.string(forKey: "screen") {
        case "today", "todaylow", "todayfull": ("2027-04-15", 8, 40)
        case "trips", "tripsdrawn": ("2027-06-06", 10, 0)
        default: nil
        }
        return day.flatMap { Day.calendar.date(bySettingHour: $0.1, minute: $0.2, second: 0, of: Day.date($0.0)) }
    }

    /// The sample trips, changed to suit the screen being looked at
    static var everything: (String?, String, [Trip]?, [String: TripSums]) {
        var (user, name, trips, sums) = basics
        guard var trip = trips?[0], var lake = trips?[1] else { return basics }
        let screen = UserDefaults.standard.string(forKey: "screen") ?? ""
        if ["group", "searching", "matches", "vote", "paused"].contains(screen) { trip.answers.append(MatchAnswer(memberId: "you", moods: ["Good food", "Nature"])) }
        if ["searching", "matches", "vote"].contains(screen) {
            trip.answers.append(MatchAnswer(memberId: "mia", moods: ["Nature", "Slow days"]))
            trip.searches = [MatchSearch(id: "s", kind: .places, status: screen == "searching" ? "running" : "done", createdAt: Date.now.ISO8601Format())]
            sums["demo"]?.match.placesLeft = 2
        }
        if ["matches", "vote"].contains(screen) { trip.ideas = matches }
        if screen == "vote" {
            for (i, votes) in [["dev"], ["you", "maya", "sofia", "dev"], ["sofia"]].enumerated() {
                let idea = matches[i]
                trip.places.append(Place(id: "m\(i)", name: idea.name, suggestedBy: "you", createdAt: "9", votes: votes.map(Vote.init), region: idea.region, lat: idea.lat, lon: idea.lon, cover: idea.cover, costCents: idea.costCents, matched: true))
                trip.ideas[i].placeId = "m\(i)"
            }
        }
        if screen == "paused" { sums["demo"]?.match.paused = true }
        if screen == "picked" { lake.activities = [] }
        if screen == "new" {
            // Only you so far, with two places tied
            trip.everyone = trip.everyone.filter { $0.id == "you" }.map { var me = $0; me.freeDays = []; return me }
            trip.places = trip.places.suffix(2).map { var place = $0; place.votes = [Vote(memberId: "you")]; return place }
            (trip.costs, trip.answers, trip.packing) = ([], [], [])
            sums["demo"] = TripSums()
        }
        if screen == "nophotos" { trip.photos = [] }
        if screen == "remind" {
            for i in trip.everyone.indices where ["sofia", "mia"].contains(trip.everyone[i].id) { trip.everyone[i].freeDays = [] }
            sums["demo"]?.bestDates = [DateOption(start: "2027-04-15", end: "2027-04-18", freeMembers: ["maya", "dev"])]
        }
        if ["pay", "upi"].contains(screen) {
            let scale = screen == "upi" ? 100 : 1
            sums["demo"]?.settlements = [Settlement(from: "you", to: "maya", amountCents: 1800 * scale), Settlement(from: "dev", to: "you", amountCents: 950 * scale), Settlement(from: "mia", to: "sofia", amountCents: 420 * scale)]
            if screen == "upi" { trip.currency = "INR" }
        }
        // Payments that wait for an answer: yours to Maya, Dev's to you, and one Maya didn't get
        if ["payask", "paywait", "paydeclined"].contains(screen) {
            let mine = Settlement(from: "you", to: "maya", amountCents: 1800), friends = Settlement(from: "mia", to: "sofia", amountCents: 420)
            func payment(_ from: String, _ to: String, _ cents: Int, _ state: Payment.State, cash: Bool = false) -> Payment {
                Payment(id: from + to, from: from, to: to, amountCents: cents, recordedBy: from, createdAt: "1", state: state, cash: cash)
            }
            switch screen {
            case "payask":
                trip.payments = [payment("dev", "you", 3300, .waiting), payment("maya", "you", 1200, .confirmed, cash: true)]
                sums["demo"]?.settlements = [Settlement(from: "sofia", to: "you", amountCents: 1400), friends]
            case "paywait":
                trip.payments = [payment("you", "maya", 1800, .waiting)]
                sums["demo"]?.settlements = [friends]
            default:
                trip.payments = [payment("you", "maya", 1800, .declined)]
                sums["demo"]?.settlements = [mine, friends]
            }
        }
        if screen.hasPrefix("today") { (trip.startDate, trip.placeId) = ("2027-04-15", "2") }
        // A venue with an address, whose pin comes from Apple Maps, and a name that was only typed in
        if ["nowhere", "where"].contains(screen) || UserDefaults.standard.bool(forKey: "venues") {
            trip.places += [
                Place(id: "6", name: "Live Casino", suggestedBy: "you", createdAt: "15", votes: ["you", "mia"].map(Vote.init)),
                Place(id: "5", name: "Live! Casino & Hotel Maryland", suggestedBy: "sofia", createdAt: "5", votes: ["sofia", "dev"].map(Vote.init), address: "Live! Casino & Hotel Maryland, 7002 Arundel Mills Cir, Hanover, MD"),
            ]
        }
        trips = [trip, lake]
        if ["trips", "tripsdrawn"].contains(screen) {
            // One a few days away with a friend who still owes, one without dates, one far off
            lake.payments.removeAll { $0.from == "sofia" }
            trips = [trip, lake, Trip(id: "lights", name: "Holiday lights", cover: "city", nights: 2, currency: "USD", inviteCode: "LIGHT8", startDate: "2027-12-10", placeId: nil, everyone: trip.everyone, places: [], costs: [], payments: [])]
        }
        return (user, name, trips, sums)
    }

    private static let matches = [
        PlaceIdea(id: "i1", searchId: "s", name: "Cape May", region: "New Jersey, United States", cover: "beach", costCents: 41000, know: "The sea is still cold in April.",
                  reasons: [.init(text: "A long, walkable beach", members: ["dev"]), .init(text: "Seafood by the harbor", members: ["you", "maya", "sofia"]), .init(text: "Birdwatching at the point", members: ["you", "mia"])], lat: 38.935, lon: -74.906, position: 1),
        PlaceIdea(id: "i2", searchId: "s", name: "Hudson Valley", region: "New York, United States", cover: "countryside", costCents: 43000, know: "Popular trails fill up on weekends.",
                  reasons: [.init(text: "Ridge trails above the river", members: ["maya"]), .init(text: "Small towns and quiet inns", members: ["dev", "mia"]), .init(text: "Farm restaurants", members: ["you", "maya", "sofia"])], lat: 41.75, lon: -73.95, position: 2),
        PlaceIdea(id: "i3", searchId: "s", name: "Portland", region: "Maine, United States", cover: "city", costCents: 52000, know: "April nights are cold, so pack layers.",
                  reasons: [.init(text: "Oysters and bakeries", members: ["you", "maya", "sofia"]), .init(text: "Lighthouses and island ferries", members: ["you", "mia"]), .init(text: "Beaches a short drive away", members: ["dev"])], lat: 43.657, lon: -70.259, position: 3),
    ]

    private static var basics: (String?, String, [Trip]?, [String: TripSums]) {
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
        var trip = Trip(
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
                place("3", "Traverse City", "you", ["you"], "Michigan", 44.76, -85.62, "countryside"),
            ],
            costs: [
                cost("1", "Van deposit", 25000, "maya", all),
                cost("2", "Planning dinner", 14000, "you", all),
                cost("3", "Park passes", 6000, "dev", ["you", "dev", "sofia", "mia"]),
            ],
            payments: [],
            answers: [MatchAnswer(memberId: "maya", moods: ["Hiking", "Good food"]), MatchAnswer(memberId: "dev", moods: ["Beach", "Slow days"]), MatchAnswer(memberId: "sofia", moods: ["Good food", "City"])]
        )
        trip.everyone[1].look = Look(picture: "fox", color: "mint")
        trip.photos = [
            PhotoLink(id: "1", addedBy: "maya", name: "Beach day", url: "https://photos.app.goo.gl/x", createdAt: "1"),
            PhotoLink(id: "2", addedBy: "you", name: "Planning dinner", url: "https://share.icloud.com/photos/x", createdAt: "2"),
            PhotoLink(id: "3", addedBy: "dev", name: "Wild horses", url: "https://www.dropbox.com/x", createdAt: "3"),
        ]
        trip.bookings = [
            Booking(id: "1", addedBy: "maya", kind: .stay, name: "Nags Head house", startDay: "2027-04-15", endDay: "2027-04-18", confirmation: "HMQ4TX", address: "S Virginia Dare Trail, Nags Head, NC", everyone: true),
            Booking(id: "2", addedBy: "dev", kind: .car, name: "Van from Norfolk airport", startDay: "2027-04-15", startTime: "11:30:00", confirmation: "7730182", address: "Norfolk International Airport", everyone: true),
            Booking(id: "3", addedBy: "you", kind: .flight, name: "Flight to Norfolk", startDay: "2027-04-15", startTime: "08:05:00", address: "Norfolk International Airport", everyone: false),
        ]
        trip.packing = [("Cooler", nil), ("Beach umbrella", nil), ("Speaker", nil), ("Coffee and filters", "you"), ("Sunscreen", "maya"), ("Board games", "dev"), ("First aid kit", "sofia")]
            .enumerated().map { PackingItem(id: "\($0)", addedBy: "maya", name: $1.0, broughtBy: $1.1, createdAt: "\($0)") }
        var lake = Trip(
            id: "lake", name: "Lake weekend", cover: "camping", nights: 2, currency: "USD", inviteCode: "LAKE24",
            startDate: "2027-06-11", placeId: "4", everyone: trip.everyone,
            places: [place("4", "Lake Placid", "dev", ["you", "maya", "dev", "sofia"], "New York", 44.28, -73.98, "camping")],
            costs: [cost("4", "Cabin", 50000, "you", all)],
            payments: ["maya", "dev", "sofia", "mia"].map { Payment(id: "p-\($0)", from: $0, to: "you", amountCents: 10000, recordedBy: $0, createdAt: "1") },
            answers: [MatchAnswer(memberId: "you", moods: ["Nature", "Good food"]), MatchAnswer(memberId: "maya", moods: ["Hiking"]), MatchAnswer(memberId: "dev", moods: ["Slow days"])],
            activities: [
                Activity(id: "a1", placeId: "4", name: "Walk around Mirror Lake", town: "Lake Placid", duration: "1 to 2 hours", price: "Free", why: "A flat path around the lake in the middle of the village, with places to stop for coffee.",
                         onDates: "Open every day of your trip.", cover: "lake", fits: ["you", "dev"], createdAt: "1", votes: ["you", "dev", "sofia"].map(Vote.init)),
                Activity(id: "a2", placeId: "4", name: "Hike a High Peak", town: "Keene", duration: "Most of a day", price: "Free", why: "Rocky trails with wide views from the top. Pick an easier one if it's your first.",
                         onDates: "Trailhead parking fills early on weekends, so start before 7.", cover: "mountains", fits: ["you", "maya"], createdAt: "2", votes: [Vote(memberId: "maya")]),
                Activity(id: "a3", placeId: "4", addedBy: "mia", name: "Campfire and s'mores", createdAt: "3", votes: [Vote(memberId: "mia")]),
            ]
        )
        lake.activities.insert(contentsOf: [
            Activity(id: "a4", placeId: "4", name: "Visit High Falls Gorge", town: "Wilmington", duration: "About an hour", price: "Check prices", why: "Bridges and walkways beside waterfalls on the Ausable River.", onDates: "Check the opening hours for June.", cover: "countryside", fits: ["you", "mia"], createdAt: "2", votes: ["you", "mia"].map(Vote.init)),
        ], at: 2)
        lake.bookings = [Booking(id: "4", addedBy: "you", kind: .stay, name: "Cabin", startDay: "2027-06-11", endDay: "2027-06-13", address: "Saranac Ave, Lake Placid, NY", everyone: true)]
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
