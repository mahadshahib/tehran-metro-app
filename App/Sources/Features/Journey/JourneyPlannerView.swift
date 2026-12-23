import SwiftUI
import SwiftData
import MetroDomain

/// The app's home: get a commuter from A to B in as few taps as possible.
/// Pick a destination (origin can be one tap via "Nearest"), and the route
/// appears instantly. When idle, saved routes and favorites offer one-tap planning.
struct JourneyPlannerView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(LocationManager.self) private var location
    @Environment(SubscriptionStore.self) private var subscription
    @Environment(TripStore.self) private var trips
    @Environment(\.modelContext) private var context

    @Query(sort: \SavedRoute.savedAt, order: .reverse) private var savedRoutes: [SavedRoute]
    @Query(sort: \FavoriteStation.addedAt, order: .reverse) private var favorites: [FavoriteStation]

    @State private var viewModel: JourneyViewModel?
    @State private var picking: Endpoint?
    @State private var pendingNearest = false
    /// Set while switching this journey only, so the rider's usual preference stays as it was.
    @State private var thisJourneyOnly = false
    @State private var routeSaved = false
    @State private var saveFailed = false
    @State private var mapPlan: JourneyPlan?
    @State private var showPro = false

    var presetOrigin: StationID? = nil
    var presetDestination: StationID? = nil
    var presetVia: StationID? = nil
    var presetStopoverMinutes: Int = 15
    var presetMode: RouteMode? = nil
    /// The Journey tab only: planners inside sheets must not take over a destination chosen on the app icon.
    var opensDestinations = false
    @Environment(JourneyNavigation.self) private var navigation

    private enum Endpoint: Identifiable { case origin, destination, via; var id: Int { hashValue } }
    private var lang: AppLanguage { settings.language }

    var body: some View {
        NavigationStack {
            Group {
                if let viewModel {
                    content(viewModel)
                } else {
                    Color.clear
                }
            }
            .navigationTitle(Loc.tabJourney.string(for: lang))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { FavoritesView() } label: { Image(systemName: "star") }
                        .accessibilityLabel(Loc.favorites.string(for: lang))
                }
            }
            .sheet(isPresented: $showPro) { ProView() }
            .tripPresentation()
            .sheet(item: Binding(get: { mapPlan.map(PlanSheet.init) }, set: { mapPlan = $0?.plan })) { item in JourneyMapView(plan: item.plan) }
            .onAppear(perform: ensureViewModel)
            .onChange(of: navigation.destination, initial: true) { _, station in
                guard opensDestinations, let station else { return }
                navigation.destination = nil
                ensureViewModel()
                guard model.station(station) != nil, let vm = viewModel else { return }
                picking = nil; mapPlan = nil
                vm.clear(); vm.destinationID = station
                useNearestOrigin(vm)
            }
            .onChange(of: subscription.isPro) { _, active in
                if active, let presetVia, viewModel?.viaID == nil {
                    viewModel?.viaID = presetVia; viewModel?.plan()
                }
                if !active {
                    viewModel?.excludedLines = []; viewModel?.viaID = nil
                    if viewModel?.mode == .fastestEstimated { viewModel?.mode = .fewestTransfers }
                    viewModel?.plan()
                }
            }
            .onChange(of: model.timing) { _, _ in viewModel?.updateEngine(model.engine) }
            .onChange(of: location.isDenied) { _, denied in
                if denied { pendingNearest = false }
            }
            .onChange(of: location.fixedAt) { _, _ in fulfillNearestIfPending() }
            .onChange(of: location.failedAt) { _, _ in
                guard pendingNearest else { return }
                pendingNearest = false
                if viewModel?.originID == nil { picking = .origin }   // no signal: let the rider choose
            }
        }
    }

    private struct PlanSheet: Identifiable { let plan: JourneyPlan; var id: JourneyPlan { plan } }

    // MARK: - Setup

    private func ensureViewModel() {
        guard viewModel == nil else { return }
        // A stale or foreign link may name stations this network lacks; leave those fields empty instead of erroring.
        func known(_ id: StationID?) -> StationID? { id.flatMap { model.station($0) == nil ? nil : $0 } }
        viewModel = JourneyViewModel(
            engine: model.engine,
            origin: known(presetOrigin), destination: known(presetDestination)
        )
        viewModel?.viaID = subscription.isPro ? known(presetVia) : nil
        viewModel?.stopoverMinutes = presetStopoverMinutes
        let preferred = presetMode ?? settings.preferredRouteMode
        viewModel?.mode = preferred == .fastestEstimated && !subscription.isPro ? .fewestTransfers : preferred
        viewModel?.plan()
        if (presetVia != nil || presetMode == .fastestEstimated) && !subscription.isPro { showPro = true }
    }

    // MARK: - Content

    @ViewBuilder
    private func content(_ vm: JourneyViewModel) -> some View {
        @Bindable var vm = vm
        ScrollView {
            VStack(spacing: DS.Spacing.l) {
                ResumeTripBanner(opensFromLink: true)
                endpointsCard(vm)
                if vm.itinerary == nil {
                    PlaceShortcuts { station in
                        vm.destinationID = station
                        if vm.originID == nil { useNearestOrigin(vm) } else { vm.plan() }
                    }
                }
                quickChips(vm)
                stopoverControl(vm)
                modePicker(vm)
                if subscription.isPro && vm.canPlan {
                    RoutePreferencesView(excludedLines: vm.excludedLines) { lines in
                        vm.excludedLines = lines
                        vm.plan()
                    }
                }

                if let error = vm.error {
                    infoCard(message(for: error, vm), systemImage: "exclamationmark.triangle.fill", tint: .warning)
                    if vm.avoidedLinesBlockRoute {
                        Button { vm.excludedLines = []; vm.plan() } label: {
                            Text(ProCopy.text("Allow all lines", "استفاده از همه خطوط", lang)).font(.app(.headline)).frame(maxWidth: .infinity).padding(.vertical, 8)
                        }.buttonStyle(.borderedProminent).accessibilityIdentifier("journey.allowAllLines")
                    }
                } else if let plan = vm.itinerary {
                    if plan.rides.count > 1 {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(ProCopy.text("Journey with a stopover", "سفر با توقف بین راه", lang), systemImage: "point.3.connected.trianglepath.dotted")
                                .font(.app(.headline))
                            Text("≈ " + Numerals.minutes(plan.totalMinutes, language: lang) + " · " + Loc.stopsLabel(plan.totalStops, language: lang))
                                .font(.app(.subheadline)).foregroundStyle(.secondary)
                            LeaveNowArrival(seconds: plan.totalSeconds)
                            Text(ProCopy.text("Includes your stopover. Each ride is optimized separately.", "شامل زمان توقف شماست. هر بخش جداگانه مسیریابی می‌شود.", lang)).font(.app(.caption)).foregroundStyle(.secondary)
                        }.metroCard()
                    }
                    ServiceHoursNote(seconds: plan.totalSeconds)
                    if subscription.isPro, let quicker = vm.quicker { quickerRoute(quicker, than: plan, vm) }
                    if subscription.isPro { StartTripButton(plan: plan) }
                    ForEach(Array(plan.rides.enumerated()), id: \.offset) { index, route in
                        if plan.rides.count > 1 {
                            Text(ProCopy.text("Ride ", "بخش ", lang) + Numerals.string(index + 1, language: lang)).font(.app(.headline)).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        RouteResultView(route: route, startsAfter: plan.totalSeconds - plan.remainingSeconds(rideIndex: index, stopIndex: 0), showsArrival: plan.rides.count == 1)
                    }
                    Button { mapPlan = plan } label: {
                        Label(ProCopy.text("See the whole journey on the map", "نمایش کامل سفر روی نقشه", lang), systemImage: "map.fill")
                            .font(.app(.headline)).frame(maxWidth: .infinity).padding(.vertical, 10)
                    }.buttonStyle(.bordered).accessibilityIdentifier("journey.showMap")
                    HStack {
                        Menu {
                            ShareLink(item: RouteFormatter.shareText(plan, model: model, settings: settings)) {
                                Label(ProCopy.text("Directions as text", "متن مسیر", lang), systemImage: "text.alignleft")
                            }
                            if let url = JourneyLink(networkID: model.activeNetworkID, origin: plan.origin, destination: plan.destination, via: plan.via,
                                                     stopoverMinutes: plan.stopoverMinutes, mode: plan.mode).url {
                                ShareLink(item: url) { Label(ProCopy.text("Link that opens in Metro", "لینک برای بازکردن در مترو", lang), systemImage: "link") }
                            }
                        } label: { Label(ProCopy.text("Share journey", "اشتراک‌گذاری سفر", lang), systemImage: "square.and.arrow.up") }
                            .accessibilityIdentifier("journey.share")
                        Spacer()
                        Button {
                            Haptics.tap()
                            routeSaved = UserDataStore.saveRoute(origin: plan.origin, destination: plan.destination, via: plan.via,
                                                                 stopoverMinutes: plan.stopoverMinutes, context: context)
                            saveFailed = !routeSaved
                        } label: { Label(Loc.saveRoute.string(for: lang), systemImage: routeSaved ? "bookmark.fill" : "bookmark") }
                    }.font(.app(.subheadline))
                    if routeSaved {
                        Label(ProCopy.text("Route saved to favorites", "مسیر در علاقه‌مندی‌ها ذخیره شد", lang), systemImage: "checkmark.circle.fill")
                            .font(.app(.footnote)).foregroundStyle(.success)
                    }
                    if saveFailed {
                        Label(ProCopy.text("Could not save this route. Please try again.", "مسیر ذخیره نشد. دوباره تلاش کنید.", lang), systemImage: "exclamationmark.triangle")
                            .font(.app(.footnote)).foregroundStyle(.warning)
                    }
                    ExportJourneyButton(plan: plan).frame(maxWidth: .infinity, alignment: .leading)
                    JourneyProTools(plan: plan, excludedLines: vm.excludedLines) { mode in show(mode, vm) }
                } else if vm.destinationID != nil {
                    EmptyStateView(systemImage: "tram.fill", message: ProCopy.text("Where are you starting from?", "از کجا راه می‌افتید؟", lang),
                                   description: ProCopy.text("Choose your starting station, or use the one nearest to you.", "ایستگاه مبدأ را انتخاب کنید یا از نزدیک‌ترین ایستگاه به خودتان شروع کنید.", lang))
                        .padding(.top, DS.Spacing.xl)
                } else {
                    quickStart(vm)
                }
            }
            .padding(DS.Spacing.l)
        }
        .background(Color(.systemGroupedBackground))
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: vm.itinerary) { _, newValue in
            routeSaved = false; saveFailed = false
            if newValue != nil { Haptics.success() }
        }
        .sheet(item: $picking) { endpoint in
            StationPickerView(
                title: endpoint == .via ? ProCopy.text("Stopover station", "ایستگاه توقف", lang) : (endpoint == .origin ? Loc.selectOrigin : Loc.selectDestination).string(for: lang)
            ) { id in
                Haptics.selection()
                switch endpoint {
                case .origin: vm.originID = id
                case .destination: vm.destinationID = id
                case .via: vm.viaID = id
                }
                // As with saved places: start from the nearest station when location is already allowed.
                if endpoint == .destination, vm.originID == nil, location.isAuthorized { useNearestOrigin(vm) } else { vm.plan() }
            }
        }
    }

    private func show(_ mode: RouteMode, _ vm: JourneyViewModel) {
        guard mode != vm.mode else { return }
        thisJourneyOnly = true
        vm.mode = mode
    }

    /// The full comparison sits below the station list, too far down to notice a route that is much quicker.
    private func quickerRoute(_ quicker: JourneyPlan, than plan: JourneyPlan, _ vm: JourneyViewModel) -> some View {
        let saved = Numerals.minutes(plan.totalMinutes - quicker.totalMinutes, language: lang)
        let changes = Loc.transfersLabel(quicker.rides.reduce(0) { $0 + $1.transferCount }, language: lang)
        return Button { show(.fastestEstimated, vm) } label: {
            HStack(spacing: DS.Spacing.m) {
                Image(systemName: "hare.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text(ProCopy.text("About \(saved) quicker by another route", "یک مسیر دیگر حدود \(saved) کوتاه‌تر است", lang)).font(.app(.subheadline, weight: .semibold))
                    Text("≈ " + Numerals.minutes(quicker.totalMinutes, language: lang) + " · " + changes).font(.app(.footnote)).foregroundStyle(Color(.label))
                }
                Spacer()
                Image(systemName: "chevron.forward").font(.app(.footnote))
            }.padding(DS.Spacing.m).contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(Color.accentColor)
        .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: DS.Radius.l, style: .continuous))
        .accessibilityIdentifier("journey.quicker")
    }

    // MARK: - From / To card

    private func endpointsCard(_ vm: JourneyViewModel) -> some View {
        HStack(spacing: DS.Spacing.s) {
            VStack(spacing: 0) {
                endpointRow(vm, .origin, dotColor: .green, label: Loc.from,
                            placeholder: Loc.selectOrigin)
                Divider().padding(.leading, 36)
                endpointRow(vm, .destination, dotColor: .red, label: Loc.to,
                            placeholder: Loc.whereTo)
            }
            Button {
                Haptics.tap()
                vm.swap()
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.app(.body, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(.thinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(vm.originID == nil && vm.destinationID == nil)
            .accessibilityLabel(Loc.swap.string(for: lang))
        }
        .padding(DS.Spacing.s)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: DS.Radius.l, style: .continuous))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
    }

    private func endpointRow(_ vm: JourneyViewModel, _ endpoint: Endpoint,
                             dotColor: Color, label: LocalizedText, placeholder: LocalizedText) -> some View {
        let stationID = endpoint == .origin ? vm.originID : vm.destinationID
        let station = stationID.flatMap { model.station($0) }
        let isLocating = endpoint == .origin && pendingNearest && station == nil
        return Button {
            Haptics.tap()
            picking = endpoint
        } label: {
            HStack(spacing: DS.Spacing.m) {
                Image(systemName: "circle.fill")
                    .font(.app(size: 11))
                    .foregroundStyle(dotColor)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(label.string(for: lang))
                        .font(.app(.caption)).foregroundStyle(.secondary)
                    Text(isLocating ? Loc.locating.string(for: lang)
                         : (station.map { settings.stationName($0) } ?? placeholder.string(for: lang)))
                        .font(.app(.body, weight: .medium))
                        .foregroundStyle(station == nil ? .secondary : .primary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.forward").font(.app(.footnote)).foregroundStyle(.tertiary)
            }
            .frame(minHeight: 52)
            .padding(.horizontal, DS.Spacing.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Quick chips (Nearest origin / clear)

    @ViewBuilder
    private func quickChips(_ vm: JourneyViewModel) -> some View {
        HStack {
            if vm.originID == nil {
                Button { useNearestOrigin(vm) } label: {
                    Label(Loc.nearestToMe.string(for: lang), systemImage: "location.fill")
                }.buttonStyle(ChipButtonStyle())
            } else {
                stopoverButton(vm)
            }
            Spacer()
            if vm.originID != nil || vm.destinationID != nil {
                Button {
                    vm.clear(); pendingNearest = false; routeSaved = false; saveFailed = false
                    Haptics.selection()
                } label: {
                    Label(ProCopy.text("Start over", "مسیر جدید", lang), systemImage: "arrow.counterclockwise")
                }.font(.app(.subheadline))
            }
        }
    }

    /// Shares the "Start over" row so the planner has one row of actions instead of two half-empty ones.
    @ViewBuilder
    private func stopoverButton(_ vm: JourneyViewModel) -> some View {
        Button {
            if subscription.isPro { picking = .via } else { showPro = true }
        } label: {
            Label(vm.viaID.flatMap { model.station($0) }.map { settings.stationName($0) }
                  ?? ProCopy.text("Add a stopover", "افزودن توقف بین راه", lang), systemImage: "plus.circle")
        }.font(.app(.subheadline))
        if vm.viaID != nil {
            Button { vm.viaID = nil; vm.plan() } label: { Image(systemName: "xmark.circle.fill") }
                .accessibilityLabel(ProCopy.text("Remove stopover", "حذف توقف", lang))
        }
    }

    @ViewBuilder
    private func stopoverControl(_ vm: JourneyViewModel) -> some View {
        @Bindable var vm = vm
        if vm.viaID != nil {
            Stepper(value: $vm.stopoverMinutes, in: 0...240, step: 5) {
                Text(ProCopy.text("Stop for ", "مدت توقف: ", lang) + Numerals.minutes(vm.stopoverMinutes, language: lang)).font(.app(.subheadline))
            }.onChange(of: vm.stopoverMinutes) { _, _ in vm.plan() }
        }
    }

    private func modePicker(_ vm: JourneyViewModel) -> some View {
        @Bindable var vm = vm
        return Picker(Loc.findRoute.string(for: lang), selection: $vm.mode) {
            Text(Loc.fewestTransfers.string(for: lang)).tag(RouteMode.fewestTransfers)
            Text(Loc.fewestStops.string(for: lang)).tag(RouteMode.fewestStops)
            // Shown to free users too, marked Pro, so they discover it; picking it opens the paywall.
            Text(ProCopy.text("Quickest", "زمان کمتر", lang) + (subscription.isPro ? "" : " ✦")).tag(RouteMode.fastestEstimated)
        }
        .pickerStyle(.segmented)
        .onChange(of: vm.mode) { old, new in
            if new == .fastestEstimated && !subscription.isPro { vm.mode = old; showPro = true; return }
            Haptics.selection()
            if thisJourneyOnly { thisJourneyOnly = false } else { settings.preferredRouteMode = vm.mode }
            vm.plan()
        }
    }

    // MARK: - Idle quick-start (saved routes + favorites)

    @ViewBuilder
    private func quickStart(_ vm: JourneyViewModel) -> some View {
        let savedPairs: [SavedRoutePair] = savedRoutes.compactMap { r in
            guard let o = model.station(r.originID), let d = model.station(r.destinationID) else { return nil }
            return SavedRoutePair(id: r.id, origin: o, dest: d, viaID: r.viaID, pause: r.stopoverMinutes, name: r.customName)
        }
        let favoriteStations = favorites.compactMap { model.station($0.stationID) }
        let recentPairs = recentTrips(excluding: savedPairs)

        if savedPairs.isEmpty && favoriteStations.isEmpty && recentPairs.isEmpty {
            EmptyStateView(systemImage: "tram.fill", message: Loc.planJourney.string(for: lang), description: Loc.quickPlanHint.string(for: lang))
            .padding(.top, DS.Spacing.xl)
        } else {
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                if !savedPairs.isEmpty {
                    sectionHeader(Loc.savedRoutes)
                    VStack(spacing: DS.Spacing.s) {
                        ForEach(savedPairs) { pair in
                            savedRouteRow(vm, origin: pair.origin, dest: pair.dest, via: pair.viaID, pause: pair.pause, customName: pair.name)
                        }
                    }
                }
                if !recentPairs.isEmpty {
                    sectionHeader(LocalizedText(en: "Recent journeys", fa: "سفرهای اخیر"))
                    VStack(spacing: DS.Spacing.s) {
                        ForEach(recentPairs) { pair in
                            savedRouteRow(vm, origin: pair.origin, dest: pair.dest, via: pair.viaID, pause: pair.pause, customName: nil, icon: "clock.arrow.circlepath")
                        }
                    }
                }
                if !favoriteStations.isEmpty {
                    sectionHeader(Loc.favorites)
                    FlowChips(stations: favoriteStations) { station in
                        Haptics.selection()
                        vm.destinationID = station.id
                        if vm.originID == nil { useNearestOrigin(vm) } else { vm.plan() }
                    }
                }
            }
        }
    }

    /// The last three different trips the rider completed that are not already saved.
    private func recentTrips(excluding saved: [SavedRoutePair]) -> [SavedRoutePair] {
        var seen = Set(saved.map { [$0.origin.id, $0.viaID ?? "", $0.dest.id] })
        var result: [SavedRoutePair] = []
        for trip in trips.history where result.count < 3 {
            let plan = trip.plan
            guard model.canDisplay(plan), let origin = model.station(plan.origin), let dest = model.station(plan.destination),
                  seen.insert([plan.origin, plan.via ?? "", plan.destination]).inserted else { continue }
            result.append(SavedRoutePair(id: trip.id.uuidString, origin: origin, dest: dest, viaID: plan.via, pause: plan.stopoverMinutes, name: nil))
        }
        return result
    }

    private func savedRouteRow(_ vm: JourneyViewModel, origin: Station, dest: Station, via: String?, pause: Int, customName: String?, icon: String = "bookmark.fill") -> some View {
        Button {
            Haptics.selection()
            guard via == nil || subscription.isPro else { showPro = true; return }
            vm.originID = origin.id
            vm.destinationID = dest.id
            vm.viaID = via
            vm.stopoverMinutes = pause
            vm.plan()
        } label: {
            HStack(spacing: DS.Spacing.m) {
                Image(systemName: icon).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(customName ?? "\(settings.stationName(origin))\(lang.arrow)\(settings.stationName(dest))")
                        .font(.app(.body, weight: .medium)).foregroundStyle(.primary).lineLimit(1)
                    Text(via.flatMap { model.station($0) }.map { ProCopy.text("Via ", "توقف در ", lang) + settings.stationName($0) } ?? Loc.findRoute.string(for: lang))
                        .font(.app(.caption)).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.forward.circle.fill").foregroundStyle(.tint)
            }
            .padding(DS.Spacing.m)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: DS.Radius.m, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Small helpers

    private func sectionHeader(_ text: LocalizedText) -> some View {
        Text(text.string(for: lang))
            .font(.app(.headline))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func message(for error: RoutingEngine.RoutingError, _ vm: JourneyViewModel) -> String {
        switch error {
        case .sameStation: return Loc.sameStationMsg.string(for: lang)
        case .stationOutOfService(let id):
            let name = model.station(id).map { settings.stationName($0) } ?? id
            return ProCopy.text("\(name) is closed. Choose a nearby station instead.", "ایستگاه \(name) بسته است. ایستگاه نزدیک دیگری انتخاب کنید.", lang)
        case .noRouteFound where vm.avoidedLinesBlockRoute:
            return ProCopy.text("This trip needs a line you chose to avoid.", "این سفر به خطی نیاز دارد که کنار گذاشته‌اید.", lang)
        case .noRouteFound, .unknownStation: return Loc.noRoute.string(for: lang)
        }
    }

    private func infoCard(_ message: String, systemImage: String, tint: Color) -> some View {
        Label(message, systemImage: systemImage)
            .font(.app(.subheadline))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Spacing.l)
            .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: DS.Radius.m))
    }

    // MARK: - Nearest origin

    private func useNearestOrigin(_ vm: JourneyViewModel) {
        Haptics.tap()
        guard !location.isDenied else { picking = .origin; return }
        location.startTracking()
        if location.isFresh, let coordinate = location.lastCoordinate {
            setNearestOrigin(vm, to: coordinate)
        } else {
            pendingNearest = true
        }
    }

    private func setNearestOrigin(_ vm: JourneyViewModel, to coordinate: Coordinate) {
        guard let nearest = model.network.nearestStation(to: coordinate) else { picking = .origin; return }   // in another city
        vm.originID = nearest.id
        vm.plan()
    }

    private func fulfillNearestIfPending() {
        guard pendingNearest, location.isFresh, let vm = viewModel, vm.originID == nil,
              let coordinate = location.lastCoordinate else { return }
        pendingNearest = false
        setNearestOrigin(vm, to: coordinate)
        Haptics.selection()
    }
}

/// A resolved saved route (both stations exist), drivable by `ForEach`.
private struct SavedRoutePair: Identifiable {
    let id: String
    let origin: Station
    let dest: Station
    let viaID: String?
    let pause: Int
    let name: String?
}

/// A wrapping row of tappable station chips.
private struct FlowChips: View {
    @Environment(AppSettings.self) private var settings
    let stations: [Station]
    let onTap: (Station) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: DS.Spacing.s)],
                  alignment: .leading, spacing: DS.Spacing.s) {
            ForEach(stations) { station in
                Button {
                    onTap(station)
                } label: {
                    Text(settings.stationName(station)).lineLimit(1)
                }
                .buttonStyle(ChipButtonStyle())
            }
        }
    }
}
