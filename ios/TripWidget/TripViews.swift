import SwiftUI
import WidgetKit
#if WIDGET_PICTURES
@testable import Togetherwhere
#endif

/// The widget in every size. It says one thing: where the trip is, and what's next.
struct TripGlanceView: View {
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var hasBackground
    let glance: Glance
    let family: WidgetFamily
    /// The room Apple wants around the edges, which is smaller in StandBy
    var margins = EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)

    var body: some View {
        content
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .widgetURL(link)
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryInline: Text(line).privacySensitive()
        case .accessoryCircular: circle
        case .accessoryRectangular: rectangle
        case .systemMedium: medium
        case .systemLarge: large
        default: small
        }
    }

    // MARK: What it says

    private var card: TripCard? { glance.card }
    private var isDayTrip: Bool { card?.nights == 0 }

    /// What the whole widget opens. Rows in the larger sizes open their own page.
    private var link: URL? {
        guard let card else { return glance.moment == .noTrip ? TripLink.new : nil }
        return switch glance.moment {
        case .next: TripLink.to(card.id, "bookings")
        case .planning, .over: TripLink.to(card.id, glance.step?.page ?? "trip")
        default: TripLink.to(card.id)
        }
    }

    /// The big number or word, and what it counts
    private var big: (String, String) {
        let nights = card?.nights ?? 0
        return switch glance.moment {
        case .before(let days): ("\(days)", days == 1 ? "day to go" : "days to go")
        case .during(let day): isDayTrip ? ("Today", "Day trip") : ("Day \(day)", "of \(nights + 1)")
        case .over: ("Over", card?.lastDay.map { Day.date($0).formatted(.dateTime.month(.abbreviated).day()) } ?? "")
        case .planning: isDayTrip ? ("1", "day") : ("\(nights)", nights == 1 ? "night" : "nights")
        default: ("", "")
        }
    }

    /// "Lake Placid, Jun 11 to 13"
    private var note: String {
        guard let card else { return "" }
        guard let start = card.startDay else { return "\(card.place ?? "No dates yet"), \(plural(card.people, "person", "people"))" }
        return [card.place, Day.range(start, nights: card.nights)].compactMap(\.self).joined(separator: ", ")
    }

    // MARK: Looks

    /// In a tinted or clear look, and in StandBy, pictures and colored panels make way for plain words
    private var isColorful: Bool { mode == .fullColor && hasBackground }
    private var main: Color { isColorful ? .ink : .primary }
    private var quiet: Color { isColorful ? .muted : .secondary }
    private var onPicture: Color { isColorful ? .white : .primary }

    private func icon(_ name: String, size: CGFloat = 34, strong: Bool = false) -> some View {
        let back: Color = isColorful ? (strong ? .go : .tint) : .primary.opacity(0.16)
        return Image(systemName: name).font(.system(size: size * 0.47, weight: .semibold))
            .foregroundStyle(isColorful ? (strong ? Color.onGo : .onTint) : .primary)
            .frame(width: size, height: size)
            .background(back, in: .rect(cornerRadius: size * 0.32))
            .accessibilityHidden(true)
    }

    private func number(_ text: String, size: CGFloat) -> some View {
        Text(text).font(.system(size: size, weight: .bold)).monospacedDigit().tracking(-1).lineLimit(1).minimumScaleFactor(0.5)
            .widgetAccentable()
    }

    /// Counts down by itself
    private func countdown(to date: Date, size: CGFloat) -> some View {
        // "2 hours, 49 minutes" takes two lines
        Countdown(date: date).font(.system(size: glance.isSoon ? size : size * 0.7, weight: .bold)).monospacedDigit().tracking(-0.6)
            .lineLimit(glance.isSoon ? 1 : 2).minimumScaleFactor(0.6)
            .widgetAccentable()
    }

    private var line1: some View { Rectangle().fill(isColorful ? Color.line : .primary.opacity(0.2)).frame(height: 1) }

    // MARK: Small

    private var small: some View {
        Group {
            switch glance.moment {
            case .closed: ask("suitcase.fill", "See your trip here", "Open the app first")
            case .noTrip: words("No trip yet", "Start a trip") { number("Where to?", size: 28) }
            case .next(let stop, let date): words(stop.title, stop.clock ?? "") { countdown(to: date, size: 34) }
            case .planning: ask(glance.step?.icon ?? "calendar", glance.step?.title ?? "", card?.name ?? "")
            case .over where glance.step != nil: ask(glance.step?.icon ?? "receipt", glance.step?.title ?? "", card?.name ?? "")
            case .during: words(card?.place ?? card?.name ?? "", big.1) { number(big.0, size: 40) }
            default: words(card?.name ?? "", big.1) { number(big.0, size: glance.moment == .over ? 40 : 54) }
            }
        }
        .padding(margins)
    }

    /// A name at the top and one big thing at the bottom, on a picture or on blue
    private func words(_ top: String, _ under: String, @ViewBuilder big: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(top).font(.subheadline.weight(.semibold)).lineLimit(2)
            Spacer(minLength: 4)
            big()
            Text(under).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(onPicture)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func ask(_ symbol: String, _ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            icon(symbol, size: 38, strong: true)
            Spacer(minLength: 4)
            Text(title).font(.headline).foregroundStyle(main).lineLimit(3).minimumScaleFactor(0.8).widgetAccentable()
            Text(note).font(.footnote).foregroundStyle(quiet).lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Medium

    @ViewBuilder private var medium: some View {
        switch glance.moment {
        case .closed: ask("suitcase.fill", "See your trip here", "Open Togetherwhere first").padding(margins)
        case .noTrip: words("No trip yet", "Start a trip and invite your friends") { number("Where to?", size: 34) }.padding(margins)
        case .next(let stop, let date):
            HStack(spacing: 0) {
                left(Color.go) {
                    Text("Next today").font(.footnote.weight(.semibold))
                    Spacer(minLength: 4)
                    countdown(to: date, size: 27)
                    Text(stop.clock ?? "").font(.subheadline.weight(.semibold))
                }
                stops.padding(.horizontal, 14).padding(.vertical, 8)
            }
        default:
            HStack(spacing: 0) {
                left(Photo(cover: .of(card?.cover)).overlay { Shade() }) {
                    Spacer(minLength: 0)
                    number(big.0, size: big.0.count < 3 ? 54 : big.0.count == 3 ? 46 : 30)
                    Text(big.1).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(card?.name ?? "").font(.headline).foregroundStyle(main).lineLimit(2).minimumScaleFactor(0.9)
                    Text(note).font(.subheadline).foregroundStyle(quiet).lineLimit(2).minimumScaleFactor(0.85)
                    Spacer(minLength: 4)
                    if let card, let row = glance.rows(1).first { Link(destination: TripLink.to(card.id, row.page)) { nextRow(row) } }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(EdgeInsets(top: 16, leading: 16, bottom: 14, trailing: 12))
            }
        }
    }

    private func nextRow(_ row: TripCard.Step) -> some View {
        var label = row.icon == "checkmark" ? "All set" : "Next"
        if case .during = glance.moment { label = "Today" }
        return HStack(spacing: 10) {
            icon(row.icon)
            VStack(alignment: .leading, spacing: 0) {
                Text(label).font(.caption).foregroundStyle(quiet)
                Text(row.title).font(.subheadline.weight(.semibold)).foregroundStyle(isColorful ? Color.onTint : .primary)
                    .lineLimit(1).minimumScaleFactor(0.75).widgetAccentable()
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect).accessibilityElement(children: .combine)
    }

    /// What's booked today
    private var stops: some View {
        let stops = Array(glance.today.prefix(3))
        return VStack(spacing: 0) {
            ForEach(stops) { stop in
                if stop.id != stops.first?.id { line1 }
                HStack(spacing: 10) {
                    icon(stop.icon, size: 30)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(stop.title).font(.footnote.weight(.semibold)).foregroundStyle(main).lineLimit(stop.clock == nil ? 2 : 1).minimumScaleFactor(0.85)
                        if let clock = stop.clock { Text(clock).font(.caption).foregroundStyle(quiet) }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity).accessibilityElement(children: .combine)
            }
        }
    }

    /// The left of the medium widget: a picture or a color, which goes away in a tinted or clear look
    private func left(_ back: some View, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .foregroundStyle(onPicture)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 16, leading: 16, bottom: 14, trailing: 8))
            .frame(width: 126)
            .background { if isColorful { back } }
            .overlay(alignment: .trailing) { if !isColorful { Rectangle().fill(.primary.opacity(0.2)).frame(width: 1) } }
            .accessibilityElement(children: .combine)
    }

    // MARK: Large

    @ViewBuilder private var large: some View {
        if let card {
            VStack(spacing: 0) {
                header(card)
                if !isColorful { line1 }
                VStack(spacing: 0) {
                    let rows = glance.rows()
                    ForEach(rows.indices, id: \.self) { i in
                        if i > 0 { line1 }
                        Link(destination: TripLink.to(card.id, rows[i].page)) { largeRow(rows[i]) }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, 16).padding(.vertical, 6)
            }
        } else {
            medium
        }
    }

    private func header(_ card: TripCard) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(card.name).font(.title2.bold()).lineLimit(2).minimumScaleFactor(0.8)
                Text(note).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 0) {
                if case .next(let stop, let date) = glance.moment {
                    countdown(to: date, size: 30).multilineTextAlignment(.trailing).frame(maxWidth: glance.isSoon ? nil : 120, alignment: .trailing)
                    Text("\(stop.short), \(stop.clock ?? "")").font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    number(big.0, size: big.0.count < 4 ? 48 : 30)
                    Text(big.1).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
            }
            .layoutPriority(1)
        }
        .foregroundStyle(onPicture)
        .padding(.horizontal, 16).padding(.bottom, 14)
        .frame(height: 134, alignment: .bottom)
        .background { if isColorful { Photo(cover: .of(card.cover)).overlay { Shade() } } }
        .accessibilityElement(children: .combine)
    }

    private func largeRow(_ row: TripCard.Step) -> some View {
        HStack(spacing: 12) {
            icon(row.icon)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.title).font(.subheadline.weight(.semibold)).foregroundStyle(main).lineLimit(1).minimumScaleFactor(0.85)
                Text(row.note).font(.footnote).foregroundStyle(quiet).lineLimit(1).minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: 74).contentShape(.rect).accessibilityElement(children: .combine)
    }

    // MARK: Lock Screen. Names stay hidden on a locked phone for people who chose that in Settings.

    private var line: String {
        let name = card?.name ?? ""
        return switch glance.moment {
        case .closed, .noTrip: "Where to?"
        case .planning: "\(name): \(glance.step?.title ?? "")"
        case .before(let days): days == 1 ? "\(name) tomorrow" : "\(name) in \(days) days"
        case .next(let stop, _): "\(stop.short) at \(stop.clock ?? "")"
        case .during(let day): isDayTrip ? "\(name) today" : "\(name), day \(day)"
        case .over: glance.step?.title ?? "\(name) is over"
        }
    }

    private var circle: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                switch glance.moment {
                case .before(let days):
                    Text("\(days)").font(.system(size: 28, weight: .bold)).minimumScaleFactor(0.6).widgetAccentable()
                    Text(days == 1 ? "day" : "days").font(.caption.weight(.semibold))
                case .during(let day):
                    Text("Day").font(.caption.weight(.semibold))
                    Text("\(day)").font(.system(size: 26, weight: .bold)).widgetAccentable()
                case .next(let stop, _):
                    Image(systemName: stop.icon).font(.system(size: 20, weight: .semibold)).widgetAccentable()
                    Text((stop.clock ?? "").filter { !$0.isLetter && !$0.isWhitespace }).font(.subheadline.weight(.bold)).minimumScaleFactor(0.7).privacySensitive()
                case .planning, .over, .closed, .noTrip:
                    Image(systemName: glance.step?.icon ?? "suitcase.fill").font(.system(size: 26, weight: .semibold)).widgetAccentable()
                }
            }
            .lineLimit(1).padding(6)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(line)
    }

    private var rectangle: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch glance.moment {
            case .closed, .noTrip:
                Text("Where to?").font(.headline).widgetAccentable()
                Text(glance.moment == .closed ? "Open Togetherwhere" : "Start a trip")
            case .next(let stop, let date):
                Text(stop.title).font(.headline).widgetAccentable().privacySensitive()
                Text(stop.clock ?? "").font(.subheadline.weight(.semibold)).privacySensitive()
                HStack(spacing: 4) { Text("In"); Countdown(date: date) }
            default:
                Text(card?.name ?? "").font(.headline).widgetAccentable().privacySensitive()
                Text(under).font(.subheadline.weight(.semibold))
                if let step = glance.step { Text(step.title).privacySensitive() }
            }
        }
        .font(.subheadline).lineLimit(1).minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var under: String {
        switch glance.moment {
        case .planning: "No dates yet"
        case .over: "Over"
        case .during where isDayTrip: "Today"
        default: "\(big.0) \(big.1)"
        }
    }
}

