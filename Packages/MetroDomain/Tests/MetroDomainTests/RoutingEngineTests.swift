import XCTest
@testable import MetroDomain

final class RoutingEngineTests: XCTestCase {

    func testDirectRouteSameLine() throws {
        let engine = RoutingEngine(network: SyntheticNetwork.make())
        let route = try engine.route(from: "A", to: "D", mode: .fewestTransfers)
        XCTAssertEqual(route.legs.count, 1)
        XCTAssertEqual(route.transferCount, 0)
        XCTAssertEqual(route.totalStops, 3)               // A→B→C→D
        XCTAssertEqual(route.legs[0].line, 1)
        XCTAssertEqual(route.legs[0].towardTerminal, "E") // heading toward E end
    }

    func testFewestTransfersAvoidsTransfer() throws {
        let engine = RoutingEngine(network: SyntheticNetwork.make())
        let route = try engine.route(from: "A", to: "E", mode: .fewestTransfers)
        XCTAssertEqual(route.transferCount, 0)
        XCTAssertEqual(route.legs.count, 1)
        XCTAssertEqual(route.totalStops, 4)               // straight down Line 1
        XCTAssertEqual(route.legs[0].line, 1)
    }

    func testFewestStopsTakesShorterTransferRoute() throws {
        let engine = RoutingEngine(network: SyntheticNetwork.make())
        let route = try engine.route(from: "A", to: "E", mode: .fewestStops)
        XCTAssertEqual(route.totalStops, 3)               // A→P→Z then Z→E
        XCTAssertEqual(route.transferCount, 1)
        XCTAssertEqual(route.legs.map(\.line), [2, 3])
    }

    func testTransferStationReported() throws {
        let engine = RoutingEngine(network: SyntheticNetwork.make())
        let route = try engine.route(from: "A", to: "E", mode: .fewestStops)
        XCTAssertEqual(route.transferStations, ["Z"])
    }

    func testSameStationThrows() {
        let engine = RoutingEngine(network: SyntheticNetwork.make())
        XCTAssertThrowsError(try engine.route(from: "A", to: "A", mode: .fewestStops)) { error in
            XCTAssertEqual(error as? RoutingEngine.RoutingError, .sameStation)
        }
    }

    func testUnknownStationThrows() {
        let engine = RoutingEngine(network: SyntheticNetwork.make())
        XCTAssertThrowsError(try engine.route(from: "A", to: "ZZZ", mode: .fewestStops)) { error in
            XCTAssertEqual(error as? RoutingEngine.RoutingError, .unknownStation("ZZZ"))
        }
    }

    func testDisabledStationExcludedFromRouting() throws {
        // Disabling Z forces the only A→E route onto Line 1.
        let engine = RoutingEngine(network: SyntheticNetwork.make(disable: ["Z"]))
        let route = try engine.route(from: "A", to: "E", mode: .fewestStops)
        XCTAssertEqual(route.legs.map(\.line), [1])
        XCTAssertEqual(route.totalStops, 4)
    }

    func testTrainPassesClosedStationWithoutStopping() throws {
        let engine = RoutingEngine(network: SyntheticNetwork.make(disable: ["C"]))
        let route = try engine.route(from: "B", to: "D", mode: .fewestTransfers)
        XCTAssertEqual(route.legs.map(\.stations), [["B", "C", "D"]])
    }

    func testDirectionNamesLastOpenStationWhenTerminalIsClosed() throws {
        let engine = RoutingEngine(network: SyntheticNetwork.make(disable: ["E"]))
        XCTAssertEqual(try engine.route(from: "A", to: "B", mode: .fewestStops).legs.first?.towardTerminal, "D")
        XCTAssertEqual(try engine.route(from: "B", to: "D", mode: .fewestStops).legs.first?.towardTerminal, "D")
    }

    func testRoutingToDisabledStationThrows() {
        let engine = RoutingEngine(network: SyntheticNetwork.make(disable: ["E"]))
        XCTAssertThrowsError(try engine.route(from: "A", to: "E", mode: .fewestStops)) { error in
            XCTAssertEqual(error as? RoutingEngine.RoutingError, .stationOutOfService("E"))
        }
    }

    func testAvoidedLineIsNeverBoardedOrUsedAsTransfer() throws {
        let engine = RoutingEngine(network: SyntheticNetwork.make())
        let route = try engine.route(from: "A", to: "E", mode: .fewestTransfers, excludingLines: [1])
        XCTAssertEqual(route.legs.map(\.line), [2, 3])
        XCTAssertFalse(route.legs.contains { $0.line == 1 })
        let reverse = try engine.route(from: "E", to: "A", mode: .fewestStops, excludingLines: [3])
        XCTAssertEqual(reverse.legs.map(\.line), [1])
    }

    func testAvoidingAllOriginLinesReturnsNoRoute() {
        let engine = RoutingEngine(network: SyntheticNetwork.make())
        XCTAssertThrowsError(try engine.route(from: "A", to: "E", mode: .fewestStops, excludingLines: [1, 2])) { error in
            XCTAssertEqual(error as? RoutingEngine.RoutingError, .noRouteFound)
        }
    }

    func testQuickestEstimateBalancesTransfersAgainstStops() throws {
        let network = SyntheticNetwork.make()
        let standard = try RoutingEngine(network: network).route(from: "A", to: "E", mode: .fastestEstimated)
        XCTAssertEqual(standard.totalStops, 4)
        XCTAssertEqual(standard.transferCount, 0)
        XCTAssertEqual(standard.estimate.totalMinutes, 8)
        let quickTransfer = try RoutingEngine(network: network, timing: RouteTiming(secondsPerStop: 120, secondsPerTransfer: 30))
            .route(from: "A", to: "E", mode: .fastestEstimated)
        XCTAssertEqual(quickTransfer.totalStops, 3)
        XCTAssertEqual(quickTransfer.transferCount, 1)
        XCTAssertEqual(quickTransfer.estimate.totalSeconds, 390)
        XCTAssertEqual(quickTransfer.journeyStops.last?.elapsedSeconds, quickTransfer.estimate.totalSeconds)
    }
    func testTimingAssumptionsAreBounded() {
        let timing = RouteTiming(secondsPerStop: -.infinity, secondsPerTransfer: -100)
        XCTAssertEqual(timing.secondsPerStop, 120)
        XCTAssertEqual(timing.secondsPerTransfer, 0)
    }

    func testTravelEstimateApproximate() throws {
        let engine = RoutingEngine(network: SyntheticNetwork.make())
        let route = try engine.route(from: "A", to: "E", mode: .fewestStops)
        let estimate = route.estimate
        XCTAssertTrue(estimate.isApproximate)
        // 3 stops * 120 + 1 transfer * 240 = 600s = 10 min
        XCTAssertEqual(estimate.totalMinutes, 10)
    }
}
