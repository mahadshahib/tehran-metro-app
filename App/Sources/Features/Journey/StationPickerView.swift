import SwiftUI
import SwiftData
import MetroDomain

/// A searchable station picker presented as a sheet. Offers search plus quick
/// access to favorites and recents.
struct StationPickerView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(LocationManager.self) private var location
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \FavoriteStation.addedAt, order: .reverse) private var favorites: [FavoriteStation]
    @Query(sort: \RecentStation.visitedAt, order: .reverse) private var recents: [RecentStation]

    let title: String
    let onSelect: (StationID) -> Void

    @State private var searchText = ""

    var body: some View {
        NavigationStack {
            List {
                if searchText.isEmpty {
                    nearestSection
                    quickSection(Loc.favorites, ids: favorites.map(\.stationID))
                    quickSection(Loc.recents, ids: recents.map(\.stationID))
                    Section(header: SectionHeaderLabel(Loc.stations.string(for: settings.language))) {
                        ForEach(settings.alphabetical(model.network.serviceStations)) { row($0) }
                    }
                } else {
                    let matches = model.network.search(searchText)
                    let results = matches.filter(\.isInService), closed = matches.filter { !$0.isInService }
                    let byAddress = model.network.searchAddresses(searchText).filter(\.isInService)
                    if matches.isEmpty && byAddress.isEmpty {
                        Text(Loc.noResults.string(for: settings.language)).foregroundStyle(.secondary)
                    }
                    ForEach(results) { row($0) }
                    // Shown but not selectable: leaving them out would look as if the app didn't know them.
                    ForEach(closed) { StationRow(station: $0, query: searchText) }
                    if results.isEmpty, let coordinate = closed.first?.coordinate, let open = model.network.nearestStation(to: coordinate) {
                        Section(header: SectionHeaderLabel(ProCopy.text("Nearest open station", "نزدیک‌ترین ایستگاه باز", settings.language))) { row(open) }
                    }
                    if !byAddress.isEmpty {
                        Section(header: SectionHeaderLabel(ProCopy.text("By address", "بر اساس نشانی", settings.language))) {
                            ForEach(byAddress) { row($0, showsAddress: true) }
                        }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: Loc.searchStations.string(for: settings.language))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(Loc.cancel.string(for: settings.language)) { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var nearestSection: some View {
        if location.isFresh, let coordinate = location.lastCoordinate {
            Section(header: SectionHeaderLabel(Loc.nearestToMe.string(for: settings.language))) {
                if let nearest = model.network.nearestStation(to: coordinate) {
                    row(nearest)
                } else {
                    Text(ProCopy.text("No station of this city is near you. Choose one below, or change city in Lines.", "هیچ ایستگاهی از این شهر نزدیک شما نیست. یکی را از فهرست انتخاب کنید یا شهر را در بخش خطوط تغییر دهید.", settings.language))
                        .font(.app(.footnote)).foregroundStyle(.secondary)
                }
            }
        } else if !location.isDenied {
            Section {
                Button {
                    location.startTracking()
                } label: {
                    Label(Loc.useMyLocation.string(for: settings.language), systemImage: "location.fill")
                }
            }
        }
    }

    @ViewBuilder
    private func quickSection(_ titleText: LocalizedText, ids: [StationID]) -> some View {
        let stations = ids.compactMap { model.station($0) }.filter(\.isInService)
        if !stations.isEmpty {
            Section(header: SectionHeaderLabel(titleText.string(for: settings.language))) {
                ForEach(stations) { row($0) }
            }
        }
    }

    private func row(_ station: Station, showsAddress: Bool = false) -> some View {
        Button {
            UserDataStore.recordRecent(station.id, context: context)
            onSelect(station.id)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                StationRow(station: station, query: searchText)
                if showsAddress, let address = station.addressFA {
                    Text(address).font(.app(.caption)).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
