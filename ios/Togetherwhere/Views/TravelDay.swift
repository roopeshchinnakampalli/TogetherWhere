import SwiftUI

extension View {
    /// Keeps a time up to date while the screen shows, right as each minute begins
    func eachMinute(_ now: Binding<Date>) -> some View {
        task {
            while !Task.isCancelled {
                now.wrappedValue = Clock.now
                try? await Task.sleep(for: .seconds(60 - Date.now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)))
            }
        }
    }
}

/// One trip in the list: how long until it starts, and the one thing to do next
struct TripRow: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var textSize
    let trip: Trip
    let now: Date
    @ScaledMetric(relativeTo: .largeTitle) private var column: CGFloat = 66

    private var note: String {
        if trip.place != nil || trip.startDate != nil {
            return [trip.place?.name, trip.startDate.map { Day.range($0, nights: trip.nights) }].compactMap(\.self).joined(separator: ", ")
        }
        return trip.places.isEmpty ? "\(plural(trip.nights, "night")), just getting started" : "\(plural(trip.places.count, "place")) in the running"
    }

    var body: some View {
        let today = Day.string(now), time = trip.time(on: today)
        // Very large text needs the whole width
        let large = textSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            count(time, large: large)
            VStack(alignment: .leading, spacing: 2) {
                Text(trip.name).font(.title3.bold()).lineLimit(2)
                Text(note).font(.subheadline).foregroundStyle(Color.muted).lineLimit(2)
                if let me = trip.me(store.userId) {
                    let next = trip.nextThing(Friends(trip, me: store.userId), me: me, places: store.visiblePlaces(trip), on: today)
                    if let words = next.map({ "Next: \($0)" }) ?? (time == .past ? nil : "Ready to go") {
                        Text(words).font(.subheadline.weight(.semibold)).foregroundStyle(Color.onTint).lineLimit(2).padding(.top, 4)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !large { Thumb(cover: .of(trip.shownCover), size: 56) }
        }
        .multilineTextAlignment(.leading).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func count(_ time: TripTime, large: Bool) -> some View {
        Group {
            switch time {
            case .before(let days):
                let layout = large ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6)) : AnyLayout(VStackLayout(spacing: 0))
                layout {
                    Text("\(days)").font(.largeTitle.bold()).monospacedDigit().foregroundStyle(days <= 7 ? Color.onHot : .ink)
                    Text(days == 1 ? "day" : "days").font(.footnote.weight(.semibold)).foregroundStyle(days <= 7 ? Color.onHot : .muted)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("In \(plural(days, "day"))")
            case .during(let day): sign("suitcase.fill", day == 1 ? "Today" : "Day \(day)", .onHot)
            case .undated: sign("calendar", "No dates", .muted)
            case .past: sign("checkmark", "Over", .muted)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(width: large ? nil : column)
    }

    private func sign(_ icon: String, _ words: String, _ color: Color) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon).font(.title2.weight(.semibold)).accessibilityHidden(true)
            Text(words).font(.footnote.weight(.semibold))
        }
        .foregroundStyle(color)
    }
}

/// On a day with bookings, the trip's card counts down to the next one and lists them in order
struct TravelDay: View {
    let plan: DayPlan
    let friends: Friends
    let now: Date
    let open: () -> Void
    @ScaledMetric(relativeTo: .largeTitle) private var big: CGFloat = 40

    private let column: CGFloat = 38

    var body: some View {
        if let next = plan.next, let time = next.time {
            let minutes = DayPlan.minutes(to: time, from: now)
            VStack(alignment: .leading, spacing: 3) {
                Text("Next today").font(.subheadline.weight(.semibold))
                Text(next.title).font(.title3.bold()).fixedSize(horizontal: false, vertical: true)
                Text(DayPlan.countdown(minutes)).font(.system(size: big, weight: .bold)).monospacedDigit().tracking(-1)
                    .lineLimit(1).minimumScaleFactor(0.5).accessibilityLabel("In \(DayPlan.spoken(minutes))")
            }
            .foregroundStyle(Color.onGo)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18).background(Color.go, in: .rect(cornerRadius: 24))
            .accessibilityElement(children: .combine)
        }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(plan.items.enumerated()), id: \.element.id) { i, item in
                row(item)
                    .padding(.leading, column + 14).padding(.vertical, 8)
                    .background(alignment: .topLeading) { line(i, item) }
            }
        }
    }

    private func row(_ item: DayPlan.Item) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    // The time goes under the name when they don't fit next to each other
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) { name(item).lineLimit(1); Spacer(minLength: 0); time(item) }
                        VStack(alignment: .leading, spacing: 2) { name(item).fixedSize(horizontal: false, vertical: true); time(item) }
                    }
                    Text(who(item.booking)).font(.subheadline).foregroundStyle(Color.muted)
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                .accessibilityElement(children: .combine).accessibilityValue(item.done ? "Done" : "")
            }
            .buttonStyle(.plain).accessibilityHint("Opens the bookings")
            if !item.booking.confirmation.isEmpty, !item.done { CodeButton(code: item.booking.confirmation) }
        }
    }

    private func name(_ item: DayPlan.Item) -> some View { Text(item.title).font(.headline) }

    @ViewBuilder private func time(_ item: DayPlan.Item) -> some View {
        if let words = item.timeWords { Text(words).font(.callout.weight(.semibold)).monospacedDigit().foregroundStyle(item.done ? Color.muted : .ink).fixedSize() }
    }

    private func who(_ booking: Booking) -> String {
        let friend = friends[booking.addedBy]
        return !booking.everyone ? "Only you see this" : "\(friend.name) added it for everyone"
    }

    /// The mark, with the line from the booking before and to the one after
    private func line(_ i: Int, _ item: DayPlan.Item) -> some View {
        let isNext = item.id == plan.next?.id
        return VStack(spacing: 4) {
            bar(i == 0 ? .clear : plan.items[i - 1].done ? .trail : .track).frame(height: 7)
            Image(systemName: item.done ? "checkmark" : item.booking.kind.icon).font(.system(size: 15, weight: item.done ? .bold : .semibold))
                .foregroundStyle(item.done ? Color.onTrail : isNext ? .onGo : .muted)
                .frame(width: column, height: column)
                .background(item.done ? Color.trail : isNext ? .go : .panel, in: .circle)
            bar(i == plan.items.count - 1 ? .clear : item.done ? .trail : .track)
        }
        .frame(width: column).accessibilityHidden(true)
    }

    private func bar(_ color: Color) -> some View { Rectangle().fill(color).frame(width: 4) }
}

/// A confirmation number that is copied with a tap
private struct CodeButton: View {
    @Environment(Store.self) private var store
    let code: String

    var body: some View {
        Button { UIPasteboard.general.string = code; store.notice = "Confirmation number copied" } label: {
            HStack(spacing: 8) {
                Text(code).font(.callout.weight(.semibold)).monospaced().lineLimit(1).truncationMode(.middle)
                Image(systemName: "doc.on.doc").font(.footnote.weight(.semibold))
            }
            .foregroundStyle(Color.onTint).padding(.horizontal, 16).frame(minHeight: 44).background(Color.tint, in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Copy confirmation number \(code)")
    }
}
