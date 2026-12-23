import Foundation

/// Codable trip state survives termination. Progress is based on user-confirmed stops.
public struct TripSession: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public let plan: JourneyPlan
    public let startedAt: Date
    public private(set) var rideIndex: Int
    public private(set) var stopIndex: Int
    /// When the rider last confirmed a stop. Optional: trips saved by earlier versions lack it.
    public private(set) var progressAt: Date?
    public var ride: Route { plan.rides[rideIndex] }
    public var stop: JourneyStop { ride.journeyStops[stopIndex] }
    public var isAtRideEnd: Bool { stopIndex == ride.journeyStops.count - 1 }
    public var isAtDestination: Bool { isAtRideEnd && rideIndex == plan.rides.count - 1 }
    public var completedStops: Int { plan.rides.prefix(rideIndex).reduce(0) { $0 + $1.totalStops } + stopIndex }
    /// The next stop on this ride; nil at a stopover or the destination.
    public var nextStop: JourneyStop? { isAtRideEnd ? nil : ride.journeyStops[stopIndex + 1] }
    /// Three hours after the rider should have arrived: a trip nobody finished, not a slow one.
    public func isStale(now: Date = .now) -> Bool {
        let last = progressAt ?? startedAt
        return now > expectedArrival(now: last).addingTimeInterval(3 * 3600)
    }
    /// When the planned stopover is over; nil anywhere else, or when no length was set.
    public var stopoverEnds: Date? {
        plan.stopoverMinutes > 0 && isAtRideEnd && !isAtDestination ? progressAt?.addingTimeInterval(Double(plan.stopoverMinutes * 60)) : nil
    }
    /// Counted from the last confirmed stop, and never in the past.
    public func expectedArrival(now: Date = .now) -> Date {
        // Overstaying the stopover pushes the rest of the journey back.
        if isAtRideEnd && !isAtDestination { return max(now, stopoverEnds ?? now).addingTimeInterval(plan.remainingSeconds(rideIndex: rideIndex + 1, stopIndex: 0)) }
        return max(now, (progressAt ?? now).addingTimeInterval(plan.remainingSeconds(rideIndex: rideIndex, stopIndex: stopIndex)))
    }
    /// The stops left on this ride where the rider changes trains or gets off, each with the estimated time one stop earlier.
    /// Leaves out the next stop, which the trip screen already announces.
    public var stopAlerts: [(stop: JourneyStop, date: Date)] {
        guard let progressAt else { return [] }
        let stops = ride.journeyStops
        return stops.indices.dropFirst(stopIndex + 2).filter { stops[$0].transferTo != nil || $0 == stops.count - 1 }.map {
            let previous = stops[$0 - 1]
            return (stops[$0], progressAt.addingTimeInterval(previous.elapsedSeconds - stops[stopIndex].elapsedSeconds))
        }
    }
    public var remainingStops: Int { max(0, plan.totalStops - completedStops) }

    public init?(plan: JourneyPlan, startedAt: Date = .now) {
        guard !plan.rides.isEmpty, plan.rides.count <= 2,
              plan.rides.allSatisfy({ !$0.journeyStops.isEmpty && $0.totalStops > 0 }),
              zip(plan.rides, plan.rides.dropFirst()).allSatisfy({ $0.destination == $1.origin }) else { return nil }
        self.id = UUID(); self.plan = plan; self.startedAt = startedAt
        self.rideIndex = 0; self.stopIndex = 0; self.progressAt = startedAt
    }
    public mutating func advance(at date: Date = .now) {
        guard !isAtDestination else { return }
        progressAt = date
        if !isAtRideEnd { stopIndex += 1 }
        else { rideIndex += 1; stopIndex = 0 }
    }
    /// The rider says where they are on this ride, after missing some stops or confirming too many.
    public mutating func move(toStop index: Int, at date: Date = .now) {
        guard ride.journeyStops.indices.contains(index), index != stopIndex else { return }
        progressAt = date
        stopIndex = index
    }
    public mutating func goBack(at date: Date = .now) {
        progressAt = date
        if stopIndex > 0 { stopIndex -= 1 }
        else if rideIndex > 0 { rideIndex -= 1; stopIndex = ride.journeyStops.count - 1 }
    }

    private enum CodingKeys: CodingKey { case id, plan, startedAt, rideIndex, stopIndex, progressAt }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let plan = try c.decode(JourneyPlan.self, forKey: .plan)
        let rideIndex = try c.decode(Int.self, forKey: .rideIndex)
        let stopIndex = try c.decode(Int.self, forKey: .stopIndex)
        guard Self(plan: plan) != nil, plan.rides.indices.contains(rideIndex),
              plan.rides[rideIndex].journeyStops.indices.contains(stopIndex) else {
            throw DecodingError.dataCorruptedError(forKey: .plan, in: c, debugDescription: "Invalid trip progress")
        }
        self.id = try c.decode(UUID.self, forKey: .id)
        self.startedAt = try c.decode(Date.self, forKey: .startedAt)
        self.progressAt = try c.decodeIfPresent(Date.self, forKey: .progressAt)
        self.plan = plan; self.rideIndex = rideIndex; self.stopIndex = stopIndex
    }
}

public struct CompletedTrip: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public let plan: JourneyPlan
    public let startedAt: Date
    public let completedAt: Date
    public var elapsedMinutes: Int { max(0, Int(completedAt.timeIntervalSince(startedAt) / 60)) }
    /// Completed when the rider reached the destination, however much later the trip is filed.
    public init(session: TripSession, completedAt: Date? = nil) {
        id = session.id; plan = session.plan; startedAt = session.startedAt
        self.completedAt = completedAt ?? (session.isAtDestination ? session.progressAt : nil) ?? .now
    }
}
