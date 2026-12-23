import SwiftUI
import SwiftData
import MetroDomain

struct StationDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var context
    let stationID: StationID

    @Environment(PlacesStore.self) private var places
    @State private var isFavorite = false
    @ScaledMetric private var facilityWidth = 110.0
    @State private var placeMessage: String?

    private var station: Station? { model.station(stationID) }

    var body: some View {
        Group {
            if let station {
                List {
                    headerSection(station)
                    linesSection(station)
                    if let address = station.addressFA {
                        Section(header: SectionHeaderLabel(Loc.address.string(for: settings.language))) {
                            Text(address).font(.app(.body))
                        }
                    }
                    if station.isInService { facilitiesSection(station) }
                    actionSection(station)
                }
                .navigationTitle(settings.stationName(station))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            UserDataStore.toggleFavorite(stationID, context: context)
                            isFavorite.toggle()
                        } label: {
                            Image(systemName: isFavorite ? "star.fill" : "star")
                        }
                        .accessibilityLabel((isFavorite ? Loc.removeFavorite : Loc.addFavorite).string(for: settings.language))
                    }
                }
                .onAppear {
                    isFavorite = UserDataStore.isFavorite(stationID, context: context)
                    UserDataStore.recordRecent(stationID, context: context)
                }
            } else {
                EmptyStateView(systemImage: "questionmark", message: Loc.noResults.string(for: settings.language))
            }
        }
    }

    private func headerSection(_ station: Station) -> some View {
        Section {
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                // The name the rider reads elsewhere leads; the other script follows, for reading signs.
                let english = settings.displayLanguage(for: settings.language) == .english
                Text(english ? station.nameEN : station.nameFA).font(.app(.title2, weight: .bold))
                    .environment(\.layoutDirection, english ? .leftToRight : .rightToLeft)
                Text(english ? station.nameFA : station.nameEN).font(.app(.title3)).foregroundStyle(.secondary)
                    .environment(\.layoutDirection, english ? .rightToLeft : .leftToRight)
                NextStopLabel(station: station)
                if !station.isInService {
                    Label(Loc.notInService.string(for: settings.language), systemImage: "exclamationmark.triangle.fill")
                        .font(.app(.subheadline)).foregroundStyle(.warning)
                }
            }
            .padding(.vertical, DS.Spacing.xs)
        }
    }

    /// Which way the bus goes from this side of the street, such as "toward Khajeh Rabi · Next stop: Shohada".
    private func departureText(_ departure: (next: StationID, end: StationID?)) -> String {
        let next = ProCopy.text("Next stop: ", "ایستگاه بعدی: ", settings.language) + (model.station(departure.next).map(settings.stationName) ?? "")
        guard let end = departure.end.flatMap(model.station), end.id != departure.next else { return next }
        return "\(Loc.toward.string(for: settings.language)) \(settings.stationName(end)) · \(next)"
    }

    private func linesSection(_ station: Station) -> some View {
        Section(header: SectionHeaderLabel(Loc.linesServed.string(for: settings.language))) {
            ForEach(station.lines, id: \.self) { lineID in
                // A destination link: a value link stays highlighted while that line is already in the path.
                NavigationLink { LineDetailView(lineID: lineID) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            LineBadge(lineID: lineID)
                            let departures = model.line(lineID).map { model.network.departures(from: station.id, on: $0) } ?? []
                            ForEach(departures, id: \.next) { Text(departureText($0)).font(.app(.caption)).foregroundStyle(.secondary) }
                            let line = model.line(lineID)
                            let beside = line.map { model.network.nextOpenStations(from: station.id, on: $0) }?.compactMap(model.station) ?? []
                            let isTerminal = line.map { model.network.openTerminals(of: $0).contains(station.id) } ?? false
                            // A shared name already shows its next stop in the header.
                            if departures.isEmpty, !beside.isEmpty, model.network.nextStopsIfNameShared(station).isEmpty {
                                Text((isTerminal ? Loc.terminal.string(for: settings.language) + " · " : "")
                                    + ProCopy.text("Next to ", "کنار ", settings.language)
                                    + beside.map(settings.stationName).joined(separator: ProCopy.text(" and ", " و ", settings.language)))
                                    .font(.app(.caption)).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if station.isInterchange {
                            Image(systemName: "arrow.triangle.swap").foregroundStyle(.secondary).accessibilityLabel(Loc.interchange.string(for: settings.language))
                        }
                    }
                }
            }
        }
    }

    private func facilitiesSection(_ station: Station) -> some View {
        let items = FacilityCatalog.available(in: station.facilities, language: settings.language)
        return Group {
            if !items.isEmpty {
                Section(header: SectionHeaderLabel(Loc.facilities.string(for: settings.language))) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: facilityWidth), spacing: DS.Spacing.s)], alignment: .leading) {
                        ForEach(items, id: \.label) { item in
                            Label(item.label, systemImage: item.symbol)
                                .font(.app(.subheadline))
                                .padding(.vertical, DS.Spacing.xs)
                        }
                    }
                }
            }
        }
    }

    private func actionSection(_ station: Station) -> some View {
        Section {
            if station.isInService {
            NavigationLink {
                JourneyPlannerView(presetOrigin: stationID)
            } label: {
                Label(Loc.findRoute.string(for: settings.language), systemImage: "figure.walk")
            }
            NavigationLink { JourneyPlannerView(presetDestination: stationID) } label: {
                Label(ProCopy.text("Plan a journey here", "مسیریابی به این ایستگاه", settings.language), systemImage: "flag.fill")
            }
            Button {
                places.set(stationID, as: .home)
                placeMessage = ProCopy.text("Home station updated", "ایستگاه خانه ذخیره شد", settings.language)
                Haptics.success()
            } label: { Label(ProCopy.text("Set as Home station", "انتخاب به‌عنوان ایستگاه خانه", settings.language), systemImage: "house") }
            Button {
                places.set(stationID, as: .work)
                placeMessage = ProCopy.text("Work station updated", "ایستگاه محل کار ذخیره شد", settings.language)
                Haptics.success()
            } label: { Label(ProCopy.text("Set as Work station", "انتخاب به‌عنوان ایستگاه محل کار", settings.language), systemImage: "briefcase") }
            if let placeMessage { Label(placeMessage, systemImage: "checkmark.circle.fill").font(.app(.caption)).foregroundStyle(.success) }
            }
            NavigationLink { SchematicMapView(embedded: true, focus: stationID) } label: {
                Label(ProCopy.text("Show on the network map", "نمایش روی نقشه شبکه", settings.language), systemImage: "map")
            }
            Button {
                ExternalMaps.openDirections(to: station, name: settings.stationName(station))
            } label: {
                Label(Loc.directions.string(for: settings.language), systemImage: "location.fill")
            }
        }
    }
}
