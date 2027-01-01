import MapKit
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

/// How one person looks on one trip: their name, their letters or the picture they picked, and their color.
struct Friend: Identifiable, Hashable {
    let id: String
    let name: String
    let letters: String
    let color: Color
    let isMe: Bool
    /// The picture they picked, shown in place of their letters
    var picture: String?

    static let former = Friend(id: "", name: "Former member", letters: "?", color: Color(0xD8E0EA), isMe: false)
}

extension Store {
    /// You, outside any trip: on the Trips page and on Your account
    var me: Friend { me(name: name, look: look) }

    func me(name: String, look: Look) -> Friend {
        Friend(id: "me", name: name, letters: initials([name]).first ?? "", color: look.hex.map { Color($0) } ?? .sunny, isMe: true, picture: look.emoji)
    }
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
            // A color someone picked goes first. Without one, you are yellow and friends take turns.
            let color = member.look?.hex.map { Color($0) } ?? (isMe ? Color.sunny : Color.friends[next % Color.friends.count])
            if !isMe { next += 1 }
            found[member.id] = Friend(id: member.id, name: names[i], letters: letters[i], color: color, isMe: isMe, picture: member.look?.emoji)
        }
        byId = found
        here = trip.people.compactMap { found[$0.id] }
    }

    subscript(id: String?) -> Friend { byId[id ?? ""] ?? .former }

    /// The first name where there's little room, unless two people share it
    func shortName(_ id: String?) -> String {
        let name = self[id].name
        func first(_ name: String) -> Substring { name.split(separator: " ").first ?? "" }
        guard let id, byId[id] != nil, !first(name).isEmpty else { return name }
        return byId.values.contains { $0.id != id && first($0.name) == first(name) } ? name : String(first(name))
    }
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
                if let picture = friend.picture {
                    Text(picture).font(.system(size: size * 0.54)).opacity(faded ? 0.45 : 1)
                } else {
                    Text(friend.letters)
                        .font(.system(size: size * (friend.letters.count > 2 ? 0.3 : 0.38), weight: .bold))
                        .foregroundStyle(faded ? Color.ink : .onFriend)
                }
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
            .foregroundStyle(isEnabled ? look.words : .muted)
            .background(isEnabled ? look.fill : .notYet, in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.75 : 1)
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
        // While it's busy it keeps its color, so it isn't disabled, but taps do nothing
        Button { if !busy { action() } } label: {
            ZStack {
                BigLabel(title: title, icon: icon).opacity(busy ? 0 : 1)
                if busy { ProgressView().tint(look.words) }
            }
        }
        .pill(look)
        .accessibilityValue(busy ? "Working" : "")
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

extension Text {
    /// The example in an empty field
    static func hint(_ words: String) -> Text { Text(words).foregroundStyle(Color.hint) }
}

struct Field: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.body.weight(.medium)).foregroundStyle(Color.ink)
            .padding(.horizontal, 18).frame(minHeight: 54).background(Color.field, in: .rect(cornerRadius: 18))
    }
}

/// Under a box, when what was typed in it has a word we don't allow
struct WordNote: View {
    var body: some View { Text("That has a word we don't allow. Try different words.").foregroundStyle(Color.danger) }
}

/// Takes the note away as soon as the text changes, and when the page closes
private struct ClearsWordNote: ViewModifier {
    @Environment(Store.self) private var store
    let typed: String

    func body(content: Content) -> some View {
        content.onChange(of: typed) { store.wordRefused = false }.onDisappear { store.wordRefused = false }
    }
}

extension View {
    func clearsWordNote(_ typed: String) -> some View { modifier(ClearsWordNote(typed: typed)) }
}

// MARK: Pages

private let sheetShape = UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34)

