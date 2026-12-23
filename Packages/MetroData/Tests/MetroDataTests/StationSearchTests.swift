import XCTest
@testable import MetroData
import MetroDomain

/// Station search on the real names, typed the way riders type them.
final class StationSearchTests: XCTestCase {
    private static let network = try! MetroDataLoader.loadBundledNetwork()
    private func ids(_ query: String) -> [StationID] { Self.network.search(query).map(\.id) }

    func testFiltersOfferOnlyAmenitiesThatNarrowTheList() {
        XCTAssertEqual(Self.network.filterableAmenities, [.elevator, .restroom, .prayerRoom, .atm, .coffee, .fastFood, .bicycleParking])
    }

    func testEveryStationHasAnAddress() {
        XCTAssertEqual(Self.network.stations.values.filter { ($0.addressFA ?? "").isEmpty }.map(\.id), [])
    }

    func testStreetsAndLandmarksFindTheStationBesideThem() {
        func found(_ query: String) -> [StationID] { Self.network.searchAddresses(query).map(\.id) }
        XCTAssertTrue(found("بهشت زهرا").contains("Kahrizak"))
        XCTAssertEqual(found("ستارخان"), ["Modafean-e Salamat"])
        XCTAssertEqual(found("خیابان کریمخان"), ["Maryam-e Moghaddas"])
        XCTAssertTrue(found("چهارراه قیام").contains("Shohada-ye Hefdah-e Shahrivar"))
        XCTAssertTrue(found("جنت آباد").contains("Ayatollah Kashani"))
        XCTAssertEqual(found("خیابان"), [])
        XCTAssertFalse(found("شریعتی").contains("Doctor Shariati"), "Name matches are listed already")
    }

    func testLineFiveEndIsFoundByTheNameRidersUse() {
        for query in ["هشتگرد", "Hashtgerd", "شهید سلیمانی", "قاسم سلیمانی"] {
            XCTAssertEqual(ids(query).first, "Shahid Sepahbod Qasem Soleimani", query)
        }
    }

    func testExactAndPrefixStayFirst() {
        XCTAssertEqual(ids("تجریش"), ["Tajrish"])
        XCTAssertEqual(ids("imam kho").first, "Imam Khomeini")
    }

    func testSpacesAndPunctuationDoNotMatter() {
        XCTAssertEqual(ids("qaem"), ["Qa'em"])
        XCTAssertEqual(ids("دروازهدولت"), ["Darvazeh Dolat"])
        XCTAssertEqual(ids("enghelab eslami"), ["Meydan-e Enghelab-e Eslami"])
    }

    func testWordsInAnyOrderAndTypedNumbers() {
        XCTAssertTrue(ids("خمینی امام").contains("Imam Khomeini"))
        XCTAssertEqual(ids("هفت تیر"), ["Shohada-ye Haftom-e Tir"])
        XCTAssertEqual(ids("۷ تیر"), ["Shohada-ye Haftom-e Tir"])
        XCTAssertEqual(ids("15 khordad"), ["Panzdah-e Khordad"])
        XCTAssertEqual(ids("۱۷ شهریور"), ["Shohada-ye Hefdah-e Shahrivar"])
    }

    func testTyposAreForgivenOnlyWhenNothingElseMatches() {
        XCTAssertEqual(ids("تجرش"), ["Tajrish"])
        XCTAssertEqual(ids("sadeghieh"), ["Tehran (Sadeghiyeh)"])
        XCTAssertEqual(ids("imam hosein"), ["Imam Hossein"])
        XCTAssertEqual(ids("tajrsh"), ["Tajrish"])
    }

    func testNoFuzzyHitsForShortOrMeaninglessText() {
        XCTAssertEqual(ids("qzx"), [])
        XCTAssertEqual(ids("zzzzzz"), [])
        XCTAssertEqual(ids("qwrtpsdfg"), [])
    }
}
