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
                case .chat: ChatView(trip: trip) { if path.last == .tool(trip.id, .chat) { path.removeLast() } }
                case .photos: PhotosView(trip: trip, friends: friends, me: me)
                case .bookings: BookingsView(trip: trip, friends: friends, me: me)
                case .packing: PackingView(trip: trip, friends: friends, me: me)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// Four tiles under the trip's name
struct ToolTiles: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    let trip: Trip
    let open: (Tool) -> Void

    var body: some View {
        let needed = store.shown(trip, trip.packing).count { $0.broughtBy == nil }
        HStack(spacing: 9) {
            tile("Chat", "ellipsis.bubble") {
                // Straight to the group once its link is there
                if let link = trip.chatUrl.flatMap(URL.init) { openURL(link) } else { open(.chat) }
            }
            tile("Photos", "photo") { open(.photos) }
            tile("Bookings", "airplane") { open(.bookings) }
            tile("Packing", "backpack") { open(.packing) }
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

    private func tile(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 21, weight: .semibold)).foregroundStyle(Color.onTint).frame(height: 26)
                Text(title).font(.footnote.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 72)
            .background(Color.tint, in: .rect(cornerRadius: 20)).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

// MARK: Pieces

private struct PageHead: View {
    let title: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).heading()
            Text(note).foregroundStyle(Color.muted)
        }
    }
}

private struct Footnote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.footnote).foregroundStyle(Color.muted) }
}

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

/// A place for a link. Paste shows inside it only while there is something to paste, then a button that clears it.
private struct LinkField: View {
    @Environment(\.scenePhase) private var phase
    let label: String
    @Binding var text: String
    @State private var canPaste = false

    var body: some View {
        HStack(spacing: 8) {
            TextField(label, text: $text, prompt: Text(label).foregroundStyle(Color.muted))
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.done)
                .font(.body.weight(.medium)).foregroundStyle(Color.ink).frame(minHeight: 54)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").font(.body).foregroundStyle(Color.muted).frame(width: 44, height: 44).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel("Clear the link")
            } else if canPaste {
                PasteControl { text = WebLink.find(in: $0) ?? $0 }.fixedSize()
            }
        }
        .padding(.leading, 18).padding(.trailing, 5).background(Color.field, in: .rect(cornerRadius: 18))
        .onAppear(perform: look)
        .onChange(of: phase) { look() }
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in look() }
    }

    /// Asks only what kind of thing was copied, so iPhone doesn't ask for permission
    private func look() { canPaste = UIPasteboard.general.hasStrings || UIPasteboard.general.hasURLs }
}

/// Apple's own Paste button, at a size a finger can hit. SwiftUI's PasteButton can't be made taller.
private struct PasteControl: UIViewRepresentable {
    let onPaste: (String) -> Void

    func makeCoordinator() -> Receiver { Receiver() }

    func makeUIView(context: Context) -> UIPasteControl {
        let look = UIPasteControl.Configuration()
        look.displayMode = .labelOnly
        look.cornerStyle = .capsule
        look.baseBackgroundColor = UIColor(Color.chosen)
        look.baseForegroundColor = .white
        let control = UIPasteControl(configuration: look)
        control.target = context.coordinator
        return control
    }

    func updateUIView(_ control: UIPasteControl, context: Context) { context.coordinator.onPaste = onPaste }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIPasteControl, context: Context) -> CGSize? {
        let size = uiView.intrinsicContentSize
        return CGSize(width: max(size.width, 80), height: max(size.height, 44))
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

/// What a link opens, once it is one
private struct LinkCheck: View {
    let link: String?

    var body: some View {
        if let link { Label(WebLink.service(link), systemImage: "checkmark").labelStyle(.titleAndIcon).font(.subheadline).foregroundStyle(Color.muted) }
    }
}

/// A tinted square with an icon, and whoever added the thing on its corner
private struct Badge: View {
    let icon: String
    let friend: Friend
    let size: CGFloat
    let ring: Color

    var body: some View {
        Image(systemName: icon).font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(Color.onTint)
            .frame(width: size, height: size).background(Color.tint, in: .rect(cornerRadius: size * 0.3))
            .overlay(alignment: .bottomTrailing) { Avatar(friend: friend, size: 26, ring: ring).offset(x: 6, y: 4) }
            .accessibilityHidden(true)
    }
}

private struct MoreMenu<Content: View>: View {
    let name: String
    @ViewBuilder let content: Content

    var body: some View {
        Menu { content } label: { Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.muted).frame(width: 44, height: 44).contentShape(.rect) }
            .accessibilityLabel("More for \(name)")
    }
}

