import SwiftUI

/// Asked once after signing in when Apple shared no name: what friends should call you
struct NameView: View {
    @Environment(Store.self) private var store
    @State private var name = ""
    @FocusState private var typing: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Group {
                    // Their letter as soon as there is one
                    if clean.isEmpty {
                        Image(systemName: "person.fill").font(.system(size: 36, weight: .semibold)).foregroundStyle(Color.onFriend)
                            .frame(width: 84, height: 84).background(Color.sunny, in: .circle)
                    } else {
                        Avatar(friend: store.me(name: clean, look: store.look), size: 84)
                    }
                }
                .accessibilityHidden(true).padding(.top, 48).padding(.bottom, 24)
                Text("What should friends call you?").heading().multilineTextAlignment(.center)
                Text("Your name shows on trips you join, so friends know who is who.")
                    .foregroundStyle(Color.muted).multilineTextAlignment(.center).padding(.top, 10).padding(.bottom, 28)
                TextField("Your name", text: $name)
                    .textContentType(.name).textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.done)
                    .focused($typing).onSubmit(save)
                    .onChange(of: name) { if name.count > 40 { name = String(name.prefix(40)) } }
                    .padding(.horizontal, 18).frame(minHeight: 56).background(Color.cell, in: .rect(cornerRadius: 18))
                Group { if store.wordRefused { WordNote() } else { Text("You can change it later in Your account.") } }
                    .font(.footnote).foregroundStyle(Color.muted).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6).padding(.top, 10)
                BigButton(title: "Continue", busy: store.busy, action: save).disabled(clean.isEmpty).padding(.top, 28)
            }
            .foregroundStyle(Color.ink).padding(.horizontal, 24).frame(maxWidth: 520).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.page)
        .clearsWordNote(name)
        // With very large text the keyboard would push the question off the screen, so it waits for a tap
        .onAppear { typing = !textSize.isAccessibilitySize }
    }

    private func save() {
        guard !clean.isEmpty else { return }
        store.chooseName(clean)
    }
}
