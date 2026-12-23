import SwiftUI
import MetroDomain

/// A saved or recent route in a list: its name or stations, then the stopover, time and changes on today's network.
struct SavedRouteLabel: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SubscriptionStore.self) private var subscription
    let origin: StationID
    let destination: StationID
    let via: StationID?
    let stopoverMinutes: Int
    var customName: String?

    private func name(_ id: StationID) -> String { model.station(id).map { settings.stationName($0) } ?? id }

    var body: some View {
        let lang = settings.language
        let stations = name(origin) + lang.arrow + name(destination)
        VStack(alignment: .leading, spacing: 2) {
            Text(customName ?? stations).font(.app(.body, weight: .medium)).foregroundStyle(.primary)
            Group {
                if customName != nil { Text(stations) }
                if let via { Text(ProCopy.text("Via ", "توقف در ", lang) + name(via)) }
                Text(summary)
            }.font(.app(.caption)).foregroundStyle(.secondary)
        }.multilineTextAlignment(.leading)
    }

    private var summary: String {
        let lang = settings.language
        // The route type the planner will open with.
        let mode = settings.preferredRouteMode == .fastestEstimated && !subscription.isPro ? .fewestTransfers : settings.preferredRouteMode
        guard let plan = try? model.engine.plan(from: origin, to: destination, via: via, stopoverMinutes: stopoverMinutes, mode: mode) else {
            return ProCopy.text("No route right now", "فعلاً مسیری پیدا نشد", lang)
        }
        return Numerals.minutes(plan.totalMinutes, language: lang) + ProCopy.text(" approx.", " تقریبی", lang) + " · " + Loc.transfersLabel(plan.transferCount, language: lang)
    }
}
