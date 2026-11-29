import ActivityKit
import Foundation
import MetroDomain

/// Mirrors the guided trip on the Lock Screen and Dynamic Island (Pro).
@MainActor
enum TripLiveActivity {
    static func sync(_ session: TripSession?, model: AppModel, settings: AppSettings, isPro: Bool) {
        let lang = settings.language
        var current: Activity<TripActivityAttributes>?
        for activity in Activity<TripActivityAttributes>.activities {
            if isPro, let session, current == nil, activity.attributes.tripID == session.id, activity.attributes.language == lang.rawValue {
                current = activity
            } else {
                Task { await activity.end(nil, dismissalPolicy: .immediate) }
            }
        }
        guard let session, isPro else { return }
        func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, lang) }
        func name(_ id: StationID) -> String { model.station(id).map { settings.stationName($0) } ?? id }
        let stop = session.stop
        let hint: String? = session.isAtDestination ? t("You have arrived", "به مقصد رسیدید")
            : session.isAtRideEnd ? t("Your stopover", "توقف بین راه")
            : stop.transferTo.map { t("Change to ", "تعویض به ") + Loc.lineName($0, language: lang) }
        let next = session.isAtRideEnd ? nil : session.ride.journeyStops[session.stopIndex + 1].stationID
        let state = TripActivityAttributes.ContentState(
            current: name(stop.stationID), next: next.map(name), hint: hint,
            remaining: Loc.stopsLabel(session.remainingStops, language: lang),
            progress: Double(session.completedStops) / Double(max(1, session.plan.totalStops)),
            colorHex: model.line(stop.line)?.colorHex ?? "#247566", arrived: session.isAtDestination)
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity = current {
            Task { await activity.update(content) }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            let attributes = TripActivityAttributes(
                tripID: session.id, language: lang.rawValue, title: name(session.plan.origin) + lang.arrow + name(session.plan.destination),
                currentLabel: t("Current station", "ایستگاه فعلی"), nextLabel: t("Next:", "بعدی:"),
                buttonLabel: t("Arrived", "رسیدم"), rightToLeft: lang == .farsi)
            // Starting needs the app in the foreground; a background update simply skips this.
            do { _ = try Activity.request(attributes: attributes, content: content) }
            catch { NSLog("Live Activity request failed: \(error)") }
        }
    }
}