// MARK: Chat

private struct ChatView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    let trip: Trip
    let done: () -> Void
    @State private var text = ""
    @State private var missing = false
    @State private var texting = false

    private let apps = [("WhatsApp", "whatsapp://", "https://www.whatsapp.com/download"), ("Telegram", "tg://", "https://telegram.org/apps"), ("Signal", "sgnl://", "https://signal.org/download/")]

    var body: some View {
        let link = WebLink.find(in: text)
        PanelPage {
            PageHead(title: "Group chat", note: "Add your group's link once. After that, Chat opens the group for everyone.")
            VStack(alignment: .leading, spacing: 20) {
                step(1, "Make a group", "Or use one you already have.") {
                    HStack(spacing: 8) {
                        ForEach(apps, id: \.0) { name, app, site in
                            Button { open(app, or: site) } label: {
                                Text(name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .pill(.tint).accessibilityLabel("Open \(name)")
                        }
                    }
                }
                step(2, "Copy its invite link", "Look in the group's info.") { EmptyView() }
                step(3, "Paste the link here", nil) {
                    LinkField(label: "Group link", text: $text).onChange(of: text) { missing = false }
                    LinkCheck(link: link)
                    if missing { Text("That isn't a link yet. It starts with https://").font(.subheadline.weight(.semibold)).foregroundStyle(Color.danger) }
                }
            }
            BigButton(title: "Save for everyone", busy: store.busy) {
                if let link { store.setChatLink(trip, link, done: done) } else { missing = true }
            }
            if trip.chatUrl != nil {
                PanelRow(title: "Remove the link", color: .danger) { store.setChatLink(trip, nil, done: done) }.padding(.horizontal, 18).panel()
            }
            Button { if GroupText.isPossible { texting = true } else { store.notice = "This phone can't send texts" } } label: {
                HStack(spacing: 12) {
                    Image(systemName: "message").font(.title3).foregroundStyle(Color.muted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Start a group text instead").font(.headline)
                        Text("You add your friends in Messages.").font(.subheadline).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted)
                }
                .multilineTextAlignment(.leading).padding(16).panel().contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $texting) { GroupText(text: trip.invite).ignoresSafeArea() }
        .onAppear { if text.isEmpty { text = trip.chatUrl ?? "" } }
    }

    private func open(_ app: String, or site: String) {
        guard let app = URL(string: app), let site = URL(string: site) else { return }
        openURL(app) { opened in if !opened { openURL(site) } }
    }

    private func step<Content: View>(_ number: Int, _ title: String, _ note: String?, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)").font(.callout.bold()).frame(width: 32, height: 32).background(Color.panel, in: .circle).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    if let note { Text(note).font(.subheadline).foregroundStyle(Color.muted) }
                }
                .padding(.top, 5)
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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
        PanelPage {
            PageHead(title: "Photos", note: albums.isEmpty ? "Everyone's albums from this trip, in one place." : "Tap an album to open it.")
            if albums.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "photo").font(.system(size: 32, weight: .medium)).foregroundStyle(Color.onTint)
                        .frame(width: 76, height: 76).background(Color.tint, in: .rect(cornerRadius: 24)).padding(.bottom, 12).accessibilityHidden(true)
                    Text("No albums yet").font(.title3.bold())
                    Text("Make a shared album in Google Photos, iCloud or anywhere else, then add its link here.").foregroundStyle(Color.muted).multilineTextAlignment(.center)
                    BigButton(title: "Add photo link", icon: "plus") { adding = true }.padding(.top, 16)
                }
                .padding(24).frame(maxWidth: .infinity).panel()
            } else {
                VStack(spacing: 18) { ForEach(albums) { row($0) } }.padding(.top, 4)
                BigButton(title: "Add photo link", icon: "plus", look: .tint) { adding = true }
            }
            Footnote("Photos stay in their own albums. Togetherwhere only keeps the links.")
        }
        .fullScreenCover(isPresented: $adding) { AddPhotosView(trip: trip, me: me) }
        #if DEBUG
        .onAppear { if UserDefaults.standard.string(forKey: "screen") == "addphoto" { adding = true } }
        #endif
    }

    private func row(_ album: PhotoLink) -> some View {
        HStack(spacing: 4) {
            Button { if let link = URL(string: album.url) { openURL(link) } } label: {
                HStack(spacing: 16) {
                    Badge(icon: "photo", friend: friends[album.addedBy], size: 58, ring: .sheet)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(album.name).font(.headline).lineLimit(2)
                        Text("\(friends[album.addedBy].name), on \(WebLink.service(album.url))").font(.subheadline).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("Opens the album")
            MoreMenu(name: album.name) {
                Button("Copy link", systemImage: "doc.on.doc") { UIPasteboard.general.string = album.url; store.notice = "Link copied" }
                if album.addedBy == me.id || me.role == "organizer" {
                    Button("Remove", systemImage: "trash", role: .destructive) { store.deletePhotos(trip, album) }
                }
            }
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
    @State private var problem: String?

    var body: some View {
        let link = WebLink.find(in: text)
        NavigationStack {
            PanelPage {
                PageHead(title: "Add photo link", note: "It shows up for everyone on the trip.")
                VStack(alignment: .leading, spacing: 9) {
                    Text("Album link").font(.headline)
                    LinkField(label: "Album link", text: $text).onChange(of: text) { problem = nil }
                    LinkCheck(link: link)
                }
                VStack(alignment: .leading, spacing: 9) {
                    Text("Name").font(.headline)
                    TextField("Name", text: $name, prompt: Text("Beach day")).submitLabel(.done).modifier(Field())
                        .onChange(of: name) { name = String(name.prefix(60)); problem = nil }
                }
                if let problem { Text(problem).font(.subheadline.weight(.semibold)).foregroundStyle(Color.danger) }
                BigButton(title: "Add for everyone", busy: store.busy) {
                    let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard let link else { problem = "Paste the album's link first."; return }
                    guard !clean.isEmpty else { problem = "Give the album a name."; return }
                    store.addPhotos(trip, me, name: clean, link: link) { dismiss() }
                }
                Footnote("Check that link sharing is on in the album, so your friends can open it. Anyone who gets the link can see the photos.")
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .overlay(alignment: .top) { SheetNotice() }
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

private struct BookingsView: View {
    @Environment(Store.self) private var store
    let trip: Trip
    let friends: Friends
    let me: Member
    @State private var editing: Booking?

    private var blank: Booking {
        let start = trip.startDate ?? store.sums[trip.id]?.bestDates.first?.start ?? Day.string(.now)
        return Booking(addedBy: me.id, kind: .stay, name: "", startDay: start, endDay: Day.adding(trip.nights, to: start), everyone: true)
    }

    var body: some View {
        let bookings = store.shown(trip, trip.bookings).sorted { ($0.startDay, $0.startTime ?? "", $0.id) < ($1.startDay, $1.startTime ?? "", $1.id) }
        PanelPage {
            PageHead(title: "Bookings", note: bookings.isEmpty ? "Keep stays, flights and cars here, for everyone or just for you." : "Everything you've booked, in one place.")
            if !bookings.isEmpty { VStack(spacing: 12) { ForEach(bookings) { row($0) } } }
            BigButton(title: "Add booking", icon: "plus", look: bookings.isEmpty ? .go : .tint) { editing = blank }
        }
        .fullScreenCover(item: $editing) { BookingForm(trip: trip, booking: $0) }
        #if DEBUG
        .onAppear { if UserDefaults.standard.string(forKey: "screen") == "booking" { editing = trip.bookings.first { $0.kind == .flight } } }
        #endif
    }

    @ViewBuilder private func row(_ booking: Booking) -> some View {
        if booking.addedBy == me.id {
            Button { editing = booking } label: {
                HStack(spacing: 14) { details(booking); Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted) }
                    .padding(14).panel().contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("Changes it")
        } else {
            HStack(spacing: 4) {
                details(booking)
                if !booking.confirmation.isEmpty || me.role == "organizer" {
                    MoreMenu(name: booking.name) {
                        if !booking.confirmation.isEmpty {
                            Button("Copy confirmation number", systemImage: "doc.on.doc") { UIPasteboard.general.string = booking.confirmation; store.notice = "Confirmation number copied" }
                        }
                        if me.role == "organizer" { Button("Remove", systemImage: "trash", role: .destructive) { store.deleteBooking(trip, booking) } }
                    }
                }
            }
            .padding(.vertical, 14).padding(.leading, 14).padding(.trailing, 4).panel()
        }
    }

    private func details(_ booking: Booking) -> some View {
        HStack(spacing: 16) {
            Badge(icon: booking.kind.icon, friend: friends[booking.addedBy], size: 54, ring: .panel)
            VStack(alignment: .leading, spacing: 2) {
                Text(booking.name).font(.headline).lineLimit(2)
                Text(booking.when).font(.subheadline).foregroundStyle(Color.muted)
                if !booking.confirmation.isEmpty {
                    Text("Confirmation \(Text(booking.confirmation).fontWeight(.semibold).foregroundStyle(Color.ink))").font(.subheadline).foregroundStyle(Color.muted)
                }
                if !booking.everyone { Label("Only you see this", systemImage: "lock.fill").labelStyle(.titleAndIcon).font(.subheadline).foregroundStyle(Color.muted) }
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.leading).accessibilityElement(children: .combine)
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
    @State private var problem: String?

    init(trip: Trip, booking: Booking) {
        self.trip = trip
        _booking = State(initialValue: booking)
        _start = State(initialValue: booking.start)
        _end = State(initialValue: booking.end)
        _saidWho = State(initialValue: !booking.id.isEmpty)
    }

    var body: some View {
        let isNew = booking.id.isEmpty
        NavigationStack {
            PanelPage {
                PageHead(title: isNew ? "Add booking" : "Edit booking", note: "Copy it from your confirmation email.")
                Segments(label: "Kind", options: Booking.Kind.allCases.map { ($0, $0.label, $0 == .other ? nil : $0.icon) }, chosen: $booking.kind)
                    .onChange(of: booking.kind) { if !saidWho { booking.everyone = booking.kind != .flight } }
                field("What") {
                    TextField("What", text: $booking.name, prompt: Text(booking.kind.example)).submitLabel(.done).modifier(Field())
                        .onChange(of: booking.name) { booking.name = String(booking.name.prefix(60)); problem = nil }
                }
                if booking.kind == .stay {
                    VStack(spacing: 0) {
                        DatePicker("Check in", selection: $start, displayedComponents: .date).frame(minHeight: 54)
                        DatePicker("Check out", selection: $end, in: start..., displayedComponents: .date).frame(minHeight: 54)
                    }
                    .font(.headline).padding(.horizontal, 18).panel()
                    .onChange(of: start) { if end < start { end = start } }
                } else {
                    DatePicker("When", selection: $start).font(.headline).frame(minHeight: 54).padding(.horizontal, 18).panel()
                }
                field("Confirmation number") {
                    TextField("Confirmation number", text: $booking.confirmation, prompt: Text("Optional")).textInputAutocapitalization(.characters).autocorrectionDisabled().submitLabel(.done).modifier(Field())
                        .onChange(of: booking.confirmation) { booking.confirmation = String(booking.confirmation.prefix(40)) }
                }
                field("Who can see it") {
                    Segments(label: "Who can see it", options: [(true, "Everyone", "person.2.fill"), (false, "Only me", "lock.fill")],
                             chosen: Binding { booking.everyone } set: { booking.everyone = $0; saidWho = true })
                }
                if let problem { Text(problem).font(.subheadline.weight(.semibold)).foregroundStyle(Color.danger) }
                BigButton(title: isNew ? "Add booking" : "Save changes", busy: store.busy, action: save)
                if !isNew { PanelRow(title: "Remove booking", color: .danger) { store.deleteBooking(trip, booking); dismiss() }.padding(.horizontal, 18).panel() }
                Footnote("A confirmation number can be enough to change a booking. Leave out passport and card numbers.")
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .overlay(alignment: .top) { SheetNotice() }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) { Text(title).font(.headline); content() }
    }

    private func save() {
        var clean = booking
        clean.name = booking.name.trimmingCharacters(in: .whitespacesAndNewlines)
        clean.confirmation = booking.confirmation.trimmingCharacters(in: .whitespacesAndNewlines)
        clean.startDay = Day.string(start)
        clean.startTime = booking.kind == .stay ? nil : Booking.time(start)
        clean.endDay = booking.kind == .stay ? max(Day.string(end), clean.startDay) : nil
        guard !clean.name.isEmpty else { problem = "Say what it is first."; return }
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

    var body: some View {
        let items = store.shown(trip, trip.packing).sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
        let needed = items.filter { $0.broughtBy == nil }, taken = items.filter { $0.broughtBy != nil }
        PanelPage {
            PageHead(title: "Who brings what", note: items.isEmpty ? "List what the group needs. Friends tap the things they can bring." : "Tap the things you can bring.")
            if !needed.isEmpty { section("Still needed", needed) }
            if !taken.isEmpty { section("Taken care of", taken) }
            HStack(spacing: 8) {
                TextField("Add something", text: $new).submitLabel(.done).onSubmit(add).onChange(of: new) { new = String(new.prefix(60)) }
                Button("Add", systemImage: "plus", action: add).labelStyle(.iconOnly).font(.headline).foregroundStyle(Color.onTint)
                    .frame(width: 44, height: 44).disabled(new.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .modifier(Field())
        }
    }

    private func add() {
        let clean = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        store.addPacking(trip, me, clean)
        new = ""
    }

    private func section(_ title: String, _ items: [PackingItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.callout.weight(.semibold)).foregroundStyle(Color.muted).accessibilityAddTraits(.isHeader)
            ForEach(items) { row($0) }
        }
    }

    private func row(_ item: PackingItem) -> some View {
        let canRemove = item.addedBy == me.id || me.role == "organizer"
        return HStack(spacing: 12) {
            if let who = item.broughtBy { Avatar(friend: friends[who], size: 34).accessibilityHidden(true) }
            Text(item.name).font(.headline).frame(maxWidth: .infinity, alignment: .leading)
            if let who = item.broughtBy {
                Text(friends[who].name).font(.subheadline).foregroundStyle(Color.muted)
            } else {
                Button { store.setBringing(trip, item, me) } label: { Text("I'll bring it").font(.subheadline.weight(.semibold)).padding(.horizontal, 16).frame(minHeight: 44) }
                    .pill(.tint).accessibilityLabel("I'll bring: \(item.name)")
            }
            if canRemove || item.broughtBy == me.id {
                MoreMenu(name: item.name) {
                    if item.broughtBy == me.id { Button("I can't bring it", systemImage: "arrow.uturn.backward") { store.setBringing(trip, item, nil) } }
                    if canRemove { Button("Remove", systemImage: "trash", role: .destructive) { store.deletePacking(trip, item) } }
                }
                .padding(.horizontal, -8)
            }
        }
        .frame(minHeight: 46)
    }
}
