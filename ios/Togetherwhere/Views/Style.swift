import SwiftUI

enum Cover: String, CaseIterable, Identifiable {
    case beach, city, mountains, island, snow, camping, roadTrip = "road_trip", lake, desert, countryside

    var id: String { rawValue }
    var label: String { self == .roadTrip ? "Road trip" : rawValue.capitalized }
    var image: String { "cover_\(rawValue)" }
    static func of(_ key: String?) -> Cover { key.flatMap(Cover.init) ?? .countryside }
}

/// A picture that fills whatever space it's given without changing the layout.
struct Picture: View {
    let cover: Cover

    var body: some View {
        Color.clear
            .overlay { Image(cover.image).resizable().scaledToFill() }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// A small square picture with round corners
struct Thumb: View {
    let cover: Cover
    let size: CGFloat

    var body: some View { Picture(cover: cover).frame(width: size, height: size).clipShape(.rect(cornerRadius: size * 0.27)) }
}

// MARK: People

/// How one person looks on one trip: their name, their letters and their color.
struct Friend: Identifiable, Hashable {
    let id: String
    let name: String
    let letters: String
    let color: Color
    let isMe: Bool

    static let former = Friend(id: "", name: "Former member", letters: "?", color: Color(0xD8E0EA), isMe: false)
}

struct Friends {
    private let byId: [String: Friend]
    /// The people on the trip now
    let here: [Friend]

    init(_ trip: Trip, me userId: String?) {
        let all = trip.everyone.sorted { ($0.joinedAt, $0.id) < ($1.joinedAt, $1.id) }
        let names = all.map { $0.userId != nil && $0.userId == userId ? "You" : $0.name }
        let letters = initials(names)
        var next = 0
        var found: [String: Friend] = [:]
        for (i, member) in all.enumerated() {
            let isMe = member.userId != nil && member.userId == userId
            let color = isMe ? Color.sunny : Color.friends[next % Color.friends.count]
            if !isMe { next += 1 }
            found[member.id] = Friend(id: member.id, name: names[i], letters: letters[i], color: color, isMe: isMe)
        }
        byId = found
        here = trip.people.compactMap { found[$0.id] }
    }

    subscript(id: String?) -> Friend { byId[id ?? ""] ?? .former }
}

struct Avatar: View {
    let friend: Friend
    let size: CGFloat
    var ring: Color?
    /// Not chosen: a pale circle with letters you can still read
    var faded = false

    var body: some View {
        Circle()
            .fill(friend.color.opacity(faded ? 0.3 : 1))
            .overlay {
                Text(friend.letters)
                    .font(.system(size: size * (friend.letters.count > 2 ? 0.3 : 0.38), weight: .bold))
                    .foregroundStyle(faded ? Color.ink : .onFriend)
            }
            .frame(width: size, height: size)
            .overlay { if let ring { Circle().strokeBorder(ring, lineWidth: 2) } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(friend.name)
    }
}

struct Avatars: View {
    let friends: [Friend]
    let size: CGFloat
    var most = 6
    var ring = Color.card

    var body: some View {
        HStack(spacing: -size / 9) {
            ForEach(friends.prefix(most)) { Avatar(friend: $0, size: size, ring: ring) }
            if friends.count > most {
                Avatar(friend: Friend(id: "more", name: "\(friends.count - most) more", letters: "+\(friends.count - most)", color: Color(0xD8E0EA), isMe: false), size: size, ring: ring)
            }
        }
    }
}

/// One segment per person, in their color when they're free.
struct Strap: View {
    let friends: [Friend]
    let on: (Friend) -> Bool
    var off = Color.notYet
    var gap: CGFloat = 2

    var body: some View {
        HStack(spacing: gap) {
            ForEach(friends) { RoundedRectangle(cornerRadius: 3).fill(on($0) ? $0.color : off) }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Buttons

enum ButtonLook {
    case go, tint, hot

    var fill: Color { switch self { case .go: .go; case .tint: .tint; case .hot: .hot } }
    var words: Color { switch self { case .go: .onGo; case .tint: .onTint; case .hot: .onHot } }
}

private struct PillStyle: ButtonStyle {
    let look: ButtonLook
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(look.words)
            .background(look.fill, in: .capsule)
            .contentShape(.capsule)
            .opacity(!isEnabled ? 0.6 : configuration.isPressed ? 0.75 : 1)
    }
}

extension View {
    func pill(_ look: ButtonLook) -> some View { buttonStyle(PillStyle(look: look)) }

    /// A raised card on the map
    func card(_ radius: CGFloat = 24) -> some View {
        // The shadow belongs to the card alone, or everything on it would cast one too
        background { RoundedRectangle(cornerRadius: radius).fill(Color.card).shadow(color: .black.opacity(0.12), radius: 12, y: 6) }
    }

    /// A flat, tinted card on a sheet
    func panel(_ radius: CGFloat = 24) -> some View { background(Color.panel, in: .rect(cornerRadius: radius)) }

    func heading() -> some View { font(.system(.largeTitle, weight: .bold)).tracking(-0.6).accessibilityAddTraits(.isHeader) }
}

/// The words inside a big button, for links that look like one
struct BigLabel: View {
    let title: String
    var icon: String?

    var body: some View {
        HStack(spacing: 9) {
            if let icon { Image(systemName: icon) }
            Text(title)
        }
        .font(.headline).frame(maxWidth: .infinity, minHeight: 54)
    }
}

/// The main button on a screen.
struct BigButton: View {
    let title: String
    var icon: String?
    var look = ButtonLook.go
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                BigLabel(title: title, icon: icon).opacity(busy ? 0 : 1)
                if busy { ProgressView().tint(look.words) }
            }
        }
        .pill(look)
        .disabled(busy)
    }
}

struct SmallButton: View {
    let title: String
    var look = ButtonLook.go
    let action: () -> Void

    var body: some View {
        Button(action: action) { Text(title).font(.callout.weight(.semibold)).lineLimit(1).padding(.horizontal, 18).frame(minHeight: 46) }
            .pill(look).fixedSize()
    }
}

struct Field: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.body.weight(.medium)).foregroundStyle(Color.ink)
            .padding(.horizontal, 18).frame(minHeight: 54).background(Color.field, in: .rect(cornerRadius: 18))
    }
}

