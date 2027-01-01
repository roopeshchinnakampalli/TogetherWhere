import SwiftUI

struct DatesView: View {
    @Environment(Store.self) private var store
    let trip: Trip
    let sums: TripSums
    let friends: Friends
    let me: Member
    /// The first day of the month on screen, once the person has picked one
    @State private var picked: String?
    /// The day tapped last, to say who is free on it
    @State private var tapped: String?
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.isRoomy) private var isRoomy
    @State private var choosing = false
    @State private var saving = false

    private var start: String? { trip.startDate ?? sums.bestDates.first?.start }
    private var today: String { Day.string(.now) }
    private var month: String { picked ?? String((start ?? today).prefix(8)) + "01" }

    var body: some View {
        let iOrganize = me.role == "organizer"
        PanelPage(spots: store.spots(trip), most: isRoomy ? 860 : 620) {
            VStack(alignment: .leading, spacing: 14) {
                if isRoomy, !textSize.isAccessibilitySize {
                    HStack(alignment: .center, spacing: 18) { title; Spacer(minLength: 0); legend }
                } else {
                    title
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 18) { legend }
                        VStack(alignment: .leading, spacing: 6) { legend }
                    }
                }
                HStack(spacing: 0) {
                    Text(Day.date(month), format: .dateTime.month(.wide).year()).font(.title3.weight(.semibold))
                    Spacer()
                    Button("Earlier month", systemImage: "chevron.left") { move(-1) }.frame(width: 44, height: 44).disabled(month <= today)
                    Button("Later month", systemImage: "chevron.right") { move(1) }.frame(width: 44, height: 44)
                }
                .labelStyle(.iconOnly).foregroundStyle(Color.ink).padding(.top, 4)
                calendar.dynamicTypeSize(...DynamicTypeSize.accessibility1)   // seven columns have no room for more
                if let tapped { whoIsFree(tapped) }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(start.map { Day.range($0, nights: trip.nights) } ?? "No match yet").font(.title3.weight(.semibold))
                        let note = trip.datesNote(sums, friends)
                        Text(iOrganize || trip.startDate != nil ? note : "\(note). \(trip.organizerName(friends)) sets the dates.")
                            .font(.subheadline).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 0)
                    if isRoomy, let best, !best.isEmpty { Avatars(friends: best, size: 34, most: 4, ring: .panel).accessibilityHidden(true) }
                    if iOrganize { SmallButton(title: trip.startDate == nil ? "Set dates" : "Change") { choosing = true } }
                }
                .modifier(Boxed(on: isRoomy))
                .padding(.top, 6)
                if trip.startDate != nil { BigButton(title: "Add to calendar", icon: "calendar.badge.plus") { saving = true }.padding(.top, 4) }
                remind
            }
        }
        .sheet(isPresented: $choosing) { ChooseDates(trip: trip, sums: sums) }
        .sheet(isPresented: $saving) { if let start = trip.startDate { AddToCalendar(trip: trip, start: start).ignoresSafeArea() } }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("When are you free?").heading()
            Text("Tap the days that work for you.").foregroundStyle(Color.muted)
        }
    }

    /// Who is free on every day of the best dates, or of the trip
    private var best: [Friend]? {
        guard let start else { return nil }
        return friends.here.filter { friend in (0...trip.nights).allSatisfy { trip.member(friend.id)?.isFree(Day.adding($0, to: start)) == true } }
    }

    /// A ready-written message for the friends who haven't marked any day
    @ViewBuilder private var remind: some View {
        let waiting = trip.waitingFor(me).map { friends[$0.id] }
        if !waiting.isEmpty {
            HStack(spacing: 12) {
                Avatars(friends: waiting, size: 34, most: 3, ring: .panel).accessibilityHidden(true)
                Text("Waiting for \(waiting.count > 3 ? plural(waiting.count, "friend") : nameList(waiting.map(\.name)))").font(.callout.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                ShareLink(item: trip.reminder(waiting.map(\.name))) {
                    Label("Remind", systemImage: "bell").labelStyle(.titleAndIcon).font(.callout.weight(.semibold)).padding(.horizontal, 16).frame(minHeight: 46)
                }
                .pill(.tint).fixedSize()
            }
            .padding(12).panel()
        }
    }

    @ViewBuilder private var legend: some View {
        HStack(spacing: 7) {
            Circle().fill(Color.go).frame(width: 16, height: 16)
            Text("You're free")
        }
        .font(.subheadline).foregroundStyle(Color.muted)
        if start != nil {
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 6).fill(Color.tint).strokeBorder(Color.onTint.opacity(0.35)).frame(width: 24, height: 16)
                Text(trip.startDate == nil ? "Best match so far" : "Your trip")
            }
            .font(.subheadline).foregroundStyle(Color.muted)
        }
    }

    private func free(_ day: String) -> [Friend] { friends.here.filter { trip.member($0.id)?.isFree(day) == true } }

    private func whoIsFree(_ day: String) -> some View {
        let free = free(day)
        return HStack(spacing: 12) {
            if !free.isEmpty { Avatars(friends: free, size: 30, most: 4, ring: .panel).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 1) {
                Text(Day.date(day), format: .dateTime.weekday(.wide).month(.wide).day()).font(.subheadline.weight(.semibold))
                Text(free.isEmpty ? "Nobody is free yet" : free.count == friends.here.count && free.count > 1 ? "Everyone is free" : "Free: \(nameList(free.map(\.name)))").font(.subheadline)
            }
            Spacer(minLength: 0)
        }
        .padding(12).panel().accessibilityElement(children: .combine)
    }

    private func move(_ months: Int) {
        picked = Day.string(Day.calendar.date(byAdding: .month, value: months, to: Day.date(month)) ?? .now)
    }

    private enum Cell: Hashable, Identifiable {
        case weekday(Int), blank(Int), day(Int)
        var id: Self { self }
    }

    private var calendar: some View {
        let first = Day.date(month)
        let count = Day.calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        let blanks = (Day.calendar.component(.weekday, from: first) - Day.calendar.firstWeekday + 7) % 7
        let names = textSize > .xLarge ? Day.calendar.veryShortStandaloneWeekdaySymbols : Day.calendar.shortStandaloneWeekdaySymbols, spoken = Day.calendar.standaloneWeekdaySymbols
        let last = start.map { Day.adding(trip.nights, to: $0) }
        // One list, so every cell has its own identity. A grid drops cells whose ids repeat.
        let cells = (0..<7).map(Cell.weekday) + (0..<blanks).map(Cell.blank) + (0..<count).map(Cell.day)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
            ForEach(cells) { cell in
                switch cell {
                case .weekday(let i): Text(names[(Day.calendar.firstWeekday - 1 + i) % 7]).font(.footnote).foregroundStyle(Color.muted)
                    .accessibilityLabel(spoken[(Day.calendar.firstWeekday - 1 + i) % 7])
                case .blank: Color.clear
                case .day(let i): day(Day.adding(i, to: month), column: (blanks + i) % 7, last: last)
                }
            }
        }
    }

    private func day(_ day: String, column: Int, last: String?) -> some View {
        let inTrip = start != nil && last != nil && day >= start! && day <= last!
        let mine = me.isFree(day)
        let past = day < today
        let free = free(day), everyone = free.count == friends.here.count && free.count > 1
        // The trip's days join up into one band
        let left: CGFloat = !inTrip || day == start || column == 0 ? 14 : 0
        let right: CGFloat = !inTrip || day == last || column == 6 ? 14 : 0
        return Button { store.toggleDay(trip, me, day); tapped = day } label: {
            VStack(spacing: 1) {
                Text("\(Day.number(day))").font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(mine ? Color.onGo : past ? .muted : .ink)
                    .padding(3).frame(minWidth: 34, minHeight: 34).background(mine ? Color.go : .clear, in: .capsule)
                // The space stays even when nobody is free, so that the rows line up
                Text(everyone ? "All" : "\(free.count) free").font(.caption).fontWeight(everyone ? .bold : .medium).lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundStyle(past ? Color.muted : .ink).opacity(free.isEmpty || friends.here.count == 1 ? 0 : 1)
            }
            .padding(.vertical, 4).frame(maxWidth: .infinity, minHeight: 58)
            .background(inTrip ? Color.tint : .clear,
                        in: .rect(topLeadingRadius: left, bottomLeadingRadius: left, bottomTrailingRadius: right, topTrailingRadius: right))
            .contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(past)
        .accessibilityLabel("\(Day.date(day).formatted(.dateTime.month(.wide).day())), \(free.count) of \(friends.here.count) free\(mine ? ", including you" : "")")
        .accessibilityAddTraits(mine ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: mine)
    }
}

