import Foundation
import Supabase

// The trip's tools: the group's chat link, photo albums, bookings, who brings what, and how friends pay each other

/// Something a friend added. It's hidden from people who blocked them.
protocol Added { var addedBy: String { get } }

struct PhotoLink: Codable, Identifiable, Hashable, Added {
    let id: String
    var addedBy: String
    var name: String
    var url: String
    var createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, url
        case addedBy = "added_by"
        case createdAt = "created_at"
    }
}

struct Booking: Codable, Identifiable, Hashable, Added {
    enum Kind: String, Codable, CaseIterable { case stay, flight, car, other }

    /// Empty until it's saved
    var id = ""
    var addedBy: String
    var kind: Kind
    var name: String
    var startDay: String
    /// "08:05:00", as printed on the booking, wherever that is
    var startTime: String?
    var endDay: String?
    var confirmation = ""
    /// Where it is, as typed or picked: a street address, or an airport. Nil until the server knows about addresses.
    var address: String?
    /// False when only the person who added it can see it
    var everyone: Bool

    enum CodingKeys: String, CodingKey {
        case id, kind, name, confirmation, address, everyone
        case addedBy = "added_by"
        case startDay = "start_day"
        case startTime = "start_time"
        case endDay = "end_day"
    }

    /// The day and time as this phone would show them
    var start: Date {
        let parts = (startTime ?? "12:00").split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return Day.date(startDay) }
        return Day.calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: Day.date(startDay)) ?? Day.date(startDay)
    }

    /// "Apr 15 to 18" or "Apr 15, 8:05 AM"
    var when: String {
        if let endDay { return Day.range(startDay, nights: Day.calendar.dateComponents([.day], from: Day.date(startDay), to: Day.date(endDay)).day ?? 0) }
        let day = start.formatted(.dateTime.month(.abbreviated).day())
        return startTime == nil ? day : "\(day), \(start.formatted(date: .omitted, time: .shortened))"
    }

    static func time(_ date: Date) -> String {
        let parts = Day.calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d:00", parts.hour ?? 0, parts.minute ?? 0)
    }
}

struct PackingItem: Codable, Identifiable, Hashable, Added {
    let id: String
    var addedBy: String
    var name: String
    /// Empty while nobody has said they'll bring it
    var broughtBy: String?
    var createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, name
        case addedBy = "added_by"
        case broughtBy = "brought_by"
        case createdAt = "created_at"
    }
}

// MARK: Money

/// The app is for the US and India
enum Currency: String, CaseIterable {
    case dollars = "USD", rupees = "INR"

    var label: String { self == .dollars ? "$ US dollars" : "₹ Indian rupees" }
    static var isInIndia: Bool { Locale.current.region?.identifier == "IN" }
    static var usual: Currency { isInIndia ? .rupees : .dollars }
    /// What a new trip splits its costs in: by where the person said they live, or by the phone's region if that's somewhere else or not known yet
    static func usual(home: Home?) -> Currency { home == .india ? .rupees : home == .us ? .dollars : usual }
}

/// The little picture and the color someone picked for themselves. Kept as words, so that both apps draw the same thing.
struct Look: Codable, Hashable {
    var picture: String?
    var color: String?

    enum CodingKeys: String, CodingKey { case picture = "avatar", color = "avatar_color" }

    struct Picture: Identifiable { let id, emoji, name: String }
    struct Shade: Identifiable { let id: String; let hex: UInt32; let name: String }

