import SwiftUI
import MetroDomain
import MetroData

/// Overview of all lines plus a global station search entry point.
struct LinesView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(TransitLibrary.self) private var library
    @State private var searchText = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { StationExplorerView() } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "magnifyingglass.circle.fill").font(.largeTitle).foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(ProCopy.text("Find the station you need", "ایستگاه موردنیازتان را پیدا کنید", settings.language)).font(.app(.headline))
                                Text(model.network.filterableAmenities.isEmpty
                                    ? ProCopy.text("Filter by line and interchanges", "فیلتر بر اساس خط و ایستگاه‌های تقاطعی", settings.language)
                                    : ProCopy.text("Filter by line, elevator, restroom, ATM and more", "فیلتر بر اساس خط، آسانسور، سرویس بهداشتی و بیشتر", settings.language)).font(.app(.caption)).foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 8)
                    }
                }
                if searchText.isEmpty {
                    Section(header: SectionHeaderLabel(Loc.lines.string(for: settings.language))) {
                        ForEach(model.network.sortedLines) { line in
                            NavigationLink { LineDetailView(lineID: line.id) } label: {
                                LineRow(line: line)
                            }
                        }
                    }
                } else {
                    let results = model.network.search(searchText)
                    let byAddress = model.network.searchAddresses(searchText)
                    if !results.isEmpty || byAddress.isEmpty {
                        Section(header: SectionHeaderLabel(Loc.stations.string(for: settings.language))) {
                            if results.isEmpty {
                                Text(Loc.noResults.string(for: settings.language))
                                    .foregroundStyle(.secondary)
                            }
                            ForEach(results) { station in
                                NavigationLink { StationDetailView(stationID: station.id) } label: {
                                    StationRow(station: station)
                                }
                            }
                        }
                    }
                    if !byAddress.isEmpty {
                        Section(header: SectionHeaderLabel(ProCopy.text("By address", "بر اساس نشانی", settings.language))) {
                            ForEach(byAddress) { station in
                                NavigationLink { StationDetailView(stationID: station.id) } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        StationRow(station: station)
                                        Text(station.addressFA ?? "").font(.app(.caption)).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                    if results.isEmpty { otherCities }
                }
            }
            .navigationTitle(model.activeNetwork.map { (settings.language == .farsi ? $0.cityFA : $0.cityEN) + ($0.mode == .brt ? " · BRT" : "") } ?? Loc.appName.string(for: settings.language))
            .toolbar { ToolbarItem(placement: .topBarTrailing) { cityMenu } }
            .onAppear { if let search = model.carriedSearch { searchText = search; model.carriedSearch = nil } }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: Loc.searchStations.string(for: settings.language))
        }
    }

    /// A tap switches city and keeps the search, so the station then shows in the list above.
    @ViewBuilder private var otherCities: some View {
        let lang = settings.language
        let matches = TransitLibrary.matches(searchText, outside: model.activeNetworkID)
        if !matches.isEmpty {
            Section(header: SectionHeaderLabel(ProCopy.text("In other cities", "در شهرهای دیگر", lang))) {
                ForEach(matches, id: \.pack?.metadata.id) { match in
                    Button {
                        model.carriedSearch = searchText
                        if let pack = match.pack { if let ready = try? library.ready(pack) { try? model.use(ready) } } else { try? model.useBundled() }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(settings.stationName(match.station)).foregroundStyle(.primary)
                            Text(ProCopy.text("Switch to ", "رفتن به ", lang) + (match.pack?.metadata.displayName(lang) ?? ProCopy.text("Tehran · Metro", "تهران · مترو", lang)))
                                .font(.app(.subheadline)).foregroundStyle(.tint)
                        }
                    }
                }
            }
        }
    }

    /// One tap to another city; the same actions as Settings › Cities.
    private var cityMenu: some View {
        let lang = settings.language
        func icon(_ m: TransitPack.Metadata) -> String { model.activeNetwork?.id == m.id ? "checkmark" : m.mode == .brt ? "bus.fill" : "tram.fill" }
        return Menu {
            Button(ProCopy.text("Tehran · Metro", "تهران · مترو", lang), systemImage: model.activeNetwork == nil ? "checkmark" : "tram.fill") { try? model.useBundled() }
            ForEach(library.installed, id: \.id) { m in
                Button(m.displayName(lang), systemImage: icon(m)) { if let pack = try? library.load(m.id) { try? model.use(pack) } }
            }
            ForEach(TransitLibrary.bundled.filter { p in !library.installed.contains { $0.id == p.metadata.id } }, id: \.metadata.id) { pack in
                Button(pack.metadata.displayName(lang), systemImage: icon(pack.metadata)) { try? library.install(pack); try? model.use(pack) }
            }
        } label: {
            Image(systemName: "building.2")
        }
        .accessibilityLabel(ProCopy.text("Switch city", "تغییر شهر", lang))
        .accessibilityIdentifier("lines.cityMenu")
    }
}

private struct LineRow: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    let line: Line
    /// Trunk stations trains stop at today; a planned extension is not where the line ends.
    private var open: [Station] { line.orderedStations.compactMap(model.station).filter(\.isInService) }

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(lineHex: line.colorHex))
                .frame(width: 6, height: 34)
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(Loc.lineName(line.id, language: settings.language))
                    .font(.app(.headline))
                if model.network.isLoop(line), let start = open.first {
                    Text(ProCopy.text("Loop from ", "خط حلقوی از ", settings.language) + settings.stationName(start))
                        .font(.app(.subheadline)).foregroundStyle(.secondary)
                } else if let a = open.first, let b = open.last {
                    // Long terminal names get a line each instead of breaking mid-name.
                    ViewThatFits(in: .horizontal) {
                        Text("\(settings.stationName(a)) — \(settings.stationName(b))").lineLimit(1)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(settings.stationName(a)).lineLimit(1)
                            Text(settings.stationName(b)).lineLimit(1)
                        }
                    }
                    .font(.app(.subheadline))
                    .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(Loc.stopsLabel(line.countedStations.filter { model.station($0)?.isInService == true }.count, language: settings.language))
                .font(.app(.caption))
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

extension TransitPack.Metadata {
    /// "Mashhad · BRT"
    func displayName(_ language: AppLanguage) -> String {
        (language == .farsi ? cityFA : cityEN) + " · " + (mode == .brt ? "BRT" : ProCopy.text("Metro", "مترو", language))
    }
}
