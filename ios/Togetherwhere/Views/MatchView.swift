import SwiftUI

/// Where to begin when the matchmaker opens
enum MatchStep: String, Identifiable, Hashable {
    case answer, consent, group, searching, matches
    var id: String { rawValue }
}

/// The matchmaker's card on the Place page
struct MatchCard: View {
    let trip: Trip
    let friends: Friends
    let me: Member
    let status: MatchStatus
    let open: (MatchStep) -> Void
    @Environment(\.isRoomy) private var isRoomy
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let answered = trip.answered
        let waiting = trip.people.filter { person in !answered.contains { $0.id == person.id } }
        let found = !trip.newestIdeas.isEmpty
        // One row where there is room for it, on an iPad
        let inRow = isRoomy && !textSize.isAccessibilitySize
        let shape = inRow ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
        shape {
            VStack(alignment: .leading, spacing: 4) {
                Text(answered.contains { $0.id == me.id } || found || status.paused ? "Trip matchmaker" : "Can't agree on a place?").font(.title3.bold())
                Group {
                    if trip.lastSearch(.places)?.isRunning == true {
                        Text("Claude is looking for places that suit you all.")
                    } else if found {
                        Text("Found places for your group. \(plural(status.placesLeft, "search", "searches")) left for this trip.")
                    } else if status.paused {
                        Text("Matching is taking a break. Your answers are saved, and you can still suggest places yourself.")
                    } else if trip.answer(me.id) == nil {
                        Text("Say what you're each in the mood for, and AI suggests 3 places that suit everyone.")
                    } else {
                        Text(waiting.isEmpty ? "Everyone has answered." : "Waiting for \(nameList(waiting.map { friends[$0.id].name })), or go ahead without them.")
                    }
                }
                .font(.subheadline).foregroundStyle(Color.muted)
            }
            .frame(maxWidth: inRow ? .infinity : nil, alignment: .leading)
            HStack(spacing: 10) {
                Avatars(friends: answered.map { friends[$0.id] }, size: 28, most: 4, ring: .panel)
                if !answered.isEmpty { Text("\(answered.count) of \(trip.people.count) in").font(.footnote.weight(.semibold)).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.7) }
                if !inRow { Spacer(minLength: 0) }
                if trip.lastSearch(.places)?.isRunning == true {
                    SmallButton(title: "Watch") { open(.searching) }
                } else if found {
                    SmallButton(title: "See them") { open(.matches) }
                } else if !status.paused {
                    if trip.answer(me.id) == nil { SmallButton(title: "Add yours") { open(.answer) } } else { SmallButton(title: "Continue") { open(.group) } }
                }
            }
            .fixedSize(horizontal: inRow, vertical: false)
        }
        .padding(18).panel()
    }
}

