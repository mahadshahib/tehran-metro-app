import XCTest
import MetroDomain
@testable import MetroData

final class TransitPackTests: XCTestCase {
    private func pack(id: String = "test-city", mode: TransitPack.Metadata.Mode = .metro, badCoordinate: Bool = false, unknownNeighbor: Bool = false) -> TransitPack {
        let stations = [
            Station(id: "A", nameEN: "Alpha", nameFA: "الف", lines: [1], coordinate: Coordinate(latitude: badCoordinate ? 1000 : 35, longitude: 51), addressFA: nil, isInService: true, neighbors: [unknownNeighbor ? "missing" : "B"], facilities: Facilities()),
            Station(id: "B", nameEN: "Beta", nameFA: "ب", lines: [1], coordinate: Coordinate(latitude: 35.1, longitude: 51.1), addressFA: nil, isInService: true, neighbors: [], facilities: Facilities())
        ]
        return TransitPack(metadata: .init(id: id, cityEN: "Test", cityFA: "تست", mode: mode, version: "1", sourceURL: "https://example.org/data", license: "ODbL-1.0"), stations: stations,
                           lines: [Line(id: 1, colorHex: "#123456", orderedStations: ["A", "B"], branches: [], terminals: ["A", "B"])])
    }
    func testPackRoundTripAndNamespacing() throws {
        let data = try JSONEncoder().encode(pack())
        let restored = try TransitPack.decode(data)
        let network = try restored.scopedNetwork()
        XCTAssertEqual(network.stations.count, 2)
        XCTAssertNotNil(network.station("test-city::A"))
        XCTAssertNil(network.station("A"))
        let route = try RoutingEngine(network: network).route(from: "test-city::A", to: "test-city::B", mode: .fewestStops)
        XCTAssertEqual(route.totalStops, 1)
    }
    func testDifferentCitiesCannotCollide() throws {
        let a = try pack(id: "first").scopedNetwork()
        let b = try pack(id: "second").scopedNetwork()
        XCTAssertTrue(Set(a.stations.keys).isDisjoint(with: b.stations.keys))
    }
    func testBRTDirectedConnectionsRemainDirected() throws {
        let network = try pack(mode: .brt).scopedNetwork()
        let engine = RoutingEngine(network: network)
        XCTAssertNoThrow(try engine.route(from: "test-city::A", to: "test-city::B", mode: .fewestStops))
        XCTAssertThrowsError(try engine.route(from: "test-city::B", to: "test-city::A", mode: .fewestStops))
    }
    func testInvalidCoordinatesAndUnknownConnectionsRejected() {
        XCTAssertThrowsError(try pack(badCoordinate: true).network())
        XCTAssertThrowsError(try pack(unknownNeighbor: true).network())
    }
    func testInvalidNetworkIDRejected() {
        XCTAssertThrowsError(try pack(id: "../escape").network())
    }
    func testTehranIDsRemainStable() throws {
        let network = try pack(id: "tehran-metro").scopedNetwork()
        XCTAssertNotNil(network.station("A"))
    }
    func testBundledDataCanBeValidatedAsPack() throws {
        let network = try MetroDataLoader.loadBundledNetwork()
        let p = TransitPack(metadata: .init(id: "tehran-metro", cityEN: "Tehran", cityFA: "تهران", mode: .metro, version: "bundled", sourceURL: "https://github.com/mahadshahib/tehran-metro-app", license: "ODbL-1.0"), stations: network.sortedStations, lines: network.sortedLines)
        XCTAssertNoThrow(try p.network())
    }
}
