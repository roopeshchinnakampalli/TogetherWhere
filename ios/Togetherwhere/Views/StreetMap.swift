import MapKit
import Network
import SwiftUI

// Apple Maps, on every page with a map. Without a connection the pages about whole places show our own drawn map instead.

/// Something to show on the street map: a picture for an idea, symbols for bookings
struct StreetPin: Identifiable, Equatable {
    let id: String
    let name: String
    let lat: Double
    let lon: Double
    var cover: Cover?
    var icons: [String] = []
    /// How many friends are in
    var hearts = 0
    /// True when the hearts are votes for a place, and not friends who are in for something to do
    var votes = false
    /// In the color of the trail
    var lead = false
    /// Shows the name under the pin
    var named = false

    var spot: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
}

/// What the street map shows
struct StreetPlan: Equatable {
    var pins: [StreetPin] = []
    /// The pin that was tapped: the map goes there
    var focus: String?
    /// Where to look while no pin has been found yet
    var lat: Double?
    var lon: Double?
    var drive: Drive?
    /// How many meters around the pins are in view at least
    var around = 4000.0
}

extension StreetPlan {
    /// Whole towns and regions, on Apple Maps. Nothing without a connection: the page then shows our own map, which is in the app.
    @MainActor static func places(_ pins: [MapPin], around: Double) -> StreetPlan? {
        guard Connection.shared.isOnline else { return nil }
        return StreetPlan(pins: pins.map {
            StreetPin(id: $0.id, name: $0.name, lat: $0.lat, lon: $0.lon, cover: $0.cover, icons: ["mappin"], hearts: $0.number ?? 0, votes: true, lead: $0.lead, named: true)
        }, around: around)
    }
}

extension Store {
    /// Where the trip goes, or else the places in the vote
    func spots(_ trip: Trip) -> [CLLocationCoordinate2D] {
        (trip.place.map { [$0] } ?? visiblePlaces(trip)).compactMap { place in
            guard let lat = place.lat, let lon = place.lon else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
    }
}

/// The way from one booking to another
struct Drive: Equatable {
    let line: MKPolyline
    let leg: Leg

    static func == (a: Drive, b: Drive) -> Bool { a.line === b.line }
}

/// How far something is by car
struct Leg: Equatable {
    let meters: Double
    let seconds: Double

    /// "1.7 mi", or kilometers where the phone uses them
    var distance: String { Measurement(value: meters, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road)) }
    /// "1 hr, 45 min", to the nearest 5 minutes on a longer drive
    var time: String {
        let minutes = max(Int((seconds / 60).rounded()), 1), shown = minutes > 30 ? Int((Double(minutes) / 5).rounded()) * 5 : minutes
        return Duration.seconds(shown * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }
    var summary: String { "\(distance), \(time)" }
}

struct StreetMap: View {
    let plan: StreetPlan
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    var left: CGFloat = 0
    var right: CGFloat = 0
    var tap: (String) -> Void = { _ in }
    @State private var camera = MapCameraPosition.automatic
    /// True once the page has its sizes. From then on the map glides to where it looks next.
    @State private var settled = false
    /// What was in view before a pin was tapped. Only kept while the card comes up for the pin, and nothing when the person had moved the map.
    @State private var before: (rect: MKMapRect?, until: Date)?

    var body: some View {
        GeometryReader { area in
            map.onAppear { camera = place(area.size) }
                .onChange(of: Seen(plan)) { old, _ in
                    before = (camera.positionedByUser ? nil : wanted(old.plan), .now + 0.3)
                    withAnimation(.easeInOut(duration: 0.5)) { camera = place(area.size) }
                }
                // The page, its card and the buttons at the side get their sizes a moment after the map appears. A map the person has moved stays where it is.
                .onChange(of: [area.size.width, area.size.height, bottom, left, right]) { old, _ in
                    guard !camera.positionedByUser else { return }
                    guard settled else { camera = place(area.size); return }
                    // The same view first, in the new room, or the map would fit the old one into it with a jump. It glides a moment
                    // later, because nothing about the map is animated while it hears of the card's new height (see below).
                    let pinned = before.map { $0.until > .now } ?? false
                    if let was = pinned ? before?.rect : wanted(plan) { camera = place(area.size, over: old[2], showing: was) }
                    Task { withAnimation(.easeInOut(duration: 0.4)) { camera = place(area.size) } }
                }
                .task { try? await Task.sleep(for: .seconds(1)); settled = true }
        }
    }

