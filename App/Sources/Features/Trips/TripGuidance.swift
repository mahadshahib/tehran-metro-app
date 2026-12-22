import SwiftUI
import MetroDomain

/// What the rider has to do now or at the very next stop. Shared by the trip screen, voice and Live Activity.
struct TripGuidance {
    let text: String
    let icon: String

    init?(_ session: TripSession, model: AppModel, settings: AppSettings, now: Date = .now) {
        let lang = settings.language
        func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, lang) }
        func change(at stop: JourneyStop, to line: LineID) -> String {
            let toward = session.ride.legs.first { $0.line == line && $0.from == stop.stationID }?.towardTerminal
            let terminal = toward.map { id in " " + Loc.toward.string(for: lang) + " " + (model.station(id).map { settings.stationName($0) } ?? id) }
            // Same line, separate trains (the airport branches).
            return (line == stop.line ? t("another train on ", "قطار دیگر در ") : "") + Loc.lineName(line, language: lang) + (terminal ?? "")
        }
        if session.isAtDestination {
            text = t("You have arrived", "به مقصد رسیدید"); icon = "checkmark.seal.fill"
        } else if session.isAtRideEnd {
            let ends = session.stopoverEnds
            text = ends.map { $0 <= now } == true ? t("Stopover over: time to continue", "توقف تمام شد؛ وقت ادامه مسیر است")
                : t("Your stopover", "توقف بین راه") + (ends.map { t(" · until ", " · تا ") + Numerals.approximateClock($0, language: lang) } ?? "")
            icon = "cup.and.saucer.fill"
        } else if let line = session.stop.transferTo {
            text = t("Change to ", "تعویض به ") + change(at: session.stop, to: line); icon = "arrow.triangle.swap"
        } else if let next = session.nextStop, let line = next.transferTo {
            text = t("Next stop: change to ", "ایستگاه بعد: تعویض به ") + change(at: next, to: line); icon = "arrow.triangle.swap"
        } else if session.nextStop?.id == session.ride.journeyStops.count - 1 {
            text = t("Get off at the next stop", "ایستگاه بعد پیاده شوید"); icon = "figure.walk"
        } else { return nil }
    }
}

extension Numerals {
    static func clock(_ date: Date, language: AppLanguage) -> String {
        date.formatted(.dateTime.hour().minute().locale(locale(for: language)))
    }
    /// A word in Persian: "≈" drifts to the wrong side of the digits in right-to-left text.
    static func approximateClock(_ date: Date, language: AppLanguage) -> String {
        (language == .farsi ? "حدود " : "≈ ") + clock(date, language: language)
    }
}

/// Clock time of arrival for a rider who sets off now.
struct LeaveNowArrival: View {
    @Environment(AppSettings.self) private var settings
    let seconds: Double
    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .trailing, spacing: 2) {
                Text(Numerals.approximateClock(context.date.addingTimeInterval(seconds), language: settings.language)).font(.app(.title3, weight: .bold))
                Text(ProCopy.text("Arrival if you leave now", "رسیدن، اگر الان راه بیفتید", settings.language)).font(.app(.caption2)).foregroundStyle(.secondary)
            }
        }.accessibilityElement(children: .combine)
    }
}
