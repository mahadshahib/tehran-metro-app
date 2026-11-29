import XCTest
import MetroDomain
@testable import MetroData

final class OpenTransitImporterTests: XCTestCase {
    private func document(reverse: Bool = false, missingName: Bool = false, version: String = "2", brt: Bool = false) throws -> Data {
        var nodes: [[String: Any]] = [
            ["type": "node", "id": 1, "lat": 36.1, "lon": 59.5, "tags": missingName ? [:] : ["name": "الف", "name:en": "Alpha"]],
            ["type": "node", "id": 2, "lat": 36.2, "lon": 59.5, "tags": ["name": "ب", "name:en": "Beta"]]
        ]
        let tags = ["type": "route", "route": brt ? "bus" : "subway", "public_transport:version": version, "ref": "1", "network": brt ? "Tehran BRT" : "Metro", "colour": "#123456"]
        nodes.append(["type": "relation", "id": 10, "tags": tags, "members": [["type": "node", "ref": 1, "role": "stop"], ["type": "node", "ref": 2, "role": "stop"]]])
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

    func testQueryDoesNotIncludeUserLocationOrAccountInformation() {
        let query = OpenTransitCity.mashhad.query(mode: .metro)
        XCTAssertTrue(query.contains("subway"))
        XCTAssertTrue(query.contains("out body center"))
        XCTAssertFalse(query.contains("0912"))
        XCTAssertFalse(query.contains(";->"), "Named-set assignment must be part of the query statement")
        XCTAssertFalse(OpenTransitCity.tehran.query(mode: .brt).contains(";->"))
    }
}