extension EnvironmentValues {
    /// True on a page that came up from the bottom, over another one
    @Entry var isSheet = false
    /// Set on the trip at the left of a wide screen: the page that is open beside it
    @Entry var pageBeside: Route?
    /// The half of a map page that this is, on an iPad. Nil where the page has the whole window, or is in one half itself.
    @Entry var pane: Pane?
    /// How wide the panel on an iPad is with the room around it
    @Entry var panelWhole = SidePanel.whole
    /// On an iPad, the first page open beside the panel: it closes with a cross and not with a back arrow
    @Entry var isBeside = false
    /// A page on an iPad with room for two columns
    @Entry var isRoomy = false
}

/// An iPad keeps the panel in place at the left while the map, or the page that is open, changes beside it. So the two are separate there.
enum Pane { case panel, map }

/// The first page beside the panel on an iPad. Closing it shows the map again.
struct Beside: ViewModifier {
    let on: Bool
    let close: () -> Void

    func body(content: Content) -> some View {
        if Device.isPad {
            content.environment(\.isBeside, on).navigationBarBackButtonHidden(on)
                .toolbar { if on { ToolbarItem(placement: .topBarLeading) { Button("Close and show the map", systemImage: "xmark", action: close) } } }
        } else {
            content
        }
    }
}

/// The buttons at the top of the panel on an iPad. They make room for the window's own buttons.
struct PanelBar<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 10) { content }
            .font(.system(size: 19, weight: .medium)).foregroundStyle(Color.ink).labelStyle(PanelIcon()).buttonStyle(.plain)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .containerCornerOffset(.leading, sizeToFit: true)
    }
}

/// A symbol with room around it to tap
private struct PanelIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { Label(configuration).labelStyle(.iconOnly).frame(width: 46, height: 46).contentShape(.rect) }
}

extension GeometryProxy {
    /// Room for the trip and a page next to each other, such as on an open iPhone Duo. The keyboard doesn't change it.
    var isWide: Bool {
        let tall = size.height + safeAreaInsets.top + safeAreaInsets.bottom
        return Device.isWide(size.width, tall)
    }
}

/// The trip at the left of a wide screen
enum SidePanel {
    static let width: CGFloat = 384
    static let edge: CGFloat = 12
    static let whole = width + 2 * edge
}

/// Keeps lines from getting too long on a wide page
private struct Readable: ViewModifier {
    @State private var margin: CGFloat?

    func body(content: Content) -> some View {
        content.contentMargins(.horizontal, margin, for: .scrollContent)
            .onGeometryChange(for: CGFloat?.self) { $0.fullWidth > 660 ? $0.listMargin : nil } action: { margin = $0 }
    }
}

/// Lines up what's under a list with the boxes in it
private struct UnderList: ViewModifier {
    @State private var sides = EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)

    func body(content: Content) -> some View {
        content.padding(sides).frame(maxWidth: .infinity)
            .onGeometryChange(for: EdgeInsets.self) { area in
                EdgeInsets(top: 0, leading: max(area.listMargin - area.safeAreaInsets.leading, 0), bottom: 0, trailing: max(area.listMargin - area.safeAreaInsets.trailing, 0))
            } action: { sides = $0 }
    }
}

private extension GeometryProxy {
    /// With the strip where iPhone Duo keeps its buttons, because a list measures its margins from the edge of the screen
    nonisolated var fullWidth: CGFloat { size.width + safeAreaInsets.leading + safeAreaInsets.trailing }
    nonisolated var listMargin: CGFloat { fullWidth > 660 ? (fullWidth - 620) / 2 : 20 }
}

/// Tall enough on an iPad for a form that is longer than the usual sheet
struct TallForm: PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { ProposedViewSize(width: 540, height: 780) }
}

extension View {
    func underList() -> some View { modifier(UnderList()) }

    /// A short task that comes up from the bottom and can be swiped away
    func asSheet() -> some View { environment(\.isSheet, true).presentationDragIndicator(Device.isPad ? .hidden : .visible) }

    /// Names a page for the back button and VoiceOver when the page shows its own heading
    func pageName(_ name: String) -> some View { navigationTitle(name).navigationBarTitleDisplayMode(.inline).toolbar(removing: .title) }
}

