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
    /// Until the rider picks a time: reachable for this trip's length, leaving within 15 minutes. Moves on when that time passes.
    private func arrival(now: Date) -> Date {
        let quarters = max(0, (now.timeIntervalSince(opened) / 900).rounded(.down))
        return chosenArrival ?? opened.addingTimeInterval((quarters + 1) * 900 + plan.totalSeconds + Double(buffer) * 60)
    }
    private func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, lang) }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let now = context.date, arrival = arrival(now: now)
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Label(t("Make this trip easier", "این سفر را آسوده‌تر کنید"), systemImage: "sparkles").font(.app(.headline))
                    Spacer()
                    Text("PRO").font(.app(.caption2, weight: .bold)).padding(.horizontal, 8).padding(.vertical, 4).background(Color.accentColor.opacity(0.12), in: Capsule())
                }
                if subscription.isPro {
                    comparison
                    Divider()
                    DatePicker(t("Arrive by", "زمان رسیدن"), selection: Binding(get: { arrival }, set: { chosenArrival = $0 }), in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                        .font(.app(.subheadline))
                    Stepper(value: $buffer, in: 0...30, step: 5) {
                        Text(t("Buffer: ", "حاشیه اطمینان: ") + Numerals.minutes(buffer, language: lang)).font(.app(.subheadline))
                    }
                    let departure = plan.suggestedDeparture(arrivingAt: arrival, bufferMinutes: buffer)
                    let late = departure < now
                    VStack(alignment: .leading, spacing: 5) {
                        Text(t("Suggested departure", "زمان حرکت پیشنهادی")).font(.app(.caption)).foregroundStyle(.secondary)
                        Text(late ? t("Now", "همین حالا") : Numerals.clock(departure, language: lang)).font(.app(.title2, weight: .bold))
                        if late {
                            Label(lateNote(arriving: now.addingTimeInterval(plan.totalSeconds), target: arrival), systemImage: "clock.badge.exclamationmark")
                                .font(.app(.footnote)).foregroundStyle(.warning)
                        } else if !Calendar.current.isDate(departure, inSameDayAs: now) {
                            Text(departure, format: Date.FormatStyle(locale: lang.swiftUILocale, calendar: lang.calendar).weekday(.wide).month().day())
                                .font(.app(.footnote)).foregroundStyle(.secondary)
                        }
                    }.accessibilityElement(children: .combine).accessibilityIdentifier("journey.departure")
                    ServiceHoursNote(departure: max(now, departure), seconds: plan.totalSeconds)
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
    private func lateNote(arriving: Date, target: Date) -> String {
        let minutes = Int((arriving.timeIntervalSince(target) / 60).rounded(.up))
        let arrival = t("You would arrive ", "رسیدن شما ") + Numerals.approximateClock(arriving, language: lang)
        return minutes > 0 ? arrival + t(", about ", "؛ حدود ") + Numerals.minutes(minutes, language: lang) + t(" late.", " دیرتر.")
            : arrival + t(", with less than your buffer to spare.", "؛ کمتر از حاشیه اطمینان وقت دارید.")
    }
    private func reminderControls(departure: Date) -> some View {
        let link = JourneyLink(networkID: model.activeNetworkID, origin: plan.origin, destination: plan.destination, via: plan.via,
                               stopoverMinutes: plan.stopoverMinutes, mode: plan.mode)
        return VStack(alignment: .leading, spacing: 8) {
            Menu {
                ForEach(DepartureReminders.Repeat.allCases, id: \.self) { repeats in
                    Button(repeats.title(lang)) {
                        Task { await reminders.schedule(link: link, departure: departure, destination: model.station(plan.destination).map { settings.stationName($0) } ?? plan.destination, repeats: repeats, language: lang) }
                    }
                }
            } label: { Label(t("Remind me when to leave", "زمان حرکت یادآوری کن"), systemImage: "bell.badge") }
                .disabled(departure.timeIntervalSinceNow < 5 || reminders.busy)
            if let scheduled = reminders.reminder(for: link) {
                HStack {
                    Text(t("Reminder: ", "یادآوری: ") + scheduled.when(lang))
                        .font(.app(.caption)).foregroundStyle(.secondary)
                    Spacer()
                    Button(t("Cancel reminder", "لغو یادآوری")) { reminders.remove(link) }.font(.app(.caption)).accessibilityIdentifier("journey.cancelReminder")
                }
            }
            if let message = reminders.message { Text(message).font(.app(.caption)).foregroundStyle(.secondary) }
        }.task(id: link) { reminders.message = nil; await reminders.refresh() }
    }

    /// Modes that lead to the same trains are one option, not several identical ones.
    private var options: [(plan: JourneyPlan, modes: [RouteMode])] {
        var result: [(plan: JourneyPlan, modes: [RouteMode])] = []
        for mode in RouteMode.allCases {
            guard let option = try? model.engine.plan(from: plan.origin, to: plan.destination, via: plan.via, stopoverMinutes: plan.stopoverMinutes, mode: mode, excludingLines: excludedLines) else { continue }
            if let same = result.firstIndex(where: { $0.plan.rides.map(\.legs) == option.rides.map(\.legs) }) { result[same].modes.append(mode) }
            else { result.append((option, [mode])) }
        }
        return result
    }
    private func title(_ mode: RouteMode) -> String {
        switch mode {
        case .fastestEstimated: t("Quickest estimate", "کمترین زمان تخمینی")
        case .fewestTransfers: Loc.fewestTransfers.string(for: lang)
        case .fewestStops: Loc.fewestStops.string(for: lang)
        }
    }

    @ViewBuilder private var comparison: some View {
        let options = options
        if options.count == 1 {
            Label(t("This route has the fewest changes and stops, and the shortest estimated time.", "این مسیر کمترین تعویض، کمترین ایستگاه و کمترین زمان تخمینی را دارد."), systemImage: "checkmark.circle.fill")
                .font(.app(.subheadline)).foregroundStyle(.secondary)
        } else {
            VStack(spacing: 10) {
                ForEach(options, id: \.modes) { option in
                    let selected = option.modes.contains(plan.mode)
                    Button { if !selected { select(option.modes[0]); Haptics.selection() } } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle").foregroundStyle(selected ? Color.accentColor : Color.secondary).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(option.modes.map(title).joined(separator: " · ")).font(.app(.subheadline, weight: .semibold))
                                Text("\(Loc.stopsLabel(option.plan.totalStops, language: lang)) · \(Loc.transfersLabel(option.plan.transferCount, language: lang))")
                                    .font(.app(.caption)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("≈ " + Numerals.minutes(option.plan.totalMinutes, language: lang)).font(.app(.subheadline, weight: .bold))
                        }.foregroundStyle(.primary).padding(12)
                            .background(selected ? Color.accentColor.opacity(0.08) : Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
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
