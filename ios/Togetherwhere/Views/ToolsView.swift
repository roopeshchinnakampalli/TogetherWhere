import MapKit
import SwiftUI
import UniformTypeIdentifiers

/// The pages behind the four tiles on a trip
enum Tool: String, Hashable { case chat, photos, bookings, packing }

struct ToolView: View {
    @Environment(Store.self) private var store
    let trip: Trip
    let tool: Tool
    @Binding var path: [Route]

    var body: some View {
        let friends = Friends(trip, me: store.userId)
        if let me = trip.me(store.userId) {
            Group {
                switch tool {
                case .chat: EmptyView()   // a sheet on the trip
                case .photos: PhotosView(trip: trip, friends: friends, me: me)
                case .bookings: BookingsView(trip: trip, friends: friends, me: me)
                case .packing: PackingView(trip: trip, friends: friends, me: me)
                }
            }
            // Bookings is a map with its name on the card
            .navigationBarTitleDisplayMode(tool == .bookings || Device.isPad ? .inline : .large)
        }
    }
}

/// Four tiles under the trip's name
struct ToolTiles: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.pageBeside) private var pageBeside
    let trip: Trip
    let open: (Tool) -> Void

    var body: some View {
        let needed = store.shown(trip, trip.packing).count { $0.broughtBy == nil }
        // Two rows when the phone's text is large, so the names fit
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: textSize > .xxLarge ? 2 : 4), spacing: 9) {
            tile("Chat", "ellipsis.bubble") {
                // Straight to the group once its link is there
                if let link = trip.chatUrl.flatMap(URL.init) { openURL(link) } else { open(.chat) }
            }
            tile("Photos", "photo", .photos) { open(.photos) }
            tile("Bookings", "airplane", .bookings) { open(.bookings) }
            tile("Packing", "backpack", .packing) { open(.packing) }
                .overlay(alignment: .topTrailing) {
                    if needed > 0 {
                        Text("\(needed)").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.onHot)
                            .padding(.horizontal, 5).frame(minWidth: 20, minHeight: 20).background(Color.hot, in: .capsule)
                            .overlay { Capsule().strokeBorder(Color.tint, lineWidth: 2).padding(-2) }
                            .padding(7).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .accessibilityValue(needed > 0 ? "\(needed) still needed" : "")
        }
    }

    private func tile(_ title: String, _ icon: String, _ tool: Tool? = nil, action: @escaping () -> Void) -> some View {
        // Marked while its page is open beside the trip
        let shown = tool != nil && pageBeside == tool.map { Route.tool(trip.id, $0) }
        return Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 21, weight: .semibold)).foregroundStyle(Color.onTint).frame(height: 26)
                Text(title).font(.footnote.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 72)
            .background(Color.tint, in: .rect(cornerRadius: 20)).contentShape(.rect)
            .overlay { if shown { RoundedRectangle(cornerRadius: 20).strokeBorder(Color.go, lineWidth: 2.5) } }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(shown ? .isSelected : [])
    }
}

// MARK: Pieces

/// A row of choices, one of them on
struct Segments<Value: Hashable>: View {
    let label: String
    let options: [(value: Value, title: String, icon: String?)]
    @Binding var chosen: Value

    var body: some View {
        HStack(spacing: 8) {
            ForEach(options, id: \.value) { option in
                let on = option.value == chosen
                Button { chosen = option.value } label: {
                    HStack(spacing: 6) {
                        if let icon = option.icon { Image(systemName: icon).font(.footnote.weight(.semibold)).accessibilityHidden(true) }
                        Text(option.title).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(on ? Color.white : .ink)
                    .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 48)
                    .background(on ? Color.chosen : .field, in: .rect(cornerRadius: 18)).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(label)
    }
}

/// A row with a link in it. Paste shows only while there is something to paste, then a button that clears the link.
private struct LinkRow: View {
    @Environment(\.scenePhase) private var phase
    @Binding var text: String
    /// Off when the page has a big Paste button of its own
    var pastes = true
    @State private var canPaste = false

    var body: some View {
        FormRow("Link") {
            HStack(spacing: 6) {
                TextField("Link", text: $text, prompt: .hint("Paste or type it"))
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.done)
                if !text.isEmpty {
                    Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.muted).frame(width: 44, height: 44).contentShape(.rect) }
                        .buttonStyle(.plain).padding(.trailing, -12).accessibilityLabel("Clear the link")
                } else if canPaste, pastes {
                    PasteControl { text = WebLink.find(in: $0) ?? $0 }.fixedSize().padding(.trailing, -8)
                }
            }
        }
        .onAppear(perform: look)
        .onChange(of: phase) { look() }
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in look() }
    }

    /// Asks only what kind of thing was copied, so iPhone doesn't ask for permission
    private func look() { canPaste = UIPasteboard.general.hasStrings || UIPasteboard.general.hasURLs }
}

