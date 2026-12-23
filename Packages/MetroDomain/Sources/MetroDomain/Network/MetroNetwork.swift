import Foundation

/// The full, immutable metro network: stations, lines, and the adjacency graph.
/// Built once by the data layer and cached. Framework-free and `Sendable` so it
/// can be shared safely across actors.
public struct MetroNetwork: Sendable {
    public let stations: [StationID: Station]
    public let lines: [LineID: Line]
    /// Junction → first station of a branch with its own trains: everyone changes trains at the junction,
    /// although the line stays the same.
    public let separateBranches: [StationID: StationID]
    /// Convenience: lines sorted by id.
    public let sortedLines: [Line]
    /// Convenience: stations sorted by English name.
    public let sortedStations: [Station]

    /// All names of every station, normalized once: search runs on each keystroke.
    private let searchNames: [(station: Station, names: [String], joined: [String])]

    private let sharedNames: Set<String>

    public init(stations: [StationID: Station], lines: [LineID: Line], separateBranches: [StationID: StationID] = [:]) {
        self.stations = stations
        self.separateBranches = separateBranches
        self.lines = lines
        self.sortedLines = lines.values.sorted { $0.id < $1.id }
        self.sortedStations = stations.values.sorted { $0.nameEN < $1.nameEN }
        self.sharedNames = Set(Dictionary(grouping: stations.values, by: \.nameFA).filter { $1.count > 1 }.keys)
        self.searchNames = sortedStations.map { station in
            let names = ([station.nameEN, station.nameFA] + (station.otherNames ?? [])).map(PersianNormalizer.normalize)
            return (station, names, names.map { StationSearch.words($0).joined() })
        }
    }

    public func station(_ id: StationID) -> Station? { stations[id] }
    public func line(_ id: LineID) -> Line? { lines[id] }

    /// All in-service stations.
    public var serviceStations: [Station] { sortedStations.filter(\.isInService) }

    /// Interchange stations (serve more than one line), in service.
    public var interchanges: [Station] {
        sortedStations.filter { $0.isInterchange && $0.isInService }
    }

    /// Stations on a given line, in travel order (trunk only).
    public func orderedStations(on lineID: LineID) -> [Station] {
        guard let line = lines[lineID] else { return [] }
        return line.orderedStations.compactMap { stations[$0] }
    }

    /// A line whose last stop leads straight back to its first.
    public func isLoop(_ line: Line) -> Bool {
        guard line.orderedStations.count > 2, let first = line.orderedStations.first, let last = line.orderedStations.last else { return false }
        return stations[last]?.neighbors.contains(first) == true
    }

    /// For a bus stop served one way only: the next stop, and where that direction ends (nil on a loop).
    /// Empty when the line runs both ways through its stations, as metro lines do.
    public func departures(from station: StationID, on line: Line) -> [(next: StationID, end: StationID?)] {
        if isLoop(line) {
            guard let i = line.orderedStations.firstIndex(of: station) else { return [] }
            return [(line.orderedStations[(i + 1) % line.orderedStations.count], nil)]
        }
        let returns = line.branches.filter(line.isReturn)
        guard !returns.isEmpty else { return [] }
        return ([line.orderedStations] + returns).compactMap { direction in
            guard let i = direction.firstIndex(of: station), i + 1 < direction.count else { return nil }
            return (direction[i + 1], direction.last)
        }
    }

    /// Where vehicles go next from a stop whose name another stop also has; empty when the name is unique.
    /// Bus stops on opposite sides of a street share a name, and only the direction tells them apart.
    public func nextStopsIfNameShared(_ station: Station) -> [Station] {
        sharedNames.contains(station.nameFA) ? station.neighbors.compactMap { stations[$0] } : []
    }

    /// The open stations on either side along a line. Trains run past a station that has not opened, so this does too.
    public func nextOpenStations(from station: StationID, on line: Line) -> [StationID] {
        var found: [StationID] = []
        for path in [line.orderedStations] + line.branches {
            guard let i = path.firstIndex(of: station) else { continue }
            let sides = [path[..<i].last { stations[$0]?.isInService == true }, path[(i + 1)...].first { stations[$0]?.isInService == true }]
            for next in sides.compactMap({ $0 }) where !found.contains(next) { found.append(next) }
        }
        return found
    }

