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
                    TextField("What was it for?", text: $what, prompt: Text("Groceries")).submitLabel(.done).modifier(Field())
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

struct SettleView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var textSize
    let trip: Trip
    /// Opens Your account, to say how friends pay you
    let account: () -> Void

    var body: some View {
        let friends = Friends(trip, me: store.userId)
        let sums = store.sums[trip.id] ?? TripSums()
        if let me = trip.me(store.userId) {
            let mine = sums.settlements.filter { $0.from == me.id }, others = sums.settlements.filter { $0.from != me.id }
            List {
                ForEach(mine, id: \.self) { payment in
                    Section { yours(payment, friends[payment.from], friends[payment.to], me) } footer: { if let note = note(payment) { Text(note) } }
                        .listRowBackground(Color.cell)
                }
                if !others.isEmpty {
                    Section(mine.isEmpty ? "To settle" : "Still to settle") {
                        ForEach(others, id: \.self) { payment in row(payment, friends[payment.from], friends[payment.to], me) }
                    }
                    .listRowBackground(Color.cell)
                }
                if others.contains(where: { $0.to == me.id }), !store.pay.works(for: trip.currency) {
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
                if !trip.payments.isEmpty { Section("Paid") { paid(friends, me) }.listRowBackground(Color.cell) }
            }
            .listPage("Settle up").navigationBarTitleDisplayMode(.large)
            .overlay {
                if sums.settlements.isEmpty, trip.payments.isEmpty {
                    ContentUnavailableView("All settled up", systemImage: "checkmark.circle", description: Text("Nobody owes anybody anything."))
                }
            }
        }
    }

    private var isRupees: Bool { trip.currency == Currency.rupees.rawValue }

    private func note(_ payment: Settlement) -> String? {
        let pay = trip.member(payment.to)?.pay
        if isRupees { return pay?.upi == nil ? nil : "Paste the UPI ID in Google Pay, PhonePe or any other UPI app, and check the name before you pay." }
        guard let pay, pay.works(for: trip.currency) else { return "Pay however you like, then mark it paid. Togetherwhere never moves money." }
        return "\(pay.venmo != nil ? "Venmo" : "PayPal") opens with the amount filled in. You check it and send it there."
    }

    /// Something you owe, with the ways to pay it
    private func yours(_ payment: Settlement, _ from: Friend, _ to: Friend, _ me: Member) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: -8) { Avatar(friend: from, size: 40, ring: .cell); Avatar(friend: to, size: 40, ring: .cell) }.accessibilityHidden(true)
            Text("You pay \(to.name)").foregroundStyle(Color.muted).padding(.top, 10)
            Text(money(payment.amountCents, trip.currency)).font(.system(size: 40, weight: .bold)).tracking(-1).lineLimit(1).minimumScaleFactor(0.5)
            VStack(spacing: 0) { ways(payment, trip.member(payment.to)?.pay ?? PayNames(), me) }.padding(.top, 14)
        }
        .frame(maxWidth: .infinity).padding(.top, 10)
        .buttonStyle(.borderless)
    }

    private func row(_ payment: Settlement, _ from: Friend, _ to: Friend, _ me: Member) -> some View {
        // The button goes under the words when the phone's text is large
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 13))
        return layout {
            HStack(spacing: -8) { Avatar(friend: from, size: 40, ring: .cell); Avatar(friend: to, size: 40, ring: .cell) }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(money(payment.amountCents, trip.currency)).font(.body.weight(.semibold))
                Text("\(from.name) pays \(to.isMe ? "you" : to.name)").font(.subheadline).foregroundStyle(Color.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if to.isMe || me.role == "organizer" {
                Button("Mark paid") { store.markPaid(trip, payment, me) }.buttonStyle(.borderless).fontWeight(.semibold).foregroundStyle(Color.onTint).frame(minHeight: 44)
                    .accessibilityLabel("Mark \(from.name) to \(to.name) as paid")
            }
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
        if hasWay {
            HStack(spacing: 0) {
                if venmo != nil, let paypal { Button { openURL(paypal) } label: { Text("Use PayPal").frame(maxWidth: .infinity, minHeight: 48).contentShape(.rect) } }
                Button { store.markPaid(trip, payment, me) } label: { Text("Mark paid").frame(maxWidth: .infinity, minHeight: 48).contentShape(.rect) }
            }
            .buttonStyle(.plain).font(.headline).foregroundStyle(Color.onTint)
        } else {
            BigButton(title: "Mark paid") { store.markPaid(trip, payment, me) }.padding(.bottom, 10)
        }
    }

    private func paid(_ friends: Friends, _ me: Member) -> some View {
        ForEach(trip.payments.sorted { $0.createdAt > $1.createdAt }) { payment in
            let to = friends[payment.to]
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(money(payment.amountCents, trip.currency)).font(.body.weight(.semibold))
                    Text("\(friends[payment.from].name) to \(to.isMe ? "you" : to.name)").font(.subheadline).foregroundStyle(Color.muted)
                }
                Spacer()
                if me.role == "organizer" || [payment.from, payment.to, payment.recordedBy].contains(me.id) {
                    Button("Undo") { store.undoPayment(trip, payment) }.buttonStyle(.borderless).foregroundStyle(Color.onTint).frame(minHeight: 44)
                }
            }
        }
    }
}
