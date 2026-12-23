import UIKit
import UserNotifications
import MetroDomain

/// Tells the rider when a planned stopover ends. Follows the active trip, so moving on or ending it cancels the alert.
@MainActor
enum StopoverAlert {
    private static let id = "metro.stopover"

    static func sync(_ session: TripSession?, model: AppModel, settings: AppSettings, isPro: Bool) {
        let center = UNUserNotificationCenter.current()
        guard isPro, let session, model.canDisplay(session.plan), let ends = session.stopoverEnds, ends > .now else {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            center.removeDeliveredNotifications(withIdentifiers: [id])
            return
        }
        let lang = settings.language
        func name(_ id: StationID) -> String { model.station(id).map { settings.stationName($0) } ?? id }
        let content = UNMutableNotificationContent()
        content.title = ProCopy.text("Your stopover is over", "توقف شما تمام شد", lang)
        content.body = ProCopy.text("Time to continue from ", "وقت ادامه مسیر از ", lang) + name(session.stop.stationID)
            + ProCopy.text(" to ", " به ", lang) + name(session.plan.destination)
        content.sound = .default
        content.userInfo = ["journeyURL": TripActivityAttributes.tripURL.absoluteString]
        Task {
            // The Lock Screen button can get here in the background, where iOS cannot ask for permission.
            if UIApplication.shared.applicationState == .active {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
            }
            // The rider may have moved on while the permission question was open.
            guard TripStore.shared.active?.id == session.id, TripStore.shared.active?.stopoverEnds == ends, ends > .now else { return }
            try? await center.add(UNNotificationRequest(identifier: id, content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: ends.timeIntervalSinceNow, repeats: false)))
        }
    }
}
