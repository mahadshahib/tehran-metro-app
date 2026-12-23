import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SubscriptionStore.self) private var subscription
    @Environment(TripStore.self) private var trips
    @Environment(JourneyNavigation.self) private var navigation
    @State private var showIncomingJourney = false
    // Lives outside the per-network TabView so switching city keeps you on the same tab.
    @State private var tab = 0

    var body: some View {
        @Bindable var subscription = subscription
        return content
            .sheet(isPresented: $showIncomingJourney, onDismiss: { navigation.request = nil }) {
                if let item = navigation.request { JourneyLaunchView(link: item.link).id(item.id) }
            }
            .sheet(isPresented: $subscription.showPaywall, onDismiss: presentIncomingJourney) { ProView() }
            .onChange(of: navigation.request?.id, initial: true) { _, _ in presentIncomingJourney() }
            .onChange(of: navigation.showTrip, initial: true) { _, _ in presentTrip() }
            .onChange(of: navigation.destination, initial: true) { _, station in
                guard station != nil else { return }
                trips.presenter = nil; showIncomingJourney = false; tab = 0
            }
            .onChange(of: navigation.retry) { _, _ in presentIncomingJourney() }
            .onChange(of: subscription.isPro) { _, _ in presentIncomingJourney() }
            .fullScreenCover(isPresented: Binding(
                get: { !settings.hasCompletedOnboarding },
                set: { _ in }
            ), onDismiss: presentIncomingJourney) {
                OnboardingView { settings.hasCompletedOnboarding = true }
            }
    }

    /// The planner's banner does the presenting; this makes sure the rider is on that screen, with nothing over it.
    private func presentTrip() {
        guard navigation.showTrip else { return }
        guard !trips.showTrip, let active = trips.active, model.canDisplay(active.plan) else { navigation.showTrip = false; return }
        showIncomingJourney = false
        tab = 0
    }

    private func presentIncomingJourney() {
        guard navigation.request != nil, settings.hasCompletedOnboarding, subscription.isPro else { return }
        if trips.showTrip { trips.presenter = nil; return }
        if subscription.showPaywall { subscription.showPaywall = false; return }
        showIncomingJourney = true
    }

    @ViewBuilder
    private var content: some View {
        if let error = model.loadError {
            EmptyStateView(systemImage: "exclamationmark.triangle", message: "Data failed to load", description: error)
        } else if settings.hasCompletedOnboarding && !subscription.isPro {
            // Paid only: nothing past onboarding until a subscription is active.
            ProView(locked: true)
        } else {
            TabView(selection: $tab) {
                // Ordered by how often a commuter reaches for them.
                JourneyPlannerView(opensDestinations: true)
                    .tabItem { Label(Loc.tabJourney.string(for: settings.language), systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill") }.tag(0)
                NearbyView()
                    .tabItem { Label(Loc.tabNearby.string(for: settings.language), systemImage: "location.fill") }.tag(1)
                SchematicMapView()
                    .tabItem { Label(Loc.tabMap.string(for: settings.language), systemImage: "map.fill") }.tag(2)
                LinesView()
                    .tabItem { Label(Loc.tabLines.string(for: settings.language), systemImage: "tram.fill") }.tag(3)
                SettingsView()
                    .tabItem { Label(Loc.tabSettings.string(for: settings.language), systemImage: "gearshape.fill") }.tag(4)
            }.id(model.networkRevision)
        }
    }
}
