import os
import SwiftUI

struct TripsView: View {
    @Environment(Store.self) private var store
    @State private var path: [Route] = []
    @State private var sheet: Sheet?
    /// Room for the trip and a page next to each other
    @State private var wide = false
    @State private var width: CGFloat = 0
    /// How far the close button and its neighbors reach in from the left of a small window on an iPad
    @State private var windowButtons: CGFloat = 0
    @State private var now = Clock.now

    private enum Sheet: String, Identifiable { case create, join, notify; var id: String { rawValue } }

    var body: some View {
        HStack(spacing: 0) {
            // On a wide screen the trip stays at the left while one of its pages is open. The stack is the same in every shape, so folding keeps the page and what was typed.
            if hasPanel {
                // The panel lies over this, or over the map when no page is open
                if isBeside { Color.page.frame(width: panelWhole).ignoresSafeArea() }
            } else if wide, path.count > 1, case .trip(let id) = path[0], let trip = store.trip(id) {
                TripView(trip: trip, path: Binding { Array(path.prefix(1)) } set: { path = $0 })
                    .environment(\.pageBeside, path[1])
                    .frame(width: SidePanel.whole).background(Color.page)
            }
            NavigationStack(path: $path) {
                content(hasPanel ? .map : nil)
                    // Beside the buttons, but not one of them: anything in the bar without glass makes Apple's map put a frosted band under the bar
                    .overlay(alignment: .topLeading) {
                        Text("Trips").font(.largeTitle.bold()).foregroundStyle(Color.ink).fixedSize().accessibilityAddTraits(.isHeader)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .padding(.leading, windowButtons > 0 ? windowButtons + 10 : 16).alignmentGuide(.top) { $0[.bottom] + 12 }
                            .allowsHitTesting(false)
                            // Not in an "if", or it would lose its place above the page. On an iPad the panel has the title.
                            .opacity(hasPanel ? 0 : 1).accessibilityHidden(hasPanel)
                    }
                    .pageName("Trips")
                    .toolbar(hasPanel ? .hidden : .automatic, for: .navigationBar)
                    .toolbar {
                        // Your own picture and color, like the account button in Apple's apps. A plain person until your name has loaded.
                        if store.name.isEmpty {
                            ToolbarItem(placement: .topBarTrailing) { Button("Your account", systemImage: "person") { path = [.account] } }
                        } else {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button { path = [.account] } label: { Avatar(friend: store.me, size: 40) }
                                    .buttonStyle(.plain).accessibilityLabel("Your account")
                            }
                        }
                        ToolbarSpacer(.fixed, placement: .topBarTrailing)
                        ToolbarItem(placement: .topBarTrailing) {
                            addMenu
                        }
                    }
                    .navigationDestination(for: Route.self) { route in
                        Group {
                            switch route {
                            case .trip(let id): WithTrip(id: id, path: $path) { TripView(trip: $0, path: $path).environment(\.pane, hasPanel ? .map : nil) }
                            case .part(let id, let part): WithTrip(id: id, path: $path) { PartView(trip: $0, part: part, path: $path) }
                            case .tool(let id, let tool): WithTrip(id: id, path: $path) { ToolView(trip: $0, tool: tool, path: $path) }
                            case .people(let id): WithTrip(id: id, path: $path) { PeopleView(trip: $0) }
                            case .settle(let id): WithTrip(id: id, path: $path) { SettleView(trip: $0) }
                            case .account: AccountView()
                            case .notifications: PushSettingsView()
                            }
                        }
                        .modifier(Beside(on: hasPanel && (path.firstIndex(of: route) ?? first) == first && !isTrip(route)) { path = Array(path.prefix(first)) })
                    }
                    .task { await store.keepFresh() }
                    .eachMinute($now)
            }
        }
        .overlay(alignment: .topLeading) { if hasPanel { panel } }
        .background {
            Color.clear.onGeometryChange(for: CGFloat.self) { Device.isPad ? $0.containerCornerInsets.topLeading.width : 0 } action: { windowButtons = $0 }.ignoresSafeArea()
        }
        .environment(\.panelWhole, panelWhole)
        .environment(\.isRoomy, hasPanel && width - panelWhole >= 640)
        .onGeometryChange(for: Bool.self) { $0.isWide } action: { wide = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .sheet(item: $sheet) { which in
            switch which {
            case .create: TripForm(trip: nil) { path = [.trip($0)] }.asSheet().modifier(RoomyForm())
            case .join: JoinView { path = [.trip($0)] }.asSheet()
            case .notify: PushAskView()
            }
        }
        .task(id: asksAboutPush) { await askAboutPush() }
        .onChange(of: Push.shared.opened, initial: true) { openPush() }
        .onChange(of: path, initial: true) { Logger(subsystem: "tapped", category: "").notice("path \(String(describing: path), privacy: .public) opened \(String(describing: Push.shared.opened), privacy: .public) panel \(hasPanel) wide \(wide)") }
        .onChange(of: Push.shared.arrivals) { Task { await store.refresh(openTrip) } }
        .onChange(of: store.pendingCode, initial: true) { openInvite() }
        .onChange(of: store.startsTrip, initial: true) { openStart() }
        #if DEBUG
        .onAppear {
            // "-screen people" and so on, for checking one screen at a time with "-demo"
            switch UserDefaults.standard.string(forKey: "screen") {
            case nil, "trips", "tripsdrawn", "first", "age", "ageindia", "young", "name": break
            case "create", "ready", "badword": sheet = .create
            case "join": sheet = .join
            case "account", "look": path = [.account]
            case "notifications": path = [.account, .notifications]
            case "asknotify": (path, sheet) = ([.trip("demo")], .notify)
            case "people": path = [.trip("demo"), .people("demo")]
            case "settle", "pay", "upi", "payask", "paywait", "paydeclined": path = [.trip("demo"), .settle("demo")]
            case "allset": path = [.trip("lake")]
            case "picked": path = [.trip("lake"), .part("lake", .places)]
            case "square": path = [.trip("lake"), .part("lake", .costs)]
            case "ideas", "idea": path = [.trip("lake"), .part("lake", .things)]
            case "things": path = [.trip("demo"), .part("demo", .things)]
            case "nophotos", "photos", "addphoto": path = [.trip("demo"), .tool("demo", .photos)]
            case "bookings", "booking", "house": path = [.trip("demo"), .tool("demo", .bookings)]
            case "packing": path = [.trip("demo"), .tool("demo", .packing)]
            case "dateset": path = [.trip("lake"), .part("lake", .dates)]
            case "dates", "remind": path = [.trip("demo"), .part("demo", .dates)]
            case "costs", "cost": path = [.trip("demo"), .part("demo", .costs)]
            case "places", "suggest", "suggestideas", "suggested", "vote", "paused", "answer", "consent", "group", "searching", "matches": path = [.trip("demo"), .part("demo", .places)]
            default: path = [.trip("demo")]
            }
        }
        #endif
    }

