import Foundation

/// Assumption-based travel-time model. The source data contains **no timetable**,
/// so all times are explicitly approximate. Constants are tunable and surfaced
/// in the UI as "approximate".
public struct TravelEstimate: Sendable, Hashable {
    /// Seconds spent riding per stop (dwell + travel between two stations).
    public static let secondsPerStop: Double = 120   // ~2 min/stop
    /// Seconds added per transfer (walk between platforms + wait).
    public static let secondsPerTransfer: Double = 240 // ~4 min/transfer

    /// Extra riding time where two neighbouring stations are far apart, as on the suburban lines.
    /// `secondsPerStop` covers a usual gap (the median is 1.1 km); the rest is ridden at 45 km/h. That speed fits the operator's
    /// 56 minutes for Tehran (Sadeghiyeh) - Golshahr with all stops (Tehran Metro operating company, Hamshahri Online 781982, August 2023).
    static func extraSeconds(from: Coordinate?, to: Coordinate?) -> Double {
        guard let from, let to else { return 0 }
        return max(0, from.distance(to: to) - 1_200) / (45_000 / 3_600)
    }

    public let totalSeconds: Double
    /// Always true for this data set — there is no real timetable.
    public let isApproximate: Bool

    public init(stops: Int, transfers: Int, timing: RouteTiming = RouteTiming(), extraSeconds: Double = 0) {
        let safe = RouteTiming(secondsPerStop: timing.secondsPerStop, secondsPerTransfer: timing.secondsPerTransfer)
        self.totalSeconds = Double(max(0, stops)) * safe.secondsPerStop
            + Double(max(0, transfers)) * safe.secondsPerTransfer + extraSeconds
        self.isApproximate = true
    }

    public var totalMinutes: Int { Int((totalSeconds / 60).rounded(.up)) }
}

public extension Route {
    /// Approximate travel-time estimate for this route.
    var estimate: TravelEstimate {
        TravelEstimate(stops: totalStops, transfers: transferCount, timing: timing ?? RouteTiming(),
                       extraSeconds: legs.reduce(0) { $0 + ($1.extraSeconds?.reduce(0, +) ?? 0) })
    }
}

/// User-editable assumptions, not a timetable or real-time prediction.
public struct RouteTiming: Codable, Hashable, Sendable {
    public let secondsPerStop: Double
    public let secondsPerTransfer: Double
    public init(secondsPerStop: Double = 120, secondsPerTransfer: Double = 240) {
        self.secondsPerStop = secondsPerStop.isFinite ? min(1800, max(15, secondsPerStop)) : 120
        self.secondsPerTransfer = secondsPerTransfer.isFinite ? min(1800, max(0, secondsPerTransfer)) : 240
    }
}