    private var map: some View {
        Map(position: $camera, interactionModes: [.pan, .zoom]) {
            if let drive = plan.drive {
                MapPolyline(drive.line).stroke(Color.go, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            ForEach(plan.pins) { pin in
                Annotation(pin.name, coordinate: pin.spot, anchor: .bottom) {
                    Button { tap(pin.id) } label: { StreetPinPicture(pin: pin, big: pin.id == plan.focus) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(pin.hearts > 0 ? "\(pin.name), \(pin.votes ? plural(pin.hearts, "vote") : "\(pin.hearts) in")" : pin.name)
                        .accessibilityAddTraits(pin.id == plan.focus ? .isSelected : [])
                }
                .annotationTitles(pin.named || pin.id == plan.focus ? .visible : .hidden)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .including([.airport, .beach, .nationalPark, .park])))
        .mapControlVisibility(.hidden)
        // Only the card is kept clear this way: Apple's name and "Legal" then stay in view above it. The map takes no taps where
        // it's padded, so the room under the page's title is left by where the map looks instead (see place).
        .safeAreaPadding(.bottom, bottom + 8)
        // A card at the left of a wide screen would cover them too
        .safeAreaPadding(.leading, left)
        // The card slides to its new height. The map hears of it at once, or it would show a gap while it follows.
        .animation(nil, value: bottom)
    }

    /// What moves the map: other spots or another tapped pin, but not a new heart
    private struct Seen: Equatable {
        let plan: StreetPlan
        init(_ plan: StreetPlan) { self.plan = plan }
        private var spots: [Double] { plan.pins.flatMap { [$0.lat, $0.lon] } + [plan.lat, plan.lon].compactMap(\.self) }
        static func == (a: Seen, b: Seen) -> Bool { a.spots == b.spots && a.plan.focus == b.plan.focus }
    }

    /// What has to be in view: the tapped pin and the streets around it, or every pin, or the place itself
    private func wanted(_ plan: StreetPlan) -> MKMapRect? {
        func around(_ spot: CLLocationCoordinate2D, meters: Double) -> MKMapRect {
            let side = meters * MKMapPointsPerMeterAtLatitude(spot.latitude), middle = MKMapPoint(spot)
            return MKMapRect(x: middle.x - side / 2, y: middle.y - side / 2, width: side, height: side)
        }
        if let pin = plan.pins.first(where: { $0.id == plan.focus }) { return around(pin.spot, meters: 2600) }
        if plan.pins.isEmpty {
            guard let lat = plan.lat, let lon = plan.lon else { return nil }
            return around(CLLocationCoordinate2D(latitude: lat, longitude: lon), meters: 24000)
        }
        let all = plan.pins.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: MKMapPoint($1.spot), size: MKMapSize(width: 0, height: 0))) }
        // One pin, or pins next to each other, still show the streets around them
        let least = plan.around * MKMapPointsPerMeterAtLatitude(plan.pins[0].lat)
        return all.insetBy(dx: -max((least - all.width) / 2, 0), dy: -max((least - all.height) / 2, 0))
    }

    /// Where the map looks, so that what's wanted lies in the window between the page's title and the card, with room
    /// for a whole pin above its spot. The map itself is as large as the screen.
    /// - Parameters:
    ///   - over: how tall the card is that the window lies above, when that's not the one there is now
    ///   - showing: what to have in view, when that's not what the plan asks for
    private func place(_ size: CGSize, over card: CGFloat? = nil, showing: MKMapRect? = nil) -> MapCameraPosition {
        guard let wanted = showing ?? wanted(plan) else { return .automatic }
        let tall = size.height - bottom - 8
        let window = CGRect(x: left + 44, y: top + 70, width: size.width - left - right - 88, height: size.height - (card ?? bottom) - 8 - top - 70 - 30)
        guard window.width > 40, window.height > 40 else { return .rect(wanted) }
        // Map points for each point of the screen
        let scale = max(wanted.width / window.width, wanted.height / window.height)
        // The map is padded at the left and the bottom, and puts this area in the room that leaves
        return .rect(MKMapRect(x: wanted.midX - (window.midX - left) * scale, y: wanted.midY - window.midY * scale, width: (size.width - left) * scale, height: tall * scale))
    }
}

/// The area of a trip behind the top of a page. Nothing on it can be tapped.
struct MapStrip: View {
    let spots: [CLLocationCoordinate2D]
    /// How much of its bottom lies under the page
    let covered: CGFloat

