import os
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
                    Logger(subsystem: "tapped", category: "").notice("url \(url.absoluteString, privacy: .public)")
                    if url == TripLink.new { store.startsTrip = true }
                    else if let target = PushTarget(url) { Push.shared.opened = target }
                    else if let code = InviteCode.find(in: url) { store.pendingCode = code }
                }
        }
    }
}

/// The app turns with the phone only on a screen as large as the inside of iPhone Duo. Other iPhones stay upright.
final class Turning: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Device.isPad = UIDevice.current.userInterfaceIdiom == .pad
        Push.shared.prepare()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) { Push.shared.got(token) }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("No notifications on this phone: \(error)")
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        if Device.isPad { return .all }
        guard let size = window?.bounds.size else { return .portrait }
        return min(size.width, size.height) >= 600 ? .all : .portrait
    }
}

enum Device {
    /// Set once, before the first page shows
    nonisolated(unsafe) static var isPad = false
    static var name: String { isPad ? "iPad" : "iPhone" }

    /// Room for the trip and a page next to each other. An iPad has it upright too. An iPhone Duo has it only when it's open and sideways.
    static func isWide(_ width: CGFloat, _ tall: CGFloat, pad: Bool = isPad) -> Bool { width >= 700 && tall >= 500 && (pad || width > tall) }
}

enum InviteCode {
    /// Opens the app at the trip, or a page that says how to get the app
    static func link(_ code: String) -> URL { URL(string: "https://www.togetherwhere.com/join/\(code)")! }

    /// The code in https://www.togetherwhere.com/join/ABC234 or togetherwhere://join/ABC234
    static func find(in url: URL) -> String? {
        let site = ["www.togetherwhere.com", "togetherwhere.com"].contains(url.host()?.lowercased() ?? "") && url.pathComponents.dropFirst().first == "join"
        guard site && url.pathComponents.count == 3 || url.scheme == "togetherwhere" && url.host() == "join" else { return nil }
        let code = clean(url.lastPathComponent)
        return code.count == 6 ? code : nil
    }

    /// What someone types or pastes, which can be a whole invite message with a link in it
    static func clean(_ text: String) -> String {
        if let link = text.firstMatch(of: /(?i)togetherwhere(?:\.com\/|:\/\/)join\/([a-z0-9]{6})(?![a-z0-9])/) { return link.1.uppercased() }
        return String(text.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(6))
    }
}

enum Route: Hashable {
    case trip(String), part(String, Part), tool(String, Tool), people(String), settle(String), account, notifications
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack(alignment: .top) {
            switch store.access {
            case .loading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.land)
            case .signedOut: WelcomeView()
            case .signedIn: if store.needsAge || store.phoneSaysUnder != nil { AgeView() } else if store.needsName { NameView() } else { TripsView() }
            }
        }
        .modifier(PhoneAgeCheck())
        .overlay(alignment: .top) { NoticeView() }
        .task(id: ready) { if let ready { await Push.shared.signedIn(ready) } }
        .onChange(of: phase) { if phase == .active { Task { await Push.shared.check() } } }
    }

    /// Whether this phone can get someone's notifications. Nil while that isn't known yet.
    private var ready: Bool? {
        switch store.access {
        case .loading: nil
        case .signedOut: false
        case .signedIn: store.isDemo ? nil : true
        }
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