    // MARK: iPad

    /// An iPad with room for it keeps a panel at the left: the trips, or the trip that is open
    private var hasPanel: Bool { Device.isPad && wide && store.trips != nil && openTrip.map { store.trip($0) != nil } != false }
    /// A little narrower on an upright iPad mini, so that the page beside it is as wide as on an iPhone
    private var panelWhole: CGFloat { width < 800 ? 344 : SidePanel.whole }
    /// Where the pages beside the panel start: the trip itself is in the panel
    private var first: Int { openTrip == nil ? 0 : 1 }
    private var isBeside: Bool { path.count > first }

    private func isTrip(_ route: Route) -> Bool { if case .trip = route { true } else { false } }

    @ViewBuilder private var panel: some View {
        Group {
            if let id = openTrip, let trip = store.trip(id) {
                TripView(trip: trip, path: Binding { Array(path.prefix(1)) } set: { path = $0 })
                    .environment(\.pageBeside, path.count > 1 ? path[1] : nil).id(id)
            } else {
                content(.panel)
            }
        }
        .environment(\.pane, .panel)
    }

    private var addMenu: some View {
        Menu("Add a trip", systemImage: "plus") {
            Button("Start a trip", systemImage: "map") { sheet = .create }
            Button("Join with a code", systemImage: "ticket") { sheet = .join }
        }
    }

    private var openTrip: String? { if case .trip(let id) = path.first { id } else { nil } }

