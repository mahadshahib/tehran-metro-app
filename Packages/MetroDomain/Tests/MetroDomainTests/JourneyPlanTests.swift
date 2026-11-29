import XCTest
@testable import MetroDomain

final class JourneyPlanTests: XCTestCase {
    let engine = RoutingEngine(network: SyntheticNetwork.make())
    func testStopoverPlansTwoRidesAndIncludesPause() throws {
        let plan = try engine.plan(from: "A", to: "E", via: "C", stopoverMinutes: 15, mode: .fewestTransfers)
        XCTAssertEqual(plan.rides.count, 2)
        XCTAssertEqual(plan.rides.map(\.origin), ["A", "C"])
        XCTAssertEqual(plan.rides.map(\.destination), ["C", "E"])
        XCTAssertEqual(plan.totalStops, 4)
        XCTAssertEqual(plan.totalMinutes, 23)
        XCTAssertEqual(plan.suggestedDeparture(arrivingAt: Date(timeIntervalSince1970: 2000), bufferMinutes: 5).timeIntervalSince1970, 320)
    }
    func testWaypointAtEndpointDoesNotCreateZeroLengthRide() throws {
        let plan = try engine.plan(from: "A", to: "E", via: "A", stopoverMinutes: 15, mode: .fewestTransfers)
        XCTAssertEqual(plan.rides.count, 1)
        XCTAssertEqual(plan.stopoverMinutes, 0)
    }
    func testReturnTripViaAnotherStation() throws {
        let plan = try engine.plan(from: "A", to: "A", via: "C", mode: .fewestStops)
        XCTAssertEqual(plan.totalStops, 4)
        XCTAssertEqual(plan.rides.last?.legs.first?.towardTerminal, "A")
    }
    func testAvoidedLinesApplyToBothRides() throws {
        let plan = try engine.plan(from: "A", to: "E", via: "Z", mode: .fewestStops, excludingLines: [1])
        XCTAssertFalse(plan.rides.flatMap(\.legs).contains { $0.line == 1 })
    }
    func testInvalidWaypointFailsWholePlan() {
        XCTAssertThrowsError(try engine.plan(from: "A", to: "E", via: "unknown", mode: .fewestStops))
    }
    func testSessionAdvancesAcrossPauseAndCanRewind() throws {
        let plan = try engine.plan(from: "A", to: "E", via: "C", stopoverMinutes: 15, mode: .fewestStops)
        var session = try XCTUnwrap(TripSession(plan: plan))
        session.goBack(); XCTAssertEqual(session.stopIndex, 0)
        session.advance(); session.advance()
        XCTAssertTrue(session.isAtRideEnd); XCTAssertFalse(session.isAtDestination)
        XCTAssertEqual(session.stop.stationID, "C")
        XCTAssertEqual(plan.remainingSeconds(rideIndex: 0, stopIndex: 2), 19 * 60)
        session.advance()
        XCTAssertEqual(session.rideIndex, 1); XCTAssertEqual(session.stopIndex, 0)
        session.goBack(); XCTAssertEqual(session.rideIndex, 0); XCTAssertEqual(session.stop.stationID, "C")
        session.advance(); session.advance(); session.advance()
        XCTAssertTrue(session.isAtDestination); XCTAssertEqual(session.remainingStops, 0)
        session.advance(); XCTAssertTrue(session.isAtDestination)
    }
    func testSessionRoundTripAndCorruptProgressRejected() throws {
        let plan = try engine.plan(from: "A", to: "E", mode: .fewestStops)
        var session = try XCTUnwrap(TripSession(plan: plan))
        session.advance()
        let data = try JSONEncoder().encode(session)
        XCTAssertEqual(try JSONDecoder().decode(TripSession.self, from: data), session)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["stopIndex"] = 10000
        XCTAssertThrowsError(try JSONDecoder().decode(TripSession.self, from: JSONSerialization.data(withJSONObject: json)))
    }
}
