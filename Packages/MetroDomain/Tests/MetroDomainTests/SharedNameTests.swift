import XCTest
@testable import MetroDomain

final class SharedNameTests: XCTestCase {
    func testOnlySharedNamesGetNextStops() {
        func stop(_ id: String, _ name: String, _ next: [String]) -> Station {
            Station(id: id, nameEN: name, nameFA: name, lines: [1], coordinate: Coordinate(latitude: 36, longitude: 59), addressFA: nil,
                    isInService: true, neighbors: next, facilities: Facilities())
        }
        let stops = [stop("a", "A", ["b1"]), stop("b1", "B", ["c"]), stop("b2", "B", ["a"]), stop("c", "C", ["b2"])]
        let network = MetroNetwork(stations: Dictionary(uniqueKeysWithValues: stops.map { ($0.id, $0) }), lines: [:])
        XCTAssertEqual(network.nextStopsIfNameShared(stops[1]).map(\.id), ["c"])
        XCTAssertEqual(network.nextStopsIfNameShared(stops[2]).map(\.id), ["a"])
        XCTAssertEqual(network.nextStopsIfNameShared(stops[0]), [])
        func line(_ ids: [String]) -> Line { Line(id: 1, colorHex: "#000000", orderedStations: ids, branches: [], terminals: []) }
        XCTAssertTrue(network.isLoop(line(["a", "b1", "c", "b2"])))
        XCTAssertFalse(network.isLoop(line(["a", "b1", "c"])))
    }
}
