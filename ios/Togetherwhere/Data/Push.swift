import SwiftUI
import UserNotifications

/// Which notifications someone wants. All of them until they say otherwise.
struct PushChoices: Codable, Equatable {
    var plans = true
    var people = true
    var money = true
    var reminder = true
}

/// What a tapped notification opens, or a tapped widget
struct PushTarget: Equatable {
    let trip: String
    let page: String
    /// A notification is about something new, so the trip is loaded before its page shows
    let isNews: Bool

    init?(_ info: [AnyHashable: Any]) {
        guard let trip = info["trip"] as? String, UUID(uuidString: trip) != nil else { return nil }
        self.trip = trip.lowercased()
        page = info["page"] as? String ?? "trip"
        isNews = true
    }

    init?(_ url: URL) {
        guard let (trip, page) = TripLink.read(url) else { return nil }
        (self.trip, self.page, isNews) = (trip, page, false)
    }

    var path: [Route] {
        switch page {
        case "dates": [.trip(trip), .part(trip, .dates)]
        case "places": [.trip(trip), .part(trip, .places)]
        case "things": [.trip(trip), .part(trip, .things)]
        case "packing": [.trip(trip), .tool(trip, .packing)]
        case "bookings": [.trip(trip), .tool(trip, .bookings)]
        case "photos": [.trip(trip), .tool(trip, .photos)]
        case "costs": [.trip(trip), .part(trip, .costs)]
        case "settle": [.trip(trip), .settle(trip)]
        case "people": [.trip(trip), .people(trip)]
        default: [.trip(trip)]
        }
    }
}

/// Permission, this phone's address at Apple, and what happens when a notification is tapped or answered.
@MainActor @Observable
final class Push: NSObject {
    static let shared = Push()

    /// Nil until the phone has said
    private(set) var permission: UNAuthorizationStatus?
    /// A tapped notification whose page isn't open yet
    var opened: PushTarget?
    /// Goes up when one arrives while the app is open, so that the page shows what's new
    private(set) var arrivals = 0

    @ObservationIgnored private var token: String?
    @ObservationIgnored private var signedIn = false

    var isOn: Bool { permission == .authorized || permission == .provisional || permission == .ephemeral }

    /// Has to happen before the app finishes opening, or a tap that opened it is lost
    func prepare() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        // Both change something for a friend, so a locked phone asks who it is first
        let arrived = UNNotificationAction(identifier: "arrived", title: "It Arrived", options: .authenticationRequired, icon: .init(systemImageName: "checkmark"))
        let notYet = UNNotificationAction(identifier: "notyet", title: "Not Yet", options: .authenticationRequired, icon: .init(systemImageName: "xmark"))
        center.setNotificationCategories([
            UNNotificationCategory(identifier: "payment", actions: [arrived, notYet], intentIdentifiers: [], hiddenPreviewsBodyPlaceholder: "Payment", options: []),
            UNNotificationCategory(identifier: "trip", actions: [], intentIdentifiers: [], hiddenPreviewsBodyPlaceholder: "Trip update", options: []),
        ])
    }

    /// Someone can change their mind in Settings while the app is in the background
    func check() async {
        permission = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        if signedIn, isOn { UIApplication.shared.registerForRemoteNotifications() }
    }

    /// Apple's own question. It's shown only once; after that the answer is in Settings.
    func ask() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        await check()
    }

    /// Apple wants the address asked for each time the app opens, because it can change
    func signedIn(_ now: Bool) async {
        signedIn = now
        if now { await check() } else {
            token = nil
            UIApplication.shared.unregisterForRemoteNotifications()
        }
    }

    func got(_ data: Data) {
        let token = data.map { String(format: "%02x", $0) }.joined()
        self.token = token
        Task { await save(token) }
    }

    private func save(_ token: String) async {
        guard signedIn else { return }
        // Tried again the next time the app opens
        do { try await API.registerDevice(token) } catch { print("This phone wasn't registered: \(error)") }
    }

    /// Before signing out, while the server still knows who's asking
    func forgetPhone() async {
        guard let token else { return }
        try? await API.forgetDevice(token)
    }

    /// Nobody is looking at the app now, so a problem has to be told the same way
    private func answer(_ payment: String, arrived: Bool, on target: PushTarget?) async {
        do { try await API.answerPayment(payment, arrived: arrived) } catch {
            let words = String(describing: error)
            let note = UNMutableNotificationContent()
            note.title = "Your answer wasn’t saved"
            note.body = words.contains("already_answered") ? "That payment was already answered."
                : words.contains("not_your_payment") ? "That payment isn’t waiting anymore."
                : "Check your connection. The payment is still waiting in the trip."
            if let target { note.userInfo = ["trip": target.trip, "page": target.page] }
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "answer:\(payment)", content: note, trigger: nil))
        }
        arrivals += 1
    }
}

// With completion handlers, not async: the phone wants its answer on the main thread, and closes the app otherwise
extension Push: UNUserNotificationCenterDelegate {
    /// While the app is open nothing covers the screen: the page updates, and the notification waits in Notification Center
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        Task { @MainActor in
            self.arrivals += 1
            done(.list)
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler done: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let target = PushTarget(info), payment = info["payment"] as? String
        let action = response.actionIdentifier
        Task { @MainActor in
            await self.handle(action, target: target, payment: payment)
            done()
        }
    }

    private func handle(_ action: String, target: PushTarget?, payment: String?) async {
        switch action {
        case "arrived", "notyet": if let payment { await answer(payment, arrived: action == "arrived", on: target) }
        case UNNotificationDefaultActionIdentifier: opened = target
        default: break
        }
    }
}
