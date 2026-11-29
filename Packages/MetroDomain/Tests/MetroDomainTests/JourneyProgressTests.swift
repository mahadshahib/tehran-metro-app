import XCTest
@testable import MetroDomain
final class JourneyProgressTests: XCTestCase {
    func testTransfersAreSingleStopsWithCorrectTime() throws {
        let route = try RoutingEngine(network: SyntheticNetwork.make()).route(from: "A", to: "E", mode: .fewestStops)
        XCTAssertEqual(route.journeyStops.map(\.stationID), ["A", "P", "Z", "E"])
        XCTAssertEqual(route.journeyStops.map(\.elapsedSeconds), [0, 120, 240, 600])
        XCTAssertEqual(route.journeyStops[2].transferTo, 3)
        XCTAssertEqual(route.journeyStops.last?.elapsedSeconds, route.estimate.totalSeconds)
    }
    func testDepartureIncludesBuffer() throws {
        let route = try RoutingEngine(network: SyntheticNetwork.make()).route(from: "A", to: "E", mode: .fewestStops)
        let arrival = Date(timeIntervalSince1970: 2000)
        XCTAssertEqual(route.suggestedDeparture(arrivingAt: arrival).timeIntervalSince1970, 1100)
        XCTAssertEqual(route.suggestedDeparture(arrivingAt: arrival, bufferMinutes: -5).timeIntervalSince1970, 1400)
    }
}
