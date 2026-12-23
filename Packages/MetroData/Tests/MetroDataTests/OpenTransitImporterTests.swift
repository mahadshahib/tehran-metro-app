import XCTest
import MetroDomain
@testable import MetroData

final class OpenTransitImporterTests: XCTestCase {
    private func document(reverse: Bool = false, missingName: Bool = false, version: String = "2", brt: Bool = false, route: String = "subway", ref: String = "1", unnamedStops: Bool = false, roundtrip: Bool = false) throws -> Data {
        var nodes: [[String: Any]] = [
            ["type": "node", "id": 1, "lat": 36.1, "lon": 59.5, "tags": missingName ? [:] : ["name": "الف", "name:en": "Alpha"]],
            ["type": "node", "id": 2, "lat": 36.2, "lon": 59.5, "tags": ["name": "ب", "name:en": "Beta"]]
        ]
        let tags = ["type": "route", "route": brt ? "bus" : route, "public_transport:version": version, "ref": ref, "network": brt ? "Tehran BRT" : "Metro", "colour": "#123456", "roundtrip": roundtrip ? "yes" : "no"]
        if unnamedStops {
            nodes += [["type": "node", "id": 3, "lat": 36.1, "lon": 59.5], ["type": "node", "id": 4, "lat": 36.2, "lon": 59.5]]
            nodes.append(["type": "relation", "id": 10, "tags": tags, "members": [["type": "node", "ref": 3, "role": "stop"], ["type": "node", "ref": 1, "role": "platform"],
                                                                                  ["type": "node", "ref": 4, "role": "stop"], ["type": "node", "ref": 2, "role": "platform"]]])
        } else {
            nodes.append(["type": "relation", "id": 10, "tags": tags, "members": [["type": "node", "ref": 1, "role": "stop"], ["type": "node", "ref": 2, "role": "stop"]]])
        }
        if reverse { nodes.append(["type": "relation", "id": 11, "tags": tags, "members": [["type": "node", "ref": 2, "role": "stop"], ["type": "node", "ref": 1, "role": "stop"]]]) }
        return try JSONSerialization.data(withJSONObject: ["elements": nodes, "osm3s": ["timestamp_osm_base": "2026-01-01T00:00:00Z"]])
    }
    func testDirectedRoutesAreNotInventedInReverse() throws {
        let result = try OpenTransitImporter.decode(document(), city: .mashhad, mode: .metro)
        let network = try result.pack.scopedNetwork()
        let engine = RoutingEngine(network: network)
        XCTAssertEqual(result.includedRoutes, 1)
        XCTAssertNoThrow(try engine.route(from: "mashhad-metro-osm::node-1", to: "mashhad-metro-osm::node-2", mode: .fewestStops))
        XCTAssertThrowsError(try engine.route(from: "mashhad-metro-osm::node-2", to: "mashhad-metro-osm::node-1", mode: .fewestStops))
    }
    func testExplicitReverseRelationEnablesReturnJourney() throws {
        let result = try OpenTransitImporter.decode(document(reverse: true), city: .mashhad, mode: .metro)
        let network = try result.pack.scopedNetwork()
        XCTAssertNoThrow(try RoutingEngine(network: network).route(from: "mashhad-metro-osm::node-2", to: "mashhad-metro-osm::node-1", mode: .fewestStops))
        XCTAssertEqual(result.pack.lines.count, 1)
        XCTAssertEqual(result.pack.lines[0].id, 1)
        XCTAssertTrue(result.pack.metadata.license.contains("OpenStreetMap"))
    }
    func testLightRailCountsAsMetroButTramDoesNot() throws {
        XCTAssertEqual(try OpenTransitImporter.decode(document(route: "light_rail"), city: .mashhad, mode: .metro).includedRoutes, 1)
        XCTAssertThrowsError(try OpenTransitImporter.decode(document(route: "tram"), city: .mashhad, mode: .metro))
        XCTAssertTrue(OpenTransitCity.mashhad.query(mode: .metro).contains("light_rail"))
    }
    func testBRTWithExpressRefsAndUnnamedStopPositionsUsesNamedPlatforms() throws {
        let result = try OpenTransitImporter.decode(document(brt: true, ref: "EXP-3", unnamedStops: true), city: .mashhad, mode: .brt)
        XCTAssertEqual(result.pack.lines.map(\.id), [3])
        XCTAssertEqual(Set(result.pack.stations.map(\.nameEN)), ["Alpha", "Beta"])
    }
    func testExplicitRoundTripClosesTheLoopButPlainRoutesDoNot() throws {
        let loop = try OpenTransitImporter.decode(document(roundtrip: true), city: .mashhad, mode: .metro).pack.scopedNetwork()
        XCTAssertNoThrow(try RoutingEngine(network: loop).route(from: "mashhad-metro-osm::node-2", to: "mashhad-metro-osm::node-1", mode: .fewestStops))
    }
    func testMisspelledStopNamesAreCorrected() {
        XCTAssertEqual(OpenTransitImporter.stationName("ایستگاه انتهای بزرگره بسیج"), "انتهای بزرگراه بسیج")
        XCTAssertEqual(OpenTransitImporter.stationName("ایستگاه تقاظع امام حسین (ع)"), "تقاطع امام حسین")
        XCTAssertEqual(OpenTransitImporter.stationName("Khayam square bus stop"), "Khayyam square")
    }
    func testStationNamesDropRedundantStationWords() {
        XCTAssertEqual(OpenTransitImporter.stationName("ایستگاه مترو امام حسین"), "امام حسین")
        XCTAssertEqual(OpenTransitImporter.stationName("Jaber metro station"), "Jaber")
        XCTAssertEqual(OpenTransitImporter.stationName("ایستگاه میدان شهدا"), "میدان شهدا")
        XCTAssertEqual(OpenTransitImporter.stationName("ایستگاه"), "ایستگاه")
    }
    func testIncompleteAndUnorderedRoutesAreRejected() throws {
        XCTAssertThrowsError(try OpenTransitImporter.decode(document(missingName: true), city: .mashhad, mode: .metro))
        XCTAssertThrowsError(try OpenTransitImporter.decode(document(version: "1"), city: .mashhad, mode: .metro))
    }
    func testBRTOnlyImportsBusRoutesMarkedBRT() throws {
        let result = try OpenTransitImporter.decode(document(brt: true), city: .tehran, mode: .brt)
        XCTAssertEqual(result.pack.metadata.mode, .brt)
        XCTAssertThrowsError(try OpenTransitImporter.decode(document(), city: .tehran, mode: .brt))
    }
    func testOnlyExplicitStopAreaCreatesInterchange() throws {
        func fixture(area: Bool) throws -> Data {
            var elements: [[String: Any]] = []
            for n in 1...4 {
                let latitude = 36.0 + Double(n) / 100.0
                let name = (n == 2 || n == 3) ? "Shared name" : "Stop \(n)"
                let node: [String: Any] = ["type": "node", "id": n, "lat": latitude, "lon": 59.5, "tags": ["name": name]]
                elements.append(node)
            }
            for (id, line, from, to) in [(10, "1", 1, 2), (11, "2", 3, 4)] {
                elements.append(["type": "relation", "id": id, "tags": ["type": "route", "route": "subway", "public_transport:version": "2", "ref": line],
                                 "members": [["type": "node", "ref": from, "role": "stop"], ["type": "node", "ref": to, "role": "stop"]]])
            }
            if area {
                elements.append(["type": "relation", "id": 100, "tags": ["public_transport": "stop_area", "name": "Shared station"],
                                 "members": [["type": "node", "ref": 2, "role": "stop"], ["type": "node", "ref": 3, "role": "stop"]]])
            }
            return try JSONSerialization.data(withJSONObject: ["elements": elements])
        }
        let separate = try OpenTransitImporter.decode(fixture(area: false), city: .mashhad, mode: .metro).pack.scopedNetwork()
        XCTAssertThrowsError(try RoutingEngine(network: separate).route(from: "mashhad-metro-osm::node-1", to: "mashhad-metro-osm::node-4", mode: .fewestStops))
        let connected = try OpenTransitImporter.decode(fixture(area: true), city: .mashhad, mode: .metro).pack.scopedNetwork()
        let route = try RoutingEngine(network: connected).route(from: "mashhad-metro-osm::node-1", to: "mashhad-metro-osm::node-4", mode: .fewestStops)
        XCTAssertEqual(route.transferCount, 1)
        XCTAssertEqual(connected.stations.count, 3)
    }

