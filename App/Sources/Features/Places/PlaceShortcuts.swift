import SwiftUI
import MetroDomain

struct PlaceShortcuts: View {
    @Environment(PlacesStore.self) private var places
    @Environment(AppSettings.self) private var settings
    @Environment(AppModel.self) private var model
    let onSelect: (StationID) -> Void
    var body: some View {
        let saved = places.places.filter { model.station($0.stationID)?.isInService == true }
        if saved.isEmpty {
            NavigationLink { MyPlacesView() } label: {
                Label(ProCopy.text("Add Home & Work for one-tap trips", "خانه و محل کار را برای سفر با یک لمس اضافه کنید", settings.language), systemImage: "house.badge.plus")
                    .font(.app(.subheadline, weight: .medium)).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
            }.buttonStyle(.plain).foregroundStyle(.tint).accessibilityIdentifier("places.addShortcut")
        } else {
            shortcuts(saved)
        }
    }
    private func shortcuts(_ saved: [CommutePlace]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(saved) { place in
                    Button { onSelect(place.stationID) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: places.symbol(place)).font(.title3).foregroundStyle(.tint)
                            Text(places.title(place, language: settings.language)).font(.app(.subheadline, weight: .semibold)).lineLimit(1)
                            Text(model.station(place.stationID).map { settings.stationName($0) } ?? "")
                                .font(.app(.caption)).foregroundStyle(.secondary).lineLimit(1)
                        }.frame(width: 120, alignment: .leading).padding(14)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
                    }.buttonStyle(.plain)
                }
                NavigationLink { MyPlacesView() } label: {
                    VStack(spacing: 10) {
                        Image(systemName: "plus.circle").font(.title2)
                        Text(ProCopy.text("My places", "مکان‌های من", settings.language)).font(.app(.caption))
                    }.frame(width: 100, height: 100).foregroundStyle(.secondary)
                }.buttonStyle(.plain)
            }
        }
    }
}