/// A row in a form: what it is, then a place to fill it in
private struct FormRow<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) { (self.title, self.content) = (title, content()) }

    var body: some View {
        HStack(spacing: 12) {
            Text(title).frame(minWidth: 72, alignment: .leading).accessibilityHidden(true)
            content
        }
        .frame(minHeight: 44)
    }
}

/// Apple's own Paste button. It pastes without a question, and unlike SwiftUI's it can be as tall and wide as it needs to be.
private struct PasteControl: UIViewRepresentable {
    /// A main button across the page
    var wide = false
    let onPaste: (String) -> Void

    func makeCoordinator() -> Receiver { Receiver() }

    func makeUIView(context: Context) -> UIPasteControl {
        let look = UIPasteControl.Configuration()
        look.displayMode = wide ? .iconAndLabel : .labelOnly
        look.cornerStyle = .capsule
        look.baseBackgroundColor = UIColor(wide ? Color.go : .chosen)
        look.baseForegroundColor = wide ? UIColor(Color.onGo) : .white
        let control = UIPasteControl(configuration: look)
        control.target = context.coordinator
        return control
    }

    func updateUIView(_ control: UIPasteControl, context: Context) { context.coordinator.onPaste = onPaste }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIPasteControl, context: Context) -> CGSize? {
        let size = uiView.intrinsicContentSize
        return wide ? CGSize(width: proposal.width ?? 320, height: 54) : CGSize(width: max(size.width, 76), height: 44)
    }

    final class Receiver: UIResponder {
        var onPaste: (String) -> Void = { _ in }

        override init() {
            super.init()
            pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.url.identifier, UTType.plainText.identifier])
        }

        override func paste(itemProviders: [NSItemProvider]) {
            guard let item = itemProviders.first else { return }
            if item.canLoadObject(ofClass: URL.self) {
                _ = item.loadObject(ofClass: URL.self) { link, _ in Task { @MainActor in self.take(link?.absoluteString) } }
            } else {
                _ = item.loadObject(ofClass: String.self) { words, _ in Task { @MainActor in self.take(words) } }
            }
        }

        private func take(_ found: String?) { if let found { onPaste(found) } }
    }
}

/// Whoever added something, on the corner of its icon
private struct Badge: View {
    let icon: String
    let friend: Friend

    var body: some View {
        RowIcon(icon: icon, size: 48)
            .overlay(alignment: .bottomTrailing) { Avatar(friend: friend, size: 24, ring: .cell).offset(x: 6, y: 4) }
            .accessibilityHidden(true)
    }
}

/// Cancel and the one main button at the top of a form that comes up from the bottom
private struct FormButtons: ToolbarContent {
    let action: String
    let ready: Bool
    let busy: Bool
    let close: () -> Void
    let save: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark", action: close) }
        ToolbarItem(placement: .confirmationAction) {
            if busy { ProgressView() } else { Button(action, action: save).buttonStyle(.glassProminent).disabled(!ready) }
        }
    }
}

private struct Chevron: View {
    var body: some View { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted).accessibilityHidden(true) }
}

// MARK: Chat

/// An app a group can chat in, and where its invite link is
struct ChatApp: Hashable, Identifiable {
    let name: String
    let how: String
    var opens = ""
    var site = ""
    var id: String { name }

    static let all = [
        ChatApp(name: "WhatsApp", how: "In WhatsApp, open the group's info, choose Invite via link, then Copy link.", opens: "whatsapp://", site: "https://www.whatsapp.com/download"),
        ChatApp(name: "Telegram", how: "In Telegram, open the group's info, then copy its invite link.", opens: "tg://", site: "https://telegram.org/apps"),
        ChatApp(name: "Signal", how: "In Signal, open the group's settings, turn on Group link, then copy it.", opens: "sgnl://", site: "https://signal.org/download/"),
    ]
    static let other = ChatApp(name: "Another app", how: "In your group's app, look for the group's invite link and copy it.")
}

