import Foundation
import SwiftData
import MetroDomain
import MetroData

@main struct AppStateChecks {
    @MainActor static func tryVersion(_ library: TransitLibrary, _ id: String) -> String { (try? library.load(id).metadata.version) ?? "" }
    @MainActor static func main() throws {
        let suite = "metro.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let places = PlacesStore(defaults: defaults)
        places.set("A", as: .home)
        places.set("B", as: .home)
        places.set("C", as: .work)
        assert(places.places.count == 2 && places.places.first?.stationID == "B", "A new Home must replace the old Home")
        places.set("D", as: .custom, name: "  Gym  ")
        places.set("D", as: .custom, name: "Gym")
        assert(places.places.count == 3, "Duplicate named destinations must not accumulate")
        assert(PlacesStore(defaults: defaults).places == places.places, "Places must survive restart")
        places.remove(Set(places.places.filter { $0.kind == .home }.map(\.id)))
        assert(places.places.count == 2)
        print("PASS: persistent Home, Work and named places")

        let leg = RouteLeg(id: 0, line: 1, colorHex: "#E0001F", stations: ["A", "B", "C"], towardTerminal: "C")
        let route = Route(origin: "A", destination: "C", legs: [leg], mode: .fewestStops)
        let plan = JourneyPlan(rides: [route])
        let trips = TripStore(defaults: defaults)
        trips.requestStart(plan)
        trips.advance()
        let reopened = TripStore(defaults: defaults)
        assert(reopened.active?.stop.stationID == "B", "Progress must survive restart")
        trips.finish()
        assert(trips.history.isEmpty, "An incomplete journey must never count as completed")
        trips.advance(); trips.finish(); trips.finish()
        assert(trips.history.count == 1 && trips.active == nil, "Completing twice must not duplicate history")
        assert(TripStore(defaults: defaults).history.count == 1)
        trips.requestStart(plan)
        let alternative = JourneyPlan(rides: [Route(origin: "C", destination: "A", legs: [RouteLeg(id: 0, line: 1, colorHex: "#E0001F", stations: ["C", "B", "A"], towardTerminal: "A")], mode: .fewestStops)])
        trips.requestStart(alternative)
        assert(trips.showReplacement && trips.active?.plan == plan, "Replacing a current trip must require the in-app choice")
        trips.replaceTrip()
        assert(trips.active?.plan == alternative)
        trips.advance(); trips.advance()
        trips.requestStart(plan)
        assert(!trips.showReplacement && trips.active?.plan == plan && trips.history.count == 2, "An arrived trip is saved, not replaced")
        trips.discard()
        assert(trips.history.count == 2 && trips.active == nil, "Discarded trips must not enter history")
        let later = Date.now.addingTimeInterval(24 * 3600)
        trips.requestStart(plan); trips.closeStale()
        assert(trips.active != nil, "A trip under way must stay open")
        trips.closeStale(now: later)
        assert(trips.active == nil && trips.history.count == 2, "A forgotten trip must close without entering history")
        trips.requestStart(plan); trips.advance(); trips.advance(); trips.closeStale(now: later)
        assert(trips.active == nil && trips.history.count == 3, "A forgotten trip that arrived must be saved")
        trips.clearHistory()
        assert(TripStore(defaults: defaults).history.isEmpty)
        print("PASS: trip recovery, completion, replacement and history")

        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: FavoriteStation.self, SavedRoute.self, RecentStation.self, configurations: configuration)
        let context = container.mainContext
        assert(UserDataStore.saveRoute(origin: "A", destination: "C", via: "B", stopoverMinutes: 15, context: context))
        assert(UserDataStore.saveRoute(origin: "A", destination: "C", via: "B", stopoverMinutes: 30, context: context))
        let saved = try context.fetch(FetchDescriptor<SavedRoute>())
        assert(saved.count == 1 && saved[0].stopoverMinutes == 30 && saved[0].viaID == "B", "Saving a plan twice must update its stopover")
        assert(UserDataStore.saveRoute(origin: "A", destination: "C", context: context))
        let savedCount = try context.fetchCount(FetchDescriptor<SavedRoute>())
        assert(savedCount == 2, "Direct and stopover plans must remain distinct")
        UserDataStore.recordRecent("A", context: context)
        UserDataStore.recordRecent("A", context: context)
        let recentCount = try context.fetchCount(FetchDescriptor<RecentStation>())
        assert(recentCount == 1)
        print("PASS: SwiftData saved stopovers, upsert and recents")

