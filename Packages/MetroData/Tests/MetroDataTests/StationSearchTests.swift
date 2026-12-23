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

    func testOtherNamesFindTheStation() {
        for (query, id) in ["چهارراه ولیعصر": "Teatr-e Shahr", "توپخانه": "Imam Khomeini", "آریاشهر": "Tehran (Sadeghiyeh)", "گمرک": "Helal Ahmar",
                            "ترمینال جنوب": "Payaneh Jonoub(Jonoub Terminal)", "سلسبیل": "Roudaki", "پارک لاله": "Bustan-e Laleh",
                            "Vali Asr Square": "Meydan-e Hazrat Vali Asr", "Sharif University": "Daneshgah-e Sharif", "Laleh Park": "Bustan-e Laleh",
                            "Tajrish Square": "Tajrish", "آزادی": "Meydan-e Azadi", "مولوی": "Mowlavi", "میرداماد": "Mirdamad"] {
            XCTAssertEqual(ids(query).first, id, query)
        }
        XCTAssertEqual(ids("بازار"), ["Khayyam", "Panzdah-e Khordad"])
    }

    func testResultFoundByAnotherNameSaysWhichOne() {
        func other(_ id: StationID, _ query: String) -> String? { Self.network.station(id)?.otherName(matching: query) }
        XCTAssertEqual(other("Shahid Bokharaei", "خزانه"), "خزانه")
        XCTAssertEqual(other("Panzdah-e Khordad", "بازار"), "بازار بزرگ تهران")
        XCTAssertNil(other("Tajrish", "تجریش"))
        XCTAssertNil(other("Tajrish", "Tajrish"), "Its own name matches too")
        XCTAssertNil(other("Imam Khomeini", ""))
    }

    func testStationFinderSearchesAddressesToo() {
        func found(_ query: String, _ filter: StationFilter = StationFilter()) -> [StationID] { Self.network.explore(query: query, filter: filter).map(\.id) }
        XCTAssertEqual(found("ستارخان"), ["Modafean-e Salamat"])
        XCTAssertEqual(found("جنت آباد"), ["Ayatollah Kashani"], "Chaharbagh hasn't opened")
        XCTAssertEqual(found("ستارخان", StationFilter(line: 1)), [])
        XCTAssertEqual(Set(found("بهشت زهرا")).count, found("بهشت زهرا").count)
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

    func testLatinSpellingsOfTheSameNameAgree() {
        for (typed, id) in [("gholhak", "Qolhak"), ("enqelab", "Meydan-e Enghelab-e Eslami"), ("azadi sq", "Meydan-e Azadi"), ("azadi sq.", "Meydan-e Azadi"),
                            ("emam khomeini", "Imam Khomeini"), ("imam khomeyni", "Imam Khomeini"), ("ghods", "Shahid Ghodousi"), ("sadeqiyeh", "Tehran (Sadeghiyeh)")] {
            XCTAssertEqual(ids(typed).first, id, typed)
        }
    }

    func testNoFuzzyHitsForShortOrMeaninglessText() {
        XCTAssertEqual(ids("qzx"), [])
        XCTAssertEqual(ids("zzzzzz"), [])
        XCTAssertEqual(ids("qwrtpsdfg"), [])
    }
}