/// Picks the app the group chats in, then adds the group's link one short step at a time
struct ChatSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let trip: Trip
    @State private var path: [ChatApp] = []
    @State private var detent = Self.short
    @State private var texting = false

    private static let short = PresentationDetent.fraction(0.66)

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    ForEach(ChatApp.all) { app in row(app) }
                    row(.other)
                } header: {
                    Text("Where does your group chat?").font(.title2.bold()).foregroundStyle(Color.ink).textCase(nil).padding(.leading, -4).padding(.bottom, 4)
                }
                .listRowBackground(Color.cell)
                Section("No group link needed") {
                    Button { if GroupText.isPossible { texting = true } else { store.notice = "This \(Device.isPad ? "iPad" : "phone") can't send texts" } } label: {
                        HStack(spacing: 13) {
                            RowIcon(icon: "ellipsis.message")
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Messages").font(.body.weight(.medium)).foregroundStyle(Color.ink)
                                Text("Start a new group text").font(.subheadline).foregroundStyle(Color.muted)
                            }
                            Spacer(minLength: 0)
                            Chevron()
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                .listRowBackground(Color.cell)
                if trip.chatUrl != nil {
                    Section { Button("Remove the chat link", role: .destructive) { store.setChatLink(trip, nil) { dismiss() } }.foregroundStyle(Color.danger) }
                        .listRowBackground(Color.cell)
                }
            }
            .listPage("Group chat").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
            .navigationDestination(for: ChatApp.self) { ChatLink(trip: trip, app: $0) { dismiss() } }
        }
        .presentationDetents([Self.short, .large], selection: $detent).presentationDragIndicator(.visible)
        .onChange(of: path) { detent = path.isEmpty ? Self.short : .large }
        .overlay(alignment: .top) { SheetNotice() }
        .sheet(isPresented: $texting) { GroupText(text: trip.invite).ignoresSafeArea() }
        #if DEBUG
        .onAppear { if let screen = UserDefaults.standard.string(forKey: "screen"), screen.hasPrefix("chat"), screen != "chat" { path = [ChatApp.all[0]] } }
        #endif
    }

    private func row(_ app: ChatApp) -> some View {
        NavigationLink(value: app) {
            HStack(spacing: 13) {
                ServiceIcon(service: app.name, symbol: "link")
                Text(app.name).font(.body.weight(.medium))
            }
            .frame(minHeight: 44)
        }
    }
}

/// One page whose big button is always the next thing to do: open the app, paste the link, add it
private struct ChatLink: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    let trip: Trip
    let app: ChatApp
    let done: () -> Void
    @State private var text = ""
    @State private var copied = false

    var body: some View {
        let link = WebLink.find(in: text)
        List {
            Section {
                LinkRow(text: $text, pastes: false)
            } header: {
                VStack(spacing: 6) {
                    ServiceIcon(service: app.name, symbol: "link", size: 76).padding(.bottom, 12)
                    Text(link != nil ? "Ready to add" : copied ? "Link copied" : "Copy your group's link").font(.title2.bold()).foregroundStyle(Color.ink)
                    Text(link != nil ? "Everyone on the trip can then open the group from Chat."
                         : copied ? "Paste it to add your group." : app.how).font(.body).foregroundStyle(Color.muted)
                }
                .textCase(nil).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 20)
            } footer: {
                if !text.isEmpty, link == nil { Text("That isn't a link yet. It starts with https://").foregroundStyle(Color.danger) }
            }
            .listRowBackground(Color.cell)
        }
        .listPage(app.name).navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                if link != nil || !text.isEmpty {
                    BigButton(title: "Add for everyone", busy: store.busy) { if let link { store.setChatLink(trip, link, done: done) } }.disabled(link == nil)
                } else if copied {
                    if !app.opens.isEmpty { Button("Open \(app.name) again", action: open).font(.headline).foregroundStyle(Color.onTint).frame(maxWidth: .infinity, minHeight: 48) }
                    PasteControl(wide: true) { text = WebLink.find(in: $0) ?? $0 }
                } else if !app.opens.isEmpty {
                    BigButton(title: "Open \(app.name)", icon: "arrow.up.right", action: open)
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 12)
        }
        .onAppear {
            look()
            #if DEBUG
            if UserDefaults.standard.string(forKey: "screen") == "chatadd" { text = "https://chat.whatsapp.com/Kd82h" }
            #endif
        }
        .onChange(of: phase) { look() }
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in look() }
    }

    /// Whether something like a link was copied. This doesn't read it, so iPhone doesn't ask for permission.
    private func look() {
        if UIPasteboard.general.hasURLs { copied = true; return }
        guard UIPasteboard.general.hasStrings else { copied = false; return }
        UIPasteboard.general.detectPatterns(for: [.probableWebURL]) { @Sendable found in
            let isLink = (try? found.get())?.contains(.probableWebURL) == true
            Task { @MainActor in copied = isLink }
        }
    }

    private func open() {
        guard let there = URL(string: app.opens), let site = URL(string: app.site) else { return }
        openURL(there) { opened in if !opened { openURL(site) } }
    }
}

