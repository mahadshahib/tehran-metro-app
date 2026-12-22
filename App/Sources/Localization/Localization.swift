import Foundation
import SwiftUI
import MetroDomain

/// A bilingual string. We centralize copy in code (rather than only in an
/// `.xcstrings` catalog) because the app supports a **per-app language override**
/// that must be independent of the system language and work fully offline. This
/// makes the override deterministic and unit-testable. Numerals and calendars
/// still go through locale-aware system formatters.
struct LocalizedText {
    let en: String
    let fa: String

    func string(for language: AppLanguage) -> String {
        language == .farsi ? fa : en
    }
}

/// Locale-aware numeral + measurement formatting.
enum Numerals {
    static func locale(for language: AppLanguage) -> Locale {
        Locale(identifier: language == .farsi ? "fa_IR" : "en_US@hours=h23")   // 24-hour, as Iran reads time
    }

    /// Format an integer using the language's native digits (۰۱۲ vs 012).
    /// Delegates to the domain layer so the logic is unit-tested there.
    static func string(_ value: Int, language: AppLanguage) -> String {
        NumberLocalization.string(value, language: language)
    }

    /// Format a distance in meters → "450 m" / "۱٫۲ km" with native digits.
    static func distance(meters: Double, language: AppLanguage) -> String {
        let formatter = MeasurementFormatter()
        formatter.locale = locale(for: language)
        // Always metric (en_US would give feet and miles); pick m or km ourselves.
        formatter.unitOptions = .providedUnit
        // Persian's medium style drops the space ("۱۴متر"); the long style keeps it.
        if language == .farsi { formatter.unitStyle = .long }
        // One decimal only between 1 and 10 km: "۱٫۲ km" helps, "۱۲٬۴۹۳٫۶ km" is noise.
        formatter.numberFormatter.maximumFractionDigits = (1000..<10_000).contains(meters) ? 1 : 0
        let measurement = Measurement(value: meters, unit: UnitLength.meters)
        return formatter.string(from: meters >= 1000 ? measurement.converted(to: .kilometers) : measurement)
    }

    /// Approximate walking time for a straight-line distance, in whole minutes.
    /// Assumes ~80 m/min (≈4.8 km/h); always at least 1 minute. Clearly an
    /// estimate — actual walking routes are longer than the crow-flies distance.
    static func walkingMinutes(meters: Double) -> Int {
        max(1, Int((meters / 80).rounded(.up)))
    }

    /// Format a duration in minutes → "12 min" / "۱۲ دقیقه".
    static func minutes(_ value: Int, language: AppLanguage) -> String {
        let number = string(value, language: language)
        return language == .farsi ? "\(number) دقیقه" : "\(value) min"
    }
}

extension AppLanguage {
    /// "A → B" separator; an unmirrored → points back at the origin in right-to-left text.
    var arrow: String { self == .farsi ? " ← " : " → " }
    var layoutDirection: LayoutDirection { isRTL ? .rightToLeft : .leftToRight }
    var swiftUILocale: Locale { Numerals.locale(for: self) }
    /// A calendar without a locale formats with Latin digits, so it carries the language's locale.
    var calendar: Calendar {
        var calendar = Calendar(identifier: self == .farsi ? .persian : .gregorian)
        calendar.locale = swiftUILocale
        return calendar
    }
}