    /// The database only checks that these are short words, so more can be added here
    static let pictures = [
        Picture(id: "fox", emoji: "🦊", name: "Fox"), Picture(id: "panda", emoji: "🐼", name: "Panda"), Picture(id: "owl", emoji: "🦉", name: "Owl"),
        Picture(id: "turtle", emoji: "🐢", name: "Turtle"), Picture(id: "butterfly", emoji: "🦋", name: "Butterfly"), Picture(id: "octopus", emoji: "🐙", name: "Octopus"),
        Picture(id: "cactus", emoji: "🌵", name: "Cactus"), Picture(id: "melon", emoji: "🍉", name: "Watermelon"), Picture(id: "mountain", emoji: "🏔️", name: "Mountain"),
        Picture(id: "surfer", emoji: "🏄", name: "Surfer"), Picture(id: "backpack", emoji: "🎒", name: "Backpack"), Picture(id: "compass", emoji: "🧭", name: "Compass"),
        Picture(id: "lion", emoji: "🦁", name: "Lion"), Picture(id: "tiger", emoji: "🐯", name: "Tiger"), Picture(id: "monkey", emoji: "🐵", name: "Monkey"),
        Picture(id: "koala", emoji: "🐨", name: "Koala"), Picture(id: "penguin", emoji: "🐧", name: "Penguin"), Picture(id: "frog", emoji: "🐸", name: "Frog"),
        Picture(id: "unicorn", emoji: "🦄", name: "Unicorn"), Picture(id: "dinosaur", emoji: "🦖", name: "Dinosaur"), Picture(id: "whale", emoji: "🐳", name: "Whale"),
        Picture(id: "shark", emoji: "🦈", name: "Shark"), Picture(id: "parrot", emoji: "🦜", name: "Parrot"), Picture(id: "flamingo", emoji: "🦩", name: "Flamingo"),
        Picture(id: "sloth", emoji: "🦥", name: "Sloth"), Picture(id: "llama", emoji: "🦙", name: "Llama"), Picture(id: "bee", emoji: "🐝", name: "Bee"),
        Picture(id: "alien", emoji: "👽", name: "Alien"), Picture(id: "robot", emoji: "🤖", name: "Robot"), Picture(id: "ghost", emoji: "👻", name: "Ghost"),
        Picture(id: "astronaut", emoji: "🧑‍🚀", name: "Astronaut"), Picture(id: "ninja", emoji: "🥷", name: "Ninja"), Picture(id: "wizard", emoji: "🧙", name: "Wizard"),
        Picture(id: "mermaid", emoji: "🧜", name: "Merperson"), Picture(id: "superhero", emoji: "🦸", name: "Superhero"), Picture(id: "pirate", emoji: "🏴‍☠️", name: "Pirate flag"),
        Picture(id: "rocket", emoji: "🚀", name: "Rocket"), Picture(id: "camper", emoji: "🚐", name: "Camper van"), Picture(id: "palm", emoji: "🌴", name: "Palm tree"),
        Picture(id: "pizza", emoji: "🍕", name: "Pizza"), Picture(id: "avocado", emoji: "🥑", name: "Avocado"), Picture(id: "donut", emoji: "🍩", name: "Donut"),
    ]
    static let colors = [
        Shade(id: "sun", hex: 0xF9BC15, name: "Yellow"), Shade(id: "coral", hex: 0xFF7F6B, name: "Coral"), Shade(id: "mint", hex: 0x7FD6B5, name: "Mint"),
        Shade(id: "sky", hex: 0x72B9F5, name: "Sky blue"), Shade(id: "lilac", hex: 0xB798EA, name: "Lilac"), Shade(id: "rose", hex: 0xF08FB8, name: "Pink"),
    ]

    /// Nil for a word a newer app might have saved
    var emoji: String? { Self.pictures.first { $0.id == picture }?.emoji }
    var hex: UInt32? { Self.colors.first { $0.id == color }?.hex }
}

// MARK: Links

enum WebLink {
    /// The first web link in some text, always secure: messaging apps put words around the links they share. Nil when there is none.
    static func find(in text: String) -> String? {
        let words = text.split(whereSeparator: \.isWhitespace)
        // A full link wins over something that only looks like an address
        for word in words.filter({ $0.contains("://") }) + words.filter({ !$0.contains("://") }) {
            var link = String(word)
            if link.lowercased().hasPrefix("http://") { link = "https://" + link.dropFirst(7) }
            if !link.contains("://") { link = "https://" + link }
            guard link.lowercased().hasPrefix("https://"), link.count <= 1000, let url = URL(string: link), let host = url.host(),
                  host.wholeMatch(of: /[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/) != nil else { continue }
            return "https://" + link.dropFirst(8)
        }
        return nil
    }

    private static let services = [
        ("photos.app.goo.gl", "Google Photos"), ("photos.google.com", "Google Photos"), ("drive.google.com", "Google Drive"), ("icloud.com", "iCloud"),
        ("dropbox.com", "Dropbox"), ("1drv.ms", "OneDrive"), ("onedrive.live.com", "OneDrive"), ("flickr.com", "Flickr"),
        ("whatsapp.com", "WhatsApp"), ("t.me", "Telegram"), ("telegram.me", "Telegram"), ("signal.group", "Signal"), ("m.me", "Messenger"), ("messenger.com", "Messenger"),
        ("discord.gg", "Discord"), ("discord.com", "Discord"), ("groupme.com", "GroupMe"),
    ]

    /// Where a link goes: "Google Photos", or its address when we don't know it
    static func service(_ link: String) -> String {
        let host = (URL(string: link)?.host() ?? "").lowercased()
        return services.first { host == $0.0 || host.hasSuffix("." + $0.0) }?.1 ?? (host.hasPrefix("www.") ? String(host.dropFirst(4)) : host)
    }
}

// MARK: Wording

extension Trip {
    /// Friends who haven't marked any day yet, while the dates are still open
    func waitingFor(_ me: Member) -> [Member] { startDate == nil ? people.filter { $0.id != me.id && $0.freeDays.isEmpty } : [] }

