import AppIntents
import SwiftUI
import WidgetKit

@main
struct TripWidgets: WidgetBundle {
    var body: some Widget { TripWidget() }
}

struct TripWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "YourTrip", intent: PickTrip.self, provider: Provider()) { TripEntryView(moment: $0) }
            .configurationDisplayName("Your Trip")
            .description("See how long until you leave, what's next to plan and what's booked today.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryCircular, .accessoryRectangular])
            .contentMarginsDisabled()
    }
}

private struct TripEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetContentMargins) private var margins
    let moment: Provider.Moment

    var body: some View {
        TripGlanceView(glance: moment.glance, family: family, margins: margins)
            .containerBackground(for: .widget) { TripBackground(glance: moment.glance, family: family) }
    }
}

// MARK: Which trip

/// Holding the widget and choosing Edit Widget asks this. Left alone, it shows the trip that matters most now.
struct PickTrip: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose a Trip"
    static let description = IntentDescription("Pick the trip to show.")

    @Parameter(title: "Trip", description: "Without one, it shows your next trip.") var trip: TripChoice?
}

struct TripChoice: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Trip"
    static let defaultQuery = TripChoices()

    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct TripChoices: EntityQuery {
    private var all: [TripChoice] { (TripCards.read() ?? []).map { TripChoice(id: $0.id, name: $0.name) } }
    func entities(for ids: [String]) async throws -> [TripChoice] { all.filter { ids.contains($0.id) } }
    func suggestedEntities() async throws -> [TripChoice] { all }
}

// MARK: When

struct Provider: AppIntentTimelineProvider {
    struct Moment: TimelineEntry {
        let date: Date
        let glance: Glance
    }

    func placeholder(in context: Context) -> Moment { Moment(date: .now, glance: Glance([.sample], now: .now)) }

    func snapshot(for intent: PickTrip, in context: Context) async -> Moment {
        let cards = TripCards.read()
        // The widget gallery shows a sample to people who have no trip yet
        return Moment(date: .now, glance: Glance(context.isPreview && cards?.isEmpty != false ? [.sample] : cards, chosen: intent.trip?.id, now: .now))
    }

    func timeline(for intent: PickTrip, in context: Context) async -> Timeline<Moment> {
        let cards = TripCards.read(), now = Date.now
        let moments = ([now] + Glance.changes(cards, after: now)).map { Moment(date: $0, glance: Glance(cards, chosen: intent.trip?.id, now: $0)) }
        // The app asks for a new one when a trip changes
        return Timeline(entries: moments, policy: moments.count > 1 ? .atEnd : .never)
    }
}

extension TripCard {
    static var sample: TripCard {
        TripCard(id: "sample", name: "Lake weekend", cover: "camping", place: "Lake Placid", startDay: Day.adding(5, to: Day.string(.now)), nights: 2, people: 4, before: [
            Step(title: "Vote on things to do", note: "4 ideas so far", icon: "ticket", page: "things"),
            Step(title: "Packing", note: "3 things nobody is bringing yet", icon: "backpack", page: "packing"),
            Step(title: "4 people in", note: "See who's coming", icon: "person.2.fill", page: "people"),
        ])
    }
}