// MARK: Photos

private struct PhotosView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    let trip: Trip
    let friends: Friends
    let me: Member
    @State private var adding = false

    var body: some View {
        let albums = store.shown(trip, trip.photos).sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
        List {
            if !albums.isEmpty {
                Section { ForEach(albums) { row($0) } } footer: { Text("Swipe left on yours to remove it. Photos stay in their own albums.") }
                    .listRowBackground(Color.cell)
            }
        }
        .listPage("Photos")
        .overlay {
            if albums.isEmpty {
                ContentUnavailableView {
                    Label("No albums yet", systemImage: "photo.on.rectangle.angled")
                } description: {
                    Text("Make a shared album in Google Photos, iCloud or anywhere else, then add its link here.")
                } actions: {
                    SmallButton(title: "Add photo link") { adding = true }
                }
            }
        }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Add photo link", systemImage: "plus") { adding = true } } }
        .sheet(isPresented: $adding) { AddPhotosView(trip: trip, me: me) }
        #if DEBUG
        .onAppear { if UserDefaults.standard.string(forKey: "screen") == "addphoto" { adding = true } }
        #endif
    }

    private func row(_ album: PhotoLink) -> some View {
        let service = WebLink.service(album.url), who = friends[album.addedBy]
        let canRemove = album.addedBy == me.id || me.role == "organizer"
        return Button { if let link = URL(string: album.url) { openURL(link) } } label: {
            HStack(spacing: 14) {
                ServiceIcon(service: service, size: 48)
                VStack(alignment: .leading, spacing: 1) {
                    Text(album.name).font(.body.weight(.medium)).foregroundStyle(Color.ink).lineLimit(2)
                    Text("\(who.name), on \(service)").font(.subheadline).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 0)
                Avatar(friend: who, size: 28).accessibilityHidden(true)
                Chevron()
            }
            .multilineTextAlignment(.leading).padding(.vertical, 3).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityHint("Opens the album")
        .swipeActions(edge: .trailing) { if canRemove { Button("Remove", systemImage: "trash", role: .destructive) { store.deletePhotos(trip, album) } } }
        .contextMenu {
            Button("Copy link", systemImage: "doc.on.doc") { UIPasteboard.general.string = album.url; store.notice = "Link copied" }
            if canRemove { Button("Remove", systemImage: "trash", role: .destructive) { store.deletePhotos(trip, album) } }
        }
    }
}

private struct AddPhotosView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let trip: Trip
    let me: Member
    @State private var text = ""
    @State private var name = ""

    var body: some View {
        let link = WebLink.find(in: text)
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        NavigationStack {
            Form {
                Section {
                    if let link {
                        HStack(spacing: 13) {
                            ServiceIcon(service: WebLink.service(link), size: 34)
                            Text(WebLink.service(link)).fontWeight(.medium)
                        }
                    }
                    LinkRow(text: $text)
                    FormRow("Name") {
                        TextField("Name", text: $name, prompt: .hint("Beach day")).submitLabel(.done).onChange(of: name) { name = String(name.prefix(60)) }
                    }
                } footer: {
                    if store.wordRefused {
                        WordNote()
                    } else if !text.isEmpty, link == nil {
                        Text("That isn't a link yet. It starts with https://").foregroundStyle(Color.danger)
                    } else {
                        Text("Turn on link sharing in the album so your friends can open it. Anyone with the link can see the photos.")
                    }
                }
                .listRowBackground(Color.cell)
            }
            .listPage("Add photo link").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                FormButtons(action: "Add", ready: link != nil && !clean.isEmpty, busy: store.busy, close: { dismiss() }) {
                    if let link { store.addPhotos(trip, me, name: clean, link: link) { dismiss() } }
                }
            }
        }
        .overlay(alignment: .top) { SheetNotice() }
        .clearsWordNote(name)
        #if DEBUG
        .onAppear { if store.isDemo { (text, name) = ("https://photos.app.goo.gl/b3Lk9", "Beach day") } }
        #endif
    }
}