        let migrationDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("metro-migration-check-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: migrationDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: migrationDirectory) }
        let storeURL = migrationDirectory.appendingPathComponent("metro.store")
        func seedLegacyStore() throws {
            let config = ModelConfiguration(url: storeURL)
            let old = try ModelContainer(for: LegacyModels.FavoriteStation.self, LegacyModels.SavedRoute.self, LegacyModels.RecentStation.self, configurations: config)
            old.mainContext.insert(LegacyModels.FavoriteStation(stationID: "A"))
            old.mainContext.insert(LegacyModels.SavedRoute(originID: "A", destinationID: "C"))
            old.mainContext.insert(LegacyModels.RecentStation(stationID: "B"))
            try old.mainContext.save()
        }
        try seedLegacyStore()
        let upgraded = try ModelContainer(for: FavoriteStation.self, SavedRoute.self, RecentStation.self, configurations: ModelConfiguration(url: storeURL))
        let migratedRoutes = try upgraded.mainContext.fetch(FetchDescriptor<SavedRoute>())
        let migratedFavorites = try upgraded.mainContext.fetchCount(FetchDescriptor<FavoriteStation>())
        let migratedRecents = try upgraded.mainContext.fetchCount(FetchDescriptor<RecentStation>())
        assert(migratedRoutes.count == 1 && migratedRoutes[0].viaID == nil && migratedRoutes[0].stopoverMinutes == 0, "Existing saved journeys must migrate without losing their endpoints")
        assert(migratedFavorites == 1 && migratedRecents == 1, "Favorites and recents must survive the schema upgrade")
        print("PASS: existing-user SwiftData migration preserves saved routes, favorites and recents")


        let networkDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("metro-network-check-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: networkDirectory) }
        let library = TransitLibrary(directory: networkDirectory)
        let stations = [
            Station(id: "A", nameEN: "A", nameFA: "الف", lines: [1], coordinate: Coordinate(latitude: 35, longitude: 51), addressFA: nil, isInService: true, neighbors: ["B"], facilities: Facilities()),
            Station(id: "B", nameEN: "B", nameFA: "ب", lines: [1], coordinate: Coordinate(latitude: 35.1, longitude: 51), addressFA: nil, isInService: true, neighbors: ["A"], facilities: Facilities())
        ]
        func networkPack(_ version: String) -> TransitPack {
            TransitPack(metadata: .init(id: "test-city", cityEN: "Test city", cityFA: "تست", mode: .metro, version: version, sourceURL: "https://example.org/data", license: "ODbL-1.0"),
                        stations: stations, lines: [Line(id: 1, colorHex: "#123456", orderedStations: ["A", "B"], branches: [], terminals: ["A", "B"])])
        }
        assert(TransitLibrary.bundled(near: Coordinate(latitude: 35.05, longitude: 51), in: [networkPack("1")]).count == 1)
        assert(TransitLibrary.bundled(near: Coordinate(latitude: 36, longitude: 59), in: [networkPack("1")]).isEmpty)
        let elsewhere = [(networkPack("1"), try networkPack("1").network())]
        let stationName = networkPack("1").stations[0].nameEN
        assert(TransitLibrary.matches(stationName, outside: "tehran-metro", in: elsewhere).first?.station.nameEN == stationName)
        assert(TransitLibrary.matches("zzzzzz", outside: "tehran-metro", in: elsewhere).isEmpty)
        try library.install(networkPack("1"))
        assert(library.installed.count == 1)
        assert(try! library.ready(networkPack("2")).metadata.version == "1", "A saved network must not be replaced by a bundled one")
        try library.install(networkPack("2"))
        assert(tryVersion(library, "test-city") == "2")
        assert(library.hasBackup("test-city"))
        let restored = try library.rollback("test-city")
        assert(restored.metadata.version == "1")
        assert(TransitLibrary(directory: networkDirectory).installed.first?.version == "1", "Network selection must be recoverable after restart")
        try library.remove("test-city")
        assert(library.installed.isEmpty)
        print("PASS: offline network installation, update, rollback and removal")

    }
}

enum LegacyModels {
    @Model final class FavoriteStation {
        @Attribute(.unique) var stationID: String
        var addedAt: Date
        init(stationID: String) { self.stationID = stationID; addedAt = .now }
    }
    @Model final class SavedRoute {
        @Attribute(.unique) var id: String
        var originID: String
        var destinationID: String
        var savedAt: Date
        init(originID: String, destinationID: String) { self.id = originID + "->" + destinationID; self.originID = originID; self.destinationID = destinationID; savedAt = .now }
    }
    @Model final class RecentStation {
        @Attribute(.unique) var stationID: String
        var visitedAt: Date
        init(stationID: String) { self.stationID = stationID; visitedAt = .now }
    }
}
