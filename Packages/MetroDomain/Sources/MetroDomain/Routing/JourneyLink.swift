import Foundation

public struct JourneyLink: Hashable, Sendable {
    public let networkID: String
    public let origin: StationID
    public let destination: StationID
    public let via: StationID?
    public let stopoverMinutes: Int
    public let mode: RouteMode
    public init(networkID: String, origin: StationID, destination: StationID, via: StationID? = nil, stopoverMinutes: Int = 0, mode: RouteMode = .fewestTransfers) {
        self.networkID = networkID; self.origin = origin; self.destination = destination; self.via = via
        self.stopoverMinutes = min(240, max(0, stopoverMinutes)); self.mode = mode
    }
    public var url: URL? {
        var c = URLComponents()
        c.scheme = "metro"; c.host = "journey"
        c.queryItems = [URLQueryItem(name: "network", value: networkID), URLQueryItem(name: "from", value: origin),
                        URLQueryItem(name: "to", value: destination), URLQueryItem(name: "mode", value: mode.rawValue)]
        if let via { c.queryItems! += [URLQueryItem(name: "via", value: via), URLQueryItem(name: "pause", value: String(stopoverMinutes))] }
        return c.url
    }
    public init?(url: URL) {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false), c.scheme?.lowercased() == "metro", c.host == "journey",
              c.path.isEmpty || c.path == "/", c.user == nil, c.password == nil, c.port == nil, c.fragment == nil else { return nil }
        let items = c.queryItems ?? []
        guard items.count <= 6, Set(items.map(\.name)).count == items.count else { return nil }
        let values = Dictionary(uniqueKeysWithValues: items.compactMap { item in item.value.map { (item.name, $0) } })
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-_")
        guard let network = values["network"], !network.isEmpty, network.count <= 80, network.unicodeScalars.allSatisfy({ allowed.contains($0) }),
              let from = values["from"], Self.validStation(from), let to = values["to"], Self.validStation(to) else { return nil }
        if let via = values["via"], !Self.validStation(via) { return nil }
        guard let mode = values["mode"].flatMap(RouteMode.init) ?? (values["mode"] == nil ? .fewestTransfers : nil),
              let pause = Int(values["pause"] ?? "0"), (0...240).contains(pause) else { return nil }
        self.init(networkID: network, origin: from, destination: to, via: values["via"], stopoverMinutes: pause, mode: mode)
    }
    private static func validStation(_ id: String) -> Bool {
        !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && id.count <= 200
            && !id.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }
}
