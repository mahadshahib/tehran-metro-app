import SwiftUI
import MetroDomain

struct StationExplorerView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(LocationManager.self) private var location
    @State private var query = ""
    @State private var filter = StationFilter()
    @State private var sortNearby = false
    @State private var showFilters = false
    var startNearMe = false
    private var lang: AppLanguage { settings.language }
    private func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, lang) }
    private var results: [Station] {
        let near = sortNearby ? location.lastCoordinate : nil
        let found = model.network.explore(query: query, filter: filter, near: near)
        return near == nil && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? settings.alphabetical(found) : found
    }
    /// Stations found by the street or landmark they are at; their rows show the address that matched.
    private var foundByAddress: Set<StationID> { Set(model.network.searchAddresses(query, limit: .max).map(\.id)) }
    var body: some View {
        let foundByAddress = foundByAddress
        List {
            Section {
                if !amenities.isEmpty { amenityChips }
                Toggle(isOn: $sortNearby) { Label(t("Nearest first", "نزدیک‌ترین‌ها اول"), systemImage: "location") }
                if sortNearby && location.lastCoordinate == nil {
                    Text(location.isDenied ? Loc.locationDenied.string(for: lang) : t("Waiting for your location. Results stay searchable offline.", "در انتظار موقعیت مکانی شما. جست‌وجوی آفلاین همچنان در دسترس است."))
                        .font(.app(.caption)).foregroundStyle(.secondary)
                }
                if filter.activeCount > 0 {
                    HStack {
                        Text(t("Active filters: ", "فیلترهای فعال: ") + Numerals.string(filter.activeCount, language: lang)).font(.app(.subheadline))
                        Spacer()
                        Button(t("Reset", "پاک‌کردن")) { filter = StationFilter() }.font(.app(.subheadline))
                    }
                }
            }
            Section(header: SectionHeaderLabel(t("Stations · ", "ایستگاه‌ها · ") + Numerals.string(results.count, language: lang))) {
                if results.isEmpty {
                    EmptyStateView(systemImage: "magnifyingglass", message: t("No results", "نتیجه‌ای پیدا نشد"), description: query.isEmpty ? nil : "“\(query)”")
                    Button(t("Clear search and filters", "پاک‌کردن جست‌وجو و فیلترها")) { query = ""; filter = StationFilter() }
                }
                ForEach(results) { station in
                    NavigationLink { StationDetailView(stationID: station.id) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            StationRow(station: station, query: query)
                            if foundByAddress.contains(station.id) {
                                Text(station.addressFA ?? "").font(.app(.caption)).foregroundStyle(.secondary)
                            }
                            if sortNearby, let coordinate = location.lastCoordinate {
                                Label(Numerals.distance(meters: station.coordinate.distance(to: coordinate), language: lang), systemImage: "location")
                                    .font(.app(.caption)).foregroundStyle(.secondary)
                            }
                            if !filter.amenities.isEmpty {
                                Text(filter.amenities.sorted { $0.rawValue < $1.rawValue }.map { AmenityCopy.title($0, lang) }.joined(separator: " · "))
                                    .font(.app(.caption)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            Section {
                Text(t("Amenities and station status come from the bundled dataset and may have changed. Missing values are not treated as available. Confirm accessibility with the station before travelling.", "امکانات و وضعیت ایستگاه‌ها از داده‌های داخلی برنامه است و ممکن است تغییر کرده باشد. اطلاعات نامشخص به‌عنوان امکان موجود نمایش داده نمی‌شود. برای دسترسی‌پذیری، پیش از سفر با ایستگاه هماهنگ کنید."))
                    .font(.app(.caption)).foregroundStyle(.secondary)
            }
        }.navigationTitle(t("Station explorer", "جست‌وجوی ایستگاه‌ها"))
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Loc.searchStations.string(for: lang))
            .toolbar { Button { showFilters = true } label: {
                Label(t("Filters", "فیلترها") + (filter.activeCount > 0 ? " (" + Numerals.string(filter.activeCount, language: lang) + ")" : ""), systemImage: "line.3.horizontal.decrease.circle")
            } }
            .sheet(isPresented: $showFilters) { filterSheet }
            .onAppear { if startNearMe { sortNearby = true } }
            .modifier(TracksLocation(active: sortNearby))
    }
    /// The filters people come here for, one tap away.
    private var amenityChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(amenities, id: \.self) { amenity in
                    Toggle(isOn: isOn(amenity)) { Label(AmenityCopy.title(amenity, lang), systemImage: AmenityCopy.symbol(amenity)).font(.app(.subheadline)) }
                        .toggleStyle(.button).buttonStyle(.bordered).buttonBorderShape(.capsule)
                }
            }
        }
        .scrollClipDisabled()
    }
    private var amenities: [StationAmenity] { model.network.filterableAmenities }
    private func isOn(_ amenity: StationAmenity) -> Binding<Bool> {
        Binding(get: { filter.amenities.contains(amenity) }, set: { on in
            if on { filter.amenities.insert(amenity) } else { filter.amenities.remove(amenity) }
        })
    }
    private var filterSheet: some View {
        NavigationStack {
            Form {
                Section(header: SectionHeaderLabel(t("Network", "شبکه"))) {
                    Picker(Loc.lines.string(for: lang), selection: $filter.line) {
                        Text(t("All lines", "همه خطوط")).tag(Optional<LineID>.none)
                        ForEach(model.network.sortedLines) { line in Text(Loc.lineName(line.id, language: lang)).tag(Optional(line.id)) }
                    }
                    Toggle(t("Interchange stations only", "فقط ایستگاه‌های تقاطعی"), isOn: $filter.interchangesOnly)
                    Toggle(t("In-service stations only", "فقط ایستگاه‌های فعال در داده‌ها"), isOn: $filter.inServiceOnly)
                }
                if !amenities.isEmpty {
                    Section(header: SectionHeaderLabel(t("Must have all selected amenities", "همه امکانات انتخاب‌شده موجود باشد"))) {
                        ForEach(amenities, id: \.self) { amenity in
                            Toggle(isOn: isOn(amenity)) { Label(AmenityCopy.title(amenity, lang), systemImage: AmenityCopy.symbol(amenity)) }
                        }
                    }
                }
            }.navigationTitle(t("Filter stations", "فیلتر ایستگاه‌ها")).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(t("Reset", "پاک‌کردن")) { filter = StationFilter() } }
                    ToolbarItem(placement: .confirmationAction) { Button(t("Show results", "نمایش نتیجه")) { showFilters = false } }
                }
        }
    }
}