/// The time left, kept right by the phone without drawing the widget again
private struct Countdown: View {
    let date: Date
    var body: some View { Text(.currentDate, format: .offset(to: date, allowedFields: [.hour, .minute], maxFieldCount: 2, sign: .never)) }
}

/// Behind the whole widget. Apple takes it away in StandBy and in the tinted and clear looks.
struct TripBackground: View {
    let glance: Glance
    let family: WidgetFamily

    var body: some View {
        switch glance.moment {
        case .noTrip: Color.go
        case .next where family == .systemSmall: Color.go
        case .before where family == .systemSmall, .during where family == .systemSmall: picture
        case .over where family == .systemSmall && glance.step == nil: picture
        default: Color.cell
        }
    }

    private var picture: some View { Photo(cover: .of(glance.card?.cover)).overlay { Shade() } }
}

/// The trip's picture, drawn no larger than the space it fills: a widget that holds a larger picture than itself stays empty.
private struct Photo: View {
    @Environment(\.displayScale) private var scale
    let cover: Cover

    var body: some View {
        GeometryReader { space in
            if let image = Self.drawn(cover, space.size, scale) { Image(uiImage: image).resizable() }
        }
        .accessibilityHidden(true)
    }

    /// The same picture is in every entry of the timeline
    private static let cache = NSCache<NSString, UIImage>()

    private static func drawn(_ cover: Cover, _ size: CGSize, _ scale: CGFloat) -> UIImage? {
        guard size.width >= 1, size.height >= 1 else { return nil }
        let key = "\(cover.rawValue) \(size) \(scale)" as NSString
        if let image = cache.object(forKey: key) { return image }
        guard let full = UIImage(named: cover.image), full.size.width > 0, full.size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (scale, true)
        let fill = max(size.width / full.size.width, size.height / full.size.height)
        let (width, height) = (full.size.width * fill, full.size.height * fill)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            full.draw(in: CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height))
        }
        cache.setObject(image, forKey: key)
        return image
    }
}

/// Darkens a picture where the words are
private struct Shade: View {
    private let dark = Color(0x061020)
    var body: some View {
        LinearGradient(stops: [.init(color: dark.opacity(0.5), location: 0), .init(color: dark.opacity(0.35), location: 0.5), .init(color: dark.opacity(0.75), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }
}