/// A sheet over a strip of map, or over a picture. In a real sheet it's plain, since that already lies over the map.
struct PanelPage<Content: View>: View {
    @Environment(\.isSheet) private var isSheet
    var cover: Cover?
    /// Where the trip may go, or goes: the strip is Apple's map of the area. Empty before anyone has suggested a place.
    var spots: [CLLocationCoordinate2D]?
    /// How wide the content gets
    var most: CGFloat = 620
    @ViewBuilder let content: Content
    /// Where iPhone Duo keeps the buttons, at the side. The sheet goes on behind them.
    /// Starts with a usual top, or the sheet would jump on most iPhones once it's known.
    @State private var sides = EdgeInsets(top: 60, leading: 0, bottom: 0, trailing: 0)
    /// From the top of the page to the sheet, so that Apple's name on the map has room: below the buttons, or below the edge
    /// of the screen on iPhone Duo, which has them at the side
    private var mapRoom: CGFloat { max(32, 84 - sides.top) }

    var body: some View {
        let plain = isSheet && cover == nil
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }
                .foregroundStyle(Color.ink)
                .frame(maxWidth: most, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20).padding(.top, plain ? 8 : 26).padding(.bottom, 28)
                // Goes on below the last thing on it, or a short page would end above the bottom of the screen
                .background { sheetShape.fill(Color.sheet).padding(.leading, -sides.leading).padding(.trailing, -sides.trailing).padding(.bottom, -1000) }
                .padding(.top, plain ? 0 : cover != nil ? 168 : spots == nil ? 10 : mapRoom)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollClipDisabled(sides.leading + sides.trailing > 0)
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { sides = $0 }
        .background(alignment: .top) {
            VStack(spacing: 0) {
                if let cover {
                    Picture(cover: cover).frame(height: 330).animation(.easeInOut(duration: 0.3), value: cover)
                } else if !plain, let spots, Connection.shared.isOnline {
                    // Apple leaves its name off a map this low, so on iPhone Duo the map starts above the screen
                    let seen = sides.top + mapRoom, above = max(150 - seen, 0)
                    MapStrip(spots: spots, covered: 300 - seen).frame(height: 300 + above).padding(.top, -above).accessibilityHidden(true)
                } else if !plain {
                    Color.clear.overlay(alignment: .top) { Image("map_strip").resizable().scaledToFill() }.clipped().frame(height: 300).accessibilityHidden(true)
                }
                Color.sheet
            }
            .ignoresSafeArea()
        }
    }
}

/// How far the card on a map is pulled up
enum CardHeight: Int { case low, half, full }

extension AnyTransition {
    /// For words that take each other's place on a card: the old ones go at once, so the two are never drawn over each other
    static var takesOver: AnyTransition { .asymmetric(insertion: .opacity, removal: .identity) }
}

/// How far the card is pulled right now. It has its own object so that only the card's place is worked out
/// again as the finger moves, and not everything on the card and the map.
@MainActor @Observable private final class CardPull {
    var by: CGFloat = 0
    /// What the card shows while it's pulled
    var shows: CardHeight?
    /// The heights when the pull began. They stay the same until it ends.
    @ObservationIgnored var stops: [CardHeight: CGFloat]?
    @ObservationIgnored var start: CGFloat = 0
    /// How far the list on a full card is pulled down past its top
    var over: CGFloat = 0
    /// True while that list is scrolled away from its top
    @ObservationIgnored var scrolled = false
    /// How far the finger had moved when the list was last away from its top
    @ObservationIgnored var from: CGFloat = 0

    /// Past the lowest and the highest place the card follows less and less
    func tall(_ stops: [CardHeight: CGFloat], _ height: CardHeight) -> CGFloat {
        let stops = self.stops ?? stops
        let low = stops[.low, default: 0], full = stops[.full, default: 0], tall = stops[height, default: 0] - by
        func give(_ past: CGFloat) -> CGFloat { 36 * (1 - 1 / (past * 0.55 / 36 + 1)) }
        return tall < low ? low - give(low - tall) : tall > full ? full + give(tall - full) : tall
    }
}