/// In a tinted box of its own
private struct Boxed: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { if on { content.padding(.horizontal, 18).padding(.vertical, 12).panel() } else { content } }
}

private struct ChooseDates: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let trip: Trip
    let sums: TripSums
    @State private var other = Date.now

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(sums.bestDates, id: \.start) { option in
                        Button { set(option.start) } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(Day.range(option.start, nights: trip.nights)).font(.headline).foregroundStyle(Color.ink)
                                    Text("\(option.freeMembers.count) of \(trip.people.count) free the whole time").font(.subheadline).foregroundStyle(Color.muted)
                                }
                                Spacer()
                                if option.start == trip.startDate { Image(systemName: "checkmark").accessibilityLabel("Set now") }
                            }
                        }
                    }
                    if sums.bestDates.isEmpty { Text(trip.nights == 0 ? "Nobody has marked a day yet. You can still pick any day." : "Nobody has marked \(trip.nights + 1) days in a row yet. You can still pick any day.").foregroundStyle(Color.muted) }
                } header: { if !sums.bestDates.isEmpty { Text("These suit the most people") } }
                Section("Or pick another first day") {
                    DatePicker("First day", selection: $other, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
                    Button("Set \(Day.range(Day.string(other), nights: trip.nights))") { set(Day.string(other)) }
                }
                if trip.startDate != nil { Section { Button("Clear the dates", role: .destructive) { set(nil) } } }
            }
            .navigationTitle("Set the dates").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .onAppear { if let start = trip.startDate ?? sums.bestDates.first?.start { other = max(Day.date(start), .now) } }
    }

    private func set(_ day: String?) {
        store.setStart(trip, day)
        dismiss()
    }
}