// MARK: Bookings

extension Booking.Kind {
    var label: String { rawValue.capitalized }
    var icon: String { switch self { case .stay: "bed.double.fill"; case .flight: "airplane"; case .car: "car.fill"; case .other: "ticket.fill" } }
    var example: String { switch self { case .stay: "Cabin by the lake"; case .flight: "Flight there"; case .car: "Van from the airport"; case .other: "Concert tickets" } }
}

/// The bookings on a street map, with a card that lists them or shows the one that was tapped
private struct BookingsView: View {
    @Environment(Store.self) private var store
    let trip: Trip
    let friends: Friends
    let me: Member
    @Environment(\.isBeside) private var isBeside
    @State private var editing: Booking?
    @State private var open: String?
    private let finder = PlaceFinder.shared

    private var blank: Booking {
        let start = trip.startDate ?? store.sums[trip.id]?.bestDates.first?.start ?? Day.string(.now)
        return Booking(addedBy: me.id, kind: .stay, name: "", startDay: start, endDay: Day.adding(trip.nights, to: start), everyone: true)
    }

    var body: some View {
        let bookings = store.shown(trip, trip.bookings).sorted { ($0.startDay, $0.startTime ?? "", $0.id) < ($1.startDay, $1.startTime ?? "", $1.id) }
        let booking = bookings.first { $0.id == open }
        let way = way(bookings)
        let drive = way.flatMap { finder.drives[$0.key] }
        MapPage(pins: [], tap: { key in open = bookings.first { $0.spotKey == key }?.id ?? open }, street: plan(bookings, booking, drive)) { _ in
            if let booking {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(booking.name).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Text("\(booking.kind.label), \(booking.when)").foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 0)
                    Button("Close", systemImage: "xmark") { open = nil }.labelStyle(.iconOnly).font(.body.weight(.bold)).foregroundStyle(Color.muted)
                        .frame(width: 44, height: 44).background(Color.field, in: .circle)
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bookings").heading()
                    Text(drive.flatMap { drive in way.map { "Drive to \($0.to.name): \(drive.leg.summary)" } } ?? "Stays, flights and cars, for everyone or just for you.").foregroundStyle(Color.muted)
                }
            }
        } content: { _ in
            if let booking {
                detail(booking)
            } else if bookings.isEmpty {
                Text("Add where you stay and how you get there. With an address, a booking shows on the map.").foregroundStyle(Color.muted)
                BigButton(title: "Add booking", icon: "plus") { editing = blank }
            } else {
                VStack(spacing: 0) {
                    ForEach(bookings) { booking in
                        row(booking)
                        if booking.id != bookings.last?.id { Rectangle().fill(Color.line).frame(height: 1) }
                    }
                }
            }
        }
        .pageName("Bookings")
        // The card has its own way back to the list
        .navigationBarBackButtonHidden(booking != nil || isBeside)
        .toolbar {
            if booking == nil { ToolbarItem(placement: .topBarTrailing) { Button("Add booking", systemImage: "plus") { editing = blank } } }
        }
        .sheet(item: $editing) { BookingForm(trip: trip, booking: $0) }
        .task(id: bookings.compactMap(\.spotKey)) { await locate(bookings) }
        #if DEBUG
        .onAppear {
            let screen = UserDefaults.standard.string(forKey: "screen")
            if screen == "booking" { editing = trip.bookings.first { $0.kind == .flight } }
            if screen == "house" { open = trip.bookings.first { $0.kind == .stay }?.id }
        }
        #endif
    }

    /// From where the group arrives to where it stays, once both have an address
    private func way(_ bookings: [Booking]) -> (key: String, from: Booking, to: Booking)? {
        guard let from = bookings.first(where: { $0.kind != .stay && $0.spotKey != nil }), let to = bookings.first(where: { $0.kind == .stay && $0.spotKey != nil }),
              let a = from.spotKey, let b = to.spotKey, a != b else { return nil }
        return ("way:\(a)>\(b)", from, to)
    }

    /// One pin for each address, with a symbol for every booking there
    private func plan(_ bookings: [Booking], _ open: Booking?, _ drive: Drive?) -> StreetPlan {
        var pins: [StreetPin] = []
        for booking in bookings {
            guard let key = booking.spotKey, let spot = finder.spot(key) else { continue }
            let stay = booking.kind == .stay
            if let i = pins.firstIndex(where: { $0.id == key }) {
                if !pins[i].icons.contains(booking.kind.icon) { pins[i].icons.append(booking.kind.icon) }
                pins[i].lead = pins[i].lead || stay
            } else {
                pins.append(StreetPin(id: key, name: stay ? booking.name : finder.items[key]?.name ?? booking.name, lat: spot.latitude, lon: spot.longitude, icons: [booking.kind.icon], lead: stay, named: true))
            }
        }
        let focus = open?.spotKey.flatMap { key in pins.contains { $0.id == key } ? key : nil }
        return StreetPlan(pins: pins, focus: focus, lat: trip.place?.lat, lon: trip.place?.lon, drive: focus == nil ? drive : nil)
    }

    /// Asks Apple Maps where the addresses are, and for the way from the first arrival to the stay. Its answers aren't kept.
    private func locate(_ bookings: [Booking]) async {
        #if DEBUG
        if store.isDemo { return finder.useSamples() }
        #endif
        for booking in bookings {
            if let key = booking.spotKey { await finder.find(key, booking.address ?? "", near: trip.place?.center) }
        }
        if let way = way(bookings), let from = way.from.spotKey.flatMap({ finder.items[$0] }), let to = way.to.spotKey.flatMap({ finder.items[$0] }) {
            await finder.drive(way.key, from: from, to: to)
        }
    }

    private func row(_ booking: Booking) -> some View {
        Button { open = booking.id } label: {
            HStack(spacing: 18) {
                Badge(icon: booking.kind.icon, friend: friends[booking.addedBy])
                VStack(alignment: .leading, spacing: 1) {
                    Text(booking.name).font(.body.weight(.medium)).foregroundStyle(Color.ink).lineLimit(2)
                    Group {
                        Text(booking.when)
                        if !booking.confirmation.isEmpty { Text("Confirmation \(booking.confirmation)") }
                        if !booking.everyone { HStack(spacing: 5) { Image(systemName: "lock.fill").font(.caption); Text("Only you see this") } }
                    }
                    .font(.subheadline).foregroundStyle(Color.muted)
                }
                Spacer(minLength: 0)
                Chevron()
            }
            .multilineTextAlignment(.leading).padding(.vertical, 10).frame(minHeight: 44).contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain).accessibilityHint("Shows it")
    }

    @ViewBuilder private func detail(_ booking: Booking) -> some View {
        let mine = booking.addedBy == me.id
        let address = (booking.address ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !address.isEmpty || !booking.confirmation.isEmpty {
            VStack(spacing: 0) {
                if !address.isEmpty { copyRow("Address", address) }
                if !address.isEmpty, !booking.confirmation.isEmpty { Rectangle().fill(Color.line).frame(height: 1).padding(.leading, 16) }
                if !booking.confirmation.isEmpty { copyRow("Confirmation", booking.confirmation) }
            }
            .panel()
        }
        if let spot = booking.spotKey.flatMap({ finder.items[$0] }) {
            VStack(alignment: .leading, spacing: 8) {
                BigButton(title: "Directions", icon: "arrow.triangle.turn.up.right.diamond") { spot.showWay() }
                Text("Directions open in Maps.").font(.footnote).foregroundStyle(Color.muted)
            }
        }
        if mine { BigButton(title: "Edit booking", icon: "pencil", look: .tint) { editing = booking } }
        HStack(spacing: 8) {
            if !booking.everyone { Image(systemName: "lock.fill").font(.caption).accessibilityHidden(true) }
            Text(!booking.everyone ? "Only you see this." : mine ? "Everyone on the trip sees this." : "Added by \(friends[booking.addedBy].name).")
            Spacer(minLength: 0)
            if !mine, me.role == "organizer" {
                Button("Remove") { store.deleteBooking(trip, booking); open = nil }.font(.subheadline.weight(.semibold)).foregroundStyle(Color.danger)
                    .frame(minWidth: 44, minHeight: 44).contentShape(.rect)
            }
        }
        .font(.footnote).foregroundStyle(Color.muted)
    }

    private func copyRow(_ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.footnote).foregroundStyle(Color.muted)
                Text(value).font(.body.weight(.medium)).textSelection(.enabled)
            }
            Spacer(minLength: 0)
            Button("Copy \(title.lowercased())", systemImage: "doc.on.doc") { UIPasteboard.general.string = value; store.notice = "\(title) copied" }
                .labelStyle(.iconOnly).foregroundStyle(Color.onTint).frame(width: 44, height: 44).contentShape(.rect)
        }
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 8)
    }
}

