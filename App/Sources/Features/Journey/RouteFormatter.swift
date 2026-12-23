import Foundation
import MetroDomain

/// Renders a route as shareable plain text in the current language.
enum RouteFormatter {
    /// Trains too rare to catch by turning up. Airport: news reports from 2023-24 give 60 to 120 minutes between trains.
    /// Hashtgerd: a March 2026 notice (Mehr 6775729, Shargh 1093720) gives 90 minutes, last trains 17:30 and 18:15.
    static func infrequentTrainNote(_ route: Route, model: AppModel, language: AppLanguage) -> String? {
        guard model.activeNetwork == nil else { return nil }
        let stations = Set(route.legs.flatMap(\.stations))
        var notes: [String] = []
        if !stations.isDisjoint(with: ["Namayeshgah-e Shahr-e Aftab", "Emam Khomeini Airport", "Shahr-e Parand"]) {
            notes.append(ProCopy.text("Airport and Parand trains can be an hour or more apart. This wait is not included; check the departure time first.",
                                      "قطارهای فرودگاه امام و پرند گاهی یک ساعت یا بیشتر با هم فاصله دارند. این انتظار در زمان سفر حساب نشده است؛ پیش از رفتن ساعت حرکت را بررسی کنید.", language))
        }
        if !stations.isDisjoint(with: ["Shahid Fakhrizadeh", "Shahid Sepahbod Qasem Soleimani"]) {
            notes.append(ProCopy.text("Trains between Golshahr and Hashtgerd are reported to run about every 90 minutes, the last around 17:30 from Golshahr and 18:15 from Hashtgerd. This wait is not included; check the departure time first.",
                                      "طبق گزارش‌ها، قطارهای بین گلشهر و هشتگرد حدود هر ۹۰ دقیقه حرکت می‌کنند و آخرین قطار حدود ۱۷:۳۰ از گلشهر و ۱۸:۱۵ از هشتگرد است. این انتظار در زمان سفر حساب نشده است؛ پیش از رفتن ساعت حرکت را بررسی کنید.", language))
        }
        return notes.isEmpty ? nil : notes.joined(separator: "\n")
    }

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
        if let note = infrequentTrainNote(route, model: model, language: lang) { lines.append(""); lines.append(note) }
        lines.append("")
        lines.append(Loc.appName.string(for: lang))
        return lines.joined(separator: "\n")
    }
}
