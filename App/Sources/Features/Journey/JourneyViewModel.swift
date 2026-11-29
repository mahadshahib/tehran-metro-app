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
    var errorMessage: String?

    private var engine: RoutingEngine
    var language: AppLanguage

    init(engine: RoutingEngine, language: AppLanguage, origin: StationID? = nil, destination: StationID? = nil) {
        self.engine = engine
        self.language = language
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
        errorMessage = nil
    }

    func plan() {
        errorMessage = nil
        itinerary = nil
        guard let origin = originID, let destination = destinationID else { return }
        do {
            itinerary = try engine.plan(from: origin, to: destination, via: viaID, stopoverMinutes: stopoverMinutes, mode: mode, excludingLines: excludedLines)
        } catch let error as RoutingEngine.RoutingError {
            errorMessage = message(for: error)
        } catch {
            errorMessage = Loc.noRoute.string(for: language)
        }
    }

    private func message(for error: RoutingEngine.RoutingError) -> String {
        switch error {
        case .sameStation: return Loc.sameStationMsg.string(for: language)
        case .noRouteFound, .unknownStation, .stationOutOfService:
            return Loc.noRoute.string(for: language)
        }
    }
}