/// Your answer, your permission, who else is in, the search and what it found.
struct MatchView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    let trip: Trip
    let friends: Friends
    let me: Member
    let kind: MatchSearch.Kind
    @State private var step: MatchStep
    /// The search being watched
    @State private var search: String?
    @State private var answer = MyAnswer()
    @State private var loaded = false
    @State private var problem: String?
    @State private var forgetting = false
    /// They say they're 18 or older. Never on by itself.
    @State private var adult = false

    init(trip: Trip, friends: Friends, me: Member, kind: MatchSearch.Kind, start: MatchStep, search: String? = nil) {
        (self.trip, self.friends, self.me, self.kind) = (trip, friends, me, kind)
        _step = State(initialValue: start)
        _search = State(initialValue: search ?? trip.lastSearch(kind)?.id)
    }

    private var status: MatchStatus { store.sums[trip.id]?.match ?? MatchStatus() }
    private var agreed: Bool { trip.answer(me.id) != nil }
    /// Someone who agreed before the matchmaker was only for adults is asked once more
    private var allowed: Bool { agreed && store.isAdult }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .answer: answerPage
                case .consent: consentPage
                case .group: groupPage
                case .searching: searchingPage
                case .matches: MatchesPage(trip: trip, friends: friends, me: me, again: status.placesLeft > 0 && !status.paused ? { step = .group } : nil) { dismiss() }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if step == .consent { Button("Back to your answer", systemImage: "chevron.left") { step = .answer } } else { Button("Close", systemImage: "xmark") { dismiss() } }
                }
            }
        }
        .overlay(alignment: .top) { SheetNotice() }
        .task { await load() }
        .alert("Delete your answer?", isPresented: $forgetting) {
            Button("Delete", role: .destructive) { store.deleteAnswer(trip) { dismiss() } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It won't be shared with Claude again, and suggestions stop mentioning you.") }
    }

    private func load() async {
        do {
            if let mine = try await store.myAnswer(trip) { answer = mine }
            loaded = true
        } catch { if !Task.isCancelled { store.notice = store.explain(error) } }
    }

    // MARK: Your answer

    private var answerPage: some View {
        PanelPage {
            VStack(alignment: .leading, spacing: 2) {
                Text("What are you up for?").heading()
                Text("Your friends see your moods. Only you see the rest.").foregroundStyle(Color.muted)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("In the mood for (up to 3)").font(.headline)
                Chips(spacing: 9) {
                    ForEach(MatchAnswer.moods, id: \.self) { mood in
                        let on = answer.moods.contains(mood)
                        Button { tap(mood) } label: { Text(mood).font(.callout.weight(.semibold)).padding(.horizontal, 17).frame(minHeight: 46) }
                            .pill(on ? .go : .tint).accessibilityAddTraits(on ? .isSelected : []).sensoryFeedback(.selection, trigger: on)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 9) {
                Text("Leaving from").font(.headline)
                TextField("Leaving from", text: $answer.from, prompt: .hint("Your city")).textContentType(.addressCity).submitLabel(.done).modifier(Field())
                    .onChange(of: answer.from) { answer.from = String(answer.from.prefix(60)); problem = nil }
            }
            VStack(alignment: .leading, spacing: 9) {
                Text("Anything to avoid? (optional)").font(.headline)
                TextField("Anything to avoid", text: $answer.avoid, prompt: .hint("Long drives, camping")).submitLabel(.done).modifier(Field())
                    .onChange(of: answer.avoid) { answer.avoid = String(answer.avoid.prefix(200)) }
            }
            if agreed {
                Button("Delete my answer and stop sharing", role: .destructive) { forgetting = true }
                    .font(.callout.weight(.semibold)).foregroundStyle(Color.danger).frame(minHeight: 44)
            }
        }
        .footer {
            if let problem { Text(problem).font(.subheadline.weight(.semibold)).foregroundStyle(Color.danger) }
            BigButton(title: allowed ? "Save" : "Continue", busy: store.busy, action: next).disabled(agreed && !loaded)
        }
    }

    private func tap(_ mood: String) {
        problem = nil
        if let i = answer.moods.firstIndex(of: mood) { answer.moods.remove(at: i) } else { answer.moods = (answer.moods + [mood]).suffix(3) }
    }

    private func next() {
        answer.from = answer.from.trimmingCharacters(in: .whitespacesAndNewlines)
        answer.avoid = answer.avoid.trimmingCharacters(in: .whitespacesAndNewlines)
        if answer.moods.isEmpty { problem = "Pick at least one mood."; return }
        if answer.from.isEmpty { problem = "Say where you would leave from."; return }
        if allowed { store.saveAnswer(trip, answer) { step = .group } } else { step = .consent }
    }

    // MARK: Permission

    private var consentPage: some View {
        PanelPage {
            VStack(alignment: .leading, spacing: 6) {
                Text("Share with Claude?").heading()
                Text("Claude is an AI made by Anthropic, a separate company. Togetherwhere sends it your answer when someone on this trip starts a search, so it can suggest places and things to do.").foregroundStyle(Color.muted)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("What is sent").font(.title3.bold()).padding(.bottom, 4)
                sent("Mood", nameList(answer.moods))
                sent("Leaving from", answer.from)
                sent("To avoid", answer.avoid.isEmpty ? "Nothing added" : answer.avoid)
                sent("Trip", "Dates, group size and chosen place", last: true)
            }
            .padding(18).panel()
            VStack(alignment: .leading, spacing: 6) {
                Text("What isn't sent").font(.title3.bold())
                Text("Your name, email, costs and votes. You can delete your answer at any time.").foregroundStyle(Color.muted)
            }
            if largeText { VStack(spacing: 10) { choices } }
        }
        .footer { if !largeText { choices } }
    }

    /// With large text they'd fill the screen and hide what is being agreed to, so they come at the end of the page instead
    private var largeText: Bool { textSize >= .xxLarge }

    @ViewBuilder private var choices: some View {
        // Beside the button that waits for it, so that it's in view whenever the button is
        if !store.isAdult {
            Toggle(isOn: $adult) {
                Text("I'm 18 or older").font(.headline).foregroundStyle(Color.ink)
                Text("Matching with AI is only for adults.").font(.subheadline).foregroundStyle(Color.muted)
            }
            .tint(.trail).padding(.horizontal, 6).frame(minHeight: 44)
        }
        BigButton(title: "Agree and share", busy: store.busy) {
            store.saveAnswer(trip, answer) { if kind == .places { step = .group } else { find() } }
        }
        .disabled(!(store.isAdult || adult) || (agreed && !loaded))
        BigButton(title: "Don't share", look: .tint) { dismiss(); store.notice = "Nothing was shared" }.disabled(store.busy)
    }

    private func sent(_ what: String, _ value: String, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            let layout = largeText ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
            layout {
                Text(what).foregroundStyle(Color.muted).frame(width: largeText ? nil : 104, alignment: .leading)
                Text(value).fontWeight(.medium).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 11)
            if !last { Rectangle().fill(Color.line).frame(height: 1) }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Who's in

    private var groupPage: some View {
        let answered = trip.answered
        let waiting = trip.people.filter { person in !answered.contains { $0.id == person.id } }
        return PanelPage {
            VStack(alignment: .leading, spacing: 2) {
                Text(waiting.isEmpty ? (answered.count == 1 ? "You're in" : "Everyone is in") : "\(answered.count) of \(trip.people.count) are in").heading()
                Text("The more answers, the better the match.").foregroundStyle(Color.muted)
            }
            VStack(spacing: 0) {
                ForEach(trip.people) { person in
                    let friend = friends[person.id], theirs = trip.answer(person.id)
                    HStack(spacing: 14) {
                        Avatar(friend: friend, size: 46, faded: theirs == nil)
                            .background(Color.sheet, in: .circle)   // the trail stays hidden behind a pale circle
                            .background(alignment: .top) { TrailPiece(solid: theirs != nil).frame(width: 7, height: 72).offset(y: 23) }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(friend.name).font(.headline)
                            Text(theirs.map { nameList($0.moods) } ?? "No answer yet").font(.subheadline).foregroundStyle(Color.muted)
                        }
                        Spacer(minLength: 0)
                        if friend.isMe {
                            SmallButton(title: "Edit", look: .tint) { step = .answer }
                        } else if theirs == nil {
                            ShareLink(item: "Tell Togetherwhere what you're in the mood for, so it can find a place for \(trip.name). Open the trip, then Place.") {
                                Text("Remind").font(.callout.weight(.semibold)).padding(.horizontal, 18).frame(minHeight: 46)
                            }
                            .pill(.tint).accessibilityLabel("Remind \(friend.name)")
                        }
                    }
                    .frame(minHeight: 72)
                }
                HStack(spacing: 14) {
                    TripFlag().frame(width: 46)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("3 places to vote on").font(.headline)
                        Text(datesNote).font(.subheadline).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 72)
            }
            if trip.lastSearch(.places)?.status == "failed" {
                Text("The last search didn't work, and it didn't count. Try again.").font(.subheadline).foregroundStyle(Color.muted)
            }
        }
        .footer {
            if status.placesLeft > 0, !status.paused {
                BigButton(title: waiting.isEmpty ? "Find 3 places" : waiting.count == 1 ? "Find places without \(friends[waiting[0].id].name)" : "Find places without them", busy: store.busy) { if store.isAdult { find() } else { step = .consent } }
            }
            Text(status.paused ? "Matching is taking a break. Try again tomorrow." : "\(plural(status.placesLeft, "search", "searches")) left for this trip")
                .font(.footnote).foregroundStyle(Color.muted)
        }
    }

    private var datesNote: String {
        if let day = trip.startDate { return "For \(Day.range(day, nights: trip.nights))" }
        if let best = store.sums[trip.id]?.bestDates.first { return "For \(Day.range(best.start, nights: trip.nights)), your best dates so far" }
        return trip.nights == 0 ? "For a day trip, with no date yet" : "For \(plural(trip.nights, "night")), with no dates yet"
    }

    // MARK: Looking

    private func find() { store.startSearch(trip, kind) { search = $0; step = .searching } }

    private var searchingPage: some View {
        let place = trip.place?.name ?? "your place"
        return VStack(spacing: 18) {
            Spacer()
            Avatars(friends: trip.answered.map { friends[$0.id] }, size: 48, ring: .land)
            VStack(spacing: 8) {
                Text(kind == .places ? "Finding places for the \(trip.answered.count) of you" : "Finding things to do in \(place)").heading()
                Text(kind == .places ? "Checking moods, travel from each city and what it's like there." : "Checking what's open, what it costs and what each of you likes.")
                Text("This can take a couple of minutes. You can close this and come back.").padding(.top, 6)
            }
            .multilineTextAlignment(.center)
            ProgressView().controlSize(.large).tint(.trail).padding(.top, 6)
            Spacer()
            Spacer()
        }
        .foregroundStyle(Color.ink).padding(.horizontal, 28).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Terrain().ignoresSafeArea() }
        .task {
            // Faster than the usual 15 seconds, because someone is watching
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                await store.refresh(trip.id)
            }
        }
        .onChange(of: trip.progress(search), initial: true) { _, progress in
            switch progress {
            case .looking: break
            case .worked:
                if kind == .places { step = .matches } else { dismiss() }
            case .failed:
                store.notice = "That search didn't work, and it didn't count. Try again."
                if kind == .places { step = .group } else { dismiss() }
            }
        }
    }
}