    /// On a trip's own page, when Apple's question was never asked
    private var asksAboutPush: Bool { path.count == 1 && openTrip != nil && sheet == nil && Push.shared.permission == .notDetermined && !store.isDemo }

    /// A moment after the trip opens, so that the page is there first. Not over something that was opened in between.
    private func askAboutPush() async {
        guard asksAboutPush else { return }
        try? await Task.sleep(for: .seconds(1.2))
        guard !Task.isCancelled, asksAboutPush, !Screen.isCovered else { return }
        sheet = .notify
    }

    /// Goes to the page a tapped notification is about
    private func openPush() {
        guard let target = Push.shared.opened else { return }
        Logger(subsystem: "tapped", category: "").notice("open \(target.trip, privacy: .public) known \(store.trip(target.trip) != nil) covered \(Screen.isCovered)")
        Push.shared.opened = nil
        let covered = sheet != nil || Screen.isCovered
        sheet = nil
        if path != target.path { path = [] }
        Task {
            if target.isNews || store.trip(target.trip) == nil { await store.refresh(target.trip) }
            // Anything open over the page closes first
            if covered { try? await Task.sleep(for: .seconds(0.7)) }
            if store.trips != nil, store.trip(target.trip) == nil, !store.loadFailed { store.notice = "That trip isn't there anymore." } else { path = target.path }
        }
    }

    /// The widget's "Where to?" opens Start a trip over the trips. Anything open over another page has to close first.
    private func openStart() {
        guard store.startsTrip else { return }
        store.startsTrip = false
        guard sheet != .create else { return }
        let covered = sheet != nil || !path.isEmpty || Screen.isCovered
        (sheet, path) = (nil, [])
        Task {
            if covered { try? await Task.sleep(for: .seconds(0.7)) }
            sheet = .create
        }
    }

    /// An invite link opens over the trips. Anything open over another page has to close first.
    private func openInvite() {
        guard store.pendingCode != nil, sheet != .join else { return }
        guard !path.isEmpty else { sheet = .join; return }
        path = []
        Task {
            try? await Task.sleep(for: .seconds(0.7))
            if store.pendingCode != nil { sheet = .join }
        }
    }

    /// The trips on a map. On an iPad the list is in the panel and the map beside it.
    @ViewBuilder private func content(_ pane: Pane?) -> some View {
        if let trips = store.trips {
            MapPage(pins: pins(trips), zoom: 4.1, tap: open, street: drawnHome ? nil : StreetPlan(pins: pins(trips).map { StreetPin(id: $0.id, name: $0.name, lat: $0.lat, lon: $0.lon, cover: $0.cover, icons: ["mappin"], lead: $0.lead, named: $0.cover != nil) })) { _ in
                if pane == .panel {
                    PanelBar {
                        Text("Trips").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        Button { path = [.account] } label: {
                            if store.name.isEmpty { Label("Your account", systemImage: "person").glassEffect(.regular.interactive(), in: .circle) } else { Avatar(friend: store.me, size: 46) }
                        }
                        .accessibilityLabel("Your account")
                        addMenu.glassEffect(.regular.interactive(), in: .circle)
                    }
                    .padding(.trailing, -6).padding(.bottom, -4)
                }
                if trips.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Where to first?").heading()
                        Text("Start a trip and invite your friends, or join one with a code.").foregroundStyle(Color.muted)
                    }
                } else {
                    Text(plural(trips.count, "trip")).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                }
            } content: { _ in
                if trips.isEmpty {
                    VStack(spacing: 12) {
                        BigButton(title: "Start a trip") { sheet = .create }
                        BigButton(title: "Join with a code", look: .tint) { sheet = .join }
                    }
                } else {
                    let sorted = trips.soonestFirst(on: Day.string(now))
                    ForEach(sorted) { trip in
                        Button { path = [.trip(trip.id)] } label: { TripRow(trip: trip, now: now) }.buttonStyle(.plain)
                        if trip.id != sorted.last?.id { Rectangle().fill(Color.line).frame(height: 1) }
                    }
                }
            }
            .environment(\.pane, pane)
        } else {
            LoadingView().background(Color.land)
        }
    }

    /// Apple Maps needs a connection. Without one this page shows our own map, which is in the app.
    private var drawnHome: Bool {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "screen") == "tripsdrawn" { return true }
        #endif
        return !Connection.shared.isOnline
    }

    private func open(_ pin: String) {
        if let trip = store.trips?.first(where: { trip in trip.places.contains { $0.id == pin } }) { path = [.trip(trip.id)] }
    }

    /// Where every trip is going: a picture once the place is picked, dots while friends are still voting
    private func pins(_ trips: [Trip]) -> [MapPin] {
        trips.flatMap { trip in
            (trip.place.map { [$0] } ?? store.visiblePlaces(trip)).compactMap { place in
                guard let lat = place.lat, let lon = place.lon else { return nil }
                return MapPin(id: place.id, name: "\(place.name), \(trip.name)", lat: lat, lon: lon, cover: trip.place == nil ? nil : .of(trip.cover))
            }
        }
    }
}

