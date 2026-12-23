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
    func testArrivalIsCountedFromTheLastConfirmedStop() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let plan = try engine.plan(from: "A", to: "C", mode: .fewestTransfers)   // two stops, 2 minutes each
        var session = try XCTUnwrap(TripSession(plan: plan, startedAt: start))
        XCTAssertEqual(session.expectedArrival(now: start), start + 240)
        session.advance(at: start + 180)
        XCTAssertEqual(session.nextStop?.stationID, "C")
        XCTAssertEqual(session.expectedArrival(now: start + 200), start + 300)
        XCTAssertEqual(session.expectedArrival(now: start + 900), start + 900, "Never in the past")
        session.advance(at: start + 300)
        session.advance(at: start + 90_000)
        XCTAssertNil(session.nextStop)
        XCTAssertEqual(CompletedTrip(session: session).completedAt, start + 300, "Filed late, but it ended on arrival")
    }
    func testStopoverEndsAfterThePlannedPause() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var session = try XCTUnwrap(TripSession(plan: try engine.plan(from: "A", to: "E", via: "B", stopoverMinutes: 15, mode: .fewestTransfers), startedAt: start))
        XCTAssertNil(session.stopoverEnds)
        session.advance(at: start + 120)
        XCTAssertEqual(session.stopoverEnds, start + 120 + 900)
        XCTAssertEqual(session.expectedArrival(now: start + 200), start + 1020 + 360)   // three stops after the pause
        XCTAssertEqual(session.expectedArrival(now: start + 2000), start + 2000 + 360, "Leaving late means arriving late")
        session.advance(at: start + 900)
        XCTAssertNil(session.stopoverEnds)
    }
    func testStopAlertsComeOneStopEarlyAndFollowTheRider() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var session = try XCTUnwrap(TripSession(plan: try engine.plan(from: "A", to: "E", mode: .fewestTransfers), startedAt: start))
        XCTAssertEqual(session.stopAlerts.map(\.stop.stationID), ["E"])
        XCTAssertEqual(session.stopAlerts.map(\.date), [start + 360], "Three stops in, one before E")
        session.advance(at: start + 200)
        XCTAssertEqual(session.stopAlerts.map(\.date), [start + 200 + 240], "Counts from the stop the rider confirmed")
        session.move(toStop: 3, at: start + 500)
        XCTAssertTrue(session.stopAlerts.isEmpty, "The next stop is already on screen")
    }
    func testStopAlertsCoverEveryChangeOnTheRide() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let ids = SyntheticNetwork.make().stations.keys
        for origin in ids {
            for destination in ids where destination != origin {
                guard let plan = try? engine.plan(from: origin, to: destination, mode: .fewestTransfers), let session = TripSession(plan: plan, startedAt: start) else { continue }
                let stops = session.ride.journeyStops
                let expected: [Int] = stops.dropFirst(2).filter { $0.transferTo != nil || $0.id == stops.count - 1 }.map(\.id)
                XCTAssertEqual(session.stopAlerts.map(\.stop.id), expected)
                for alert in session.stopAlerts { XCTAssertEqual(alert.date, start + stops[alert.stop.id - 1].elapsedSeconds) }
            }
        }
    }
    func testStopoverWithoutALengthHasNoEnd() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var session = try XCTUnwrap(TripSession(plan: try engine.plan(from: "A", to: "E", via: "B", stopoverMinutes: 0, mode: .fewestTransfers), startedAt: start))
        session.advance(at: start + 120)
        XCTAssertTrue(session.isAtRideEnd)
        XCTAssertNil(session.stopoverEnds)
        XCTAssertEqual(session.expectedArrival(now: start + 2000), start + 2000 + 360)
    }
    func testForgottenTripGoesStaleButALongStopoverDoesNot() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var session = try XCTUnwrap(TripSession(plan: try engine.plan(from: "A", to: "E", via: "B", stopoverMinutes: 240, mode: .fewestTransfers), startedAt: start))
        session.advance(at: start + 120)
        let arrival = start + 120 + 240 * 60 + 360
        XCTAssertFalse(session.isStale(now: arrival + 3 * 3600))
        XCTAssertTrue(session.isStale(now: arrival + 3 * 3600 + 1))
    }
    func testServiceHoursUseTehranTime() {
        func at(_ hour: Int, _ minute: Int) -> Date {   // Tehran is UTC+3:30
            Date(timeIntervalSince1970: 1_797_897_600 - 3.5 * 3600 + Double(hour * 3600 + minute * 60))
        }
        XCTAssertFalse(ServiceHours.mayBeClosed(departing: at(5, 30), seconds: 600))
        XCTAssertFalse(ServiceHours.mayBeClosed(departing: at(21, 0), seconds: 3540))
        XCTAssertTrue(ServiceHours.mayBeClosed(departing: at(5, 29), seconds: 600))
        XCTAssertTrue(ServiceHours.mayBeClosed(departing: at(21, 0), seconds: 3600))
        XCTAssertTrue(ServiceHours.mayBeClosed(departing: at(23, 50), seconds: 1200))
    }
    func testRiderCanCorrectTheCurrentStop() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var session = try XCTUnwrap(TripSession(plan: try engine.plan(from: "A", to: "E", mode: .fewestTransfers), startedAt: start))
        session.move(toStop: 3, at: start + 400)
        XCTAssertEqual(session.stop.stationID, "D"); XCTAssertEqual(session.progressAt, start + 400)
        session.move(toStop: 99, at: start + 500); session.move(toStop: 3, at: start + 500)
        XCTAssertEqual(session.stopIndex, 3); XCTAssertEqual(session.progressAt, start + 400)
    }
    func testTripSavedByAnEarlierVersionStillOpens() throws {
        let session = try XCTUnwrap(TripSession(plan: try engine.plan(from: "A", to: "E", mode: .fewestStops)))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(session)) as? [String: Any])
        XCTAssertNotNil(json.removeValue(forKey: "progressAt"))
        XCTAssertNil(try JSONDecoder().decode(TripSession.self, from: JSONSerialization.data(withJSONObject: json)).progressAt)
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
