import ActivityKit
import AppIntents
import Foundation

/// Live Activity for a guided trip. Compiled into the app and the widget extension.
/// Strings arrive already localized because the extension cannot read the app's language setting.
struct TripActivityAttributes: ActivityAttributes {
    /// Opens the trip in progress. Used by the Live Activity and the stopover notification.
    static let tripURL = URL(string: "metro://trip")!
    struct ContentState: Codable, Hashable {
        var current: String
        var next: String?
        var hint: String?
        var hintIcon: String?
        var remaining: String
        var progress: Double
        var colorHex: String
        var arrived: Bool
        var arrival: String?
        /// Replaces the usual button text, e.g. at a stopover.
        var buttonLabel: String?
    }
    /// Attributes are fixed for an activity's lifetime; a different trip or language needs a new activity.
    var tripID: UUID
    var language: String
    var title: String
    var currentLabel: String
    var nextLabel: String
    var buttonLabel: String
    var rightToLeft: Bool
}

/// "Reached next station" from the Lock Screen. Runs in the app process, which owns trip state.
struct AdvanceTripIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Reached next station"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        await MainActor.run { TripStore.shared.advance() }
        #endif
        return .result()
    }
}
