import SwiftUI

extension EnvironmentValues {
    /// Identifies the nearest `tripPresentation()` host so a trip opens from the view the user is looking at.
    @Entry var tripOwner: String = "app"
}

/// Presents the guided trip and the replace-trip choice from this view, not from the root,
/// so it still works when the trigger lives inside a sheet.
private struct TripPresentation: ViewModifier {
    @Environment(TripStore.self) private var trips
    @Environment(AppSettings.self) private var settings
    @Environment(JourneyNavigation.self) private var navigation
    @Environment(AppModel.self) private var model
    @State private var owner = UUID().uuidString
    /// A journey in another city is hidden from the app, so the rider needs to hear about it here.
    private var replaceTitle: String {
        if let active = trips.active, !model.canDisplay(active.plan) {
            return ProCopy.text("You have a journey in progress in another city. Replace it?", "سفری در شهر دیگری در حال انجام دارید. جایگزین شود؟", settings.language)
        }
        return ProCopy.text("Replace the journey in progress?", "سفر در حال انجام جایگزین شود؟", settings.language)
    }

    func body(content: Content) -> some View {
        content
            .environment(\.tripOwner, owner)
            .fullScreenCover(isPresented: Binding(get: { trips.presenter == owner },
                                                  set: { if !$0, trips.presenter == owner { trips.presenter = nil } }),
                             onDismiss: { navigation.retry += 1 }) { GuidedTripView() }
            .confirmationDialog(replaceTitle,
                                isPresented: Binding(get: { trips.replacementPresenter == owner },
                                                     set: { if !$0, trips.replacementPresenter == owner { trips.replacementPresenter = nil } }),
                                titleVisibility: .visible) {
                Button(ProCopy.text("Start new journey", "شروع سفر جدید", settings.language), role: .destructive) { trips.replaceTrip(from: owner) }
                Button(Loc.cancel.string(for: settings.language), role: .cancel) { trips.cancelReplacement() }
            }
    }
}

extension View {
    func tripPresentation() -> some View { modifier(TripPresentation()) }
}
