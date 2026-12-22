import XCTest
@testable import MetroDomain

final class LineDirectionTests: XCTestCase {
    func testWayBackIsNotCountedTwice() {
        let bus = Line(id: 3, colorHex: "#000000", orderedStations: ["A", "b1", "c1", "D"], branches: [["D", "c2", "A"]], terminals: ["A", "D"])
        XCTAssertTrue(bus.isReturn(bus.branches[0]))
        XCTAssertEqual(bus.countedStations, ["A", "b1", "c1", "D"])
        XCTAssertEqual(bus.allStations.count, 5)
    }

    func testForkIsCounted() {
        let metro = Line(id: 1, colorHex: "#000000", orderedStations: ["A", "B", "C"], branches: [["X", "B"]], terminals: ["A", "C", "X"])
        XCTAssertFalse(metro.isReturn(metro.branches[0]))
        XCTAssertEqual(metro.countedStations, ["A", "B", "C", "X"])
    }
}
