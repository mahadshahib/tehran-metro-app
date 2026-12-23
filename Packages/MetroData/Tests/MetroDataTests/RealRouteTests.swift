import XCTest
@testable import MetroData
import MetroDomain

/// Asserts several known real-world routes end-to-end on the actual data. The
/// expected stop/transfer counts were derived directly from the source graph.
final class RealRouteTests: XCTestCase {

    private static let network: MetroNetwork = {
        try! MetroDataLoader.loadBundledNetwork()
    }()
    private var engine: RoutingEngine { RoutingEngine(network: Self.network) }

    func testTajrishToImamKhomeiniDirectOnLine1() throws {
        let route = try engine.route(from: "Tajrish", to: "Imam Khomeini", mode: .fewestTransfers)
        XCTAssertEqual(route.transferCount, 0)
        XCTAssertEqual(route.legs.count, 1)
        XCTAssertEqual(route.legs[0].line, 1)
        XCTAssertEqual(route.totalStops, 15)
        // Travelling south from Tajrish — the forward terminal is not Tajrish.
        XCTAssertNotEqual(route.legs[0].towardTerminal, "Tajrish")
    }

    func testLongGapsTakeLonger() throws {
        func minutes(_ from: String, _ to: String) throws -> Int {
            let route = try engine.route(from: from, to: to, mode: .fewestTransfers)
            XCTAssertEqual(route.journeyStops.last?.elapsedSeconds ?? 0, route.estimate.totalSeconds, accuracy: 0.001)
            print("ESTIMATE", from, "-", to, route.totalStops, "stops", route.transferCount, "changes", route.estimate.totalMinutes, "min")
            return route.estimate.totalMinutes
        }
        // The operator gives 56 minutes for this ride with all stops.
        XCTAssertEqual(Double(try minutes("Tehran (Sadeghiyeh)", "Golshahr")), 56, accuracy: 5)
        XCTAssertGreaterThan(try minutes("Golshahr", "Shahid Sepahbod Qasem Soleimani"), 25)
        XCTAssertGreaterThan(try minutes("Shahed - BagherShahr", "Emam Khomeini Airport"), 25)
        XCTAssertGreaterThan(try minutes("Shahed - BagherShahr", "Shahr-e Parand"), 45)
        _ = try minutes("Tajrish", "Imam Khomeini"); _ = try minutes("Tajrish", "Kahrizak")
    }

    func testTajrishToAzadeganSingleTransfer() throws {
        let route = try engine.route(from: "Tajrish", to: "Azadegan", mode: .fewestStops)
        XCTAssertEqual(route.transferCount, 1)
        XCTAssertEqual(route.totalStops, 22)
        XCTAssertEqual(route.origin, "Tajrish")
        XCTAssertEqual(route.destination, "Azadegan")
    }

    func testSohrevardiToSadeghiyehTwoTransfers() throws {
        let route = try engine.route(from: "Sohrevardi", to: "Tehran (Sadeghiyeh)", mode: .fewestTransfers)
        XCTAssertEqual(route.transferCount, 2)
        XCTAssertEqual(route.totalStops, 11)
        // Legs must be contiguous: each leg's end equals the next leg's start.
        for i in 1..<route.legs.count {
            XCTAssertEqual(route.legs[i - 1].to, route.legs[i].from)
        }
    }

    func testEveryConnectedOpenStationIsReachableTowardAnOpenTerminal() throws {
        let network = Self.network
        // A station with no neighbour on its own line (Chaharbagh, in the source data) cannot be reached by train.
        let stations = network.serviceStations.filter { station in
            station.neighbors.contains { !Set(network.station($0)?.lines ?? []).isDisjoint(with: station.lines) }
        }
        for station in stations where station.id != "Tajrish" {
            let route = try engine.route(from: "Tajrish", to: station.id, mode: .fewestTransfers)
            for leg in route.legs {
                XCTAssertEqual(network.station(leg.towardTerminal)?.isInService, true, "\(station.id): line \(leg.line) toward \(leg.towardTerminal)")
                XCTAssertEqual(network.station(leg.to)?.isInService, true, "\(station.id): changes at closed \(leg.to)")
            }
        }
    }

    func testAirportBranchesNeedAChangeOfTrain() throws {
        func legs(_ from: StationID, _ to: StationID) throws -> [[String]] {
            try engine.route(from: from, to: to, mode: .fewestTransfers).legs.map { ["\($0.line)", $0.to, $0.towardTerminal] }
        }
        XCTAssertEqual(try legs("Tajrish", "Imam Khomeini").map { $0[2] }, ["Kahrizak"])
        XCTAssertEqual(try legs("Meydan-e Azadi", "Mehrabad Airport Terminal 4&6"),
                       [["4", "Bimeh", try XCTUnwrap(legs("Meydan-e Azadi", "Shahrak-e Ekbatan").first)[2]],
                        ["4", "Mehrabad Airport Terminal 4&6", "Mehrabad Airport Terminal 4&6"]])
        let airport = try legs("Tajrish", "Emam Khomeini Airport")
        XCTAssertEqual(airport.map { $0[1] }, ["Shahed - BagherShahr", "Emam Khomeini Airport"])
        XCTAssertEqual(airport.first?[2], "Kahrizak")
        XCTAssertEqual(try legs("Kahrizak", "Emam Khomeini Airport").count, 2)
        XCTAssertEqual(try legs("Emam Khomeini Airport", "Namayeshgah-e Shahr-e Aftab").map { $0[2] }, ["Shahed - BagherShahr"])
        XCTAssertEqual(try legs("Emam Khomeini Airport", "Tajrish").map { $0[2] }, ["Shahed - BagherShahr", "Tajrish"])
    }

    func testAdjacentStationsAreOneStop() throws {
        let route = try engine.route(from: "Tajrish", to: "Gheytariyeh", mode: .fewestStops)
        XCTAssertEqual(route.totalStops, 1)
        XCTAssertEqual(route.transferCount, 0)
    }

    func testRouteIsReversible() throws {
        let forward = try engine.route(from: "Tajrish", to: "Azadegan", mode: .fewestStops)
        let backward = try engine.route(from: "Azadegan", to: "Tajrish", mode: .fewestStops)
        XCTAssertEqual(forward.totalStops, backward.totalStops)
        XCTAssertEqual(forward.transferCount, backward.transferCount)
    }

    func testSearchFindsTajrishAcrossLanguages() {
        XCTAssertEqual(Self.network.search("tajrish").first?.id, "Tajrish")
        // Persian query (with Persian yeh) finds the station.
        XCTAssertEqual(Self.network.search("تجریش").first?.id, "Tajrish")
    }

    func testNearestStationToTajrishCoordinateIsTajrish() {
        let tajrish = Self.network.station("Tajrish")!
        let nearest = Self.network.nearestStations(to: tajrish.coordinate, limit: 1).first
        XCTAssertEqual(nearest?.id, "Tajrish")
    }

    func testEveryOpenStationIsReachable() throws {
        for station in Self.network.serviceStations where station.id != "Tajrish" {
            XCTAssertNoThrow(try engine.route(from: "Tajrish", to: station.id, mode: .fewestTransfers), station.id)
        }
    }

    func testNearestStationIgnoresOtherCities() throws {
        let tajrish = try XCTUnwrap(Self.network.serviceStations.first { $0.nameEN == "Tajrish" })
        XCTAssertEqual(Self.network.nearestStation(to: tajrish.coordinate)?.id, tajrish.id)
        XCTAssertNil(Self.network.nearestStation(to: Coordinate(latitude: 36.2972, longitude: 59.6067)))   // Mashhad
    }
}