extension Booking {
    /// For the date pickers: the last day of a stay
    fileprivate var end: Date { Day.date(endDay ?? startDay) }
}

private struct BookingForm: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let trip: Trip
    @State var booking: Booking
    @State private var start: Date
    @State private var end: Date
    /// Once someone has said who sees it, the kind no longer changes that
    @State private var saidWho: Bool
    @State private var place: String
    /// The suggestion that was tapped, which needs no more suggestions
    @State private var picked = ""
    @State private var search = AddressSearch()
    @FocusState private var typingPlace: Bool

    init(trip: Trip, booking: Booking) {
        _place = State(initialValue: booking.address ?? "")
        self.trip = trip
        _booking = State(initialValue: booking)
        _start = State(initialValue: booking.start)
        _end = State(initialValue: booking.end)
        _saidWho = State(initialValue: !booking.id.isEmpty)
    }

    var body: some View {
        let isNew = booking.id.isEmpty
        NavigationStack {
            Form {
                Section {
                    Picker("Kind", selection: $booking.kind) { ForEach(Booking.Kind.allCases, id: \.self) { Text($0.label) } }
                        .tint(.onTint)
                        .onChange(of: booking.kind) { if !saidWho { booking.everyone = booking.kind != .flight } }
                    FormRow("Name") {
                        TextField("Name", text: $booking.name, prompt: .hint(booking.kind.example)).submitLabel(.done)
                            .onChange(of: booking.name) { booking.name = String(booking.name.prefix(60)) }
                    }
                    FormRow("Where") {
                        TextField("Address or airport", text: $place, prompt: .hint("Optional")).textContentType(.fullStreetAddress).submitLabel(.done).focused($typingPlace)
                            .onChange(of: place) {
                                place = String(place.prefix(200))
                                if typingPlace, place != picked, !store.isDemo { search.look(place, near: trip.place) } else { search.clear() }
                            }
                            .onChange(of: typingPlace) { if !typingPlace { search.clear() } }
                    }
                    ForEach(search.found) { found in
                        Button {
                            picked = String(found.full.prefix(200))
                            place = picked
                            typingPlace = false
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(found.title)
                                if !found.subtitle.isEmpty { Text(found.subtitle).font(.footnote).foregroundStyle(Color.muted) }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    if booking.kind == .stay {
                        DatePicker("Check in", selection: $start, displayedComponents: .date).onChange(of: start) { if end < start { end = start } }
                        DatePicker("Check out", selection: $end, in: start..., displayedComponents: .date)
                    } else {
                        DatePicker("When", selection: $start)
                    }
                    FormRow("Number") {
                        TextField("Confirmation number", text: $booking.confirmation, prompt: .hint("Optional")).textInputAutocapitalization(.characters).autocorrectionDisabled().submitLabel(.done)
                            .onChange(of: booking.confirmation) { booking.confirmation = String(booking.confirmation.prefix(40)) }
                    }
                } footer: {
                    if store.wordRefused { WordNote() } else {
                        Text("With an address or an airport, it shows on the map with directions. Use the confirmation number from your email, and leave out passport and card numbers.")
                    }
                }
                    .listRowBackground(Color.cell)
                Section {
                    Toggle("Only I can see it", isOn: Binding { !booking.everyone } set: { booking.everyone = !$0; saidWho = true })
                } footer: { Text(booking.everyone ? "Everyone on the trip can see it." : "Turn this off to share it with everyone on the trip.") }
                    .listRowBackground(Color.cell)
                if !isNew {
                    Section { Button("Remove booking", role: .destructive) { store.deleteBooking(trip, booking); dismiss() }.foregroundStyle(Color.danger) }.listRowBackground(Color.cell)
                }
            }
            .listPage(isNew ? "Add booking" : "Edit booking").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                FormButtons(action: isNew ? "Add" : "Save", ready: !booking.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, busy: store.busy, close: { dismiss() }, save: save)
            }
        }
        .overlay(alignment: .top) { SheetNotice() }
        .clearsWordNote("\(booking.name)\n\(place)\n\(booking.everyone)")
    }

    private func save() {
        var clean = booking
        clean.name = booking.name.trimmingCharacters(in: .whitespacesAndNewlines)
        clean.confirmation = booking.confirmation.trimmingCharacters(in: .whitespacesAndNewlines)
        // Left out where there was none and none was typed, so a booking can be saved before the server knows about addresses
        let address = place.trimmingCharacters(in: .whitespacesAndNewlines)
        clean.address = booking.address == nil && address.isEmpty ? nil : address
        clean.startDay = Day.string(start)
        clean.startTime = booking.kind == .stay ? nil : Booking.time(start)
        clean.endDay = booking.kind == .stay ? max(Day.string(end), clean.startDay) : nil
        store.saveBooking(trip, clean) { dismiss() }
    }
}

