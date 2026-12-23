import SwiftUI
import MetroDomain

struct ResumeTripBanner: View {
    @Environment(TripStore.self) private var trips
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SubscriptionStore.self) private var subscription
    @Environment(JourneyNavigation.self) private var navigation
    @Environment(\.tripOwner) private var tripOwner
    var opensFromLink = false
    @State private var showPro = false
    var body: some View {
        if let session = trips.active, model.canDisplay(session.plan) {
            Button {
                if subscription.isPro { trips.presenter = tripOwner } else { showPro = true }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "play.circle.fill").font(.title)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ProCopy.text("Resume your journey", "ادامه سفر شما", settings.language)).font(.app(.headline))
                        Text(name(session.stop.stationID) + settings.language.arrow + name(session.plan.destination))
                            .font(.app(.subheadline)).lineLimit(1)
                        Text(Loc.stopsLabel(session.remainingStops, language: settings.language)).font(.app(.caption))
                    }
                    Spacer()
                    Image(systemName: "chevron.forward")
                }.foregroundStyle(.white).padding(18)
                    .background(LinearGradient(colors: [Color(hex: "#123B38"), Color(hex: "#247566")], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 20))
            }.buttonStyle(.plain).accessibilityIdentifier("trip.resume")
                .onChange(of: navigation.showTrip, initial: true) { _, show in
                    guard opensFromLink, show else { return }
                    navigation.showTrip = false
                    if trips.presenter == nil { trips.presenter = tripOwner }
                }
                .sheet(isPresented: $showPro) { ProView() }
        }
    }
    private func name(_ id: String) -> String { model.station(id).map { settings.stationName($0) } ?? id }
}
