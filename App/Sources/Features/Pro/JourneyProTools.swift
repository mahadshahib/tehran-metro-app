import SwiftUI
import MetroDomain

struct JourneyProTools: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SubscriptionStore.self) private var subscription
    @Environment(DepartureReminders.self) private var reminders
    let plan: JourneyPlan
    var excludedLines: Set<LineID> = []
    let select: (RouteMode) -> Void
    @State private var showPro = false
    @State private var opened = Date.now
    @State private var chosenArrival: Date?
    @State private var buffer = 5
    private var lang: AppLanguage { settings.language }
    /// Until the rider picks a time: reachable for this trip's length, leaving in 15 minutes.
    private var arrival: Date { chosenArrival ?? opened.addingTimeInterval(plan.totalSeconds + Double(buffer) * 60 + 900) }
    private func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, lang) }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Label(t("Make this trip easier", "این سفر را آسوده‌تر کنید"), systemImage: "sparkles").font(.app(.headline))
                    Spacer()
                    Text("PRO").font(.app(.caption2, weight: .bold)).padding(.horizontal, 8).padding(.vertical, 4).background(Color.accentColor.opacity(0.12), in: Capsule())
                }
                if subscription.isPro {
                    comparison
                    if let alternate = try? model.engine.plan(from: plan.origin, to: plan.destination, via: plan.via, stopoverMinutes: plan.stopoverMinutes,
                                                               mode: plan.mode == .fewestStops ? .fewestTransfers : .fewestStops, excludingLines: excludedLines),
                       alternate.rides.map(\.legs) == plan.rides.map(\.legs) {
                        Text(t("Some options share the same route for this journey.", "بعضی گزینه‌ها در این سفر مسیر یکسانی دارند."))
                            .font(.app(.caption)).foregroundStyle(.secondary)
                    }
                    Divider()
                    DatePicker(t("Arrive by", "زمان رسیدن"), selection: Binding(get: { arrival }, set: { chosenArrival = $0 }), in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                        .font(.app(.subheadline))
                    Stepper(value: $buffer, in: 0...30, step: 5) {
                        Text(t("Buffer: ", "حاشیه اطمینان: ") + Numerals.minutes(buffer, language: lang)).font(.app(.subheadline))
                    }
                    let departure = plan.suggestedDeparture(arrivingAt: arrival, bufferMinutes: buffer)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(t("Suggested departure", "زمان حرکت پیشنهادی")).font(.app(.caption)).foregroundStyle(.secondary)
                        Text(departure, format: .dateTime.hour().minute().locale(lang.swiftUILocale)).font(.app(.title2, weight: .bold))
                        if departure < .now {
                            Label(t("Leave now; this arrival target may be too soon.", "همین حالا حرکت کنید؛ شاید به زمان انتخاب‌شده نرسید."), systemImage: "exclamationmark.clock")
                                .font(.app(.footnote)).foregroundStyle(.warning)
                        }
                    }
                    reminderControls(departure: departure)
                    Text(t("Approximate ride and transfer time plus your buffer. Add walking time and allow for train waits; no timetable is available.", "زمان تقریبی سفر و تعویض خط به‌اضافه حاشیه اطمینان شما. زمان پیاده‌روی و انتظار قطار را هم در نظر بگیرید؛ جدول حرکت در دسترس نیست."))
                        .font(.app(.caption)).foregroundStyle(.secondary)
                } else {
                    Text(t("Compare routes, plan your departure and follow every stop offline.", "مسیرها را مقایسه کنید، زمان حرکت را بدانید و سفر را ایستگاه‌به‌ایستگاه آفلاین دنبال کنید."))
                        .font(.app(.subheadline)).foregroundStyle(.secondary)
                    Button { showPro = true } label: {
                        Label(t("Explore Metro Pro", "آشنایی با مترو پرو"), systemImage: "arrow.forward.circle.fill").frame(maxWidth: .infinity)
                    }.buttonStyle(.bordered).accessibilityIdentifier("journey.explorePro")
                }
            }.metroCard()
        }.sheet(isPresented: $showPro) { ProView() }
    }
    private func reminderControls(departure: Date) -> some View {
        let link = JourneyLink(networkID: model.activeNetworkID, origin: plan.origin, destination: plan.destination, via: plan.via,
                               stopoverMinutes: plan.stopoverMinutes, mode: plan.mode)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                Task { await reminders.schedule(link: link, departure: departure, destination: model.station(plan.destination).map { settings.stationName($0) } ?? plan.destination, language: lang) }
            } label: { Label(t("Remind me when to leave", "زمان حرکت یادآوری کن"), systemImage: "bell.badge") }
                .disabled(departure.timeIntervalSinceNow < 5 || reminders.busy)
            if let scheduled = reminders.date(for: link) {
                Text(t("Reminder: ", "یادآوری: ") + scheduled.formatted(Date.FormatStyle(locale: lang.swiftUILocale, calendar: lang.calendar).month().day().hour().minute()))
                    .font(.app(.caption)).foregroundStyle(.secondary)
            }
            if let message = reminders.message { Text(message).font(.app(.caption)).foregroundStyle(.secondary) }
        }.task { await reminders.refresh() }
    }

    private var comparison: some View {
        VStack(spacing: 10) {
            ForEach(RouteMode.allCases, id: \.self) { mode in
                if let option = try? model.engine.plan(from: plan.origin, to: plan.destination, via: plan.via, stopoverMinutes: plan.stopoverMinutes, mode: mode, excludingLines: excludedLines) {
                    Button { select(mode); Haptics.selection() } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: mode == plan.mode ? "checkmark.circle.fill" : "circle").foregroundStyle(mode == plan.mode ? Color.accentColor : Color.secondary).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(mode == .fastestEstimated ? t("Quickest estimate", "کمترین زمان تخمینی") : (mode == .fewestTransfers ? Loc.fewestTransfers : Loc.fewestStops).string(for: lang)).font(.app(.subheadline, weight: .semibold))
                                Text("\(Loc.stopsLabel(option.totalStops, language: lang)) · \(Loc.transfersLabel(option.transferCount, language: lang))")
                                    .font(.app(.caption)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("≈ " + Numerals.minutes(option.totalMinutes, language: lang)).font(.app(.subheadline, weight: .bold))
                        }.foregroundStyle(.primary).padding(12)
                            .background(mode == plan.mode ? Color.accentColor.opacity(0.08) : Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain).accessibilityAddTraits(mode == plan.mode ? .isSelected : [])
                }
            }
        }
    }
}

/// Sits above the station list, so starting the trip never means scrolling past the whole route.
struct StartTripButton: View {
    @Environment(AppSettings.self) private var settings
    @Environment(TripStore.self) private var trips
    @Environment(\.tripOwner) private var tripOwner
    let plan: JourneyPlan
    var body: some View {
        Button { trips.requestStart(plan, from: tripOwner) } label: {
            Label(ProCopy.text("Start guided trip", "شروع سفر همراه", settings.language), systemImage: "play.fill").font(.app(.headline)).frame(maxWidth: .infinity).padding(.vertical, 8)
        }.buttonStyle(.borderedProminent).accessibilityIdentifier("journey.startTrip")
    }
}
