import AuthenticationServices
import SwiftUI

extension View {
    /// Asks before deleting the account, then has Apple confirm who it is
    func deletesAccount(asking: Binding<Bool>) -> some View { modifier(DeleteAccount(asking: asking)) }
}

private struct DeleteAccount: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(\.authorizationController) private var apple
    @Binding var asking: Bool
    @State private var deletingAnyway = false

    func body(content: Content) -> some View {
        content
            .alert("Delete your account?", isPresented: $asking) {
                Button("Delete account", role: .destructive) { confirmWithApple() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your name, votes, free days, private bookings and payment names are deleted right away and can't be brought back. Costs you're part of and things you shared stay, under \"Former member\", so your friends' sums still add up. Apple asks you to confirm first.")
            }
            .alert("Delete without Apple?", isPresented: $deletingAnyway) {
                Button("Delete account", role: .destructive) { store.deleteAccount(appleCode: nil) }
                Button("Keep my account", role: .cancel) {}
            } message: {
                Text("Everything here is deleted either way. Togetherwhere stays in your list of apps that use Sign in with Apple until you remove it in Settings.")
            }
    }

    /// Apple gives a fresh code only when the person confirms it's them. With it, our access to their Apple account ends too.
    private func confirmWithApple() {
        guard !store.isDemo else { return }
        Task {
            do {
                guard case .appleID(let credential) = try await apple.performRequest(ASAuthorizationAppleIDProvider().createRequest()),
                      let code = credential.authorizationCode.flatMap({ String(data: $0, encoding: .utf8) }) else { deletingAnyway = true; return }
                store.deleteAccount(appleCode: code)
            } catch { deletingAnyway = true }
        }
    }
}
