import EventKitUI
import MessageUI
import SwiftUI

/// Whether a sheet, a menu or an alert is open over the page
@MainActor enum Screen {
    static var isCovered: Bool {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.contains { $0.presentedViewController != nil }
    }
}

/// The phone's own "new event" page with the trip filled in. It needs no access to the calendar.
struct AddToCalendar: UIViewControllerRepresentable {
    let trip: Trip
    let start: String
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let page = EKEventEditViewController()
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = trip.name
        event.location = trip.place.map { [$0.name, $0.whereabouts].compactMap(\.self).joined(separator: ", ") }
        event.isAllDay = true
        event.startDate = Day.date(start)
        event.endDate = Day.date(Day.adding(trip.nights, to: start))
        page.eventStore = store
        page.event = event
        page.editViewDelegate = context.coordinator
        return page
    }

    func updateUIViewController(_ page: EKEventEditViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator { dismiss() } }

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let close: () -> Void
        init(_ close: @escaping () -> Void) { self.close = close }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) { close() }
    }
}

/// A new text in Messages. The person picks who gets it.
struct GroupText: UIViewControllerRepresentable {
    let text: String
    @Environment(\.dismiss) private var dismiss

    static var isPossible: Bool { MFMessageComposeViewController.canSendText() }

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let page = MFMessageComposeViewController()
        page.body = text
        page.messageComposeDelegate = context.coordinator
        return page
    }

    func updateUIViewController(_ page: MFMessageComposeViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator { dismiss() } }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let close: () -> Void
        init(_ close: @escaping () -> Void) { self.close = close }
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) { close() }
    }
}
