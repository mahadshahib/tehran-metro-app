import Foundation

/// One or two independently optimized rides, separated by an intentional stopover.
/// A stopover ends the first ride; boarding directions are recalculated for the next ride.
public struct JourneyPlan: Codable, Hashable, Sendable {
    public let rides: [Route]
    public let stopoverMinutes: Int
    public var origin: StationID { rides.first?.origin ?? "" }
    public var destination: StationID { rides.last?.destination ?? "" }
    public var via: StationID? { rides.count > 1 ? rides.first?.destination : nil }
    public var mode: RouteMode { rides.first?.mode ?? .fewestTransfers }
    public var totalStops: Int { rides.reduce(0) { $0 + $1.totalStops } }
    public var transferCount: Int { rides.reduce(0) { $0 + $1.transferCount } }
    public var totalSeconds: Double { rides.reduce(0) { $0 + $1.estimate.totalSeconds } + Double(stopoverMinutes * 60) }
    public var totalMinutes: Int { Int((totalSeconds / 60).rounded(.up)) }

    public init(rides: [Route], stopoverMinutes: Int = 0) {
        self.rides = rides
        self.stopoverMinutes = rides.count > 1 ? min(240, max(0, stopoverMinutes)) : 0
    }
    private enum CodingKeys: CodingKey { case rides, stopoverMinutes }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(rides: try c.decode([Route].self, forKey: .rides), stopoverMinutes: try c.decode(Int.self, forKey: .stopoverMinutes))
    }
    public func suggestedDeparture(arrivingAt date: Date, bufferMinutes: Int) -> Date {
        date.addingTimeInterval(-totalSeconds - Double(max(0, bufferMinutes)) * 60)
    }
    public func remainingSeconds(rideIndex: Int, stopIndex: Int) -> Double {
        guard rides.indices.contains(rideIndex) else { return 0 }
        let ride = rides[rideIndex]
        let elapsed = ride.journeyStops.indices.contains(stopIndex) ? ride.journeyStops[stopIndex].elapsedSeconds : 0
        let later = rides.dropFirst(rideIndex + 1).reduce(0) { $0 + $1.estimate.totalSeconds }
        return max(0, ride.estimate.totalSeconds - elapsed) + later + (rideIndex < rides.count - 1 ? Double(stopoverMinutes * 60) : 0)
    }
}

public extension RoutingEngine {
    func plan(from origin: StationID, to destination: StationID, via: StationID? = nil,
              stopoverMinutes: Int = 0, mode: RouteMode, excludingLines: Set<LineID> = []) throws -> JourneyPlan {
        let rides: [Route]
        if let via, via != origin && via != destination {
            rides = [try route(from: origin, to: via, mode: mode, excludingLines: excludingLines),
                     try route(from: via, to: destination, mode: mode, excludingLines: excludingLines)]
        } else {
            rides = [try route(from: origin, to: destination, mode: mode, excludingLines: excludingLines)]
        }
        return JourneyPlan(rides: rides, stopoverMinutes: stopoverMinutes)
    }
}
