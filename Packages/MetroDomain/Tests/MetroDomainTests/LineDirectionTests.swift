import XCTest
@testable import MetroDomain

final class LineDirectionTests: XCTestCase {
    func testWayBackIsNotCountedTwice() {
        let bus = Line(id: 3, colorHex: "#000000", orderedStations: ["A", "b1", "c1", "D"], branches: [["D", "c2", "A"]], terminals: ["A", "D"])
        XCTAssertTrue(bus.isReturn(bus.branches[0]))
        XCTAssertEqual(bus.countedStations, ["A", "b1", "c1", "D"])
        XCTAssertEqual(bus.allStations.count, 5)
    }

    func testDeparturesNameTheOneDirectionABusStopServes() {
        func stop(_ id: String, _ next: [String]) -> Station {
            Station(id: id, nameEN: id, nameFA: id, lines: [3], coordinate: Coordinate(latitude: 36, longitude: 59), addressFA: nil,
                    isInService: true, neighbors: next, facilities: Facilities())
        }
        let stops = [stop("A", ["b1"]), stop("b1", ["D"]), stop("D", ["c2"]), stop("c2", ["A"])]
        let network = MetroNetwork(stations: Dictionary(uniqueKeysWithValues: stops.map { ($0.id, $0) }), lines: [:])
        func ends(_ id: String, _ line: Line) -> [String] { network.departures(from: id, on: line).map { "\($0.next)>\($0.end ?? "loop")" } }
        let bus = Line(id: 3, colorHex: "#000000", orderedStations: ["A", "b1", "D"], branches: [["D", "c2", "A"]], terminals: ["A", "D"])
        XCTAssertEqual(ends("b1", bus), ["D>D"])
        XCTAssertEqual(ends("c2", bus), ["A>A"])
        XCTAssertEqual(ends("D", bus), ["c2>A"])
        let loop = Line(id: 8, colorHex: "#000000", orderedStations: ["A", "b1", "D", "c2"], branches: [], terminals: [])
        XCTAssertEqual(ends("c2", loop), ["A>loop"])
        let metro = Line(id: 1, colorHex: "#000000", orderedStations: ["A", "b1", "D"], branches: [], terminals: ["A", "D"])
        XCTAssertEqual(ends("b1", metro), [])
    }

    func testForkIsCounted() {
        let metro = Line(id: 1, colorHex: "#000000", orderedStations: ["A", "B", "C"], branches: [["X", "B"]], terminals: ["A", "C", "X"])
        XCTAssertFalse(metro.isReturn(metro.branches[0]))
        XCTAssertEqual(metro.countedStations, ["A", "B", "C", "X"])
    }
}
