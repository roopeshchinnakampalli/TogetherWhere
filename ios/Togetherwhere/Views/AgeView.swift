import DeclaredAgeRange
import SwiftUI

/// Asked once after signing in: where someone lives, and whether they're old enough there.
struct AgeView: View {
    @Environment(Store.self) private var store
    @State private var home: Home?
    @State private var isOldEnough: Bool?
    @State private var tooYoung = false

    var body: some View {
        NavigationStack {
            if let limit = store.phoneSaysUnder ?? (tooYoung ? home?.ageLimit : nil) {
                TooYoungView(limit: limit, inIndia: home == .india && store.phoneSaysUnder == nil) { tooYoung = false }
            } else {
                questions
            }
        }
        #if DEBUG
        .onAppear {
            let screen = UserDefaults.standard.string(forKey: "screen")
            if screen == "ageindia" || screen == "young" { (home, isOldEnough, tooYoung) = (.india, screen == "ageindia", screen == "young") }
        }
        #endif
    }

    private var questions: some View {
        List {
            // Not in the bar, so that it lines up with the boxes on a wide screen
            Text("Before you start").heading().foregroundStyle(Color.ink)
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
            Section {
                ForEach(Home.allCases, id: \.self) { place in
                    choice(place.name, on: home == place) { if home != place { (home, isOldEnough) = (place, nil) } }
                }
            } header: { Text("Where do you live?") } footer: { Text("The age limit depends on where you live.") }
                .listRowBackground(Color.cell)
            if let limit = home?.ageLimit {
                Section("How old are you?") {
                    choice("Under \(limit)", on: isOldEnough == false) { isOldEnough = false }
                    choice("\(limit) or older", on: isOldEnough == true) { isOldEnough = true }
                }
                .listRowBackground(Color.cell)
            }
        }
        .listPage("Before you start").toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                Text("By continuing, you agree to our [privacy policy](https://www.togetherwhere.com/privacy).")
                    .font(.footnote).foregroundStyle(Color.muted).tint(.onTint).multilineTextAlignment(.center)
                BigButton(title: "Agree and continue", busy: store.busy) {
                    guard let home, let isOldEnough else { return }
                    if isOldEnough { store.confirmAge(home) } else { tooYoung = true }
                }
                .disabled(isOldEnough == nil)
            }
            .underList().padding(.vertical, 12).background(Color.page)
        }
    }

    private func choice(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(Color.ink)
                Spacer()
                if on { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.onTint) }
            }
            .frame(minHeight: 32).contentShape(.rect)
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct TooYoungView: View {
    @Environment(Store.self) private var store
    let limit: Int
    let inIndia: Bool
    let change: () -> Void
    @State private var deleting = false

    var body: some View {
        ContentUnavailableView {
            Text("You need to be \(limit)").font(.title2.bold())
        } description: {
            Text("\(inIndia ? "In India, " : "")Togetherwhere is only for people \(limit) and older. You're welcome back when you're \(limit).")
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                if store.phoneSaysUnder != nil {
                    Text("This comes from the age set on this iPhone.").font(.footnote).foregroundStyle(Color.muted).padding(.bottom, 6)
                    BigButton(title: "Check again") { store.askPhoneForAge() }
                } else {
                    BigButton(title: "Change my answer", action: change)
                }
                Button("Delete my account") { deleting = true }.font(.headline).foregroundStyle(Color.danger).frame(minHeight: 48)
                Text("Deleting removes your name and everything you added.").font(.footnote).foregroundStyle(Color.muted).multilineTextAlignment(.center)
            }
            .frame(maxWidth: 620).padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: .infinity)
        }
        .background(Color.page)
        .alert("Delete your account?", isPresented: $deleting) {
            Button("Delete", role: .destructive) { store.deleteAccount() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This can't be undone.") }
    }
}

/// Asks the phone for an age range where the law says apps must, such as Texas and California. The phone knows which places those are.
struct PhoneAgeCheck: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(\.requestAgeRange) private var requestAgeRange

    func body(content: Content) -> some View {
        content.task(id: store.ageAsks) {
            guard store.access == .signedIn, !store.isDemo, #available(iOS 26.2, *) else { return }
            guard (try? await AgeRangeService.shared.isEligibleForAgeFeatures) == true,
                  let answer = try? await requestAgeRange(ageGates: 13, 18) else { return }
            // Someone who doesn't share it goes by what they told us
            if case .sharing(let range) = answer { store.phoneSaid(from: range.lowerBound, to: range.upperBound) }
        }
    }
}