    var body: some View {
        Map(position: .constant(area), interactionModes: [])
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
            .mapControlVisibility(.hidden)
            // Keeps Apple's name in view, above the page
            .safeAreaPadding(.bottom, max(covered, 0) + 8)
    }

    /// The middle of all the spots, close enough to know the area by its coast and lakes
    private var area: MapCameraPosition {
        guard !spots.isEmpty else { return .automatic }
        let all = spots.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: MKMapPoint($1), size: MKMapSize(width: 0, height: 0))) }
        let side = 300_000 * MKMapPointsPerMeterAtLatitude(spots[0].latitude)
        // As wide as the spots lie apart, and flat: a strip has no room to show them all from north to south
        let wide = max(all.width, all.height) + side
        return .rect(MKMapRect(x: all.midX - wide / 2, y: all.midY - wide / 40, width: wide, height: wide / 20))
    }
}

/// What a pin on the street map looks like
private struct StreetPinPicture: View {
    let pin: StreetPin
    let big: Bool
    private static let onPin = Color(0xFFFFFF, 0x1C1C1E)

    var body: some View {
        let color = pin.lead ? Color.trail : Color.pin, size: CGFloat = big ? 66 : 48
        VStack(spacing: -3) {
            if let cover = pin.cover {
                Picture(cover: cover).frame(width: size, height: size).clipShape(.circle)
                    .overlay { Circle().strokeBorder(color, lineWidth: big ? 4 : 3.5) }
                    .overlay(alignment: .topTrailing) {
                        if pin.hearts > 0 {
                            HStack(spacing: 2) {
                                Image(systemName: "heart.fill").font(.system(size: 11)).foregroundStyle(Color.trail)
                                Text("\(pin.hearts)").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.ink)
                            }
                            .padding(.horizontal, 6).frame(height: 24).background(Color.card, in: .capsule).offset(x: 10, y: -6)
                        }
                    }
            } else {
                HStack(spacing: 6) { ForEach(pin.icons, id: \.self) { Image(systemName: $0) } }
                    .font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(Self.onPin)
                    .padding(.horizontal, pin.icons.count > 1 ? 12 : 0).frame(minWidth: size, minHeight: size).background(color, in: .capsule)
            }
            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: 22, y: 0))
                path.addLine(to: CGPoint(x: 11, y: 14))
            }
            .fill(color).frame(width: 22, height: 14).zIndex(-1)
        }
        .compositingGroup().shadow(color: .black.opacity(0.25), radius: 4, y: 2)
        .contentShape(.rect)
    }
}

/// Whether the phone has a connection right now
@MainActor @Observable final class Connection {
    static let shared = Connection()

    private(set) var isOnline = true
    @ObservationIgnored private let monitor = NWPathMonitor()

    private init() {
        #if DEBUG
        // "-offline YES" shows the pages as they are without a connection
        if UserDefaults.standard.bool(forKey: "offline") { isOnline = false; return }
        #endif
        monitor.pathUpdateHandler = { path in
            let online = path.status == .satisfied
            Task { @MainActor in Connection.shared.isOnline = online }
        }
        monitor.start(queue: .global(qos: .utility))
    }
}

// MARK: Finding places

/// Asks Apple Maps where things are. Nothing it answers is stored: it's asked again the next time the app runs.
@MainActor @Observable final class PlaceFinder {
    static let shared = PlaceFinder()

    private(set) var items: [String: MKMapItem] = [:]
    private(set) var legs: [String: Leg] = [:]
    private(set) var drives: [String: Drive] = [:]
    /// Asked, whatever the answer was. A question that failed for want of a connection can be asked again.
    @ObservationIgnored private var asked: Set<String> = []