enum AmenityCopy {
    static func title(_ amenity: StationAmenity, _ language: AppLanguage) -> String {
        let pair: (String, String)
        switch amenity {
        case .elevator: pair = ("Elevator", "آسانسور")
        case .restroom: pair = ("Restroom", "سرویس بهداشتی")
        case .prayerRoom: pair = ("Prayer room", "نمازخانه")
        case .atm: pair = ("ATM", "خودپرداز")
        case .coffee: pair = ("Coffee shop", "کافی‌شاپ")
        case .fastFood: pair = ("Fast food", "فست‌فود")
        case .tactilePaving: pair = ("Tactile paving", "مسیر نابینایان")
        case .bicycleParking: pair = ("Bicycle parking", "پارک دوچرخه")
        case .ticketSales: pair = ("Ticket sales", "فروش بلیط")
        }
        return ProCopy.text(pair.0, pair.1, language)
    }
    static func symbol(_ amenity: StationAmenity) -> String {
        switch amenity { case .elevator: return "figure.roll"; case .restroom: return "toilet"; case .prayerRoom: return "moon.stars"; case .atm: return "creditcard"; case .coffee: return "cup.and.saucer"; case .fastFood: return "takeoutbag.and.cup.and.straw"; case .tactilePaving: return "figure.walk.motion"; case .bicycleParking: return "bicycle"; case .ticketSales: return "ticket" }
    }
}
