import SwiftUI
import CoreLocation
import Observation
import MetroDomain

/// CoreLocation wrapper supporting **live tracking** (continuous updates so the
/// user's position follows them as they move). GPS is poor underground, so it
/// degrades gracefully: it keeps the last-known coordinate, exposes the
/// authorization state, and never blocks the offline station-finding features.
@Observable
final class LocationManager: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()

    var authorizationStatus: CLAuthorizationStatus
    var lastCoordinate: Coordinate?
    var isTracking = false
    /// Horizontal accuracy of the most recent fix, in meters (for UI hints).
    var accuracy: Double?
    /// When the most recent fix was taken.
    private(set) var fixedAt: Date?
    /// A fix from earlier in the day can name the wrong nearest station.
    var isFresh: Bool { fixedAt.map { Date.now.timeIntervalSince($0) < 300 } ?? false }

    /// The live search last ended in an error, as it can underground. The next fix or a new try clears it.
    private var searchFailed = false
    /// Live tracking has no position yet but may still get one.
    var isSearching: Bool { isTracking && lastCoordinate == nil && !searchFailed }

    /// When a one-time request last ended without a usable fix.
    private(set) var failedAt: Date?

    /// Screens showing the live position now. With none, a request is for one fix and then ends:
    /// searching for GPS underground for a whole trip drains the battery.
    @ObservationIgnored private var watchers: Set<UUID> = []
    func watch(_ id: UUID) { watchers.insert(id); startTracking() }
    func unwatch(_ id: UUID) {
        guard watchers.remove(id) != nil else { return }
        if watchers.isEmpty { stopTracking() }
    }

    /// Set when the user has asked to start, so we begin updates as soon as
    /// authorization is granted.
    private var wantsTracking = false

    override init() {
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        manager.distanceFilter = 10   // update every ~10 m of movement
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    var isDenied: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    /// Begin live tracking, requesting permission first if needed.
    func startTracking() {
        wantsTracking = true
        switch authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            beginUpdates()
        default:
            break
        }
    }

    func stopTracking() {
        wantsTracking = false
        isTracking = false
        manager.stopUpdatingLocation()
    }

    private func beginUpdates() {
        guard !watchers.isEmpty else { wantsTracking = false; manager.requestLocation(); return }
        isTracking = true
        // Starting again while already running does nothing, so a new try after an error needs a stop first.
        if searchFailed { manager.stopUpdatingLocation(); searchFailed = false }
        manager.startUpdatingLocation()
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if isAuthorized && wantsTracking { beginUpdates() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        lastCoordinate = Coordinate(latitude: location.coordinate.latitude,
                                    longitude: location.coordinate.longitude)
        searchFailed = false
        accuracy = location.horizontalAccuracy >= 0 ? location.horizontalAccuracy : nil
        fixedAt = location.timestamp
        if watchers.isEmpty, !isFresh { failedAt = .now }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Keep last-known coordinate; underground failures are expected.
        if watchers.isEmpty { failedAt = .now } else { searchFailed = true }
    }
}

/// Keeps the position live while this view is on screen and `active`.
struct TracksLocation: ViewModifier {
    @Environment(LocationManager.self) private var location
    @State private var id = UUID()
    let active: Bool

    func body(content: Content) -> some View {
        content
            .onAppear { if active { location.watch(id) } }
            .onDisappear { location.unwatch(id) }
            .onChange(of: active) { _, on in if on { location.watch(id) } else { location.unwatch(id) } }
    }
}