private struct CloseSections: ViewModifier {
    func body(content: Content) -> some View { if Device.isPad { content.listSectionSpacing(.compact).contentMargins(.top, 0, for: .scrollContent) } else { content } }
}

/// The whole form in view on an iPad
struct RoomyForm: ViewModifier {
    func body(content: Content) -> some View { if Device.isPad { content.presentationSizing(TallForm()) } else { content } }
}

struct LoadingView: View {
    @Environment(Store.self) private var store

    var body: some View {
        VStack(spacing: 14) {
            if store.loadFailed {
                Text("Couldn't load your trips.").font(.headline)
                SmallButton(title: "Try again") { Task { await store.refresh() } }
            } else {
                ProgressView().controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Shows a screen about one trip and keeps it up to date while it's open. Goes back if the trip is gone.
private struct WithTrip<Content: View>: View {
    @Environment(Store.self) private var store
    let id: String
    @Binding var path: [Route]
    @ViewBuilder let content: (Trip) -> Content

    var body: some View {
        Group {
            if let trip = store.trip(id) { content(trip) } else { LoadingView().background(Color.land) }
        }
        .task { await store.keepFresh(id) }
        .onChange(of: store.trips != nil && store.trip(id) == nil) { _, gone in if gone { path = [] } }
    }
}

/// Starts a trip, or edits one.
struct TripForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let trip: Trip?
    var done: (String) -> Void = { _ in }
    @State private var name = ""
    @State private var cover = Cover.beach
    @State private var nights = 3
    @FocusState private var typing: Bool
    /// The new trip, once it is made: the sheet then shows its invite
    @State private var made: String?

    init(trip: Trip?, done: @escaping (String) -> Void = { _ in }) {
        self.trip = trip
        self.done = done
        if let trip {
            _name = State(initialValue: trip.name)
            _cover = State(initialValue: .of(trip.cover))
            _nights = State(initialValue: trip.nights)
        }
    }

    var body: some View {
        if let made, let trip = store.trip(made) {
            // Closing it any way, by the button or a swipe, goes to the trip
            TripReady(trip: trip) { dismiss() }.onDisappear { done(made) }
        } else {
            form
        }
    }

    private var form: some View {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return NavigationStack {
            List {
                // The trip as it will look, taking shape while you type and pick
                Section {
                    Picture(cover: cover).frame(height: 150)
                        .overlay { LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: UnitPoint(x: 0.5, y: 0.3), endPoint: .bottom) }
                        .overlay(alignment: .bottomLeading) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(clean.isEmpty ? "Your trip" : clean).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.7).opacity(clean.isEmpty ? 0.85 : 1)
                                Text(summary).font(.subheadline.weight(.semibold)).opacity(0.9)
                            }
                            .foregroundStyle(.white).padding(.horizontal, 18).padding(.bottom, 14)
                        }
                        .clipShape(.rect(cornerRadius: 26))
                        .animation(.easeInOut(duration: 0.25), value: cover)
                        .accessibilityElement(children: .ignore).accessibilityLabel("Preview: \(clean.isEmpty ? "Your trip" : clean), \(summary)")
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
                Section {
                    TextField("Trip name", text: $name, prompt: .hint("Name your trip")).submitLabel(.done).focused($typing)
                        .onChange(of: name) { name = String(name.prefix(40)) }
                } footer: {
                    if store.wordRefused { WordNote() }
                }
                .listRowBackground(Color.cell)
                Section("Pick a picture") {
                    // All ten at once, so none hides off the edge
                    // Not a lazy grid: in the sheet on an iPad it lost its second row
                    VStack(spacing: 10) {
                        ForEach([0, 5], id: \.self) { first in
                            HStack(alignment: .top, spacing: 8) {
                                ForEach(Cover.allCases[first..<first + 5]) { option in
                                    Button { cover = option } label: {
                                        VStack(spacing: 5) {
                                            Picture(cover: option).aspectRatio(1, contentMode: .fit).clipShape(.rect(cornerRadius: 16))
                                                .overlay { if option == cover { RoundedRectangle(cornerRadius: 20).strokeBorder(Color.onTint, lineWidth: 3).padding(-5) } }
                                            Text(option.label).font(.caption2.weight(option == cover ? .bold : .medium)).foregroundStyle(option == cover ? Color.ink : .muted)
                                                .lineLimit(1).minimumScaleFactor(0.7)
                                        }
                                        .frame(maxWidth: .infinity).contentShape(.rect)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(option.label).accessibilityAddTraits(option == cover ? .isSelected : [])
                                }
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                }
                .listRowBackground(Color.cell)
                Section {
                    HStack {
                        Text("How long?")
                        Spacer()
                        HStack(spacing: 0) {
                            Button("One night fewer", systemImage: "minus") { nights -= 1 }.frame(width: 44, height: 44).disabled(nights <= 0).opacity(nights <= 0 ? 0.35 : 1)
                            Text(length).font(.headline).monospacedDigit().frame(minWidth: 76)
                            Button("One night more", systemImage: "plus") { nights += 1 }.frame(width: 44, height: 44).disabled(nights >= 30).opacity(nights >= 30 ? 0.35 : 1)
                        }
                        .buttonStyle(.borderless).labelStyle(.iconOnly).font(.headline).foregroundStyle(Color.onTint).background(Color.tint, in: .capsule)
                        .accessibilityElement(children: .ignore).accessibilityLabel("How long").accessibilityValue(length)
                        .accessibilityAdjustableAction { nights = $0 == .increment ? min(30, nights + 1) : max(0, nights - 1) }
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(nights == 0 ? "Out and back the same day. You pick the day with your friends later." : "A rough guess is fine. You pick the dates with your friends later.")
                        if trip == nil { Text("Next: invite your friends with a code.").frame(maxWidth: .infinity, alignment: .center) }
                    }
                }
                .listRowBackground(Color.cell)
            }
            .modifier(CloseSections())
            .listPage(trip == nil ? "New trip" : "Edit trip").navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(trip == nil ? "Create" : "Save", action: save).fontWeight(.semibold).disabled(clean.isEmpty || store.busy)
                }
            }
        }
        .overlay(alignment: .top) { SheetNotice() }
        .clearsWordNote(name)
        // A new trip starts with its name, so the keyboard is ready
        .onAppear {
            #if DEBUG
            if UserDefaults.standard.string(forKey: "screen") == "ready" { made = "demo" }
            if UserDefaults.standard.string(forKey: "screen") == "badword" {
                name = "Beach week #$@!"
                Task { try? await Task.sleep(for: .seconds(1)); store.wordRefused = true }
            }
            if ProcessInfo.processInfo.arguments.contains("-demo") { return }
            #endif
            if trip == nil { typing = true }
        }
    }

    private var length: String { nights == 0 ? "Day trip" : plural(nights, "night") }

    private var summary: String {
        let people = trip?.people.count ?? 1
        return "\(length) · \(people == 1 ? "just you so far" : "\(people) people")"
    }

    private func save() {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if let trip {
            store.editTrip(trip, name: clean, cover: cover.rawValue, nights: nights) { dismiss() }
        } else {
            store.createTrip(name: clean, cover: cover.rawValue, nights: nights, currency: store.usualCurrency) { id in typing = false; made = id }
        }
    }
}

/// Right after a trip is made, one screen with one job: send the invite. It also says what comes next.
struct TripReady: View {
    let trip: Trip
    let close: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Picture(cover: .of(trip.cover)).frame(height: 230)
                    .overlay { LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: UnitPoint(x: 0.5, y: 0.35), endPoint: .bottom) }
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Your trip is ready").font(.subheadline.weight(.semibold)).opacity(0.9)
                            Text(trip.name).font(.system(.largeTitle, weight: .bold)).tracking(-0.6).lineLimit(2).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(.white).padding(.horizontal, 24).padding(.bottom, 18)
                        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                    }
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("First, bring your friends in").font(.title3.bold())
                        Text("Send them this code. They join with it and you plan together.").font(.subheadline).foregroundStyle(Color.muted)
                    }
                    CodeBoxes(code: trip.inviteCode)
                    ShareLink(item: trip.invite) { BigLabel(title: "Share invite", icon: "square.and.arrow.up") }.pill(.go)
                    Text("THEN, TOGETHER").font(.footnote.weight(.semibold)).foregroundStyle(Color.muted).padding(.top, 10).accessibilityAddTraits(.isHeader)
                    step(1, "Pick dates", "that work for everyone")
                    step(2, "Pick a place", "by voting")
                    step(3, "Plan and split", "things to do and costs")
                    Button(action: close) { Text("Go to the trip").font(.headline).foregroundStyle(Color.onTint).frame(maxWidth: .infinity, minHeight: 50).contentShape(.rect) }
                        .buttonStyle(.plain).padding(.top, 8)
                }
                .foregroundStyle(Color.ink)
                .frame(maxWidth: 620, alignment: .leading).frame(maxWidth: .infinity)
                .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 24)
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(Color.sheet)
        .presentationBackground(Color.sheet)
    }

    private func step(_ number: Int, _ title: String, _ rest: String) -> some View {
        HStack(spacing: 12) {
            Text("\(number)").font(.subheadline.bold()).foregroundStyle(Color.onTint).frame(width: 30, height: 30).background(Color.tint, in: .circle)
            Text("\(Text(title).fontWeight(.semibold)) \(Text(rest).foregroundStyle(Color.muted))").font(.callout)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Problems shown inside a sheet, which would otherwise cover the message.
struct SheetNotice: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let notice = store.notice {
            Text(notice).font(.headline).foregroundStyle(Color.ink)
                .padding(.horizontal, 22).padding(.vertical, 13)
                .background(Color.card, in: .rect(cornerRadius: 24)).shadow(radius: 10, y: 4)
                .padding(.horizontal, 20).padding(.top, 60)
        }
    }
}

