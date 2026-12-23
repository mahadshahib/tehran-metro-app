import XCTest
@testable import MetroDomain

final class StationFilterTests: XCTestCase {
    func testLineAndInterchangeFiltersCompose() {
        let network = SyntheticNetwork.make()
        let result = network.explore(filter: StationFilter(line: 1, interchangesOnly: true))
        XCTAssertEqual(result.map(\.id), ["A", "E"])
    }
    func testOutOfServiceExcludedUnlessExplicitlyRequested() {
        let network = SyntheticNetwork.make(disable: ["B"])
        XCTAssertFalse(network.explore().contains { $0.id == "B" })
        XCTAssertTrue(network.explore(filter: StationFilter(inServiceOnly: false)).contains { $0.id == "B" })
    }
    func testUnknownAmenitiesNeverPretendToBePresent() {
        XCTAssertFalse(StationAmenity.elevator.isPresent(in: Facilities()))
        XCTAssertFalse(StationAmenity.restroom.isPresent(in: Facilities(restroom: false)))
        XCTAssertTrue(StationAmenity.restroom.isPresent(in: Facilities(restroom: true)))
        XCTAssertTrue(SyntheticNetwork.make().explore(filter: StationFilter(amenities: [.elevator])).isEmpty)
    }
    func testSearchAndFiltersCompose() {
        let network = SyntheticNetwork.make()
        XCTAssertEqual(network.explore(query: "A", filter: StationFilter(line: 2)).map(\.id), ["A"])
        XCTAssertTrue(network.explore(query: "B", filter: StationFilter(line: 2)).isEmpty)
    }
    func testNetworksWithoutFacilityDataOfferNoAmenityFilters() {
        XCTAssertEqual(SyntheticNetwork.make().filterableAmenities, [])
    }

    func testAllRequestedAmenitiesAreRequired() {
        let station = Station(id: "test", nameEN: "Test", nameFA: "تست", lines: [1], coordinate: Coordinate(latitude: 35, longitude: 51), addressFA: nil,
                              isInService: true, neighbors: [], facilities: Facilities(restroom: true, elevator: false, atm: true))
        XCTAssertTrue(StationFilter(amenities: [.restroom, .atm]).matches(station))
        XCTAssertFalse(StationFilter(amenities: [.restroom, .elevator]).matches(station))
        let unopened = Station(id: "test", nameEN: "Test", nameFA: "تست", lines: [1], coordinate: Coordinate(latitude: 35, longitude: 51), addressFA: nil,
                               isInService: false, neighbors: [], facilities: Facilities(restroom: true))
        XCTAssertTrue(StationFilter(inServiceOnly: false).matches(unopened))
        XCTAssertFalse(StationFilter(amenities: [.restroom], inServiceOnly: false).matches(unopened))
    }
}
