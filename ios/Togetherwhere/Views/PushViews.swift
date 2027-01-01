import SwiftUI

/// Says what notifications are for, just before Apple's own question. Apple's guidelines: one button, and no way around the question.
struct PushAskView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var asking = false
    @State private var height: CGFloat = 460

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Know when plans change").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text("Togetherwhere can send you a notification when:").foregroundStyle(Color.muted)
                }
                row("calendar", "The dates or the place are decided")
                row("person.2.fill", "A friend joins your trip")
                row("receipt", "Someone adds a cost you share, or pays you back")
                Text("You choose which ones in Your account.").font(.subheadline).foregroundStyle(Color.muted)
                BigButton(title: "Continue", busy: asking) {
                    asking = true
                    Task { await Push.shared.ask(); dismiss() }
                }
            }
            .foregroundStyle(Color.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24).padding(.top, 32).padding(.bottom, 16)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationBackground(Color.sheet)
        .interactiveDismissDisabled()
    }

    private func row(_ icon: String, _ words: String) -> some View {
        HStack(spacing: 14) {
            RowIcon(icon: icon, size: 40)
            Text(words).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The switches, opened from Your account
struct PushSettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var choices: PushChoices?
    @State private var failed = false

    var body: some View {
        let push = Push.shared
        List {
            if push.permission == .denied {
                Section {
                    Button("Open Settings") { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) } }.foregroundStyle(Color.onTint)
                } header: { Text("Notifications are off").textCase(nil) } footer: { Text("Turn them on for Togetherwhere in your \(Device.name)'s Settings.") }
                    .listRowBackground(Color.cell)
            } else if push.permission == .notDetermined {
                Section {
                    Button("Turn on notifications") { Task { await push.ask() } }.foregroundStyle(Color.onTint)
                } footer: { Text("Your \(Device.name) asks you first.") }
                    .listRowBackground(Color.cell)
            }
            if failed {
                Section {
                    Button("Try again") { Task { await load() } }.foregroundStyle(Color.onTint)
                } footer: { Text("Couldn't load your choices.") }
                    .listRowBackground(Color.cell)
            } else {
                Section {
                    toggle("Dates and place", "When they're decided or changed, and when someone suggests a place", \.plans)
                    toggle("Friends joining", "When someone joins your trip", \.people)
                    toggle("Costs and payments", "Costs you share, and paying each other back", \.money)
                    toggle("Trip reminder", "The day before you leave", \.reminder)
                } footer: {
                    Text("These apply to all your trips. You never get a notification for something you did yourself.")
                }
                .listRowBackground(Color.cell)
                .disabled(choices == nil || !push.isOn)
            }
        }
        .listPage("Notifications").navigationBarTitleDisplayMode(.inline)
        .task { await push.check(); await load() }
    }

    private func toggle(_ title: String, _ note: String, _ choice: WritableKeyPath<PushChoices, Bool>) -> some View {
        Toggle(isOn: Binding { (choices ?? PushChoices())[keyPath: choice] } set: { set(choice, $0) }) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(note).font(.subheadline).foregroundStyle(Color.muted)
            }
            .padding(.vertical, 3)
        }
        .tint(Color.go)
    }

    private func load() async {
        if store.isDemo { choices = PushChoices(); return }
        do { (choices, failed) = (try await API.pushChoices(), false) } catch { if !Task.isCancelled { failed = choices == nil } }
    }

    /// Shows at once and is saved in the background, one after another. Back to how it was if that fails.
    private func set(_ choice: WritableKeyPath<PushChoices, Bool>, _ on: Bool) {
        guard var new = choices else { return }
        let before = new[keyPath: choice]
        new[keyPath: choice] = on
        choices = new
        guard !store.isDemo else { return }
        let earlier = saving
        saving = Task {
            await earlier?.value
            do { try await API.savePushChoices(new) } catch {
                choices?[keyPath: choice] = before
                store.notice = store.explain(error)
            }
        }
    }

    @State private var saving: Task<Void, Never>?
}