struct JoinView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let done: (String) -> Void
    @State private var code = ""
    @State private var found: TripPreview?
    @State private var looking = false
    @State private var wrong: String?
    /// The code couldn't be checked, so it may still be right
    @State private var failed = false
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            PanelPage {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Got a code?").heading()
                    Text("Type or paste the 6 characters your friend sent you.").foregroundStyle(Color.muted)
                }
                CodeBoxes(code: code)
                    .overlay {
                        // The real text field sits invisibly on top of the boxes. It has no title, because the title would show in gray over the empty boxes.
                        // Cleaned as it's set: doing that afterwards lost letters typed quickly in lowercase
                        TextField("", text: Binding { code } set: { code = InviteCode.clean($0) }).accessibilityLabel("Invite code")
                            .textInputAutocapitalization(.characters).autocorrectionDisabled().focused($typing)
                            .foregroundStyle(.clear).tint(.clear).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(.rect)
                    }
                if let found {
                    VStack(alignment: .leading, spacing: 0) {
                        Picture(cover: .of(found.cover)).frame(height: 150)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(found.name).font(.title2.bold())
                            Text(alreadyIn(found.memberNames)).font(.subheadline).foregroundStyle(Color.muted)
                        }
                        .padding(18)
                    }
                    .panel().clipShape(.rect(cornerRadius: 24))
                    BigButton(title: "Join trip", busy: store.busy) {
                        store.join(code) { id in dismiss(); done(id) }
                    }
                } else if looking {
                    ProgressView().frame(maxWidth: .infinity)
                } else if let wrong {
                    Text(wrong).font(.headline).foregroundStyle(Color.danger)
                    if failed { BigButton(title: "Try again", look: .tint) { Task { await look() } } }
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .overlay(alignment: .top) { SheetNotice() }
        .onAppear {
            if store.pendingCode == nil { typing = true }
            #if DEBUG
            if UserDefaults.standard.string(forKey: "screen") == "join" {
                (code, typing) = ("SPRNG7", false)
                found = TripPreview(name: "Spring getaway", cover: "countryside", nights: 3, memberNames: ["Maya", "Dev", "Sofia", "Mia"])
            }
            #endif
        }
        // Also when a second link is tapped while this is open
        .onChange(of: store.pendingCode, initial: true) { if let pending = store.pendingCode { (code, typing) = (pending, false); store.pendingCode = nil } }
        .task(id: code) { await look() }
    }

    private func look() async {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") { return }
        #endif
        (found, wrong, failed) = (nil, nil, false)
        guard code.count == 6 else { return }
        looking = true
        defer { looking = false }
        do {
            let trip = try await API.preview(code)
            guard !Task.isCancelled else { return }
            found = trip
            if trip == nil { wrong = "That code doesn't match a trip. Check it with your friend." } else { typing = false }
        } catch {
            if !Task.isCancelled { (wrong, failed) = (store.explain(error), true) }
        }
    }

    private func alreadyIn(_ names: [String]) -> String {
        switch names.count {
        case 0: ""
        case 1: "\(names[0]) is already in"
        case 2...4: "\(names.dropLast().joined(separator: ", ")) and \(names.last ?? "") are already in"
        default: "\(names.prefix(3).joined(separator: ", ")) and \(names.count - 3) more are already in"
        }
    }
}

