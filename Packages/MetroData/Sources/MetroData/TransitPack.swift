import Foundation
import MetroDomain

/// Portable, self-contained, offline network. Can describe any city, Metro or BRT.
/// It contains data only, never executable code. Source and license travel with the pack.
public struct TransitPack: Codable, Sendable {
    public struct Metadata: Codable, Sendable, Hashable {
        public enum Mode: String, Codable, Sendable { case metro, brt }
        public let id: String
        public let cityEN: String
        public let cityFA: String
        public let mode: Mode
        public let version: String
        public let sourceURL: String
        public let license: String
        public let publishedAt: String?
        public init(id: String, cityEN: String, cityFA: String, mode: Mode, version: String, sourceURL: String, license: String, publishedAt: String? = nil) {
            self.id = id; self.cityEN = cityEN; self.cityFA = cityFA; self.mode = mode; self.version = version
            self.sourceURL = sourceURL; self.license = license; self.publishedAt = publishedAt
        }
    }
    public let schemaVersion: Int
    public let metadata: Metadata
    public let stations: [Station]
    public let lines: [Line]
    public init(metadata: Metadata, stations: [Station], lines: [Line]) {
        schemaVersion = 1; self.metadata = metadata; self.stations = stations; self.lines = lines
    }

    public enum ValidationError: Error, Equatable { case tooLarge, unsupportedVersion, invalidMetadata, invalidStation(String), invalidLine(Int), invalidConnection(String), emptyNetwork }
    public static let maximumBytes = 10_000_000
    public static func decode(_ data: Data) throws -> TransitPack {
        guard data.count <= maximumBytes else { throw ValidationError.tooLarge }
        let pack = try JSONDecoder().decode(TransitPack.self, from: data)
        _ = try pack.network()
        return pack
    }
    public func network() throws -> MetroNetwork {
        guard schemaVersion == 1 else { throw ValidationError.unsupportedVersion }
        guard (2...5000).contains(stations.count), (1...100).contains(lines.count) else { throw ValidationError.emptyNetwork }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-_")
        guard !metadata.id.isEmpty, metadata.id.count <= 80, metadata.id.unicodeScalars.allSatisfy({ allowed.contains($0) }),
              !metadata.cityEN.isEmpty, !metadata.cityFA.isEmpty, metadata.cityEN.count <= 120, metadata.cityFA.count <= 120,
              !metadata.version.isEmpty, metadata.version.count <= 80, !metadata.license.isEmpty, metadata.license.count <= 1000,
              let source = URL(string: metadata.sourceURL), source.scheme == "https", source.host != nil, source.user == nil, source.password == nil else {
            throw ValidationError.invalidMetadata
        }
        var stationMap: [String: Station] = [:]
        for station in stations {
            guard !station.id.isEmpty, station.id.count <= 200, stationMap[station.id] == nil,
                  !station.id.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
                  !station.nameEN.isEmpty, !station.nameFA.isEmpty, station.nameEN.count <= 300, station.nameFA.count <= 300,
                  station.coordinate.latitude.isFinite, station.coordinate.longitude.isFinite,
                  (-90...90).contains(station.coordinate.latitude), (-180...180).contains(station.coordinate.longitude),
                  !station.lines.isEmpty, station.lines.count <= 20, Set(station.lines).count == station.lines.count,
                  station.neighbors.count <= 50 else { throw ValidationError.invalidStation(station.id) }
            stationMap[station.id] = station
        }
        var lineMap: [Int: Line] = [:]
        for line in lines {
            guard line.id > 0, lineMap[line.id] == nil, line.colorHex.count == 7, line.colorHex.first == "#",
                  line.colorHex.dropFirst().allSatisfy({ $0.isHexDigit }), line.orderedStations.count >= 2,
                  !line.terminals.isEmpty, Set(line.allStations).isSuperset(of: line.terminals),
                  line.allStations.allSatisfy({ stationMap[$0]?.lines.contains(line.id) == true }) else { throw ValidationError.invalidLine(line.id) }
            lineMap[line.id] = line
        }
        let memberships = Dictionary(uniqueKeysWithValues: lineMap.values.map { ($0.id, Set($0.allStations)) })
        for station in stations {
            guard station.lines.allSatisfy({ memberships[$0]?.contains(station.id) == true }) else { throw ValidationError.invalidStation(station.id) }
            guard station.neighbors.allSatisfy({ neighbor in
                neighbor != station.id && stationMap[neighbor] != nil
            }) else { throw ValidationError.invalidConnection(station.id) }
        }
        guard stations.contains(where: { $0.isInService && !$0.neighbors.isEmpty }) else { throw ValidationError.emptyNetwork }
        return MetroNetwork(stations: stationMap, lines: lineMap)
    }

    /// Raw datasets can contain non-ride relations. They are preserved for fidelity;
    /// the line-aware routing engine never turns a cross-line relation into a ride.
    public var stationsWithoutRideConnections: Int {
        let map = Dictionary(stations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var connected = Set<String>()
        for station in stations where station.isInService {
            for neighborID in station.neighbors {
                if let neighbor = map[neighborID], neighbor.isInService, !Set(neighbor.lines).isDisjoint(with: station.lines) {
                    connected.insert(station.id); connected.insert(neighborID)
                }
            }
        }
        return stations.filter { $0.isInService && !connected.contains($0.id) }.count
    }

    /// Namespace imported cities so bookmarks can never resolve to a station in another city.
    /// Tehran's original IDs remain stable for existing users.
    public func scopedNetwork() throws -> MetroNetwork {
        let network = try network()
        guard metadata.id != "tehran-metro" else { return network }
        func key(_ id: String) -> String { metadata.id + "::" + id }
        let scoped = network.sortedStations.map { station in
            Station(id: key(station.id), nameEN: station.nameEN, nameFA: station.nameFA, lines: station.lines,
                    coordinate: station.coordinate, addressFA: station.addressFA, isInService: station.isInService,
                    neighbors: station.neighbors.map(key), facilities: station.facilities)
        }
        let scopedLines = network.sortedLines.map { line in
            Line(id: line.id, colorHex: line.colorHex, orderedStations: line.orderedStations.map(key), branches: line.branches.map { $0.map(key) }, terminals: line.terminals.map(key))
        }
        return MetroNetwork(stations: Dictionary(uniqueKeysWithValues: scoped.map { ($0.id, $0) }), lines: Dictionary(uniqueKeysWithValues: scopedLines.map { ($0.id, $0) }))
    }

    public static func tehran(from legacyData: Data) throws -> TransitPack {
        guard legacyData.count <= maximumBytes else { throw ValidationError.tooLarge }
        let network = try MetroDataLoader.buildNetwork(from: legacyData)
        let pack = TransitPack(metadata: Metadata(id: "tehran-metro", cityEN: "Tehran", cityFA: "تهران", mode: .metro,
                                                 version: "imported", sourceURL: "https://github.com/mahadshahib/tehran-metro-app", license: "ODbL-1.0"),
                               stations: network.sortedStations, lines: network.sortedLines)
        _ = try pack.network()
        return pack
    }
}

public struct NetworkChangeSummary: Sendable {
    public let added: Int
    public let removed: Int
    public let changed: Int
    public init(old: MetroNetwork, new: MetroNetwork) {
        added = Set(new.stations.keys).subtracting(old.stations.keys).count
        removed = Set(old.stations.keys).subtracting(new.stations.keys).count
        changed = Set(old.stations.keys).intersection(new.stations.keys).filter { old.station($0) != new.station($0) }.count
    }
}
