import Foundation

public enum StationAmenity: String, Codable, CaseIterable, Hashable, Sendable {
    case elevator, restroom, atm, coffee, tactilePaving, bicycleParking, ticketSales
    public func isPresent(in facilities: Facilities) -> Bool {
        switch self {
        case .elevator: return facilities.elevator == true
        case .restroom: return facilities.restroom == true
        case .atm: return facilities.atm == true
        case .coffee: return facilities.coffeeShop == true
        case .tactilePaving: return facilities.tactilePaving == true
        case .bicycleParking: return facilities.bicycleParking == true
        case .ticketSales: return facilities.creditTicketSales == true
        }
    }
}

public struct StationFilter: Hashable, Sendable {
    public var line: LineID?
    public var amenities: Set<StationAmenity>
    public var interchangesOnly: Bool
    public var inServiceOnly: Bool
    public init(line: LineID? = nil, amenities: Set<StationAmenity> = [], interchangesOnly: Bool = false, inServiceOnly: Bool = true) {
        self.line = line; self.amenities = amenities; self.interchangesOnly = interchangesOnly; self.inServiceOnly = inServiceOnly
    }
    public var activeCount: Int { (line == nil ? 0 : 1) + amenities.count + (interchangesOnly ? 1 : 0) + (inServiceOnly ? 0 : 1) }
    public func matches(_ station: Station) -> Bool {
        (!inServiceOnly || station.isInService) && (!interchangesOnly || station.isInterchange)
            && (line.map { station.lines.contains($0) } ?? true)
            && amenities.allSatisfy { $0.isPresent(in: station.facilities) }
    }
}

public extension MetroNetwork {
    func explore(query: String = "", filter: StationFilter = StationFilter(), near coordinate: Coordinate? = nil) -> [Station] {
        let candidates = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? sortedStations : search(query, limit: Int.max)
        let result = candidates.filter { filter.matches($0) }
        guard let coordinate else { return result }
        return result.sorted {
            let a = $0.coordinate.distance(to: coordinate), b = $1.coordinate.distance(to: coordinate)
            return a == b ? $0.id < $1.id : a < b
        }
    }
}
