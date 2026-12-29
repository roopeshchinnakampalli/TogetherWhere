import SwiftUI

@main
struct TogetherwhereApp: App {
    @UIApplicationDelegateAdaptor(Turning.self) private var turning
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(.go)
                .task { await store.start() }
                .onOpenURL { url in
                    // togetherwhere://join/ABC234
                    guard url.scheme == "togetherwhere", url.host() == "join" else { return }
                    store.pendingCode = InviteCode.clean(url.lastPathComponent)
                }
        }
    }
}

/// The app turns with the phone only on a screen as large as the inside of iPhone Duo. Other iPhones stay upright.
final class Turning: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        guard let size = window?.bounds.size else { return .portrait }
        return min(size.width, size.height) >= 600 ? .all : .portrait
    }
}

enum InviteCode {
    static func clean(_ text: String) -> String {
        String(text.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(6))
    }
}

enum Route: Hashable {
    case trip(String), part(String, Part), tool(String, Tool), people(String), settle(String), account
}

struct RootView: View {
    @Environment(Store.self) private var store

    var body: some View {
        ZStack(alignment: .top) {
            switch store.access {
            case .loading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.land)
            case .signedOut: WelcomeView()
            case .signedIn: if store.needsAge || store.phoneSaysUnder != nil { AgeView() } else { TripsView() }
            }
        }
        .modifier(PhoneAgeCheck())
        .overlay(alignment: .top) { NoticeView() }
    }
}

/// A short message that floats at the top and goes away by itself.
private struct NoticeView: View {
    @Environment(Store.self) private var store

    var body: some View {
        ZStack {
            if let notice = store.notice {
                Text(notice)
                    .font(.headline)
                    .foregroundStyle(Color.ink)
                    .padding(.horizontal, 22).padding(.vertical, 13)
                    .glassEffect(.regular.tint(Color.card.opacity(0.7)))
                    .padding(.horizontal, 20)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: notice) {
                        AccessibilityNotification.Announcement(notice).post()
                        try? await Task.sleep(for: .seconds(notice.count > 30 ? 4.5 : 2.6))
                        if !Task.isCancelled { store.notice = nil }
                    }
            }
        }
        .animation(.snappy, value: store.notice)
    }
}
