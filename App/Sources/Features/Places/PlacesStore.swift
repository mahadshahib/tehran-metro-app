import Foundation
import Observation
import MetroDomain

@Observable final class PlacesStore {
    private(set) var places: [CommutePlace]
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        places = defaults.data(forKey: "places.v1").flatMap { try? JSONDecoder().decode([CommutePlace].self, from: $0) } ?? []
    }
    func set(_ stationID: StationID, as kind: CommutePlace.Kind, name: String = "") {
        if kind != .custom { places.removeAll { $0.kind == kind } }
        else { places.removeAll { $0.kind == .custom && $0.stationID == stationID && $0.name == name.trimmingCharacters(in: .whitespacesAndNewlines) } }
        places.append(CommutePlace(stationID: stationID, kind: kind, name: name))
        persist()
    }
    func remove(_ ids: Set<UUID>) { places.removeAll { ids.contains($0.id) }; persist() }
    func title(_ place: CommutePlace, language: AppLanguage) -> String {
        switch place.kind {
        case .home: return ProCopy.text("Home", "خانه", language)
        case .work: return ProCopy.text("Work", "محل کار", language)
        case .custom: return place.name
        }
    }
    func symbol(_ place: CommutePlace) -> String {
        switch place.kind { case .home: return "house.fill"; case .work: return "briefcase.fill"; case .custom: return "mappin.circle.fill" }
    }
    private func persist() { if let data = try? JSONEncoder().encode(places) { defaults.set(data, forKey: "places.v1") } }
}