/// An invite code, one character to a box
struct CodeBoxes: View {
    let code: String

    var body: some View {
        let letters = code.map(String.init)
        HStack(spacing: 7) {
            ForEach(0..<6, id: \.self) { i in
                Text(i < letters.count ? letters[i] : " ").font(.system(size: 28, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 62).background(Color.field, in: .rect(cornerRadius: 16))
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Invite code").accessibilityValue(letters.joined(separator: " "))
    }
}

/// Your account, in groups of rows like the iPhone's own Settings
struct AccountView: View {
    @Environment(Store.self) private var store
    @State private var name = ""
    @State private var look = Look()
    @State private var choosing = false
    @State private var deleting = false

    private var blockedPeople: [Member] {
        var seen = Set<String>()
        return (store.trips ?? []).flatMap(\.everyone).filter { $0.userId.map { store.blocked.contains($0) && seen.insert($0).inserted } ?? false }
    }

    private var me: Friend { store.me(name: name.isEmpty ? store.name : name, look: look) }

    var body: some View {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let changed = !clean.isEmpty && (clean != store.name || look != store.look)
        List {
            Section {
                VStack(spacing: 6) {
                    Avatar(friend: me, size: 84).accessibilityHidden(true)
                    Button("Change") { choosing = true }.buttonStyle(.borderless).font(.subheadline.weight(.semibold)).foregroundStyle(Color.onTint)
                        .frame(minHeight: 44).accessibilityLabel("Change your picture")
                }
                .frame(maxWidth: .infinity)
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            Section {
                HStack(spacing: 12) {
                    Text("Name").foregroundStyle(Color.muted).accessibilityHidden(true)
                    TextField("Your name", text: $name).textContentType(.name).submitLabel(.done)
                        .onChange(of: name) { name = String(name.prefix(40)) }
                }
            } footer: {
                if store.wordRefused { WordNote() } else { Text("Your friends see this name and picture on every trip.") }
            }
            .listRowBackground(Color.cell)
            if !blockedPeople.isEmpty {
                Section("Blocked people") {
                    ForEach(blockedPeople) { person in
                        HStack {
                            Text(person.name)
                            Spacer()
                            Button("Unblock") { if let id = person.userId { store.unblock(id) } }.buttonStyle(.borderless).fontWeight(.semibold).foregroundStyle(Color.onTint)
                        }
                    }
                }
                .listRowBackground(Color.cell)
            }
            Section {
                NavigationLink(value: Route.notifications) { Text("Notifications").foregroundStyle(Color.ink) }
            }
            .listRowBackground(Color.cell)
            // Shares the app itself. Inviting someone to a trip is on the trip.
            Section {
                ShareLink(item: URL(string: "https://www.togetherwhere.com")!, message: Text("Plan our next trip with me on Togetherwhere. We pick the dates and the place together and split the costs.")) {
                    HStack(spacing: 12) {
                        Image(systemName: "square.and.arrow.up").font(.body.weight(.semibold)).foregroundStyle(Color.onTint).frame(width: 30, height: 30)
                            .background(Color.tint, in: .rect(cornerRadius: 9)).accessibilityHidden(true)
                        Text("Invite friends").foregroundStyle(Color.ink)
                        Spacer()
                    }
                    .contentShape(.rect)
                }
            } footer: {
                Text("Send friends a link to get Togetherwhere.")
            }
            .listRowBackground(Color.cell)
            Section {
                webLink("Help", "help")
                webLink("Terms of use", "terms")
                webLink("Privacy policy", "privacy")
            }
            .listRowBackground(Color.cell)
            Section {
                Button("Sign out") { store.signOut() }.foregroundStyle(Color.onTint)
                Button("Delete account") { deleting = true }.foregroundStyle(Color.danger)
            } footer: {
                Text("Map data from Natural Earth, drawn with MapLibre. Place names from GeoNames (CC BY 4.0).").padding(.top, 14)
            }
            .listRowBackground(Color.cell)
        }
        .listPage("Your account").navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { store.saveAccount(name: clean, look: look) }.fontWeight(.semibold).disabled(!changed || store.busy)
            }
        }
        .sheet(isPresented: $choosing) { LookPicker(look: $look, name: name.isEmpty ? store.name : name) }
        .deletesAccount(asking: $deleting)
        .clearsWordNote(name)
        .onChange(of: store.name, initial: true) { name = store.name }
        .onChange(of: store.look, initial: true) { look = store.look }
        #if DEBUG
        .onAppear { if UserDefaults.standard.string(forKey: "screen") == "look" { choosing = true } }
        #endif
    }

    private func webLink(_ title: String, _ page: String) -> some View {
        Link(destination: URL(string: "https://www.togetherwhere.com/\(page)")!) {
            HStack {
                Text(title).foregroundStyle(Color.ink)
                Spacer()
                Image(systemName: "arrow.up.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted).accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
    }
}

/// A little picture and a color to stand for you. Tapping the chosen picture again goes back to your letter.
struct LookPicker: View {
    @Binding var look: Look
    /// For the letter, while no picture is chosen
    let name: String
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // The title, Done and the colors stay put while the pictures scroll between them
        VStack(spacing: 0) {
            ZStack {
                Text("Pick a picture").font(.headline).accessibilityAddTraits(.isHeader)
                Button("Done") { dismiss() }.fontWeight(.semibold).foregroundStyle(Color.onTint)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 4)
            // How you'll look, changing with every tap
            Avatar(friend: store.me(name: name, look: look), size: 72).padding(.bottom, 12)
                .accessibilityLabel("Preview").animation(.snappy(duration: 0.2), value: look)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 8) {
                    ForEach(Look.pictures) { picture in
                        let chosen = look.picture == picture.id
                        Button { look.picture = chosen ? nil : picture.id } label: {
                            Text(picture.emoji).font(.system(size: 30)).frame(maxWidth: .infinity, minHeight: 48)
                                .background(chosen ? Color.tint : .clear, in: .rect(cornerRadius: 14)).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityLabel(picture.name).accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 6)
            }
            Divider()
            HStack(spacing: 0) {
                ForEach(Look.colors) { color in
                    let chosen = (look.color ?? "sun") == color.id
                    Button { look.color = color.id } label: {
                        Circle().fill(Color(color.hex)).frame(width: 36, height: 36)
                            .overlay { if chosen { Circle().strokeBorder(Color.onTint, lineWidth: 3).padding(-5) } }
                            .frame(maxWidth: .infinity, minHeight: 56).contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityLabel(color.name).accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 4)
        }
        .foregroundStyle(Color.ink)
        // As tall as everything in it, so no empty space is left below. A shorter screen gets what fits, and the pictures scroll.
        .presentationDetents([.height(620)])
        // Solid, or the page behind shows through as a glow
        .presentationBackground(Color.sheet)
    }
}