    /// Finds the first result that will do
    func find(_ key: String, _ words: String, near: CLLocation?, fits: (MKMapItem) -> Bool = { _ in true }) async {
        guard !words.isEmpty, asked.insert(key).inserted else { return }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = words
        if let near { request.region = MKCoordinateRegion(center: near.coordinate, latitudinalMeters: 80000, longitudinalMeters: 80000) }
        do {
            if let item = try await MKLocalSearch(request: request).start().mapItems.first(where: fits) { items[key] = item }
        } catch {
            if (error as? MKError)?.code != .placemarkNotFound { asked.remove(key) }
        }
    }

    /// How far it is by car
    func measure(_ key: String, from: MKMapItem, to: MKMapItem) async {
        guard asked.insert("leg:" + key).inserted else { return }
        do {
            let answer = try await directions(from, to).calculateETA()
            legs[key] = Leg(meters: answer.distance, seconds: answer.expectedTravelTime)
        } catch {
            if (error as? MKError)?.code != .directionsNotFound { asked.remove("leg:" + key) }
        }
    }

    func drive(_ key: String, from: MKMapItem, to: MKMapItem) async {
        guard asked.insert(key).inserted else { return }
        do {
            if let route = try await directions(from, to).calculate().routes.first { drives[key] = Drive(line: route.polyline, leg: Leg(meters: route.distance, seconds: route.expectedTravelTime)) }
        } catch {
            if (error as? MKError)?.code != .directionsNotFound { asked.remove(key) }
        }
    }

    func spot(_ key: String) -> CLLocationCoordinate2D? { items[key]?.location.coordinate }
    func spot(of booking: Booking) -> CLLocationCoordinate2D? { booking.spotKey.flatMap { spot($0) } }

    #if DEBUG
    /// The sample trips have their places with them, so their pictures don't wait for Apple Maps
    func useSamples() {
        guard items["sample"] == nil else { return }
        func item(_ name: String, _ lat: Double, _ lon: Double) -> MKMapItem {
            let item = MKMapItem(location: CLLocation(latitude: lat, longitude: lon), address: nil)
            item.name = name
            return item
        }
        items = [
            "sample": item("", 0, 0),
            "idea:a1": item("Mirror Lake", 44.2869, -73.9799), "idea:a2": item("Cascade Mountain", 44.2187, -73.8604), "idea:a4": item("High Falls Gorge", 44.3483, -73.8775),
            "at:saranac ave, lake placid, ny": item("Saranac Ave", 44.2876, -73.9925),
            "at:s virginia dare trail, nags head, nc": item("S Virginia Dare Trail", 35.9571, -75.6241),
            "at:live! casino & hotel maryland, 7002 arundel mills cir, hanover, md": item("Live! Casino & Hotel Maryland", 39.1567, -76.7264),
            "at:norfolk international airport": item("Norfolk International Airport", 36.8946, -76.2012),
        ]
        legs = ["idea:a1": Leg(meters: 1300, seconds: 240), "idea:a2": Leg(meters: 21000, seconds: 1500), "idea:a4": Leg(meters: 14200, seconds: 1020)]
        asked.formUnion(items.keys)
        asked.formUnion(legs.keys.map { "leg:" + $0 })
        var way = [(36.8946, -76.2012), (36.84, -76.19), (36.77, -76.23), (36.72, -76.24), (36.55, -76.18), (36.33, -75.95), (36.17, -75.87), (36.07, -75.74), (36.02, -75.67), (35.9571, -75.6241)]
            .map { CLLocationCoordinate2D(latitude: $0.0, longitude: $0.1) }
        let key = "way:at:norfolk international airport>at:s virginia dare trail, nags head, nc"
        drives[key] = Drive(line: MKPolyline(coordinates: &way, count: way.count), leg: Leg(meters: 145_000, seconds: 6300))
        asked.insert(key)
    }
    #endif

    private func directions(_ from: MKMapItem, _ to: MKMapItem) -> MKDirections {
        let request = MKDirections.Request()
        (request.source, request.destination, request.transportType) = (from, to, .automobile)
        return MKDirections(request: request)
    }
}

extension MKMapItem {
    /// Opens Maps with the way there
    func showWay() { openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault]) }
}

