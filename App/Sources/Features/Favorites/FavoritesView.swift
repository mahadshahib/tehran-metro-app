import SwiftUI
import SwiftData
import MetroDomain

struct FavoritesView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var context

    @State private var renaming: SavedRoute?
    @State private var routeName = ""
    @State private var renameError = false

    @Query(sort: \FavoriteStation.addedAt, order: .reverse) private var allFavorites: [FavoriteStation]
    @Query(sort: \SavedRoute.savedAt, order: .reverse) private var allRoutes: [SavedRoute]
    // Items from other cities stay saved but belong to a network that is not open now.
    private var favorites: [FavoriteStation] { allFavorites.filter { model.station($0.stationID) != nil } }
    private var savedRoutes: [SavedRoute] { allRoutes.filter { model.station($0.originID) != nil && model.station($0.destinationID) != nil } }

    private var lang: AppLanguage { settings.language }

    var body: some View {
        List {
            Section(header: SectionHeaderLabel(Loc.favorites.string(for: lang))) {
                if favorites.isEmpty {
                    Text(Loc.noFavorites.string(for: lang)).foregroundStyle(.secondary)
                }
                ForEach(favorites) { fav in
                    if let station = model.station(fav.stationID) {
                        NavigationLink { StationDetailView(stationID: station.id) } label: {
                            StationRow(station: station)
                        }
                    }
                }
                .onDelete { indexSet in
                    for index in indexSet { UserDataStore.delete(favorites[index], context: context) }
                }
            }

            Section(header: SectionHeaderLabel(Loc.savedRoutes.string(for: lang))) {
                if savedRoutes.isEmpty {
                    Text(Loc.noSavedRoutes.string(for: lang)).foregroundStyle(.secondary)
                }
                ForEach(savedRoutes) { route in
                    if let origin = model.station(route.originID), let dest = model.station(route.destinationID) {
                        NavigationLink {
                            JourneyPlannerView(presetOrigin: route.originID, presetDestination: route.destinationID, presetVia: route.viaID, presetStopoverMinutes: route.stopoverMinutes)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(route.customName ?? "\(settings.stationName(origin))\(lang.arrow)\(settings.stationName(dest))")
                                    .font(.app(.body, weight: .medium))
                                if let via = route.viaID.flatMap({ model.station($0) }) {
                                    Text(ProCopy.text("Via ", "توقف در ", lang) + settings.stationName(via))
                                        .font(.app(.caption)).foregroundStyle(.secondary)
                                }
                                Text(Loc.tabJourney.string(for: lang))
                                    .font(.app(.caption)).foregroundStyle(.secondary)
                            }
                        }
                        .contextMenu {
                            Button(ProCopy.text("Rename journey", "تغییر نام سفر", lang), systemImage: "pencil") {
                                routeName = route.customName ?? ""; renaming = route
                            }
                        }
                    }
                }
                .onDelete { indexSet in
                    for index in indexSet { UserDataStore.delete(savedRoutes[index], context: context) }
                }
            }
        }
        .alert(ProCopy.text("Rename journey", "تغییر نام سفر", lang), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(ProCopy.text("Journey name", "نام سفر", lang), text: $routeName)
            Button(ProCopy.text("Save", "ذخیره", lang)) {
                let name = String(routeName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
                renaming?.customName = name.isEmpty ? nil : name
                do { try context.save() } catch { renameError = true }
                renaming = nil
            }
            Button(Loc.cancel.string(for: lang), role: .cancel) { renaming = nil }
        } message: { Text(ProCopy.text("Leave blank to use station names.", "برای استفاده از نام ایستگاه‌ها، خالی بگذارید.", lang)) }
        .alert(ProCopy.text("Could not save the name", "نام ذخیره نشد", lang), isPresented: $renameError) {
            Button(ProCopy.text("OK", "باشه", lang), role: .cancel) {}
        }
        .navigationTitle(Loc.favorites.string(for: lang))
    }
}
