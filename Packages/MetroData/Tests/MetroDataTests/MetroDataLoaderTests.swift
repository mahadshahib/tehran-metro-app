import XCTest
@testable import MetroData
import MetroDomain

final class MetroDataLoaderTests: XCTestCase {

    private static let network: MetroNetwork = {
        do { return try MetroDataLoader.loadBundledNetwork() }
        catch { fatalError("Failed to load bundled network: \(error)") }
    }()

    private var net: MetroNetwork { Self.network }

    // MARK: - Decoding & inventory

    func testDecodesAll151Stations() {
        XCTAssertEqual(net.stations.count, 151)
    }

    func testInServiceCount() {
        // 6 stations had not opened by December 2026 (sources in DATA_REPORT.md §11).
        XCTAssertEqual(net.stations.values.filter { !$0.isInService }.map(\.id).sorted(), [
            "Chaharbagh", "Cheshmeh Ali", "Ebn-e Babviyeh", "Haram-e Hazrat-e Abdol Azim", "Meydan-e Hazrat-e Abdol Azim", "Vavan"
        ])
    }

    /// Only the Line 7 platform of Hefdah-e Shahrivar is open: no changing to Line 6 there, whose trains run past it.
    func testHefdahShahrivarServesLine7Only() {
        XCTAssertEqual(net.station("Shohada-ye Hefdah-e Shahrivar")?.lines, [7])
        XCTAssertTrue(net.station("Amirkabir")!.neighbors.contains("Meydan-e Khorasan"))
        XCTAssertEqual(net.line(6)?.allStations.count, 30)
    }

    func testSevenLinesWithVerifiedColors() {
        let expected: [LineID: String] = [
            1: "#E0001F", 2: "#2F4389", 3: "#67C5F5",
            4: "#F8E100", 5: "#007E46", 6: "#EF639F", 7: "#7F0B74"
        ]
        XCTAssertEqual(Set(net.lines.keys), Set(expected.keys))
        for (id, color) in expected {
            XCTAssertEqual(net.line(id)?.colorHex, color, "Line \(id) color mismatch")
        }
    }

    /// Open since September 2023, between Golshahr and Hashtgerd (sources in DATA_REPORT.md §14).
    func testFakhrizadehSitsBetweenGolshahrAndHashtgerd() {
        XCTAssertEqual(net.line(5)?.allStations.count, 13)
        XCTAssertEqual(net.station("Shahid Fakhrizadeh")?.neighbors.sorted(), ["Golshahr", "Shahid Sepahbod Qasem Soleimani"])
        XCTAssertFalse(net.station("Golshahr")!.neighbors.contains("Shahid Sepahbod Qasem Soleimani"))
    }

    func testNextStationsSkipUnopenedOnes() {
        func next(_ id: StationID, _ line: LineID) -> Set<StationID> { Set(net.nextOpenStations(from: id, on: net.line(line)!)) }
        XCTAssertEqual(next("Shohada-ye Dowlat Abad", 6), ["Kiyan Shahr"])
        XCTAssertEqual(next("Emam Khomeini Airport", 1), ["Shahr-e Parand", "Namayeshgah-e Shahr-e Aftab"])
        XCTAssertEqual(next("Vavan", 1), ["Emam Khomeini Airport", "Namayeshgah-e Shahr-e Aftab"])
        XCTAssertEqual(next("Bimeh", 4), ["Shahrak-e Ekbatan", "Meydan-e Azadi", "Mehrabad Airport Terminal 1&2"])
        // Everywhere else it agrees with the station's own neighbors.
        for line in net.sortedLines {
            for station in line.allStations.compactMap(net.station) {
                let beside = station.neighbors.compactMap(net.station).filter { $0.lines.contains(line.id) }
                if beside.allSatisfy(\.isInService) { XCTAssertEqual(next(station.id, line.id), Set(beside.map(\.id)), "\(station.id) \(line.id)") }
            }
        }
    }

    func testInterchangeCount() {
        // 17 stations serve more than one line.
        let interchanges = net.stations.values.filter(\.isInterchange)
        XCTAssertEqual(interchanges.count, 17)
    }

    // MARK: - Graph integrity

    func testGraphIsConnected() {
        // BFS over the full undirected graph must reach all 151 stations.
        guard let start = net.stations.keys.first else { return XCTFail("empty") }
        var seen: Set<StationID> = [start]
        var queue = [start]
        var head = 0
        while head < queue.count {
            let node = queue[head]; head += 1
            for n in net.station(node)?.neighbors ?? [] where seen.insert(n).inserted {
                queue.append(n)
            }
        }
        XCTAssertEqual(seen.count, net.stations.count, "Graph is not fully connected")
    }

    func testAdjacencyIsSymmetric() {
        for station in net.stations.values {
            for neighbor in station.neighbors {
                XCTAssertTrue(
                    net.station(neighbor)?.neighbors.contains(station.id) ?? false,
                    "Asymmetric edge \(station.id) -> \(neighbor)"
                )
            }
        }
    }

    func testNoSelfEdges() {
        for station in net.stations.values {
            XCTAssertFalse(station.neighbors.contains(station.id), "\(station.id) has a self-edge")
        }
    }

    func testEveryStationHasValidCoordinate() {
        for station in net.stations.values {
            XCTAssert((35.0...36.5).contains(station.coordinate.latitude))
            XCTAssert((50.5...52.0).contains(station.coordinate.longitude))
        }
    }

    func testLineOrderingHasTwoTerminalsMinimum() {
        for line in net.sortedLines {
            XCTAssertGreaterThanOrEqual(line.terminals.count, 2, "Line \(line.id) has too few terminals")
            XCTAssertFalse(line.orderedStations.isEmpty, "Line \(line.id) has no ordered stations")
        }
    }

    func testOpenTerminalsSkipUnopenedStations() {
        XCTAssertEqual(Set(net.openTerminals(of: net.line(6)!)), ["Shohada-ye Dowlat Abad", "Kouhsar"])
        XCTAssertEqual(Set(net.openTerminals(of: net.line(1)!)), ["Tajrish", "Kahrizak", "Shahr-e Parand"])
    }
}
