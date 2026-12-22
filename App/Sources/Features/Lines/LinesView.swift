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
                                Text(ProCopy.text("Filter by line, elevator, restroom, ATM and more", "فیلتر بر اساس خط، آسانسور، سرویس بهداشتی و بیشتر", settings.language)).font(.app(.caption)).foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 8)
                    }
                }
                if searchText.isEmpty {
                    Section(header: SectionHeaderLabel(Loc.lines.string(for: settings.language))) {
                        ForEach(model.network.sortedLines) { line in
                            NavigationLink(value: NavTarget.line(line.id)) {
                                LineRow(line: line)
                            }
                        }
                    }
                } else {
                    Section(header: SectionHeaderLabel(Loc.stations.string(for: settings.language))) {
                        let results = model.network.search(searchText)
                        if results.isEmpty {
                            Text(Loc.noResults.string(for: settings.language))
                                .foregroundStyle(.secondary)
                        }
                        ForEach(results) { station in
                            NavigationLink(value: NavTarget.station(station.id)) {
                                StationRow(station: station)
                            }
                        }
                    }
                }
            }
            .navigationTitle(model.activeNetwork.map { (settings.language == .farsi ? $0.cityFA : $0.cityEN) + ($0.mode == .brt ? " · BRT" : "") } ?? Loc.appName.string(for: settings.language))
            .toolbar { ToolbarItem(placement: .topBarTrailing) { cityMenu } }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: Loc.searchStations.string(for: settings.language))
            .navigationDestination(for: NavTarget.self) { $0.destination }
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

/// Type-safe navigation targets shared across the app.
enum NavTarget: Hashable {
    case line(LineID)
    case station(StationID)

    @ViewBuilder var destination: some View {
        switch self {
        case .line(let id): LineDetailView(lineID: id)
        case .station(let id): StationDetailView(stationID: id)
        }
    }
}
