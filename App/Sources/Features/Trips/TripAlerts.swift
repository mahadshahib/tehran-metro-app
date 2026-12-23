import UIKit
import UserNotifications
import MetroDomain

/// Notifications for the active trip: the end of a planned stopover and, if the rider wants them, stops where they change or get off.
/// Every progress change replaces them, so moving on or ending the trip cancels the old ones.
@MainActor
enum TripAlerts {
    private static let stopoverID = "metro.stopover"
    private static let stopIDs = (0..<8).map { "metro.stop.\($0)" }

    static func sync(_ session: TripSession?, model: AppModel, settings: AppSettings, isPro: Bool) {
        let center = UNUserNotificationCenter.current()
        var alerts: [(id: String, date: Date, title: String, body: String)] = []
        if isPro, let session, model.canDisplay(session.plan) {
            let lang = settings.language
            func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, lang) }
            func name(_ id: StationID) -> String { model.station(id).map { settings.stationName($0) } ?? id }
            if let ends = session.stopoverEnds {
                alerts.append((stopoverID, ends, t("Your stopover is over", "توقف شما تمام شد"),
                               t("Time to continue from ", "وقت ادامه مسیر از ") + name(session.stop.stationID) + t(" to ", " به ") + name(session.plan.destination)))
            }
            if TripStore.shared.stopAlerts {
                for (id, alert) in zip(stopIDs, session.stopAlerts) {
                    let station = name(alert.stop.stationID)
                    alerts.append((id, alert.date,
                                   alert.stop.transferTo == nil ? t("Get off soon: ", "نزدیک پیاده شدن: ") + station : t("Change trains soon: ", "نزدیک تعویض قطار: ") + station,
                                   t("About one stop away by the estimated time. Check the station name before you get off.",
                                     "طبق زمان تقریبی، حدود یک ایستگاه مانده است. پیش از پیاده شدن نام ایستگاه را ببینید.")))
                }
            }
            alerts.removeAll { $0.date <= .now }
        }
        let unused = ([stopoverID] + stopIDs).filter { id in !alerts.contains { $0.id == id } }
        center.removePendingNotificationRequests(withIdentifiers: unused)
        center.removeDeliveredNotifications(withIdentifiers: unused)
        guard !alerts.isEmpty else { return }
        Task {
            // The Lock Screen button can get here in the background, where iOS cannot ask for permission.
            if UIApplication.shared.applicationState == .active {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
            }
            for alert in alerts {
                // The rider may have moved on or turned alerts off while the permission question was open.
                guard TripStore.shared.active == session, alert.id == stopoverID || TripStore.shared.stopAlerts, alert.date > .now else { continue }
                let content = UNMutableNotificationContent()
                content.title = alert.title
                content.body = alert.body
                content.sound = .default
                content.userInfo = ["journeyURL": TripActivityAttributes.tripURL.absoluteString]
                try? await center.add(UNNotificationRequest(identifier: alert.id, content: content,
                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, alert.date.timeIntervalSinceNow), repeats: false)))
            }
        }
    }
}
