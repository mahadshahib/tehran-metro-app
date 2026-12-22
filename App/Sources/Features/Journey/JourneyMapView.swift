import SwiftUI
import MapKit
import MetroDomain

/// The schematic remains fully offline; geographic tiles use the system's map cache/network.
struct JourneyMapView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    let plan: JourneyPlan
    @State private var geographic = false
    @State private var camera: MapCameraPosition = .automatic
    @State private var selected: StationID?
    private var lang: AppLanguage { settings.language }
    private func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, lang) }
    private var stations: [Station] {
        let ids = Set(plan.rides.flatMap { $0.legs.flatMap(\.stations) })
        return ids.sorted().compactMap { model.station($0) }
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(name(plan.origin) + lang.arrow + name(plan.destination)).font(.app(.headline)).lineLimit(2)
                    if let via = plan.via { Text(t("Stopover: ", "توقف در ") + name(via)).font(.app(.subheadline)).foregroundStyle(.secondary) }
                    Picker(t("Map style", "نوع نقشه"), selection: $geographic) {
                        Text(t("Offline schematic", "نقشه آفلاین")).tag(false)
                        Text(t("Geographic", "جغرافیایی")).tag(true)
                    }.pickerStyle(.segmented)
                }.padding(16).background(.regularMaterial)
                if geographic {
                    geographicMap
                    Text(t("Map tiles may require internet. The route uses the bundled network and follows station coordinates, not the exact rail alignment.", "کاشی‌های نقشه ممکن است به اینترنت نیاز داشته باشند. مسیر از شبکه داخلی و مختصات ایستگاه‌ها استفاده می‌کند و شکل دقیق ریل را نشان نمی‌دهد."))
                        .font(.app(.caption)).foregroundStyle(.secondary).padding(12)
                    if model.activeNetwork?.license.contains("OpenStreetMap") == true {
                        Link("© OpenStreetMap contributors · ODbL", destination: URL(string: "https://www.openstreetmap.org/copyright")!).font(.app(.caption2)).padding(6)
                    }
                } else {
                    SchematicMapView(plan: plan, embedded: true)
                }
            }.navigationTitle(t("Journey map", "نقشه سفر")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(t("Done", "تمام")) { dismiss() } } }
                .sheet(item: Binding(get: { selected.map(SelectedStation.init) }, set: { selected = $0?.id })) { item in
                    NavigationStack { StationDetailView(stationID: item.id).navigationDestination(for: NavTarget.self) { $0.destination } }
                }
        }
    }
    private var geographicMap: some View {
        Map(position: $camera, selection: $selected) {
            ForEach(Array(plan.rides.enumerated()), id: \.offset) { rideIndex, ride in
                ForEach(ride.legs) { leg in
                    MapPolyline(coordinates: leg.stations.compactMap { model.station($0) }.map { CLLocationCoordinate2D(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude) })
                        .stroke(Color(hex: leg.colorHex), lineWidth: 6)
                }
            }
            ForEach(stations) { station in
                // Not `Marker`: those pins stay invisible until map tiles have loaded, so offline the route had no stations.
                Annotation(label(station.id), coordinate: CLLocationCoordinate2D(latitude: station.coordinate.latitude, longitude: station.coordinate.longitude)) {
                    pin(station.id)
                }.annotationTitles(.hidden).tag(station.id)
            }
        }.mapControls { MapCompass(); MapScaleView() }
            .safeAreaPadding(.horizontal, 56).safeAreaPadding(.vertical, 24)   // room for the names of stations at the edge
            .environment(\.layoutDirection, .leftToRight)
    }
    /// Where the rider boards, changes or gets off: larger, and named without help from the map tiles.
    private var keyStops: Set<StationID> { Set(plan.rides.flatMap(\.legs).flatMap { [$0.from, $0.to] }) }
    private func pin(_ id: StationID) -> some View {
        let key = keyStops.contains(id)
        let color: Color = id == plan.destination ? .red : id == plan.origin ? .green : key ? .orange : .secondary
        return Circle().fill(Color(.systemBackground))
            .overlay(Circle().stroke(color, lineWidth: key ? 5 : 3))
            .frame(width: key ? 20 : 12, height: key ? 20 : 12)
            .padding(8).contentShape(Circle())
            .overlay(alignment: .top) {
                if key {
                    Text(label(id)).font(.app(.caption, weight: .semibold)).fixedSize()
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color(.systemBackground).opacity(0.9), in: Capsule())
                        .environment(\.layoutDirection, lang.layoutDirection)
                        .offset(y: 34)
                }
            }
            .accessibilityLabel(label(id))
    }
    private func name(_ id: String) -> String { model.station(id).map { settings.stationName($0) } ?? id }
    private func label(_ id: String) -> String {
        (id == plan.origin ? t("Start · ", "شروع · ") : id == plan.destination ? t("Arrive · ", "مقصد · ") : "") + name(id)
    }
    private struct SelectedStation: Identifiable { let id: String }
}
