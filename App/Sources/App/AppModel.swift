import Foundation
import Observation
import MetroDomain
import MetroData

/// Root app model: owns the immutable network and the routing engine, both built
/// once at launch from the bundled data. Everything is offline.
@Observable
final class AppModel {
    private(set) var network: MetroNetwork
    private(set) var engine: RoutingEngine
    private(set) var timing = RouteTiming()
    private(set) var activeNetwork: TransitPack.Metadata?
    /// A search to repeat after switching city, which rebuilds every screen.
    @ObservationIgnored var carriedSearch: String?
    private(set) var networkRevision = UUID()
    var activeNetworkID: String { activeNetwork?.id ?? "tehran-metro" }
    /// Non-nil if data loading failed (shown as an error state).
    private(set) var loadError: String?
    @ObservationIgnored private var mapLayoutTask: Task<SchematicLayout, Never>?

    @MainActor func schematicLayout() async -> SchematicLayout {
        if let task = mapLayoutTask { return await task.value }
        let network = self.network
        // Imported OSM cities (BRT especially, with a platform per direction) read best as real geography.
        let schematic = activeNetwork == nil
        let task = Task.detached(priority: .userInitiated) { SchematicLayout(network: network, schematic: schematic) }
        mapLayoutTask = task
        return await task.value
    }

    init() {
        do {
            let network = try MetroDataLoader.loadBundledNetwork()
            self.network = network
            let timing = Self.readTiming("tehran-metro")
            self.timing = timing
            self.engine = RoutingEngine(network: network, timing: timing)
            self.loadError = nil
        } catch {
            // Construct an empty network so the app can still launch and show an
            // explicit error rather than crashing.
            let empty = MetroNetwork(stations: [:], lines: [:])
            self.network = empty
            self.engine = RoutingEngine(network: empty)
            self.loadError = String(describing: error)
        }
    }

    func use(_ pack: TransitPack) throws {
        let newNetwork = try pack.scopedNetwork()
        let timing = Self.readTiming(pack.metadata.id)
        self.timing = timing
        network = newNetwork; engine = RoutingEngine(network: newNetwork, timing: timing)
        activeNetwork = pack.metadata; networkRevision = UUID(); mapLayoutTask = nil; loadError = nil
        UserDefaults.standard.set(pack.metadata.id, forKey: "networks.active")
    }
    func useBundled() throws {
        let network = try MetroDataLoader.loadBundledNetwork()
        let timing = Self.readTiming("tehran-metro")
        self.timing = timing
        self.network = network; self.engine = RoutingEngine(network: network, timing: timing)
        activeNetwork = nil; networkRevision = UUID(); mapLayoutTask = nil; loadError = nil
        UserDefaults.standard.set("bundled", forKey: "networks.active")
    }
    private static func readTiming(_ id: String) -> RouteTiming {
        UserDefaults.standard.data(forKey: "timing." + id).flatMap { try? JSONDecoder().decode(RouteTiming.self, from: $0) } ?? RouteTiming()
    }
    func updateTiming(_ timing: RouteTiming) {
        self.timing = timing
        engine = RoutingEngine(network: network, timing: timing)
        if let data = try? JSONEncoder().encode(timing) { UserDefaults.standard.set(data, forKey: "timing." + activeNetworkID) }
    }

    func canDisplay(_ plan: JourneyPlan) -> Bool {
        plan.rides.allSatisfy { network.station($0.origin) != nil && network.station($0.destination) != nil }
    }

    func station(_ id: StationID?) -> Station? {
        guard let id else { return nil }
        return network.station(id)
    }

    func line(_ id: LineID) -> Line? { network.line(id) }
}
