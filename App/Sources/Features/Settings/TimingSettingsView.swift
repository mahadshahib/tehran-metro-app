import SwiftUI
import MetroDomain

struct TimingSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @State private var stopSeconds = 120.0
    @State private var transferSeconds = 240.0
    @State private var saved = false
    private func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, settings.language) }
    var body: some View {
        Form {
            Section {
                Text(t("These assumptions power travel estimates, departure planning and the Pro quickest-estimate route. They are saved separately for each network.", "این فرض‌ها مبنای زمان تقریبی سفر، برنامه‌ریزی حرکت و مسیر کمترین زمان تخمینی پرو هستند و برای هر شبکه جدا ذخیره می‌شوند."))
                    .font(.app(.subheadline)).foregroundStyle(.secondary)
            }
            Section(header: SectionHeaderLabel(t("Per stop", "به‌ازای هر ایستگاه"))) {
                Stepper(value: $stopSeconds, in: 30...600, step: 30) {
                    Text(Numerals.string(Int(stopSeconds), language: settings.language) + t(" seconds", " ثانیه"))
                }
                Text(t("Include average movement and station dwell time. Stations far apart get extra time automatically.", "میانگین حرکت و توقف کوتاه در ایستگاه را در نظر بگیرید. برای ایستگاه‌های دور از هم، زمان بیشتری خودکار حساب می‌شود.")).font(.app(.caption)).foregroundStyle(.secondary)
            }
            Section(header: SectionHeaderLabel(t("Per transfer", "به‌ازای هر تعویض خط"))) {
                Stepper(value: $transferSeconds, in: 0...900, step: 60) {
                    Text(Numerals.string(Int(transferSeconds), language: settings.language) + t(" seconds", " ثانیه"))
                }
                Text(t("Include walking between platforms and an average wait for the next train or bus.", "پیاده‌روی بین سکوها و انتظار میانگین قطار یا اتوبوس بعدی را در نظر بگیرید.")).font(.app(.caption)).foregroundStyle(.secondary)
            }
            Section {
                Button(t("Apply to this network", "اعمال برای این شبکه")) {
                    model.updateTiming(RouteTiming(secondsPerStop: stopSeconds, secondsPerTransfer: transferSeconds))
                    saved = true; Haptics.success()
                }
                Button(t("Restore default assumptions", "بازگردانی فرض‌های پیش‌فرض")) { stopSeconds = 120; transferSeconds = 240; saved = false }
                if saved { Label(t("Saved", "ذخیره شد"), systemImage: "checkmark.circle.fill").foregroundStyle(.success) }
                Text(t("These are estimates, not operator timetables. Traffic, waiting and disruptions can make actual journeys longer. Existing reminders keep their scheduled time; reschedule them after changing these assumptions.", "این زمان‌ها تخمینی هستند، نه جدول حرکت بهره‌بردار. ترافیک، انتظار و اختلال می‌تواند سفر را طولانی‌تر کند. زمان یادآوری‌های قبلی تغییر نمی‌کند؛ پس از تغییر فرض‌ها دوباره آن‌ها را تنظیم کنید."))
                    .font(.app(.footnote)).foregroundStyle(.secondary)
            }
        }.navigationTitle(t("Travel time assumptions", "فرض‌های زمان سفر"))
            .onAppear { stopSeconds = min(600, max(30, model.timing.secondsPerStop)); transferSeconds = min(900, max(0, model.timing.secondsPerTransfer)) }
            .onChange(of: stopSeconds) { _, _ in saved = false }
            .onChange(of: transferSeconds) { _, _ in saved = false }
    }
}
