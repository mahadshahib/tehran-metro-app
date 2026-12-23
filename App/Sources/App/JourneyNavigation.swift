import SwiftUI
import UserNotifications
import MetroDomain

@MainActor @Observable final class JourneyNavigation {
    static let shared = JourneyNavigation()
    struct Request: Identifiable { let id = UUID(); let link: JourneyLink }
    var request: Request?
    /// Bumped after a modal closes so the root can present a journey that was waiting for it.
    var retry = 0
    /// Set by the Live Activity or a stopover notification; the planner's resume banner opens the trip and clears it.
    var showTrip = false
    /// Set by Home or Work on the app icon; the planner starts from the nearest station and clears it.
    var destination: StationID?
    func open(_ url: URL) {
        if url == TripActivityAttributes.tripURL { showTrip = true }
        else if let link = JourneyLink(url: url) { request = Request(link: link) }
    }
}

final class MetroAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { HomeScreenActions.open(item) }   // the app was closed
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = MetroSceneDelegate.self
        return configuration
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if let text = response.notification.request.content.userInfo["journeyURL"] as? String, let url = URL(string: text) {
            Task { @MainActor in JourneyNavigation.shared.open(url) }
        }
        completionHandler()
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

struct JourneyLaunchView: View {
    @Environment(AppModel.self) private var model
    @Environment(TransitLibrary.self) private var library
    @Environment(AppSettings.self) private var settings
    @Environment(SubscriptionStore.self) private var subscription
    let link: JourneyLink
    @State private var unavailable = false
    var body: some View {
        Group {
            if model.activeNetworkID == link.networkID {
                if (link.via != nil || link.mode == .fastestEstimated) && !subscription.isPro {
                    ProView()
                } else {
                    JourneyPlannerView(presetOrigin: link.origin, presetDestination: link.destination, presetVia: link.via,
                                       presetStopoverMinutes: link.stopoverMinutes, presetMode: link.mode)
                }
            } else if unavailable {
                NavigationStack {
                    EmptyStateView(systemImage: "square.and.arrow.down", message: ProCopy.text("Install this network first", "ابتدا این شبکه را اضافه کنید", settings.language), description: link.networkID)
                        .toolbar { NavigationLink { NetworkLibraryView() } label: { Text(ProCopy.text("Network library", "شبکه‌های آفلاین", settings.language)) } }
                }
            } else { ProgressView() }
        }.task {
            guard model.activeNetworkID != link.networkID else { return }
            do {
                if let pack = try? library.load(link.networkID) { try model.use(pack) }
                else if link.networkID == "tehran-metro" { try model.useBundled() }
                else { unavailable = true }
            } catch { unavailable = true }
        }
    }
}
