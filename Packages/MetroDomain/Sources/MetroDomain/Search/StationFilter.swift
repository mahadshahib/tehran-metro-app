import Foundation

public enum StationAmenity: String, Codable, CaseIterable, Hashable, Sendable {
    case elevator, restroom, prayerRoom, atm, coffee, fastFood, tactilePaving, bicycleParking, ticketSales
    public func isPresent(in facilities: Facilities) -> Bool {
        switch self {
        case .elevator: return facilities.elevator == true
        case .restroom: return facilities.restroom == true
        case .prayerRoom: return facilities.prayerRoom == true
        case .atm: return facilities.atm == true
        case .coffee: return facilities.coffeeShop == true
        case .fastFood: return facilities.fastFood == true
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
            // Nobody can use an amenity at a station that has not opened.
            && (amenities.isEmpty || station.isInService) && amenities.allSatisfy { $0.isPresent(in: station.facilities) }
    }
}

public extension MetroNetwork {
    /// Amenities worth filtering by: some stations have them and some don't. Cities without facility data have none.
    var filterableAmenities: [StationAmenity] {
        StationAmenity.allCases.filter { amenity in
            let count = serviceStations.count { amenity.isPresent(in: $0.facilities) }
            // At least 1 in 20 must drop out: one station with no data doesn't make a filter useful.
            return count > 0 && (serviceStations.count - count) * 20 >= serviceStations.count
        }
    }

    func explore(query: String = "", filter: StationFilter = StationFilter(), near coordinate: Coordinate? = nil) -> [Station] {
        let candidates = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? sortedStations
            : search(query, limit: Int.max) + searchAddresses(query, limit: Int.max)
        let result = candidates.filter { filter.matches($0) }
        guard let coordinate else { return result }
        return result.sorted {
            let a = $0.coordinate.distance(to: coordinate), b = $1.coordinate.distance(to: coordinate)
            return a == b ? $0.id < $1.id : a < b
        }
    }
}