// MARK: Who brings what

private struct PackingView: View {
    @Environment(Store.self) private var store
    let trip: Trip
    let friends: Friends
    let me: Member
    @State private var new = ""
    /// Put back in the box because of a word in it
    @State private var refused = ""
    @FocusState private var typing: Bool

    var body: some View {
        let items = store.shown(trip, trip.packing).sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
        let needed = items.filter { $0.broughtBy == nil }, taken = items.filter { $0.broughtBy != nil }
        List {
            Section {
                ForEach(needed) { row($0) }
                HStack(spacing: 13) {
                    Image(systemName: "plus").font(.body.weight(.semibold)).foregroundStyle(Color.onTint).accessibilityHidden(true)
                    TextField("Add something", text: $new, prompt: Text("Add something").foregroundStyle(Color.onTint)).focused($typing).submitLabel(.done).onSubmit(add)
                        .onChange(of: new) { _, now in
                            new = String(now.prefix(60))
                            if now != refused { (store.wordRefused, refused) = (false, "") }
                        }
                    if !new.trimmingCharacters(in: .whitespaces).isEmpty { Button("Add", action: add).font(.body.weight(.semibold)).buttonStyle(.borderless) }
                }
                .frame(minHeight: 44)
            } header: { Text("Still needed") } footer: {
                if store.wordRefused { WordNote() } else if items.isEmpty { Text("List what the group needs. Friends tap the things they can bring.") }
            }
                .listRowBackground(Color.cell)
            if !taken.isEmpty {
                Section { ForEach(taken) { row($0) } } header: { Text("Taken care of") } footer: { Text("Swipe left to change or remove something.") }
                    .listRowBackground(Color.cell)
            }
        }
        .listPage("Packing")
        .onDisappear { store.wordRefused = false }
    }

