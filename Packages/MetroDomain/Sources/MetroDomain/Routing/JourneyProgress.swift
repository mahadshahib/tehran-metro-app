import Foundation

/// Manual progress is dependable underground, where GPS and network are unavailable.
public struct JourneyStop: Identifiable, Equatable, Sendable {
    public let id: Int
    public let stationID: StationID
    public let line: LineID
    public let transferTo: LineID?
    public let elapsedSeconds: Double
}

public extension Route {
    var journeyStops: [JourneyStop] {
        var stops: [JourneyStop] = []
        var elapsed: Double = 0
        let source = self.timing ?? RouteTiming()
        let timing = RouteTiming(secondsPerStop: source.secondsPerStop, secondsPerTransfer: source.secondsPerTransfer)
        for (index, leg) in legs.enumerated() {
            for (offset, station) in leg.stations.enumerated() {
                if index > 0 && offset == 0 { continue }
                if offset > 0 { elapsed += timing.secondsPerStop + (leg.extraSeconds.flatMap { $0.indices.contains(offset - 1) ? $0[offset - 1] : nil } ?? 0) }
                let transfer = offset == leg.stations.count - 1 && index < legs.count - 1 ? legs[index + 1].line : nil
                stops.append(JourneyStop(id: stops.count, stationID: station, line: leg.line, transferTo: transfer, elapsedSeconds: elapsed))
                if transfer != nil { elapsed += timing.secondsPerTransfer }
            }
        }
        return stops
    }
    func suggestedDeparture(arrivingAt date: Date, bufferMinutes: Int = 5) -> Date {
        date.addingTimeInterval(-estimate.totalSeconds - Double(max(0, bufferMinutes)) * 60)
    }
}