/// The card always has its full size and slides down behind the bottom of the screen, so nothing on it is laid out again as it moves.
private struct CardPlace: ViewModifier {
    let pull: CardPull
    let stops: [CardHeight: CGFloat]
    let height: CardHeight
    let size: CGFloat

    func body(content: Content) -> some View { content.offset(y: size - pull.tall(stops, height)) }
}

/// Keeps the lines on the card from getting too long on a large iPad. No iPhone is this wide.
private struct CardWidth: ViewModifier {
    func body(content: Content) -> some View { content.frame(maxWidth: 900).frame(maxWidth: .infinity) }
}

/// The list stays where it is on the card while it's pulled down past its top: the card comes down instead
private struct CardSteady: ViewModifier {
    let pull: CardPull

    func body(content: Content) -> some View { content.offset(y: -pull.over) }
}

/// Where a list is, counted from its top: above zero when it's scrolled, below when it's pulled down past its top
private func fromTop(_ page: ScrollGeometry) -> CGFloat { page.contentOffset.y + page.contentInsets.top }

/// What's under the name fades as the card comes down
private struct CardFade: ViewModifier {
    let pull: CardPull
    let stops: [CardHeight: CGFloat]
    let height: CardHeight

    func body(content: Content) -> some View {
        let low = stops[.low, default: 0]
        // Fully there when the card is half open, however short it is
        let way = max(min(60, stops[.half, default: 0] - low), 1)
        return content.opacity(min(max((pull.tall(stops, height) - low) / way, 0), 1))
    }
}

/// A map you can move, with a card at the bottom that you can pull down to its title or up over the whole screen.
/// On a wide screen the card stands at the left instead, with everything in it.
struct MapPage<Head: View, Content: View>: View {
    @Environment(\.isSheet) private var isSheet
    @Environment(\.pageBeside) private var pageBeside
    @Environment(\.pane) private var pane
    @Environment(\.panelWhole) private var panelWhole
    var pins: [MapPin]
    var top: CGFloat = 120
    var zoom = 4.6
    var tap: (String) -> Void = { _ in }
    /// Real streets in place of our own map
    var street: StreetPlan?
    /// True when the content is longer once the card is all the way up
    var unfolds = false
    /// How tall the card is when the page opens
    var opens = CardHeight.half
    /// Stays at the bottom of the screen, below the card at every height. On a wide screen it's the end of the card.
    var foot: AnyView?
    /// Stays in view at every height
    @ViewBuilder let head: (CardHeight) -> Head
    @ViewBuilder let content: (CardHeight) -> Content
    @State private var height = CardHeight.half
    @State private var opened = false
    @State private var headTall: CGFloat = 90
    /// The lowered card has other words, so it can be taller or shorter. Kept apart, or the heights would change under the finger.
    @State private var lowTall: CGFloat?
    @State private var folded: CGFloat = 260
    @State private var pull = CardPull()
    @GestureState private var isPulling = false
    @State private var scrolled = ScrollPosition(edge: .top)
    @State private var isScrolled = false

