import UIKit
import MetroDomain

/// Home and Work on the app icon's press-and-hold menu, in the app's own language: one tap plans a route there.
@MainActor
enum HomeScreenActions {
    private static let stationKey = "stationID"

    static func update(_ places: PlacesStore, model: AppModel, language: AppLanguage) {
        UIApplication.shared.shortcutItems = places.places
            .filter { $0.kind != .custom && model.station($0.stationID)?.isInService == true }
            .sorted { $0.kind == .home && $1.kind != .home }
            .map { UIApplicationShortcutItem(type: "place", localizedTitle: places.title($0, language: language), localizedSubtitle: nil,
                                             icon: UIApplicationShortcutIcon(systemImageName: places.symbol($0)),
                                             userInfo: [stationKey: $0.stationID as NSString]) }
    }
    static func open(_ item: UIApplicationShortcutItem) {
        JourneyNavigation.shared.destination = item.userInfo?[stationKey] as? String
    }
}

final class MetroSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem) async -> Bool {
        HomeScreenActions.open(shortcutItem)
        return true
    }
}
