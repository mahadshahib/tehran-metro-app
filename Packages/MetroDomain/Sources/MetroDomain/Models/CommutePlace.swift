import Foundation

public struct CommutePlace: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case home, work, custom }
    public let id: UUID
    public let stationID: StationID
    public let kind: Kind
    public let name: String
    public init(stationID: StationID, kind: Kind, name: String = "", id: UUID = UUID()) {
        self.id = id; self.stationID = stationID; self.kind = kind
        self.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
    }
}