    var body: some View {
        if pane == .panel {
            side
        } else if pane == .map {
            GeometryReader { area in map(pins, top: 20, left: panelWhole, right: area.safeAreaInsets.trailing) }
        } else if pageBeside != nil {
            side.frame(maxHeight: .infinity, alignment: .top)
        } else {
            GeometryReader { area in
                if area.isWide, !isSheet, !Device.isPad {
                    ZStack(alignment: .topLeading) {
                        map(pins, top: 20, left: SidePanel.whole, right: area.safeAreaInsets.trailing)
                        side
                    }
                } else {
                    // The card and the map's name stand on top of the foot
                    GeometryReader { bottomCard($0) }
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            if let foot {
                                foot.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 8).frame(maxWidth: .infinity)
                                    .background { Color.sheet.overlay(alignment: .top) { footLine }.ignoresSafeArea(edges: .bottom) }
                            }
                        }
                }
            }
        }
    }

    @ViewBuilder private func map(_ pins: [MapPin], top: CGFloat, bottom: CGFloat = 0, left: CGFloat = 0, right: CGFloat) -> some View {
        if let street {
            StreetMap(plan: street, top: top, bottom: bottom, left: left, right: right, tap: tap).ignoresSafeArea()
        } else {
            WorldMap(pins: pins, top: top, bottom: bottom, left: left, right: right, zoom: zoom, tap: tap).ignoresSafeArea()
        }
    }

    /// Only as wide as the card: a color would otherwise go on over the map beside it, on a closed iPhone Duo
    private var footLine: some View { Divider().overlay(Color.line, ignoresSafeAreaEdges: []) }

    /// The card at the left of a wide screen
    private var side: some View {
        VStack(spacing: 0) {
            head(unfolds ? .full : .half).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, pane == .panel ? 14 : 22).padding(.bottom, 14)
            // As tall as what's in it, and it scrolls when that's more than the screen
            ViewThatFits(in: .vertical) {
                sideContent
                ScrollView { sideContent }
            }
            if let foot {
                foot.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 20).frame(maxWidth: .infinity)
                    .overlay(alignment: .top) { footLine }
            }
        }
        .foregroundStyle(Color.ink)
        .frame(width: panelWhole - 2 * SidePanel.edge)
        // On an iPad it stands as tall as the window, whatever is in it
        .frame(maxHeight: pane == .panel ? .infinity : nil, alignment: .top)
        .background(Color.sheet)
        .clipShape(.rect(cornerRadius: 34))
        .background { RoundedRectangle(cornerRadius: 34).fill(Color.sheet).shadow(color: .black.opacity(0.16), radius: 14, y: 4) }
        .padding([.horizontal, .bottom], SidePanel.edge).padding(.top, pane == .panel ? 4 : SidePanel.edge)
        // The list of trips has its title above the card
        .ignoresSafeArea(edges: unfolds && pane == nil ? .vertical : .bottom)
    }

    private var sideContent: some View {
        VStack(alignment: .leading, spacing: 18) { content(unfolds ? .full : .half) }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 20)
    }

    /// The card at the bottom, at the height the person pulled it to
    private func bottomCard(_ area: GeometryProxy) -> some View {
        Group {
            let stops = self.stops(area.size.height)
            // From the top of the screen to the bottom. It never changes, so sliding is all the card ever does.
            let size = isSheet ? stops[.full, default: 0] : area.size.height + area.safeAreaInsets.top
            // While it's pulled up, the longer content shows as soon as there is room for it
            let shows = pull.shows ?? (height == .full && !unfolds ? .half : height)
            // A closed iPhone Duo has the buttons at the side, not over the top of the map
            let aside = area.safeAreaInsets.trailing
            ZStack(alignment: .bottom) {
                // The map stays where the person left it when the card moves
                // Apple's map keeps its name just above a lowered card. It's told once the card has come to rest, not while it moves.
                // Apple's pins have to lie below the bar with the page's buttons: it takes every tap, also between the buttons
                map(aside > 0 ? pins.map { $0.smaller } : pins, top: aside > 0 ? (street == nil ? 10 : max(area.safeAreaInsets.top, 10)) : Device.isPad ? min(top, 60) : top, bottom: stops[street != nil && height == .low ? .low : .half, default: 0] + area.safeAreaInsets.bottom, right: aside)
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        if isSheet { Color.clear.frame(height: 24) } else { handle(stops) }
                        // Never squeezed, however large the text is
                        head(shows).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.bottom, 14)
                            .modifier(CardWidth())
                    }
                    .contentShape(.rect)
                    .highPriorityGesture(drag(stops), isEnabled: !isSheet)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if shows == .low { lowTall = $0 } else { headTall = $0 } }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) { content(shows) }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 16)
                            .modifier(CardWidth())
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if !unfolds || shows != .full { folded = $0 } }
                            .modifier(CardSteady(pull: pull))
                    }
                    // What's below the bottom of the screen when the card is all the way up
                    .contentMargins(.bottom, max(size - stops[.full, default: 0], 0), for: .scrollContent)
                    .scrollPosition($scrolled)
                    .scrollBounceBehavior(height == .full ? .always : .basedOnSize)
                    .scrollDisabled(height != .full && !isSheet)
                    .highPriorityGesture(drag(stops), isEnabled: height != .full && !isSheet)
                    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { isScrolled = $1 }
                    // Pulling the list down from its top brings a full card down with the finger, as pulling the name does
                    .simultaneousGesture(listDrag(stops), isEnabled: height == .full && !isSheet)
                    .onScrollGeometryChange(for: CGFloat.self) { fromTop($0) } action: { _, place in
                        guard !isSheet else { return }
                        pull.scrolled = place > 0.5
                        // The list doesn't stretch while the card comes down, or while it springs back afterwards
                        pull.over = max(-place, 0)
                    }
                    // A long list goes on to the bottom edge of the screen, and never over the name
                    .scrollClipDisabled()
                    .mask { Rectangle().padding(.bottom, -area.safeAreaInsets.bottom) }
                    .modifier(CardFade(pull: pull, stops: stops, height: height))
                    .accessibilityHidden(shows == .low)
                }
                .foregroundStyle(Color.ink)
                .frame(height: max(size, 60), alignment: .top)
                // A little longer than the screen, so there's no gap when it's pulled past the top
                .background { sheetShape.fill(Color.sheet).padding(.bottom, -60).shadow(color: .black.opacity(0.16), radius: 14, y: -6).ignoresSafeArea(edges: .bottom) }
                // Everything on the card moves as one
                .geometryGroup()
                .modifier(CardPlace(pull: pull, stops: stops, height: height, size: size))
                // The card is taller than the room for it, and stands on the bottom
                .frame(height: area.size.height, alignment: .bottom)
            }
        }
        // The drag was taken away, by a call for example
        .onChange(of: isPulling) { if !isPulling, pull.stops != nil { settle(height) } }
        .sensoryFeedback(.selection, trigger: height)
        // A tapped pin is shown on the map, so the card leaves room for it
        .onChange(of: street?.focus) { if street?.focus != nil, height != .half { settle(.half) } }
        .onAppear { if !opened { (opened, height) = (true, opens) } }
        #if DEBUG
        .onAppear {
            switch UserDefaults.standard.string(forKey: "card") { case "low": height = .low; case "full": height = .full; default: break }
        }
        #endif
    }

    /// How tall the card is at each height. The last two are the same when everything already fits.
    private func stops(_ room: CGFloat) -> [CardHeight: CGFloat] {
        let half = min(headTall + folded, room * (isSheet ? 0.62 : 0.66))
        let most = max(room - 8, half)
        return [.low: lowTall ?? headTall, .half: half, .full: isSheet ? half : unfolds ? most : min(headTall + folded, most)]
    }

    private func drag(_ stops: [CardHeight: CGFloat]) -> some Gesture {
        // Measured on the screen, because the card itself moves
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($isPulling) { _, pulling, _ in pulling = true }
            .onChanged { drag in
                if pull.stops == nil { (pull.stops, pull.start) = (stops, drag.translation.height) }
                // Lets the card go on at the speed of the finger when it's let go
                var moving = Transaction()
                moving.tracksVelocity = true
                withTransaction(moving) { pull.by = drag.translation.height - pull.start }
                showWhatFits(stops)
            }
            .onEnded { drag in
                let set = pull.stops ?? stops
                let end = set[height, default: 0] - (drag.predictedEndTranslation.height - pull.start)
                settle(usable(set).min { abs(set[$0, default: 0] - end) < abs(set[$1, default: 0] - end) } ?? .half)
            }
    }

    /// A drag on the list of a full card. The list scrolls as usual. Once it's at its top, going further down moves the card.
    /// It's measured on the screen, because the list moves with the card, and by the finger, because a list follows it less and less.
    private func listDrag(_ stops: [CardHeight: CGFloat]) -> some Gesture {
        // The first few points are left to the list, so that it takes the touch away from a button under the finger
        let slack: CGFloat = 12
        return DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isPulling) { _, pulling, _ in pulling = true }
            .onChanged { drag in
                let moved = drag.translation.height
                if pull.stops == nil, pull.scrolled || moved <= 0 { pull.from = moved }
                let by = max(moved - pull.from - slack, 0)
                guard by > 0 || pull.stops != nil else { return }
                if pull.stops == nil { pull.stops = stops }
                var moving = Transaction()
                moving.tracksVelocity = true
                withTransaction(moving) { pull.by = by }
                showWhatFits(stops)
            }
            .onEnded { drag in
                defer { pull.from = 0 }
                guard let set = pull.stops else { return }
                // A short, slow pull goes back up. Otherwise the card goes on to where it would have come to rest.
                let coast = max(drag.predictedEndTranslation.height - pull.from - slack, pull.by)
                let end = set[.full, default: 0] - coast
                let lower = usable(set).filter { $0 != .full }
                settle(coast < 70 ? .full : lower.min { abs(set[$0, default: 0] - end) < abs(set[$1, default: 0] - end) } ?? .half)
            }
    }

    /// While the card is pulled it shows what there is room for
    private func showWhatFits(_ stops: [CardHeight: CGFloat]) {
        let set = pull.stops ?? stops, tall = pull.tall(set, height)
        let shows: CardHeight = tall < set[.low, default: 0] + 30 ? .low : unfolds && tall > set[.half, default: 0] + 40 ? .full : .half
        if shows != pull.shows { withAnimation(.snappy(duration: 0.2)) { pull.shows = shows } }
    }

    private func settle(_ to: CardHeight) {
        pull.stops = nil
        pull.from = 0
        withAnimation(.snappy) {
            if height == .full, to != .full, isScrolled { scrolled.scrollTo(edge: .top) }
            height = to
            pull.by = 0
            pull.shows = nil
        }
    }

    private func usable(_ stops: [CardHeight: CGFloat]) -> [CardHeight] {
        stops[.full, default: 0] - stops[.half, default: 0] > 24 ? [.low, .half, .full] : [.low, .half]
    }

    private func handle(_ stops: [CardHeight: CGFloat]) -> some View {
        let all = usable(stops)
        return Button {
            settle(height == all.last ? (all.count > 2 ? .half : .low) : CardHeight(rawValue: height.rawValue + 1) ?? .half)
        } label: {
            Capsule().fill(Color.track).frame(width: 36, height: 5).frame(maxWidth: .infinity).padding(.top, 7).padding(.bottom, 12).contentShape(.rect.inset(by: -10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Card").accessibilityHint("Swipe up or down to change its height")
        .accessibilityValue(height == .low ? "Lowered" : height == .full ? "Full screen" : "Half open")
        .accessibilityAdjustableAction { way in
            let next = CardHeight(rawValue: height.rawValue + (way == .increment ? 1 : -1))
            if let next, all.contains(next) { settle(next) }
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

// MARK: Lists

extension View {
    /// The background behind a list of white cards
    func listPage(_ name: String) -> some View {
        listStyle(.insetGrouped).modifier(Readable()).scrollContentBackground(.hidden).background(Color.page)
            .foregroundStyle(Color.ink).navigationTitle(name)
    }
}

/// The square with a symbol at the start of a row
struct RowIcon: View {
    let icon: String
    var size: CGFloat = 38

    var body: some View {
        Image(systemName: icon).font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(Color.onTint)
            .frame(width: size, height: size).background(Color.tint, in: .rect(cornerRadius: size * 0.28)).accessibilityHidden(true)
    }
}

/// The official logo of a service, or a plain symbol for the ones that don't let other apps show theirs, such as Apple's
struct ServiceIcon: View {
    let service: String
    var symbol = "photo"
    var size: CGFloat = 38

    private var logo: String? {
        ["WhatsApp": "logo_whatsapp", "Telegram": "logo_telegram", "Signal": "logo_signal", "Google Photos": "logo_google_photos", "Dropbox": "logo_dropbox"][service]
    }

    var body: some View {
        if let logo { Image(logo).resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true) } else { RowIcon(icon: symbol, size: size) }
    }
}
