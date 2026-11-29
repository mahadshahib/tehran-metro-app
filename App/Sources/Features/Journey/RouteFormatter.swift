import Foundation
import MetroDomain

/// Renders a route as shareable plain text in the current language.
enum RouteFormatter {
    static func shareText(_ plan: JourneyPlan, model: AppModel, settings: AppSettings) -> String {
        var parts = plan.rides.enumerated().map { index, route in
            (plan.rides.count > 1 ? ProCopy.text("Ride ", "بخش ", settings.language) + Numerals.string(index + 1, language: settings.language) + "\n" : "")
                + shareText(route, model: model, settings: settings)
        }
        if plan.via != nil {
            parts.insert(ProCopy.text("Stopover: ", "مدت توقف: ", settings.language) + Numerals.minutes(plan.stopoverMinutes, language: settings.language), at: 1)
            parts.append(ProCopy.text("Total estimate: ", "زمان تقریبی کل: ", settings.language) + Numerals.minutes(plan.totalMinutes, language: settings.language))
        }
        return parts.joined(separator: "\n\n")
    }

    static func shareText(_ route: Route, model: AppModel, settings: AppSettings) -> String {
        let lang = settings.language
        func name(_ id: StationID) -> String { model.station(id).map { settings.stationName($0) } ?? id }

        var lines: [String] = []
        lines.append("\(name(route.origin))\(lang.arrow)\(name(route.destination))")
        lines.append("\(Loc.stopsLabel(route.totalStops, language: lang)) · \(Loc.transfersLabel(route.transferCount, language: lang)) · \(Numerals.minutes(route.estimate.totalMinutes, language: lang)) (\(Loc.approximate.string(for: lang)))")
        lines.append("")
        for (index, leg) in route.legs.enumerated() {
            let step = Numerals.string(index + 1, language: lang)
            lines.append("\(step). \(Loc.lineName(leg.line, language: lang)) — \(Loc.toward.string(for: lang)) \(name(leg.towardTerminal))")
            lines.append("   \(Loc.board.string(for: lang)): \(name(leg.from))\(lang.arrow)\(name(leg.to)) (\(Loc.stopsLabel(leg.stopCount, language: lang)))")
        }
        lines.append("")
        lines.append(Loc.appName.string(for: lang))
        return lines.joined(separator: "\n")
    }
}
