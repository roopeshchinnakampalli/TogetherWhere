import AuthenticationServices
import SwiftUI

struct WelcomeView: View {
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var nonce = AppleSignIn.makeNonce()
    @State private var askForCode = false
    @State private var code = ""
    @State private var covered: CGFloat = 0
    @State private var wide = false
    /// Where iPhone Duo keeps the clock and the camera, at the side
    @State private var side: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Get everyone on the same trip")
                .font(.system(size: 38, weight: .bold)).tracking(-1.1).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Agree on dates, pick a place and split the costs with your friends.")
                .foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
            SignInWithAppleButton(.continue) { request in
                nonce = AppleSignIn.makeNonce()
                request.requestedScopes = [.fullName]
                request.nonce = AppleSignIn.hash(nonce)
            } onCompletion: { result in
                switch result {
                case .success(let authorization): store.finishApple(authorization, nonce: nonce)
                case .failure(let error):
                    if (error as? ASAuthorizationError)?.code != .canceled { store.notice = "Apple didn't sign you in. Try again." }
                }
            }
            .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
            .id(scheme)   // the button keeps its first color otherwise
            .frame(height: 54)
            .clipShape(.capsule)
            .disabled(store.busy)
            Button {
                code = store.pendingCode ?? ""
                askForCode = true
            } label: {
                Text(store.pendingCode.map { "Invite code \($0) saved" } ?? "I have an invite code")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 54)
            }
            .pill(.tint)
            #if DEBUG
            Button("Test sign-in (debug builds only)") { store.signInForTesting() }
                .font(.footnote).frame(maxWidth: .infinity, minHeight: 44)
            #endif
        }
        .foregroundStyle(Color.ink)
        .frame(maxWidth: Device.isPad ? 480 : nil)
        .padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 12)
        .padding(.bottom, wide ? 16 : 0)
        .frame(maxWidth: Device.isPad ? .infinity : nil)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 34, bottomLeadingRadius: wide ? 34 : 0, bottomTrailingRadius: wide ? 34 : 0, topTrailingRadius: 34).fill(Color.sheet)
                .shadow(color: .black.opacity(0.16), radius: 14, y: -6).ignoresSafeArea(edges: wide ? [] : .bottom)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height + $0.safeAreaInsets.bottom } action: { covered = $0 }
        // At the left of a wide screen, with the picture beside it
        .frame(maxWidth: wide ? SidePanel.width : .infinity).padding(.leading, wide ? SidePanel.edge : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: wide ? .leading : .bottom)
        .background(alignment: .top) {
            Gathering(covered: wide ? 0 : covered, left: wide ? SidePanel.whole : 0, right: side).ignoresSafeArea()
        }
        .onGeometryChange(for: Bool.self) { $0.isWide && $0.size.width > $0.size.height } action: { wide = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.trailing } action: { side = $0 }
        .alert("Your invite code", isPresented: $askForCode) {
            TextField("ABC234", text: $code, prompt: .hint("ABC234")).textInputAutocapitalization(.characters).autocorrectionDisabled()
            Button("Save") {
                let clean = InviteCode.clean(code)
                store.pendingCode = clean.count == 6 ? clean : nil
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Type the 6 characters your friend sent you. You'll see the trip as soon as you sign in.")
        }
    }
}

/// Five friends whose ways meet and lead to one flag
private struct Gathering: View {
    /// How much of the bottom is behind the sheet
    let covered: CGFloat
    /// How much of the sides is behind the card, or behind the clock
    let left: CGFloat
    let right: CGFloat
    private let friends: [(letters: String, color: Color, x: CGFloat, y: CGFloat)] = [
        ("Y", .sunny, 44, 112), ("Ma", .friends[0], 128, 74), ("D", .friends[1], 214, 96), ("S", .friends[2], 300, 72), ("Mi", .friends[3], 352, 150),
    ]

    var body: some View {
        GeometryReader { area in
            let scale = (area.size.width - left - right) / 390
            // On a short screen the ways get shorter, so that the flag stays above the sheet
            let squeeze = min(1, max(0.36, ((area.size.height - covered) / scale - 14 - 72) / (478 - 72)))
            let fit = CGAffineTransform(a: 1, b: 0, c: 0, d: squeeze, tx: 0, ty: 72 * (1 - squeeze))
            ZStack(alignment: .topLeading) {
                Terrain(lakes: ["M -10 250 C 60 262 92 300 80 336 C 66 372 20 380 -10 372 Z"],
                        trees: [(332, 300, 1.1), (354, 322, 0.9), (312, 326, 0.8), (26, 440, 1), (48, 456, 0.8), (360, 430, 1), (120, 284, 0.8), (262, 400, 0.8)], firstHill: 60)
                Canvas { canvas, _ in
                    canvas.translateBy(x: left, y: 0)
                    canvas.scaleBy(x: scale, y: scale)
                    let ways = friends.map { Path(drawing: "M \($0.x) \($0.y) C \($0.x) \($0.y + 90) \(195 + ($0.x - 195) * 0.55) 236 195 318").applying(fit) }
                    let together = Path(drawing: "M 195 318 C 195 372 96 372 104 420 C 112 462 250 440 292 478").applying(fit)
                    func round(_ width: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round) }
                    for way in ways { canvas.stroke(way, with: .color(.road), style: round(13)) }
                    for (way, friend) in zip(ways, friends) { canvas.stroke(way, with: .color(friend.color), style: round(6)) }
                    canvas.stroke(together, with: .color(.road), style: round(17))
                    canvas.stroke(together, with: .color(.trail), style: round(8))
                }
                ForEach(friends, id: \.letters) { friend in
                    Avatar(friend: Friend(id: "", name: "", letters: friend.letters, color: friend.color, isMe: false), size: 50 * scale, ring: .road)
                        .position(x: left + friend.x * scale, y: (72 + (friend.y - 72) * squeeze) * scale)
                }
                TripFlag().scaleEffect(scale, anchor: .topLeading).offset(x: left + 282 * scale, y: (72 + 406 * squeeze - 48) * scale)
            }
        }
        .accessibilityHidden(true)
    }
}