    /// Where a line's trains end today: a terminal that has not opened gives way to the last open station before it.
    public func openTerminals(of line: Line) -> [StationID] {
        line.terminals.compactMap { terminal in
            for path in [line.orderedStations] + line.branches where path.first == terminal || path.last == terminal {
                let inward = path.first == terminal ? path : path.reversed()
                return inward.first { stations[$0]?.isInService == true }
            }
            return nil
        }
    }

    /// Color hex for a line, or nil if unknown.
    public func color(of lineID: LineID) -> String? { lines[lineID]?.colorHex }

    /// Stations on a street or beside a landmark the rider typed, such as "بهشت زهرا" for Kahrizak. Name matches are `search`'s job.
    public func searchAddresses(_ query: String, limit: Int = 10) -> [Station] {
        let words = StationSearch.words(PersianNormalizer.normalize(query)).filter { !StationSearch.addressFiller.contains($0) }
        guard words.joined().count > 2 else { return [] }
        let named = Set(search(query, limit: .max).map(\.id))
        return Array(sortedStations.filter { station in
            guard !named.contains(station.id), let address = station.addressFA else { return false }
            let joined = StationSearch.words(PersianNormalizer.normalize(address)).joined()
            return words.allSatisfy { joined.contains($0) }
        }.prefix(limit))
    }

    /// Search stations by query across both languages, best matches first: exact, prefix, substring,
    /// then the same letters ignoring spaces and punctuation, then all words in any order.
    /// Only when none of those match does it fall back to names within a typo or two.
    public func search(_ query: String, limit: Int = 50) -> [Station] {
        let q = PersianNormalizer.normalize(query)
        guard !q.isEmpty else { return Array(sortedStations.prefix(limit)) }
        let words = StationSearch.words(q), joined = words.joined()

        var scored: [(Station, Int)] = searchNames.compactMap { station, names, joinedNames in
            if names.contains(q) { return (station, 0) }
            if names.contains(where: { $0.hasPrefix(q) }) { return (station, 1) }
            if names.contains(where: { $0.contains(q) }) { return (station, 2) }
            guard joined.count > 1 else { return nil }
            if joinedNames.contains(where: { $0.contains(joined) }) { return (station, 3) }
            let hasAllWords = joinedNames.contains { name in
                words.allSatisfy { word in StationSearch.spellings(of: word).contains { name.contains($0) } }
            }
            return hasAllWords ? (station, 4) : nil
        }
        if scored.isEmpty, let allowed = StationSearch.allowedTypos(in: joined) {
            // Of equally close names, the one with the fewest extra letters comes first: "Emam Khomeini" is that station before its airport.
            let closest = searchNames.compactMap { entry in
                zip(entry.names, entry.joined).map { (typos: StationSearch.typos(joined, in: $0), extra: abs($1.count - joined.count)) }
                    .min { $0 < $1 }.map { (entry.station, $0) }
            }
            let best = closest.map(\.1.typos).min() ?? .max
            if best <= allowed { scored = closest.filter { $0.1.typos == best }.map { ($0.0, $0.1.extra) } }
        }
        return scored
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0.nameEN < $1.0.nameEN }
            .prefix(limit)
            .map(\.0)
    }

    /// Nearest in-service stations to a coordinate, closest first.
    public func nearestStations(to coordinate: Coordinate, limit: Int = 5) -> [Station] {
        serviceStations
            .map { ($0, $0.coordinate.distance(to: coordinate)) }
            .sorted { $0.1 < $1.1 }
            .prefix(limit)
            .map(\.0)
    }

    /// Farther than this many meters from every station, a rider is in another city.
    public static let reach = 20_000.0

    /// The closest open station, or nil when even that one is out of reach.
    public func nearestStation(to coordinate: Coordinate) -> Station? {
        nearestStations(to: coordinate, limit: 1).first { $0.coordinate.distance(to: coordinate) <= Self.reach }
    }
}
