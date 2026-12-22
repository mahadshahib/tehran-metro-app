import Foundation
import Observation
import MetroDomain

/// Drives the journey planner. Pure presentation state on top of the framework-
/// free `RoutingEngine`.
@Observable
final class JourneyViewModel {
    var originID: StationID?
    var destinationID: StationID?
    var mode: RouteMode = .fewestTransfers
    var excludedLines: Set<LineID> = []
    var viaID: StationID?
    var stopoverMinutes = 15
    var itinerary: JourneyPlan?
    var route: Route? { itinerary?.rides.first }
    private(set) var error: RoutingEngine.RoutingError?
    /// True when the route exists but only over lines the rider chose to avoid.
    private(set) var avoidedLinesBlockRoute = false

    private var engine: RoutingEngine

    init(engine: RoutingEngine, origin: StationID? = nil, destination: StationID? = nil) {
        self.engine = engine
        self.originID = origin
        self.destinationID = destination
    }

    var canPlan: Bool { originID != nil && destinationID != nil }

    func updateEngine(_ engine: RoutingEngine) { self.engine = engine; plan() }

    func swap() {
        let o = originID
        originID = destinationID
        destinationID = o
        plan()
    }

    func clear() {
        originID = nil
        destinationID = nil
        excludedLines = []
        viaID = nil
        stopoverMinutes = 15
        itinerary = nil
        error = nil
        avoidedLinesBlockRoute = false
    }

    func plan() {
        error = nil
        avoidedLinesBlockRoute = false
        itinerary = nil
        guard let origin = originID, let destination = destinationID else { return }
        do {
            itinerary = try engine.plan(from: origin, to: destination, via: viaID, stopoverMinutes: stopoverMinutes, mode: mode, excludingLines: excludedLines)
        } catch {
            self.error = error as? RoutingEngine.RoutingError ?? .noRouteFound
            avoidedLinesBlockRoute = self.error == .noRouteFound && !excludedLines.isEmpty
                && (try? engine.plan(from: origin, to: destination, via: viaID, mode: mode)) != nil
        }
    }
}