    func reminder(_ names: [String]) -> String {
        "\(nameList(names)), which days work for \"\(name)\"? Open Togetherwhere and tap the days you're free, so that we can set the dates."
    }
}

// MARK: Requests

extension API {
    static func setChatLink(_ trip: String, _ link: String?) async throws {
        try await client.rpc("set_chat_link", params: ["p_trip": trip, "p_url": link ?? ""]).execute()
    }

    static func addPhotos(_ trip: String, _ me: String, name: String, link: String) async throws {
        try await insert("photo_links", ["trip_id": .string(trip), "added_by": .string(me), "name": .string(name), "url": .string(link)])
    }

    static func saveBooking(_ trip: String, _ booking: Booking) async throws {
        var values: [String: AnyJSON] = [
            "kind": .string(booking.kind.rawValue), "name": .string(booking.name), "start_day": .string(booking.startDay),
            "start_time": booking.startTime.map { .string($0) } ?? .null, "end_day": booking.endDay.map { .string($0) } ?? .null,
            "confirmation": .string(booking.confirmation), "everyone": .bool(booking.everyone),
        ]
        if let address = booking.address { values["address"] = .string(address) }
        if booking.id.isEmpty {
            values["trip_id"] = .string(trip)
            values["added_by"] = .string(booking.addedBy)
            try await insert("bookings", values)
        } else {
            try await client.from("bookings").update(values, returning: .minimal).eq("id", value: booking.id).execute()
        }
    }

    static func addPacking(_ trip: String, _ me: String, _ name: String) async throws {
        try await insert("packing_items", ["trip_id": .string(trip), "added_by": .string(me), "name": .string(name)])
    }

    static func setBringing(_ item: String, _ member: String?) async throws {
        let values: [String: AnyJSON] = ["brought_by": member.map { .string($0) } ?? .null]
        try await client.from("packing_items").update(values, returning: .minimal).eq("id", value: item).execute()
    }
}

// MARK: What people can do

extension Store {
    func shown<T: Added>(_ trip: Trip, _ items: [T]) -> [T] { items.filter { !blocked.contains(trip.member($0.addedBy)?.userId ?? "") } }

    func setChatLink(_ trip: Trip, _ link: String?, done: @escaping () -> Void) {
        work {
            try await API.setChatLink(trip.id, link)
            await self.refresh(trip.id)
            done()
            self.notice = link == nil ? "Chat link removed" : "Chat now opens your group"
        }
    }

    func addPhotos(_ trip: Trip, _ me: Member, name: String, link: String, done: @escaping () -> Void) {
        work { try await API.addPhotos(trip.id, me.id, name: name, link: link); await self.refresh(trip.id); done() }
    }

    func deletePhotos(_ trip: Trip, _ photos: PhotoLink) {
        change(trip) { $0.photos.removeAll { $0.id == photos.id } } save: { try await API.delete("photo_links", photos.id) }
    }

    func saveBooking(_ trip: Trip, _ booking: Booking, done: @escaping () -> Void) {
        work { try await API.saveBooking(trip.id, booking); await self.refresh(trip.id); done() }
    }

    func deleteBooking(_ trip: Trip, _ booking: Booking) {
        change(trip) { $0.bookings.removeAll { $0.id == booking.id } } save: { try await API.delete("bookings", booking.id) }
    }

    /// "refused" runs when the server doesn't allow a word in it
    func addPacking(_ trip: Trip, _ me: Member, _ name: String, refused: @escaping () -> Void) {
        change(trip) { _ in } save: {
            do { try await API.addPacking(trip.id, me.id, name) } catch where self.isBlockedWord(error) { refused() }
        }
    }

    /// Say that you'll bring something, or that you won't after all
    func setBringing(_ trip: Trip, _ item: PackingItem, _ member: Member?) {
        change(trip) { trip in
            if let i = trip.packing.firstIndex(where: { $0.id == item.id }) { trip.packing[i].broughtBy = member?.id }
        } save: { try await API.setBringing(item.id, member?.id) }
    }

    func deletePacking(_ trip: Trip, _ item: PackingItem) {
        change(trip) { $0.packing.removeAll { $0.id == item.id } } save: { try await API.delete("packing_items", item.id) }
    }
}
