import SwiftUI
import MapKit
import MetroDomain

/// Offline-first "find a station near me" screen.
///
/// Two modes, both of which compute results from the **bundled** station
/// coordinates — no network required:
///   • **My location** — live GPS tracking; the nearest station updates as you move.
///   • **Explore map** — pan the map and a crosshair finds the nearest station to
///     any point, even with no GPS signal (e.g. underground).
///
/// Only the map *tiles* need a connection; an indicator makes that explicit.
struct NearbyView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(LocationManager.self) private var location
    @Environment(TransitLibrary.self) private var library
    @Environment(\.openURL) private var openURL
    @State private var reachability = ReachabilityMonitor()

    @State private var mode: Mode = .myLocation
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var mapCenter: Coordinate?
    @State private var selected: StationID?
    @State private var activeSheet: ActiveSheet?

    enum Mode: String, CaseIterable { case myLocation, exploreMap }

    private enum ActiveSheet: Identifiable {
        case detail(StationID)
        case plan(StationID)
        var id: String {
            switch self {
            case .detail(let s): return "detail-\(s)"
            case .plan(let s): return "plan-\(s)"
            }
        }
    }

    private var lang: AppLanguage { settings.language }

    /// The coordinate we measure "nearest" from, depending on mode.
    private var reference: Coordinate? {
        mode == .myLocation ? location.lastCoordinate : mapCenter
    }

    private var nearest: [Station] {
        guard let reference else { return [] }
        return model.network.nearestStations(to: reference, limit: 6)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                mapSection
                Divider()
                controls
            }
            .navigationTitle(Loc.tabNearby.string(for: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { reachabilityBadge }
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink { StationExplorerView(startNearMe: true) } label: {
                        Label(ProCopy.text("Find amenities", "امکانات ایستگاه‌ها", lang), systemImage: "line.3.horizontal.decrease.circle")
                    }
                }
            }
            .sheet(item: $activeSheet, onDismiss: { selected = nil }) { sheet in
                switch sheet {
                case .detail(let id):
                    NavigationStack { StationDetailView(stationID: id) }
                        .presentationDetents([.medium, .large])
                case .plan(let id):
                    JourneyPlannerView(presetOrigin: id)
                }
            }
            .onChange(of: selected) { _, newValue in
                if let id = newValue { activeSheet = .detail(id) }
            }
            .onAppear { applyMode() }
            .modifier(TracksLocation(active: mode == .myLocation))
            .onChange(of: mode) { _, _ in applyMode() }
            .onChange(of: nearest.first?.id) { _, _ in if mode == .myLocation { withMotion { showMeAndNearest() } } }
        }
    }

    /// The rider is in another city, so "nearest" would mean stations hundreds of kilometres away.
    private var isOutOfReach: Bool {
        guard mode == .myLocation, let here = location.lastCoordinate, let first = nearest.first else { return false }
        return first.coordinate.distance(to: here) >= MetroNetwork.reach
    }

    /// Frames the rider with the three closest stations. Following the dot alone often leaves every station off the map.
    private func showMeAndNearest() {
        guard let here = location.lastCoordinate, !nearest.isEmpty, !isOutOfReach else {
            cameraPosition = isOutOfReach ? .region(networkRegion) : .userLocation(fallback: .region(networkRegion))
            return
        }
        // Centered on the rider, wide enough for the farthest of the three plus room for its pin.
        let close = nearest.prefix(3).map(\.coordinate)
        let latitude = close.map { abs($0.latitude - here.latitude) }.max() ?? 0
        let longitude = close.map { abs($0.longitude - here.longitude) }.max() ?? 0
        cameraPosition = .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: here.latitude, longitude: here.longitude),
            span: MKCoordinateSpan(latitudeDelta: max(latitude * 2.8, 0.008), longitudeDelta: max(longitude * 2.8, 0.008))
        ))
    }

    /// Configure tracking + camera for the active mode.
    private func applyMode() {
        switch mode {
        case .myLocation:
            showMeAndNearest()
        case .exploreMap:
            // Freeze to a pannable region so the crosshair can explore freely.
            // With no station in view (4 km), start in the middle of the network: half its stations lie on each side.
            var center = mapCenter ?? Coordinate(latitude: networkRegion.center.latitude, longitude: networkRegion.center.longitude)
            let stations = model.network.serviceStations.map(\.coordinate)
            if !stations.isEmpty, !stations.contains(where: { $0.distance(to: center) < 4_000 }) {
                center = Coordinate(latitude: stations.map(\.latitude).sorted()[stations.count / 2],
                                    longitude: stations.map(\.longitude).sorted()[stations.count / 2])
            }
            cameraPosition = .region(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: center.latitude, longitude: center.longitude),
                span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
            ))
        }
    }

    // MARK: - Map

    private var mapSection: some View {
        ZStack {
            Map(position: $cameraPosition, selection: $selected) {
                UserAnnotation()
                // MapKit's own titles need loaded tiles too, so the closest stations carry their names themselves.
                let named = Set(nearest.prefix(mode == .exploreMap ? 1 : 3).map(\.id))
                ForEach(model.network.serviceStations) { station in
                    // Not `Marker`: those pins stay invisible until map tiles have loaded, so offline the map was empty.
                    Annotation(settings.stationName(station), coordinate: station.clLocation) {
                        Circle().fill(Color(.systemBackground))
                            .overlay(Circle().stroke(Color(lineHex: station.lines.first.flatMap { model.line($0)?.colorHex } ?? "#888888"), lineWidth: 4))
                            .frame(width: 16, height: 16)
                            .padding(8).contentShape(Circle())   // a finger-sized target
                            .overlay(alignment: .top) {
                                if named.contains(station.id) {
                                    Text(settings.stationName(station)).font(.app(.caption2, weight: .semibold)).fixedSize()
                                        .padding(.horizontal, 5).padding(.vertical, 1)
                                        .background(Color(.systemBackground).opacity(0.85), in: Capsule())
                                        .offset(y: 28)
                                }
                            }
                            .accessibilityLabel(settings.stationName(station))
                    }
                    .annotationTitles(named.contains(station.id) ? .hidden : .automatic)
                        .tag(station.id)
                }
            }
            .mapControls { MapUserLocationButton(); MapCompass() }
            .onMapCameraChange(frequency: .onEnd) { context in
                mapCenter = Coordinate(latitude: context.region.center.latitude,
                                       longitude: context.region.center.longitude)
            }
            .environment(\.layoutDirection, .leftToRight)   // geography never mirrors

            if mode == .exploreMap {
                Image(systemName: "scope")
                    .font(.app(size: 34, weight: .light))
                    .foregroundStyle(.primary)
                    .shadow(radius: 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(height: 300)
    }

    // MARK: - Controls + nearest list

    private var controls: some View {
        List {
            Section {
                Picker("", selection: $mode) {
                    Label(Loc.myLocation.string(for: lang), systemImage: "location.fill").tag(Mode.myLocation)
                    Label(Loc.exploreMap.string(for: lang), systemImage: "scope").tag(Mode.exploreMap)
                }
                .pickerStyle(.segmented)
            } footer: {
                if mode == .exploreMap {
                    Label(Loc.panToExplore.string(for: lang), systemImage: "hand.draw").font(.app(.footnote))
                } else if location.isTracking, location.lastCoordinate != nil {
                    Label {
                        Text(Loc.live.string(for: lang))
                    } icon: {
                        Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(.success)
                    }
                    .font(.app(.footnote))
                }
            }

            localNetworkSection

            if !reachability.isOnline {
                Section {
                    Label(Loc.offlineMapNote.string(for: lang), systemImage: "wifi.slash")
                        .font(.app(.footnote)).foregroundStyle(.secondary)
                }
            }

            statusSection

            Section(header: SectionHeaderLabel(Loc.nearestStations.string(for: lang))) {
                if nearest.isEmpty, location.isSearching {
                    HStack(spacing: DS.Spacing.s) {
                        ProgressView()
                        Text(Loc.locating.string(for: lang)).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                } else if nearest.isEmpty {
                    Text(Loc.locationUnavailable.string(for: lang)).foregroundStyle(.secondary)
                }
                if isOutOfReach {
                    Text(ProCopy.text("You're far from this network, so no station is within reach.", "از این شبکه دور هستید و ایستگاهی در نزدیکی شما نیست.", lang))
                        .foregroundStyle(.secondary)
                    Button { mode = .exploreMap } label: { Label(Loc.exploreMap.string(for: lang), systemImage: "scope") }
                } else {
                    ForEach(Array(nearest.enumerated()), id: \.element.id) { index, station in
                        NearbyRow(station: station, reference: reference, isNearest: index == 0,
                                  onDirections: { ExternalMaps.openDirections(to: station, name: settings.stationName(station)) },
                                  onPlan: { activeSheet = .plan(station.id) })
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    @ViewBuilder
    private var statusSection: some View {
        if mode == .myLocation {
            if location.isDenied {
                Section {
                    Label(Loc.locationDenied.string(for: lang), systemImage: "location.slash")
                        .font(.app(.subheadline)).foregroundStyle(.warning)
                    Button(ProCopy.text("Allow location in Settings", "فعال‌کردن موقعیت مکانی در تنظیمات", lang)) {
                        openURL(URL(string: UIApplication.openSettingsURLString)!)
                    }
                }
            } else if location.lastCoordinate == nil, !location.isSearching {
                Section {
                    Button {
                        location.startTracking()
                    } label: {
                        Label(Loc.useMyLocation.string(for: lang), systemImage: "location.fill")
                    }
                }
            }
        }
    }

    /// Offers the networks where the rider is, such as Mashhad's while the app is set to Tehran.
    @ViewBuilder
    private var localNetworkSection: some View {
        if isOutOfReach, let here = location.lastCoordinate {
            let local = TransitLibrary.bundled(near: here)
            let inTehran = model.activeNetwork != nil && TransitLibrary.isNearTehran(here)
            if !local.isEmpty || inTehran {
                Section(header: SectionHeaderLabel(ProCopy.text("Networks near you", "شبکه‌های نزدیک شما", lang))) {
                    if inTehran {
                        Button { try? model.useBundled() } label: { Label(ProCopy.text("Switch to Tehran · Metro", "رفتن به تهران · مترو", lang), systemImage: "tram.fill") }
                    }
                    ForEach(local, id: \.metadata.id) { pack in
                        Button { if let ready = try? library.ready(pack) { try? model.use(ready) } } label: {
                            Label(ProCopy.text("Switch to ", "رفتن به ", lang) + pack.metadata.displayName(lang), systemImage: pack.metadata.mode == .brt ? "bus.fill" : "tram.fill")
                        }
                    }
                }
            }
        }
    }

    private var reachabilityBadge: some View {
        Label(
            (reachability.isOnline ? Loc.online : Loc.offline).string(for: lang),
            systemImage: reachability.isOnline ? "wifi" : "wifi.slash"
        )
        .font(.app(.caption2))
        .foregroundStyle(reachability.isOnline ? Color.secondary : Color.warning)
        .labelStyle(.titleAndIcon)
    }

    private var networkRegion: MKCoordinateRegion {
        let stations = model.network.serviceStations
        let latitudes = stations.map { $0.coordinate.latitude }
        let longitudes = stations.map { $0.coordinate.longitude }
        let minLat = latitudes.min() ?? 35.6, maxLat = latitudes.max() ?? 35.8
        let minLon = longitudes.min() ?? 51.3, maxLon = longitudes.max() ?? 51.5
        return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2),
                                  span: MKCoordinateSpan(latitudeDelta: max(0.05, (maxLat - minLat) * 1.2), longitudeDelta: max(0.05, (maxLon - minLon) * 1.2)))
    }
}

private struct NearbyRow: View {
    @Environment(AppSettings.self) private var settings
    let station: Station
    let reference: Coordinate?
    let isNearest: Bool
    let onDirections: () -> Void
    let onPlan: () -> Void

    private var lang: AppLanguage { settings.language }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            NavigationLink { StationDetailView(stationID: station.id) } label: {
                HStack(spacing: DS.Spacing.s) {
                    StationRow(station: station)
                    if isNearest {
                        Image(systemName: "location.north.circle.fill")
                            .foregroundStyle(.tint)
                            .accessibilityLabel(Loc.nearestStation.string(for: lang))
                    }
                }
            }
            if let reference {
                let meters = station.coordinate.distance(to: reference)
                HStack(spacing: DS.Spacing.m) {
                    Label(Numerals.distance(meters: meters, language: lang), systemImage: "ruler")
                    // Beyond about an hour on foot a walking time is noise, not advice.
                    if meters <= 5_000 {
                        Label(Loc.walkMinutes(Numerals.walkingMinutes(meters: meters), language: lang),
                              systemImage: "figure.walk")
                    }
                }
                .font(.app(.caption)).foregroundStyle(.secondary)
            }
            if isNearest {
                HStack(spacing: DS.Spacing.l) {
                    Button(action: onDirections) {
                        Label(Loc.directions.string(for: lang), systemImage: "location.fill")
                    }
                    Button(action: onPlan) {
                        Label(Loc.planFromHere.string(for: lang), systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    }
                }
                .font(.app(.subheadline))
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, DS.Spacing.xs)
    }
}

private extension Station {
    var clLocation: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
}
