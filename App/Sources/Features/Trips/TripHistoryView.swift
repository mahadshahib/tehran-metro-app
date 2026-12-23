import SwiftUI
import MetroDomain

struct TripHistoryView: View {
    @Environment(TripStore.self) private var trips
    @Environment(AppSettings.self) private var settings
    @Environment(AppModel.self) private var model
    @Environment(SubscriptionStore.self) private var subscription
    @State private var clear = false
    @State private var replayError = false
    private var lang: AppLanguage { settings.language }
    private func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, lang) }
    private func name(_ id: String) -> String { model.station(id).map { settings.stationName($0) } ?? id }
    private var visibleHistory: [CompletedTrip] { trips.history.filter { model.canDisplay($0.plan) } }
    private var monthTrips: [CompletedTrip] {
        visibleHistory.filter { lang.calendar.isDate($0.completedAt, equalTo: .now, toGranularity: .month) }
    }
    var body: some View {
        List {
            if trips.active != nil { Section { ResumeTripBanner().listRowInsets(EdgeInsets()) } }
            Section(header: SectionHeaderLabel(t("This month", "این ماه"))) {
                HStack {
                    metric(Numerals.string(monthTrips.count, language: lang), t("Trips", "سفر"))
                    metric(Numerals.string(monthTrips.reduce(0) { $0 + $1.plan.totalStops }, language: lang), t("Stops", "ایستگاه"))
                    metric(Numerals.minutes(monthTrips.reduce(0) { $0 + $1.elapsedMinutes }, language: lang), t("Recorded time", "زمان ثبت‌شده"))
                }.padding(.vertical, 8)
                Text(t("Summaries include the last 100 completed guided trips stored on this device. Time is measured between starting and finishing a trip.", "خلاصه بر اساس ۱۰۰ سفر همراه اخیر ذخیره‌شده در این دستگاه است. زمان از شروع تا پایان ثبت‌شده سفر محاسبه می‌شود."))
                    .font(.app(.caption)).foregroundStyle(.secondary)
            }
            Section(header: SectionHeaderLabel(t("Completed journeys", "سفرهای انجام‌شده"))) {
                if visibleHistory.isEmpty {
                    EmptyStateView(systemImage: "tram.fill", message: t("Your journeys start here", "سفرهای شما از اینجا شروع می‌شوند"), description: t("Complete a guided trip to build your personal travel history.", "با پایان یک سفر همراه، سابقه سفر شما اینجا ثبت می‌شود."))
                }
                ForEach(visibleHistory) { trip in
                    NavigationLink { detail(trip) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(name(trip.plan.origin) + lang.arrow + name(trip.plan.destination)).font(.app(.headline))
                            if let via = trip.plan.via { Text(t("Via ", "توقف در ") + name(via)).font(.app(.caption)).foregroundStyle(.secondary) }
                            Text(trip.completedAt, format: Date.FormatStyle(locale: lang.swiftUILocale, calendar: lang.calendar).month().day().hour().minute()).font(.app(.caption)).foregroundStyle(.secondary)
                            Text(Loc.stopsLabel(trip.plan.totalStops, language: lang) + " · " + Numerals.minutes(trip.elapsedMinutes, language: lang)).font(.app(.caption))
                        }.padding(.vertical, 4)
                    }
                }.onDelete { offsets in trips.deleteHistory(Set(offsets.map { visibleHistory[$0].id })) }
            }
        }.navigationTitle(t("My journeys", "سفرهای من"))
            .toolbar { if !trips.history.isEmpty { Button(role: .destructive) { clear = true } label: { Image(systemName: "trash") }.accessibilityLabel(t("Clear travel history", "پاک‌کردن سابقه سفر")) } }
            .confirmationDialog(t("Clear all completed trips?", "همه سفرهای ثبت‌شده پاک شوند؟"), isPresented: $clear, titleVisibility: .visible) {
                Button(t("Clear history", "پاک‌کردن سابقه"), role: .destructive) { trips.clearHistory() }
            }
    }
    private func metric(_ value: String, _ label: String) -> some View {
        VStack(spacing: 6) { Text(value).font(.app(.title3, weight: .bold)); Text(label).font(.app(.caption)).foregroundStyle(.secondary) }.frame(maxWidth: .infinity)
    }
    private func detail(_ trip: CompletedTrip) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(name(trip.plan.origin) + lang.arrow + name(trip.plan.destination)).font(.app(.title2, weight: .bold))
                Label(t("Recorded duration: ", "مدت ثبت‌شده: ") + Numerals.minutes(trip.elapsedMinutes, language: lang), systemImage: "clock")
                ForEach(Array(trip.plan.rides.enumerated()), id: \.offset) { _, route in RouteResultView(route: route) }
                TravelAgainButtons(plan: trip.plan, failed: $replayError)
                ShareLink(item: RouteFormatter.shareText(trip.plan, model: model, settings: settings)) {
                    Label(t("Share journey", "اشتراک‌گذاری سفر"), systemImage: "square.and.arrow.up")
                }
                ExportJourneyButton(plan: trip.plan)
                Text(t("Historical route. Check current station availability before travelling again.", "این مسیر مربوط به سفر گذشته است. پیش از سفر دوباره، وضعیت ایستگاه‌ها را بررسی کنید."))
                    .font(.app(.caption)).foregroundStyle(.secondary)
            }.padding(20)
        }.background(Color(.systemGroupedBackground)).navigationTitle(t("Journey details", "جزئیات سفر"))
            .tripPresentation()   // the list behind this page cannot present over it
            .alert(t("This journey is unavailable", "این سفر در دسترس نیست"), isPresented: $replayError) {
                Button(t("OK", "باشه"), role: .cancel) {}
            } message: { Text(t("A station may no longer be in service. Plan a new journey using the current network.", "ممکن است ایستگاهی از سرویس خارج شده باشد. با شبکه فعلی مسیر جدیدی انتخاب کنید.")) }
    }
}

/// Its own view, so the trip opens from the details page it sits on.
private struct TravelAgainButtons: View {
    @Environment(TripStore.self) private var trips
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SubscriptionStore.self) private var subscription
    @Environment(\.tripOwner) private var tripOwner
    let plan: JourneyPlan
    @Binding var failed: Bool

    var body: some View {
        let lang = settings.language
        Button { travel(from: plan.origin, to: plan.destination) } label: {
            Label(ProCopy.text("Travel this journey again", "تکرار این سفر", lang), systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
        }.buttonStyle(.borderedProminent)
        if plan.origin != plan.destination {
            Button { travel(from: plan.destination, to: plan.origin) } label: {
                Label(ProCopy.text("Travel back", "سفر برگشت", lang) + " · " + (model.station(plan.origin).map { settings.stationName($0) } ?? plan.origin),
                      systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity)
            }.buttonStyle(.bordered).accessibilityIdentifier("trip.travelBack")
        }
    }
    /// Plans on today's network: stations may have opened or closed since the saved trip.
    private func travel(from origin: StationID, to destination: StationID) {
        guard subscription.isPro else { subscription.showPaywall = true; return }
        guard let updated = try? model.engine.plan(from: origin, to: destination, via: plan.via, stopoverMinutes: plan.stopoverMinutes, mode: plan.mode)
        else { failed = true; return }
        trips.requestStart(updated, from: tripOwner)
    }
}