    func testStopAreaGroupJoinsOneInterchangesPerLineAreas() throws {
        func fixture(grouped: Bool) throws -> Data {
            var elements: [[String: Any]] = []
            for n in 1...4 {
                let name = (n == 2 || n == 3) ? "Imam Hossein" : "Stop \(n)"
                let node: [String: Any] = ["type": "node", "id": n, "lat": 29.6 + Double(n) / 100.0, "lon": 52.5, "tags": ["name": name]]
                elements.append(node)
            }
            for (id, line, from, to) in [(10, "1", 1, 2), (11, "2", 3, 4)] {
                elements.append(["type": "relation", "id": id, "tags": ["type": "route", "route": "subway", "public_transport:version": "2", "ref": line],
                                 "members": [["type": "node", "ref": from, "role": "stop"], ["type": "node", "ref": to, "role": "stop"]]])
            }
            // Each line has its own stop_area, as in Shiraz; only the group says they are one station.
            for (area, node) in [(200, 2), (100, 3)] {
                elements.append(["type": "relation", "id": area, "tags": ["public_transport": "stop_area", "name": "Imam Hossein"],
                                 "members": [["type": "node", "ref": node, "role": "stop"]]])
            }
            if grouped {
                elements.append(["type": "relation", "id": 300, "tags": ["public_transport": "stop_area_group"],
                                 "members": [["type": "relation", "ref": 200, "role": ""], ["type": "relation", "ref": 100, "role": ""]]])
            }
            return try JSONSerialization.data(withJSONObject: ["elements": elements])
        }
        let separate = try OpenTransitImporter.decode(fixture(grouped: false), city: .shiraz, mode: .metro).pack.scopedNetwork()
        XCTAssertThrowsError(try RoutingEngine(network: separate).route(from: "shiraz-metro-osm::node-1", to: "shiraz-metro-osm::node-4", mode: .fewestStops))
        let joined = try OpenTransitImporter.decode(fixture(grouped: true), city: .shiraz, mode: .metro).pack
        let route = try RoutingEngine(network: joined.scopedNetwork()).route(from: "shiraz-metro-osm::node-1", to: "shiraz-metro-osm::node-4", mode: .fewestStops)
        XCTAssertEqual(route.transferCount, 1)
        XCTAssertEqual(joined.stations.count, 3)
        XCTAssertEqual(joined.stations.first { $0.lines == [1, 2] }?.id, "area-100", "the lowest area id survives")
    }

    func testQueryDoesNotIncludeUserLocationOrAccountInformation() {
        let query = OpenTransitCity.mashhad.query(mode: .metro)
        XCTAssertTrue(query.contains("subway"))
        XCTAssertTrue(query.contains("out body center"))
        XCTAssertFalse(query.contains("0912"))
        XCTAssertFalse(query.contains(";->"), "Named-set assignment must be part of the query statement")
        XCTAssertFalse(OpenTransitCity.tehran.query(mode: .brt).contains(";->"))
    }
}