// MARK: Pages

private let sheetShape = UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34)

/// A sheet over a strip of map, or over a picture. Most screens are one of these.
struct PanelPage<Content: View>: View {
    var cover: Cover?
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }
                .foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 28)
                .background(Color.sheet, in: sheetShape)
                .padding(.top, cover == nil ? 10 : 168)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(alignment: .top) {
            VStack(spacing: 0) {
                if let cover {
                    Picture(cover: cover).frame(height: 330).animation(.easeInOut(duration: 0.3), value: cover)
                } else {
                    Color.clear.overlay(alignment: .top) { Image("map_strip").resizable().scaledToFill() }.clipped().frame(height: 300).accessibilityHidden(true)
                }
                Color.sheet
            }
            .ignoresSafeArea()
        }
    }
}

/// A map you can move, with a sheet at the bottom that is as tall as it needs to be.
struct MapPage<Content: View>: View {
    var pins: [MapPin]
    var top: CGFloat = 120
    var zoom = 4.6
    var tap: (String) -> Void = { _ in }
    @ViewBuilder let content: Content
    @State private var needed: CGFloat = 320
    @State private var covered: CGFloat = 0

    var body: some View {
        GeometryReader { area in
            ZStack(alignment: .bottom) {
                WorldMap(pins: pins, top: top, bottom: covered, zoom: zoom, tap: tap).ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) { content }
                        .foregroundStyle(Color.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 16)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { needed = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(needed, area.size.height * 0.62))
                .background { sheetShape.fill(Color.sheet).shadow(color: .black.opacity(0.16), radius: 14, y: -6).ignoresSafeArea(edges: .bottom) }
                .onGeometryChange(for: CGFloat.self) { $0.size.height + $0.safeAreaInsets.bottom } action: { covered = $0 }
            }
        }
    }
}

/// A row in a tinted card, such as on Your account
struct PanelRow: View {
    let title: String
    var color = Color.ink
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.body.weight(.medium)).foregroundStyle(color).frame(maxWidth: .infinity, minHeight: 54, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
