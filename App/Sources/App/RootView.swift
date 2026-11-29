import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SubscriptionStore.self) private var subscription
    @Environment(TripStore.self) private var trips
    @Environment(JourneyNavigation.self) private var navigation
    @State private var showIncomingJourney = false

    var body: some View {
        @Bindable var subscription = subscription
        return content
            .sheet(isPresented: $showIncomingJourney, onDismiss: { navigation.request = nil }) {
                if let item = navigation.request { JourneyLaunchView(link: item.link).id(item.id) }
            }
            .sheet(isPresented: $subscription.showPaywall, onDismiss: presentIncomingJourney) { ProView() }
            .onChange(of: navigation.request?.id, initial: true) { _, _ in presentIncomingJourney() }
            .onChange(of: navigation.retry) { _, _ in presentIncomingJourney() }
            .fullScreenCover(isPresented: Binding(
                get: { !settings.hasCompletedOnboarding },
                set: { _ in }
            ), onDismiss: presentIncomingJourney) {
                OnboardingView { settings.hasCompletedOnboarding = true }
            }
    }

    private func presentIncomingJourney() {
        guard navigation.request != nil, settings.hasCompletedOnboarding else { return }
        if trips.showTrip { trips.presenter = nil; return }
        if subscription.showPaywall { subscription.showPaywall = false; return }
        showIncomingJourney = true
    }

    @ViewBuilder
    private var content: some View {
        if let error = model.loadError {
            ContentUnavailableView {
                Label("Data failed to load", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error).font(.app(.footnote))
            }
        } else {
            TabView {
                // Ordered by how often a commuter reaches for them.
                JourneyPlannerView()
                    .tabItem { Label(Loc.tabJourney.string(for: settings.language), systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill") }
                NearbyView()
                    .tabItem { Label(Loc.tabNearby.string(for: settings.language), systemImage: "location.fill") }
                SchematicMapView()
                    .tabItem { Label(Loc.tabMap.string(for: settings.language), systemImage: "map.fill") }
                LinesView()
                    .tabItem { Label(Loc.tabLines.string(for: settings.language), systemImage: "tram.fill") }
                SettingsView()
                    .tabItem { Label(Loc.tabSettings.string(for: settings.language), systemImage: "gearshape.fill") }
            }.id(model.networkRevision)
        }
    }
}