/// A short stretch of the trail: solid once someone has answered, dotted while we wait
private struct TrailPiece: View {
    let solid: Bool

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 3.5, y: 0))
            path.addLine(to: CGPoint(x: 3.5, y: 72))
        }
        .stroke(Color.trail, style: StrokeStyle(lineWidth: 6, lineCap: .round, dash: solid ? [] : [0.5, 13]))
        .accessibilityHidden(true)
    }
}

/// The three places
private struct MatchesPage: View {
    @Environment(Store.self) private var store
    let trip: Trip
    let friends: Friends
    let me: Member
    let again: (() -> Void)?
    let done: () -> Void
    @State private var removing: Place?

    var body: some View {
        let ideas = trip.newestIdeas
        let left = ideas.filter { $0.placeId == nil }
        let pins = ideas.compactMap(pin)
        MapPage(pins: pins, top: 60, zoom: 5, street: .places(pins, around: 400_000)) { _ in
            VStack(alignment: .leading, spacing: 2) {
                Text("\(plural(ideas.count, "place")) for you all").heading()
                Text(trip.answered.count == trip.people.count ? "Picked from everyone's answers." : "From \(trip.answered.count) of \(trip.people.count) answers.").foregroundStyle(Color.muted)
            }
        } content: { _ in
            ForEach(ideas) { card($0) }
            if let again { BigButton(title: "Look for others", look: .tint, action: again) }
            Text("Suggested by AI. Check prices before you book.").font(.footnote).foregroundStyle(Color.muted)
        }
        .footer {
            if left.count == ideas.count {
                BigButton(title: "Add all \(ideas.count) to the vote") { store.addIdeas(trip, ideas) }
            } else {
                BigButton(title: "Go to the vote", action: done)
            }
        }
        .alert("Take \(removing?.name ?? "") out of the vote?", isPresented: .init(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { place in
            Button("Take it out", role: .destructive) { store.deletePlace(trip, place) }
            Button("Cancel", role: .cancel) {}
        } message: { place in Text(place.removeNote) }
    }

    private func pin(_ idea: PlaceIdea) -> MapPin? {
        guard let lat = idea.lat, let lon = idea.lon else { return nil }
        return MapPin(id: idea.id, name: idea.name, lat: lat, lon: lon, cover: .of(idea.cover), size: 58, lead: idea.placeId != nil)
    }

    private func card(_ idea: PlaceIdea) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 13) {
                Thumb(cover: .of(idea.cover), size: 70)
                VStack(alignment: .leading, spacing: 1) {
                    Text(idea.name).font(.title3.bold())
                    Text(idea.region).font(.subheadline).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 0)
                if let cents = idea.costCents {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(roughMoney(cents, trip.currency)).font(.title3.bold())
                        Text("each, roughly").font(.footnote).foregroundStyle(Color.muted)
                    }
                    .fixedSize()
                }
            }
            ForEach(idea.reasons, id: \.self) { reason in
                HStack(spacing: 10) {
                    Avatars(friends: reason.members.map { friends[$0] }, size: 30, most: 4, ring: .panel)
                    Text(reason.text).font(.callout)
                }
                .accessibilityElement(children: .combine)
            }
            Text("Worth knowing: \(idea.know)").font(.subheadline).foregroundStyle(Color.muted)
            HStack(spacing: 10) {
                if let place = trip.places.first(where: { $0.id == idea.placeId }) {
                    let mine = me.role == "organizer" || place.suggestedBy == me.id
                    SmallButton(title: "In the vote", look: .hot) { removing = place }
                        .disabled(!mine).accessibilityHint(mine ? "Takes it out of the vote" : "")
                } else {
                    SmallButton(title: "Add to vote") { store.addIdeas(trip, [idea]) }.accessibilityLabel("Add \(idea.name) to the vote")
                }
                Spacer(minLength: 0)
                Button("Report") { store.reportSuggestion(idea.id) }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Color.muted).frame(minHeight: 44).accessibilityLabel("Report the \(idea.name) suggestion")
            }
        }
        .padding(16).panel()
    }
}

// MARK: Parts

/// Buttons that wrap onto as many lines as they need
struct Chips: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = lay(subviews, proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.map(\.x).max() ?? 0, height: rows.last.map { $0.y } ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, tall: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > bounds.width { (x, y, tall) = (0, y + tall + spacing, 0) }
            view.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            tall = max(tall, size.height)
        }
    }

    /// The right and bottom edge of each button
    private func lay(_ subviews: Subviews, _ width: CGFloat) -> [CGPoint] {
        var x: CGFloat = 0, y: CGFloat = 0, tall: CGFloat = 0
        return subviews.map { view in
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { (x, y, tall) = (0, y + tall + spacing, 0) }
            x += size.width + spacing
            tall = max(tall, size.height)
            return CGPoint(x: x - spacing, y: y + tall)
        }
    }
}

extension View {
    /// Buttons that stay at the bottom while the page scrolls
    func footer<Buttons: View>(@ViewBuilder _ buttons: () -> Buttons) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) { buttons() }
                .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 8)
                .frame(maxWidth: .infinity).background { Color.sheet.ignoresSafeArea(edges: .bottom) }
        }
    }
}