extension Booking {
    /// Names its address when Apple Maps is asked where it is. Bookings at the same address share it.
    var spotKey: String? {
        let clean = (address ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return clean.isEmpty ? nil : "at:" + clean
    }
}

extension Place {
    /// Names its address when Apple Maps is asked where it is, as a booking's does
    var spotKey: String? {
        let clean = (address ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return clean.isEmpty ? nil : "at:" + clean
    }

    var center: CLLocation? { lat.flatMap { lat in lon.map { CLLocation(latitude: lat, longitude: $0) } } }
}

/// Turns an idea such as "Walk around Mirror Lake" into something Maps can find, and checks that the answer is that place
enum IdeaSpot {
    private static let doing: Set<String> = [
        "a", "an", "and", "around", "along", "at", "bike", "boat", "browse", "by", "climb", "day", "drive", "eat", "enjoy", "explore", "for", "from", "go", "hike", "in", "kayak",
        "of", "on", "paddle", "relax", "ride", "see", "ski", "stroll", "swim", "take", "the", "through", "to", "tour", "trip", "try", "up", "visit", "walk", "watch", "with",
    ]
    /// Words that many places share, so they prove nothing
    private static let common: Set<String> = [
        "beach", "cafe", "center", "falls", "garden", "gardens", "high", "historic", "island", "lake", "market", "mountain", "mt", "mount", "museum", "old", "park", "peak", "restaurant",
        "river", "state", "town", "trail", "view", "village",
    ]

    private static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" && $0 != "’" }.map { $0.replacingOccurrences(of: "’", with: "'") }
    }

    /// The idea without what you do there: "Mirror Lake"
    static func place(in idea: String) -> String {
        idea.split(separator: " ").drop { doing.contains($0.lowercased()) }.joined(separator: " ")
    }

    /// True when both share a word that says which place it is: not what you do there, a word many places have, or the town
    static func matches(_ idea: String, _ found: String, town: String) -> Bool {
        let own = Set(words(idea)).subtracting(doing).subtracting(common).subtracting(words(town))
        return !own.isDisjoint(with: words(found))
    }
}

// MARK: Addresses

/// Apple Maps always answers with something, also when it doesn't know the address. This says whether the answer is that place.
enum AddressMatch {
    private static let empty: Set<String> = ["united", "states", "usa", "us", "india", "the", "and", "of"]

    private static func words(_ text: String) -> Set<String> {
        Set(text.lowercased().folding(options: .diacriticInsensitive, locale: nil).split { !$0.isLetter && !$0.isNumber }.map(String.init)).subtracting(empty)
    }

    /// Two words or numbers in common. A phone in another language still has the same house number and postcode.
    static func fits(_ address: String, _ found: String) -> Bool {
        let asked = words(address), shared = asked.intersection(words(found))
        return !shared.isEmpty && shared.count >= min(2, asked.count)
    }
}

extension PlaceFinder {
    /// Finds a venue or an address in the vote
    func find(venue key: String, _ address: String) async {
        await find(key, address, near: nil) { item in
            AddressMatch.fits(address, [item.name, item.address?.fullAddress].compactMap(\.self).joined(separator: " "))
        }
    }
}

/// Suggests addresses and places while someone types
@MainActor @Observable final class AddressSearch: NSObject, MKLocalSearchCompleterDelegate {
    struct Suggestion: Identifiable, Hashable {
        let title: String
        let subtitle: String
        var id: String { full }
        var full: String { subtitle.isEmpty ? title : "\(title), \(subtitle)" }
        /// A town or a region has only its country under it. A venue has its address, and a street its town.
        var isTown: Bool { !subtitle.contains(",") && !subtitle.contains(where: \.isNumber) }
    }

    private(set) var found: [Suggestion] = []
    /// How many to keep
    @ObservationIgnored private let most: Int
    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    init(most: Int = 4) {
        self.most = most
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func look(_ text: String, near place: Place?) {
        guard text.trimmingCharacters(in: .whitespaces).count > 2 else { return clear() }
        if let lat = place?.lat, let lon = place?.lon {
            completer.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: lat, longitude: lon), latitudinalMeters: 200_000, longitudinalMeters: 200_000)
        }
        completer.queryFragment = text
    }

    func clear() {
        completer.cancel()
        found = []
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        var seen: Set<String> = []
        found = completer.results.map { Suggestion(title: $0.title, subtitle: $0.subtitle) }.filter { seen.insert($0.id).inserted }.prefix(most).map(\.self)
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) { found = [] }
}
