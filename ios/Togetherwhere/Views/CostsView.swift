import SwiftUI

struct CostsView: View {
    @Environment(Store.self) private var store
    let trip: Trip
    let sums: TripSums
    let friends: Friends
    let me: Member
    let add: () -> Void
    let settle: () -> Void
    @State private var opened: Cost?

    var body: some View {
        let mine = sums.balances.first { $0.memberId == me.id }?.cents ?? 0
        PanelPage {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(trip.balanceWords(mine)).foregroundStyle(Color.muted)
                    Text(money(abs(mine), trip.currency)).font(.system(size: 46, weight: .bold)).tracking(-1.6).lineLimit(1).minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 8)
                if !trip.costs.isEmpty || !trip.payments.isEmpty { SmallButton(title: "Settle up", action: settle) }
            }
            let waiting = trip.payments.filter { $0.state == .waiting }
            if waiting.contains(where: { trip.mayConfirm(me, to: $0.to) }) {
                Button(action: settle) { Label("A friend says you've been paid. Did it arrive?", systemImage: "questionmark.circle").font(.callout.weight(.semibold)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect) }
                    .buttonStyle(.plain).foregroundStyle(Color.onTint)
            } else if waiting.contains(where: { $0.from == me.id }) {
                Label("Your payment is waiting to be confirmed", systemImage: "clock").font(.callout).foregroundStyle(Color.muted)
            }
            if trip.costs.isEmpty {
                Text("Add the first thing someone paid for. Everyone's share is worked out for you.").foregroundStyle(Color.muted)
                BigButton(title: "Add a cost", action: add)
            } else {
                balances
                Text("Shared costs").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                list
            }
        }
        .sheet(item: $opened) { CostSheet(trip: trip, cost: $0, friends: friends, me: me) }
    }

    private var balances: some View {
        let most = CGFloat(max(1, sums.balances.map { abs($0.cents) }.max() ?? 1))
        return VStack(spacing: 14) {
            ForEach(sums.balances, id: \.memberId) { balance in
                let friend = friends[balance.memberId]
                HStack(spacing: 12) {
                    Avatar(friend: friend, size: 36).accessibilityHidden(true)
                    VStack(spacing: 5) {
                        HStack {
                            Text(friend.name).lineLimit(1)
                            Spacer()
                            Text((balance.cents > 0 ? "+" : "") + money(balance.cents, trip.currency)).monospacedDigit().foregroundStyle(balance.cents == 0 ? Color.muted : .ink)
                        }
                        .font(.callout.weight(.semibold))
                        GeometryReader { area in
                            let half = area.size.width / 2
                            let bar = half * CGFloat(abs(balance.cents)) / most
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.track)
                                Capsule().fill(friend.color).frame(width: bar).offset(x: balance.cents < 0 ? half - bar : half)
                            }
                        }
                        .frame(height: 8).accessibilityHidden(true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14).panel()
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(trip.costs.sorted { $0.createdAt > $1.createdAt }) { cost in
                let payer = friends[cost.paidBy]
                let share = cost.shares.first { $0.memberId == me.id }?.cents
                Button { opened = cost } label: {
                    HStack(spacing: 14) {
                        Avatar(friend: payer, size: 38)
                        VStack(alignment: .leading) {
                            Text(cost.what).font(.headline).lineLimit(2)
                            Text("\(payer.name) paid").font(.subheadline).foregroundStyle(Color.muted)
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing) {
                            Text(money(cost.amountCents, trip.currency)).font(.headline)
                            Text(share.map { "Yours \(money($0, trip.currency))" } ?? "Not yours").font(.subheadline).foregroundStyle(Color.muted)
                        }
                        .monospacedDigit()
                    }
                    .foregroundStyle(Color.ink).multilineTextAlignment(.leading).frame(minHeight: 58).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, -8)
    }
}

private struct CostSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let trip: Trip
    let cost: Cost
    let friends: Friends
    let me: Member
    @State private var deleting = false

    var body: some View {
        NavigationStack {
            List {
                Section { LabeledContent("\(friends[cost.paidBy].name) paid", value: money(cost.amountCents, trip.currency)) }
                Section("Split between") {
                    ForEach(cost.shares, id: \.memberId) { LabeledContent(friends[$0.memberId].name, value: money($0.cents, trip.currency)) }
                }
                if me.role == "organizer" || me.id == cost.addedBy || me.id == cost.paidBy {
                    Button("Delete cost", role: .destructive) { deleting = true }
                        .confirmationDialog("Delete \(cost.what)?", isPresented: $deleting, titleVisibility: .visible) {
                            Button("Delete cost", role: .destructive) { store.deleteCost(trip, cost); dismiss() }
                        } message: { Text("What everyone owes changes.") }
                }
            }
            .navigationTitle(cost.what).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

struct AddCostView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let trip: Trip
    let friends: Friends
    let me: Member
    @State private var amount = ""
    @State private var what = ""
    @State private var payer: String?
    @State private var leftOut: Set<String> = []
    @State private var problem: String?

    var body: some View {
        let split = friends.here.filter { !leftOut.contains($0.id) }
        let cents = parseCents(amount)
        let shares = Dictionary(uniqueKeysWithValues: zip(split.map(\.id), evenShares(cents ?? 0, split.count)))
        let each = split.count > 1 ? cents.map { $0 % split.count == 0 ? ", \(money($0 / split.count, trip.currency)) each" : "" } ?? "" : ""
        NavigationStack {
            PanelPage {
                Text("Add a cost").heading()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Amount in \(trip.currency)").font(.headline)
                    TextField("", text: $amount, prompt: Text("0.00").foregroundStyle(Color.muted.opacity(0.6)))
                        .font(.system(size: 56, weight: .bold)).tracking(-2).keyboardType(.decimalPad)
                        .accessibilityLabel("Amount")
                        .onChange(of: amount) { old, new in
                            if new.wholeMatch(of: /\d{0,6}([.,]\d{0,2})?/) == nil { amount = old }
                            problem = nil
                        }
                    Capsule().fill(Color.trail).frame(height: 3)
                }
                VStack(alignment: .leading, spacing: 9) {
                    Text("What was it for?").font(.headline)
                    TextField("What was it for?", text: $what, prompt: .hint("Groceries")).submitLabel(.done).modifier(Field())
                        .onChange(of: what) { what = String(what.prefix(60)); problem = nil }
                }
                VStack(alignment: .leading, spacing: 9) {
                    Text("Who paid?").font(.headline)
                    picker(on: { $0.id == payer ?? me.id }, note: { _ in nil }) { payer = $0.id }
                }
                VStack(alignment: .leading, spacing: 9) {
                    Text(split.isEmpty ? "Pick at least one person" : split.count == 1 ? "All of it is for 1 person" : "Split evenly between \(split.count)\(each)").font(.headline)
                    picker(on: { !leftOut.contains($0.id) }, note: { friend in
                        leftOut.contains(friend.id) ? "Not in" : cents == nil || !each.isEmpty ? nil : money(shares[friend.id] ?? 0, trip.currency)
                    }) { friend in
                        if leftOut.remove(friend.id) == nil { leftOut.insert(friend.id) }
                        problem = nil
                    }
                }
                if let problem { Text(problem).font(.subheadline.weight(.semibold)).foregroundStyle(Color.danger) }
                BigButton(title: "Add cost", busy: store.busy) { save(cents, split.map(\.id)) }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .overlay(alignment: .top) { SheetNotice() }
        #if DEBUG
        .onAppear { if UserDefaults.standard.string(forKey: "screen") == "cost" { (amount, what) = ("84.00", "Groceries") } }
        #endif
    }

    private func save(_ cents: Int?, _ split: [String]) {
        let name = what.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let cents else { problem = "Enter an amount first."; return }
        guard !name.isEmpty else { problem = "Say what it was for."; return }
        guard !split.isEmpty else { problem = "Pick at least one person to split it."; return }
        store.addCost(trip, what: name, cents: cents, paidBy: payer ?? me.id, split: split) { dismiss() }
    }

    private func picker(on: @escaping (Friend) -> Bool, note: @escaping (Friend) -> String?, tap: @escaping (Friend) -> Void) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 4)], spacing: 12) {
            ForEach(friends.here) { friend in
                let chosen = on(friend)
                Button { tap(friend) } label: {
                    VStack(spacing: 3) {
                        Avatar(friend: friend, size: 46, faded: !chosen).padding(6)
                            .overlay { if chosen { Circle().strokeBorder(Color.trail, lineWidth: 3) } }
                        Text(friend.name).font(.footnote.weight(chosen ? .semibold : .regular)).foregroundStyle(chosen ? Color.ink : .muted).lineLimit(1)
                        if let note = note(friend) { Text(note).font(.caption).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.7) }
                    }
                    .frame(maxWidth: .infinity).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }
}

/// What people owe each other. A payment counts once the person who was owed confirms it.
struct SettleView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var textSize
    let trip: Trip
    /// Opens Your account, to say how friends pay you
    let account: () -> Void

    var body: some View {
        let friends = Friends(trip, me: store.userId)
        let owed = (store.sums[trip.id] ?? TripSums()).settlements
        if let me = trip.me(store.userId) {
            let mine = owed.filter { $0.from == me.id }
            let toMe = owed.filter { $0.from != me.id && trip.mayConfirm(me, to: $0.to) }
            let others = owed.filter { !mine.contains($0) && !toMe.contains($0) }
            let waiting = trip.payments.filter { $0.state == .waiting }.sorted { $0.createdAt > $1.createdAt }
            let asking = waiting.filter { trip.mayConfirm(me, to: $0.to) }, waitingForOthers = waiting.filter { !trip.mayConfirm(me, to: $0.to) }
            let done = trip.payments.filter { $0.state == .confirmed }.sorted { $0.createdAt > $1.createdAt }
            List {
                ForEach(asking) { payment in
                    Section { ask(payment, friends[payment.from], friends[payment.to]) } footer: { if !payment.cash { Text("Check \(isRupees ? "your UPI app" : "your Venmo, PayPal") or bank first.") } }
                        .listRowBackground(Color.cell)
                }
                ForEach(mine, id: \.self) { payment in
                    Section { yours(payment, friends[payment.from], friends[payment.to], me) } footer: { Text(note(payment, friends[payment.to])) }
                        .listRowBackground(Color.cell)
                }
                if !waitingForOthers.isEmpty {
                    Section {
                        ForEach(waitingForOthers) { waits($0, friends, me) }
                    } header: { Text("Waiting to be confirmed") } footer: {
                        if waitingForOthers.contains(where: { $0.from == me.id }) { Text("Your balance changes once it's confirmed.") }
                    }
                    .listRowBackground(Color.cell)
                }
                if !toMe.isEmpty {
                    Section("Owed to you") {
                        ForEach(toMe, id: \.self) { payment in
                            row(friends[payment.from], friends[payment.to], payment.amountCents, "\(friends[payment.from].name) pays \(friends[payment.to].isMe ? "you" : friends[payment.to].name)") {
                                Menu {
                                    Button("In cash", systemImage: "banknote") { store.markPaid(trip, payment, me, cash: true) }
                                    Button("Another way", systemImage: "checkmark") { store.markPaid(trip, payment, me) }
                                } label: { Text("Mark received").fontWeight(.semibold).foregroundStyle(Color.onTint).frame(minHeight: 44).contentShape(.rect) }
                                .buttonStyle(.borderless).accessibilityLabel("Mark \(money(payment.amountCents, trip.currency)) from \(friends[payment.from].name) as received")
                            }
                        }
                    }
                    .listRowBackground(Color.cell)
                }
                if !others.isEmpty {
                    Section("Between your friends") {
                        ForEach(others, id: \.self) { payment in
                            row(friends[payment.from], friends[payment.to], payment.amountCents, "\(friends[payment.from].name) pays \(friends[payment.to].name)") {}
                        }
                    }
                    .listRowBackground(Color.cell)
                }
                if !toMe.isEmpty, !store.pay.works(for: trip.currency) {
                    Section {
                        Button(action: account) {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(isRupees ? "Add your UPI ID" : "Add your Venmo or PayPal").font(.body.weight(.medium)).foregroundStyle(Color.ink)
                                    Text("So friends can pay you").font(.subheadline).foregroundStyle(Color.muted)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color.muted).accessibilityHidden(true)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    .listRowBackground(Color.cell)
                }
                if owed.isEmpty, waiting.isEmpty, !done.isEmpty {
                    Section {
                        VStack(spacing: 10) {
                            Image(systemName: "checkmark.circle").font(.system(size: 46)).foregroundStyle(Color.onTint).accessibilityHidden(true)
                            Text("You're all settled up").font(.title2.bold()).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                    }
                    .listRowBackground(Color.cell)
                }
                if !done.isEmpty {
                    Section("Paid") {
                        ForEach(done) { payment in
                            let to = friends[payment.to]
                            row(friends[payment.from], to, payment.amountCents, "\(friends[payment.from].name) paid \(to.isMe ? "you" : to.name)\(payment.cash ? " in cash" : "")") {
                                if trip.mayConfirm(me, to: payment.to) { rowButton("Undo") { store.undoPayment(trip, payment) } }
                            }
                        }
                    }
                    .listRowBackground(Color.cell)
                }
            }
            .listPage("Settle up").navigationBarTitleDisplayMode(.large)
            .overlay {
                if owed.isEmpty, waiting.isEmpty, done.isEmpty {
                    ContentUnavailableView("All settled up", systemImage: "checkmark.circle", description: Text("Nobody owes anybody anything."))
                }
            }
        }
    }

    private var isRupees: Bool { trip.currency == Currency.rupees.rawValue }

    private func note(_ payment: Settlement, _ to: Friend) -> String {
        let pay = trip.member(payment.to)?.pay
        let confirm = "\(to.name) confirms it before your balance changes."
        if isRupees, pay?.upi != nil { return "Paste the UPI ID in Google Pay, PhonePe or any other UPI app, and check the name before you pay. \(confirm)" }
        guard let pay, pay.works(for: trip.currency) else { return "Pay however you like, then say so here. \(confirm)" }
        return "\(pay.venmo != nil ? "Venmo" : "PayPal") opens with the amount filled in. \(confirm)"
    }

    private func pair(_ from: Friend, _ to: Friend) -> some View {
        HStack(spacing: -8) { Avatar(friend: from, size: 40, ring: .cell); Avatar(friend: to, size: 40, ring: .cell) }.accessibilityHidden(true)
    }

    private func top(_ from: Friend, _ to: Friend, _ words: String, _ cents: Int) -> some View {
        VStack(spacing: 0) {
            pair(from, to)
            Text(words).foregroundStyle(Color.muted).multilineTextAlignment(.center).padding(.top, 10)
            Text(money(cents, trip.currency)).font(.system(size: 40, weight: .bold)).tracking(-1).lineLimit(1).minimumScaleFactor(0.5)
                // Only a long amount may shrink. Without this a tall row squeezes it too.
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func rowButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(.borderless).fontWeight(.semibold).foregroundStyle(Color.onTint).frame(minHeight: 44)
    }

    /// A friend says they paid you
    private func ask(_ payment: Payment, _ from: Friend, _ to: Friend) -> some View {
        VStack(spacing: 0) {
            top(from, to, (to.isMe ? "\(from.name) says you've been paid" : "\(from.name) says they paid \(to.name)") + (payment.cash ? " in cash" : ""), payment.amountCents)
            BigButton(title: to.isMe ? "I got it" : "\(to.name) got it") { store.answerPayment(trip, payment, arrived: true) }.padding(.top, 14)
            Button { store.answerPayment(trip, payment, arrived: false) } label: { Text(to.isMe ? "I haven't received it" : "It didn't arrive").frame(maxWidth: .infinity, minHeight: 48).contentShape(.rect) }
                .buttonStyle(.plain).font(.headline).foregroundStyle(Color.onTint)
        }
        .frame(maxWidth: .infinity).padding(.top, 10)
        .buttonStyle(.borderless)
    }

    @ViewBuilder private func waits(_ payment: Payment, _ friends: Friends, _ me: Member) -> some View {
        let to = friends[payment.to]
        if payment.from == me.id {
            VStack(alignment: .leading, spacing: 4) {
                row(friends[payment.from], to, payment.amountCents, payment.cash ? "Cash, waiting for \(to.name) to confirm" : "Waiting for \(to.name) to confirm") {}
                Divider()
                HStack {
                    rowButton("Take it back") { store.undoPayment(trip, payment) }
                    Spacer()
                    ShareLink(item: "\(to.name), I paid you \(money(payment.amountCents, trip.currency)) \(payment.cash ? "in cash " : "")for \"\(trip.name)\". Can you confirm it in Togetherwhere, under Settle up?") {
                        Text("Remind \(to.name)").frame(minHeight: 44)
                    }
                    .buttonStyle(.borderless).fontWeight(.semibold).foregroundStyle(Color.onTint)
                }
            }
        } else {
            row(friends[payment.from], to, payment.amountCents, "\(friends[payment.from].name) paid \(to.name)\(payment.cash ? " in cash" : "")") {}
        }
    }

    /// Something you owe, with the ways to pay it
    private func yours(_ payment: Settlement, _ from: Friend, _ to: Friend, _ me: Member) -> some View {
        VStack(spacing: 0) {
            top(from, to, "You pay \(to.name)", payment.amountCents)
            if trip.payments.contains(where: { $0.state == .declined && $0.from == payment.from && $0.to == payment.to }) {
                Label("\(to.name) hasn't received your payment yet. Check that it went through, then mark it paid again.", systemImage: "exclamationmark.circle")
                    .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12).background(Color.field, in: .rect(cornerRadius: 16)).padding(.top, 12)
            }
            VStack(spacing: 0) { ways(payment, trip.member(payment.to)?.pay ?? PayNames(), me) }.padding(.top, 14)
        }
        .frame(maxWidth: .infinity).padding(.top, 10)
        .buttonStyle(.borderless)
    }

    private func row(_ from: Friend, _ to: Friend, _ cents: Int, _ words: String, @ViewBuilder button: () -> some View) -> some View {
        // The button goes under the words when the phone's text is large
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 13))
        return layout {
            pair(from, to)
            VStack(alignment: .leading, spacing: 1) {
                Text(money(cents, trip.currency)).font(.body.weight(.semibold))
                Text(words).font(.subheadline).foregroundStyle(Color.muted)
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)
            button().fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: false)
        }
        .padding(.vertical, 3)
    }

    /// Venmo and PayPal open with the amount filled in. UPI apps turn down links that pay a person, so a UPI ID is there to copy.
    @ViewBuilder private func ways(_ payment: Settlement, _ pay: PayNames, _ me: Member) -> some View {
        let venmo = isRupees ? nil : pay.venmoLink(payment.amountCents, note: trip.name), paypal = isRupees ? nil : pay.paypalLink(payment.amountCents)
        let upi = isRupees ? pay.upi : nil
        if let upi {
            Text(upi).font(.headline).textSelection(.enabled).accessibilityLabel("UPI ID \(upi)").padding(.bottom, 10)
            BigButton(title: "Copy UPI ID", icon: "doc.on.doc") { UIPasteboard.general.string = upi; store.notice = "UPI ID copied" }
        } else if let venmo {
            // Venmo's own word logo in its own blue, as its guidelines ask
            Button { openURL(venmo) } label: {
                Image("logo_venmo").resizable().scaledToFit().frame(width: 88).frame(maxWidth: .infinity, minHeight: 54).background(Color(0x008CFF), in: .capsule).contentShape(.capsule)
            }
            .buttonStyle(.plain).accessibilityLabel("Pay with Venmo")
        } else if let paypal {
            BigButton(title: "Pay with PayPal", icon: "arrow.up.right") { openURL(paypal) }
        }
        let hasWay = upi != nil || venmo != nil || paypal != nil
        if !hasWay { BigButton(title: "I've paid") { store.markPaid(trip, payment, me) } }
        if venmo != nil, let paypal { link("Use PayPal instead") { openURL(paypal) } }
        // Side by side while they fit
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { said(payment, me, hasWay: hasWay) }
            VStack(spacing: 0) { said(payment, me, hasWay: hasWay) }
        }
    }

    @ViewBuilder private func said(_ payment: Settlement, _ me: Member, hasWay: Bool) -> some View {
        link("Paid in cash") { store.markPaid(trip, payment, me, cash: true) }
        if hasWay { link("I've paid") { store.markPaid(trip, payment, me) } }
    }

    private func link(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).lineLimit(1).fixedSize().frame(maxWidth: .infinity, minHeight: 48).contentShape(.rect) }
            .buttonStyle(.plain).font(.headline).foregroundStyle(Color.onTint)
    }
}
