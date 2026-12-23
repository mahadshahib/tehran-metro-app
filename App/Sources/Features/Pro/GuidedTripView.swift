import SwiftUI
import UserNotifications
import MetroDomain

struct GuidedTripView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SubscriptionStore.self) private var subscription
    @Environment(TripStore.self) private var trips
    @Environment(\.dismiss) private var dismiss
    @State private var confirmEnd = false
    @State private var showStops = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var alertsDenied = false
    @State private var showMap = false
    private var lang: AppLanguage { settings.language }
    private func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, lang) }
    private func name(_ id: StationID) -> String { model.station(id).map { settings.stationName($0) } ?? id }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let session = trips.active { content(session).padding(20) }
            }.safeAreaInset(edge: .bottom) {
                // Pinned: a long station name or large text must never push the main action off the screen.
                if let session = trips.active { mainAction(session).padding(.horizontal, 20).padding(.vertical, 10).background(.bar) }
            }.background(Color(.systemGroupedBackground))
                .navigationTitle(t("Your journey", "سفر شما")).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(t("Minimize", "کوچک‌کردن")) { dismiss() } }
                    ToolbarItem(placement: .topBarTrailing) { Button(t("End", "پایان")) { confirmEnd = true } }
                }
                .confirmationDialog(t("End this guided trip?", "سفر همراه پایان یابد؟"), isPresented: $confirmEnd, titleVisibility: .visible) {
                    if trips.active?.isAtDestination == true {
                        Button(t("Finish and save trip", "پایان و ثبت سفر")) { trips.finish() }
                    }
                    Button(t("Discard this trip", "حذف سفر در حال انجام"), role: .destructive) { trips.discard() }
                    Button(t("Keep travelling", "ادامه سفر"), role: .cancel) {}
                }
                .sheet(isPresented: $showMap) { if let plan = trips.active?.plan { JourneyMapView(plan: plan) } }
                .onChange(of: subscription.isPro) { _, active in if !active { dismiss() } }
                .onChange(of: trips.active) { _, _ in announceCurrent() }
                .onAppear { if !subscription.isPro { dismiss() } else { announceCurrent() } }
                .onDisappear { trips.silence() }
        }
    }

    private func content(_ session: TripSession) -> some View {
        @Bindable var trips = trips
        let stop = session.stop
        return VStack(spacing: 24) {
            HStack {
                Text(name(session.plan.origin) + lang.arrow + name(session.plan.destination)).font(.app(.subheadline, weight: .semibold)).lineLimit(2)
                Spacer()
                if session.plan.rides.count > 1 {
                    Text(t("Part ", "بخش ") + Numerals.string(session.rideIndex + 1, language: lang) + "/" + Numerals.string(session.plan.rides.count, language: lang)).font(.app(.caption))
                }
            }
            VStack(spacing: 16) {
                Image(systemName: session.isAtDestination ? "checkmark.circle.fill" : session.isAtRideEnd ? "cup.and.saucer.fill" : "tram.fill")
                    .font(.system(size: 48)).foregroundStyle(session.isAtDestination ? .success : Color(lineHex: model.line(stop.line)?.colorHex ?? "#247566"))
                Text(session.isAtDestination ? t("You have arrived", "به مقصد رسیدید") : session.isAtRideEnd ? t("Your stopover", "توقف بین راه") : t("Current station", "ایستگاه فعلی"))
                    .font(.app(.subheadline)).foregroundStyle(.secondary)
                Text(name(stop.stationID)).font(.app(.largeTitle, weight: .bold)).multilineTextAlignment(.center)
                if stop.transferTo != nil, let guidance = TripGuidance(session, model: model, settings: settings) {
                    Label(guidance.text, systemImage: guidance.icon)
                        .font(.app(.headline)).foregroundStyle(.warning).multilineTextAlignment(.center)
                }
                ProgressView(value: Double(session.completedStops), total: Double(max(1, session.plan.totalStops))).tint(.accentColor)
                Text(t("Stops remaining: ", "ایستگاه باقی‌مانده: ") + Numerals.string(session.remainingStops, language: lang))
                    .font(.app(.subheadline)).foregroundStyle(.secondary)
                if !session.isAtDestination {
                    TimelineView(minutes(of: session)) { context in
                        let arrival = session.expectedArrival(now: context.date)
                        // A stopover is spent by the clock; a ride only by reaching stations.
                        let left = session.isAtRideEnd ? arrival.timeIntervalSince(context.date)
                            : session.plan.remainingSeconds(rideIndex: session.rideIndex, stopIndex: session.stopIndex)
                        VStack(spacing: 16) {
                            Text("≈ " + Numerals.minutes(Int((left / 60).rounded(.up)), language: lang)).font(.app(.title3, weight: .semibold))
                            Text(t("Estimated time left · arriving about ", "زمان تقریبی باقی‌مانده · رسیدن حدود ") + Numerals.clock(arrival, language: lang))
                                .font(.app(.caption)).foregroundStyle(.secondary)
                        }
                    }
                }
            }.padding(24).frame(maxWidth: .infinity).background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 28))
            if !session.isAtDestination { nextStep(session) }
            if session.completedStops > 0 || session.rideIndex > 0 {
                Button(t("Go back one step", "بازگشت به مرحله قبل")) { trips.goBack(); Haptics.selection() }.font(.app(.subheadline))
            }
            Button { showMap = true } label: { Label(t("Journey map", "نقشه سفر"), systemImage: "map.fill").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
            VStack(spacing: 14) {
                Toggle(isOn: $trips.voiceEnabled) {
                    Label(t("Spoken guidance", "راهنمای صوتی"), systemImage: "speaker.wave.2.fill")
                }.font(.app(.subheadline)).onChange(of: trips.voiceEnabled) { _, enabled in if enabled { announceCurrent() } }
                Text(t("Uses system voices available on your device. Prompts play while the trip screen is open.", "از صداهای موجود در دستگاه استفاده می‌کند. راهنما هنگام باز بودن صفحه سفر پخش می‌شود."))
                    .font(.app(.caption)).foregroundStyle(.secondary)
                Toggle(isOn: Binding { trips.stopAlerts } set: { setStopAlerts($0) }) {
                    Label(t("Alert me before my stop", "پیش از ایستگاه خبرم کن"), systemImage: "bell.badge.fill")
                }.font(.app(.subheadline)).accessibilityIdentifier("trip.stopAlerts")
                    .task(id: scenePhase) {
                        // Notifications may have been turned off in Settings since the switch was set.
                        guard scenePhase == .active, trips.stopAlerts else { return }
                        alertsDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
                    }
                Text(alertsDenied ? t("Notifications are off for this app. Turn them on in iPhone Settings.", "اعلان‌های برنامه خاموش است. آن را از تنظیمات آیفون روشن کنید.")
                     : t("About one stop before you change trains or get off, even with the phone locked. It goes by estimated time, so a delayed train makes it early.",
                         "حدود یک ایستگاه پیش از تعویض یا پیاده شدن، حتی با گوشی قفل. بر اساس زمان تقریبی است؛ اگر قطار دیر کند، زودتر خبر می‌دهد."))
                    .font(.app(.caption)).foregroundStyle(alertsDenied ? .warning : .secondary).frame(maxWidth: .infinity, alignment: .leading)
                DisclosureGroup(t("All stops on this ride", "همه ایستگاه‌های این بخش"), isExpanded: $showStops) {
                    Text(t("Missed a few? Tap the station you are at.", "چند ایستگاه جا افتاد؟ روی ایستگاهی که در آن هستید بزنید."))
                        .font(.app(.caption)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                    ForEach(session.ride.journeyStops) { item in
                        Button { trips.move(toStop: item.id); Haptics.selection() } label: { HStack {
                            Image(systemName: item.id < session.stopIndex ? "checkmark.circle.fill" : item.id == session.stopIndex ? "location.circle.fill" : "circle")
                                .foregroundStyle(item.id <= session.stopIndex ? Color.accentColor : .secondary)
                            Text(name(item.stationID)).font(.app(.subheadline))
                            Spacer()
                            if item.transferTo != nil { Image(systemName: "arrow.triangle.swap").foregroundStyle(.warning) }
                        }.padding(.vertical, 6).contentShape(Rectangle()) }
                            .buttonStyle(.plain).accessibilityAddTraits(item.id == session.stopIndex ? .isSelected : [])
                    }
                }.font(.app(.subheadline))
            }.metroCard()
            Label(t("Manual progress · Saved automatically · Offline", "پیشرفت دستی · ذخیره خودکار · آفلاین"), systemImage: "hand.tap")
                .font(.app(.caption)).foregroundStyle(.secondary)
            Text(t("Confirm each stop yourself. You can minimize this screen or close the app and resume later. GPS is not used to follow your trip.", "رسیدن به هر ایستگاه را خودتان تأیید کنید. می‌توانید صفحه را کوچک کنید یا برنامه را ببندید و بعداً ادامه دهید. برای دنبال کردن سفر از GPS استفاده نمی‌شود."))
                .font(.app(.footnote)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }
    @ViewBuilder private func mainAction(_ session: TripSession) -> some View {
        if session.isAtDestination {
            Button { trips.finish(); Haptics.success() } label: {
                Label(t("Finish and save journey", "پایان و ثبت سفر"), systemImage: "checkmark.seal.fill").font(.app(.headline)).frame(maxWidth: .infinity).padding(.vertical, 12)
            }.buttonStyle(.borderedProminent).accessibilityIdentifier("trip.finish")
        } else {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { trips.advance() }
                if trips.active?.isAtDestination == true { Haptics.success() } else { Haptics.selection() }
            } label: {
                Label(session.isAtRideEnd ? t("Continue after stopover", "ادامه مسیر پس از توقف") : t("Reached next station", "به ایستگاه بعدی رسیدم"), systemImage: session.isAtRideEnd ? "play.fill" : "checkmark")
                    .font(.app(.headline)).frame(maxWidth: .infinity).padding(.vertical, 12)
            }.buttonStyle(.borderedProminent).accessibilityIdentifier("trip.nextStop")
        }
    }
    /// Ticks on whole minutes after the last confirmed stop, so a stopover ends exactly on one.
    private func minutes(of session: TripSession) -> PeriodicTimelineSchedule { .periodic(from: session.progressAt ?? .now, by: 60) }
    @ViewBuilder private func nextStep(_ session: TripSession) -> some View {
        if session.isAtRideEnd {
            if let ends = session.stopoverEnds {
                TimelineView(minutes(of: session)) { context in
                    if ends <= context.date, let guidance = TripGuidance(session, model: model, settings: settings, now: context.date) {
                        Label(guidance.text, systemImage: guidance.icon).font(.app(.headline)).foregroundStyle(.warning)
                    } else {
                        Text(t("Planned stopover: ", "توقف برنامه‌ریزی‌شده: ") + Numerals.minutes(session.plan.stopoverMinutes, language: lang)
                             + t(" · until ", " · تا ") + Numerals.approximateClock(ends, language: lang)).font(.app(.subheadline))
                    }
                }
            }
            if let leg = session.plan.rides.dropFirst(session.rideIndex + 1).first?.legs.first {
                HStack { LineBadge(lineID: leg.line); Text(Loc.toward.string(for: lang) + " " + name(leg.towardTerminal)).font(.app(.subheadline)) }
            }
        } else if let next = session.nextStop {
            VStack(spacing: 6) {
                Text(t("Next station", "ایستگاه بعدی")).font(.app(.caption)).foregroundStyle(.secondary)
                Text(name(next.stationID)).font(.app(.title2, weight: .semibold))
                if model.station(next.stationID)?.isInService == false {
                    Text(t("Closed; the train does not stop", "بسته است؛ قطار توقف نمی‌کند")).font(.app(.subheadline)).foregroundStyle(.warning)
                }
                if session.stop.transferTo == nil, let guidance = TripGuidance(session, model: model, settings: settings) {
                    Label(guidance.text, systemImage: guidance.icon).font(.app(.subheadline, weight: .semibold)).foregroundStyle(.warning)
                        .multilineTextAlignment(.center).accessibilityIdentifier("trip.nextAction")
                }
            }
        }
    }
    private func setStopAlerts(_ on: Bool) {
        guard on else { trips.stopAlerts = false; return }
        Task {
            let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true
            alertsDenied = !allowed
            trips.stopAlerts = allowed
        }
    }
    private func announceCurrent() {
        guard let session = trips.active else { return }
        var text = name(session.stop.stationID)
        if session.isAtDestination { text += ". " + t("You have arrived at your destination.", "به مقصد رسیدید.") }
        else if session.stop.transferTo != nil, let guidance = TripGuidance(session, model: model, settings: settings) { text += ". " + guidance.text }
        else if session.isAtRideEnd { text += ". " + t("Your planned stopover.", "محل توقف بین راه.") }
        else if let next = session.nextStop {
            text += ". " + t("Next station: ", "ایستگاه بعدی: ") + name(next.stationID)
            if let guidance = TripGuidance(session, model: model, settings: settings) { text += ". " + guidance.text }
        }
        trips.speak(text, language: lang)
    }
}
