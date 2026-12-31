import SwiftUI

struct PeopleView: View {
    @Environment(Store.self) private var store
    let trip: Trip
    @State private var reporting: Member?
    @State private var blocking: Member?
    @State private var removing: Member?

    var body: some View {
        let friends = Friends(trip, me: store.userId)
        let iOrganize = trip.organizer?.userId == store.userId
        PanelPage(spots: store.spots(trip)) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Invite friends").heading()
                Text("Send a link to \(trip.name). Friends can also type this code in the app.").foregroundStyle(Color.muted)
            }
            CodeBoxes(code: trip.inviteCode)
                .contextMenu {
                    Button("Copy code", systemImage: "doc.on.doc") { UIPasteboard.general.string = trip.inviteCode; store.notice = "Code copied" }
                    Button("Copy link", systemImage: "link") { UIPasteboard.general.url = InviteCode.link(trip.inviteCode); store.notice = "Link copied" }
                }
            ShareLink(item: trip.invite) { BigLabel(title: "Share invite", icon: "square.and.arrow.up") }.pill(.go)
            VStack(alignment: .leading, spacing: 4) {
                Text(friends.here.count == 1 ? "Just you so far" : "\(friends.here.count) people").font(.title3.bold())
                ForEach(trip.people) { member in
                    let friend = friends[member.id]
                    let isBlocked = store.blocked.contains(member.userId ?? "")
                    HStack(spacing: 14) {
                        Avatar(friend: friend, size: 46)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(friend.name).font(.headline)
                            Text(isBlocked ? "Blocked" : member.role == "organizer" ? "Organizer, sets the dates and place" : "Joined")
                                .font(.subheadline).foregroundStyle(Color.muted)
                        }
                        Spacer(minLength: 0)
                        if !friend.isMe {
                            Menu {
                                Button("Report \(friend.name)", systemImage: "flag") { reporting = member }
                                if isBlocked {
                                    Button("Unblock \(friend.name)", systemImage: "hand.raised.slash") { if let id = member.userId { store.unblock(id) } }
                                } else {
                                    Button("Block \(friend.name)", systemImage: "hand.raised", role: .destructive) { blocking = member }
                                }
                                if iOrganize { Button("Remove from trip", systemImage: "person.badge.minus", role: .destructive) { removing = member } }
                            } label: {
                                Image(systemName: "ellipsis").foregroundStyle(Color.muted).frame(width: 44, height: 44).contentShape(.rect)
                            }
                            .accessibilityLabel("More options for \(friend.name)")
                        }
                    }
                    .frame(minHeight: 62)
                }
            }
            .padding(.top, 8)
        }
        .pageName("Invite friends")
        .sheet(item: $reporting) { ReportSheet(trip: trip, member: $0) }
        .alert("Block \(blocking?.name ?? "")?", isPresented: .init(get: { blocking != nil }, set: { if !$0 { blocking = nil } }), presenting: blocking) { member in
            Button("Block", role: .destructive) { store.block(member) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("You won't see the places they suggest, and they can't join trips you organize. They aren't told.") }
        .alert("Remove \(removing?.name ?? "")?", isPresented: .init(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { member in
            Button("Remove", role: .destructive) { store.removeMember(trip, member) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("They lose access to this trip and can't rejoin with the code. Costs they're part of stay in the sums.") }
    }
}

private struct ReportSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let trip: Trip
    let member: Member
    @State private var reason = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What happened?", text: $reason, prompt: .hint("What happened?"), axis: .vertical).lineLimit(4...8)
                        .onChange(of: reason) { reason = String(reason.prefix(1000)) }
                } footer: { Text("Reports go to the Togetherwhere team. \(member.name) isn't told.") }
            }
            .navigationTitle("Report \(member.name)").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") { store.report(trip, member, reason.trimmingCharacters(in: .whitespacesAndNewlines)); dismiss() }
                        .disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