    private func add() {
        let clean = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        store.addPacking(trip, me, clean) {
            store.wordRefused = true
            if new.isEmpty { (refused, new) = (clean, clean) }
        }
        new = ""
        typing = true   // for the next thing on the list
    }

    private func row(_ item: PackingItem) -> some View {
        HStack(spacing: 13) {
            if let who = item.broughtBy { Avatar(friend: friends[who], size: 32).accessibilityHidden(true) }
            Text(item.name).fontWeight(.medium).frame(maxWidth: .infinity, alignment: .leading)
            if let who = item.broughtBy {
                Text(friends[who].name).foregroundStyle(Color.muted)
            } else {
                Button { store.setBringing(trip, item, me) } label: { Text("I'll bring it").font(.subheadline.weight(.semibold)).padding(.horizontal, 16).frame(minHeight: 44) }
                    .pill(.tint).padding(.trailing, -8).accessibilityLabel("I'll bring: \(item.name)")
            }
        }
        .frame(minHeight: 44)
        .swipeActions(edge: .trailing) { actions(item) }
        .contextMenu { actions(item) }
    }

    @ViewBuilder private func actions(_ item: PackingItem) -> some View {
        if item.addedBy == me.id || me.role == "organizer" { Button("Remove", systemImage: "trash", role: .destructive) { store.deletePacking(trip, item) } }
        if item.broughtBy == me.id { Button("I can't bring it", systemImage: "arrow.uturn.backward") { store.setBringing(trip, item, nil) } }
    }
}
