import SwiftUI
import SwiftData
import MetroDomain

@main
struct TehranMetroApp: App {
    @UIApplicationDelegateAdaptor(MetroAppDelegate.self) private var delegate
    private let container: ModelContainer
    @State private var model: AppModel
    @State private var settings: AppSettings
    @State private var location = LocationManager()
    @State private var subscription: SubscriptionStore
    @State private var trips = TripStore.shared
    @State private var places = PlacesStore()
    @State private var networks: TransitLibrary
    @State private var navigation = JourneyNavigation.shared
    @State private var reminders = DepartureReminders()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        FontRegistrar.registerBundledFonts()
        let model = AppModel(), settings = AppSettings(), subscription = SubscriptionStore(), networks = TransitLibrary()
        // Before the first frame, and before a background launch updates the Live Activity: both need the rider's own city.
        if let id = UserDefaults.standard.string(forKey: "networks.active"), id != "bundled",
           let pack = try? networks.load(id) { try? model.use(pack) }
        _model = State(initialValue: model)
        _settings = State(initialValue: settings)
        _subscription = State(initialValue: subscription)
        _networks = State(initialValue: networks)
        // A store that cannot be opened (full disk, damaged file) must not stop the whole app; the file is left as it is.
        let types: [any PersistentModel.Type] = [FavoriteStation.self, SavedRoute.self, RecentStation.self]
        do { container = try ModelContainer(for: Schema(types)) }
        catch {
            NSLog("Saved data unavailable: \(error)")
            container = try! ModelContainer(for: Schema(types), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        }
        // Set here, not in a view, so the Lock Screen intent works when iOS launches the app in the background.
        TripStore.shared.onChange = { session in
            TripLiveActivity.sync(session, model: model, settings: settings, isPro: subscription.isPro)
            StopoverAlert.sync(session, model: model, settings: settings, isPro: subscription.isPro)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(settings)
                .environment(location)
                .environment(subscription)
                .environment(trips)
                .environment(places)
                .environment(networks)
                .environment(navigation)
                .environment(reminders)
                .onOpenURL { url in
                    if JourneyLink(url: url) != nil || url == TripActivityAttributes.tripURL { navigation.open(url) }
                    else { Task { await subscription.handle(url, language: settings.language) } }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background { HomeScreenActions.update(places, model: model, language: settings.language) }
                    if phase == .active {
                        trips.closeStale()
                        trips.onChange?(trips.active)
                        Task { await subscription.refresh(language: settings.language) }
                        Task { await reminders.refresh() }
                    }
                }
                .font(.app(.body))   // default font for any unstyled Text
                .environment(\.layoutDirection, settings.language.layoutDirection)
                // Sheets and full-screen covers take their direction from the window, not the SwiftUI environment.
                .onChange(of: subscription.isPro) { _, _ in trips.onChange?(trips.active) }
                .onChange(of: model.networkRevision) { _, _ in trips.onChange?(trips.active) }
                .onChange(of: settings.language, initial: true) { _, language in
                    let direction: UITraitEnvironmentLayoutDirection = language.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
                    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                        scene.windows.forEach { $0.traitOverrides.layoutDirection = direction }
                    }
                }
                .environment(\.locale, settings.language.swiftUILocale)
                // Date pickers follow the environment calendar, not the locale's default; Iranians read Solar Hijri dates.
                .environment(\.calendar, settings.language.calendar)
                .preferredColorScheme(settings.colorScheme)
                .tint(.accentColor)
        }
        .modelContainer(container)
    }
}
