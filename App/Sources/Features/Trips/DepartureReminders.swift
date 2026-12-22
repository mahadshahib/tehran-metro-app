import Foundation
import SwiftUI
import Observation
import UserNotifications
import CryptoKit
import MetroDomain

@MainActor @Observable final class DepartureReminders {
    struct Reminder: Identifiable {
        let id: String
        let date: Date
        let title: String
    }
    private(set) var scheduled: [Reminder] = []
    private(set) var busy = false
    var message: String?
    private let center = UNUserNotificationCenter.current()
    private let prefix = "metro.departure."
    func date(for link: JourneyLink) -> Date? { scheduled.first { $0.id == identifier(link) }?.date }
    func refresh() async {
        let requests = await center.pendingNotificationRequests()
        scheduled = requests.compactMap { request in
            guard request.identifier.hasPrefix(prefix), let trigger = request.trigger as? UNCalendarNotificationTrigger, let date = trigger.nextTriggerDate() else { return nil }
            return Reminder(id: request.identifier, date: date, title: request.content.title)
        }.sorted { $0.date < $1.date }
    }
    func schedule(link: JourneyLink, departure: Date, destination: String, language: AppLanguage) async {
        guard !busy else { return }
        guard departure.timeIntervalSinceNow >= 5 else {
            message = ProCopy.text("Choose an arrival time with a future departure.", "زمان رسیدن را طوری انتخاب کنید که زمان حرکت هنوز نرسیده باشد.", language); return
        }
        busy = true; defer { busy = false }
        do {
            let allowed = try await center.requestAuthorization(options: [.alert, .sound])
            guard allowed else {
                message = ProCopy.text("Enable notifications for Metro in system Settings to receive departure reminders.", "برای یادآوری زمان حرکت، اعلان‌های مترو را در تنظیمات دستگاه فعال کنید.", language); return
            }
            await refresh()
            let id = identifier(link)
            guard scheduled.count < 20 || scheduled.contains(where: { $0.id == id }) else {
                message = ProCopy.text("Remove an old reminder before adding more.", "پیش از افزودن یادآوری، یکی از یادآوری‌های قبلی را حذف کنید.", language); return
            }
            let content = UNMutableNotificationContent()
            content.title = ProCopy.text("Time to leave for ", "زمان حرکت به‌سمت ", language) + destination
            content.body = ProCopy.text("Your planned departure time has arrived. Open Metro for directions. Times are estimates.", "زمان حرکت برنامه‌ریزی‌شده شما رسید. برای دیدن مسیر مترو را باز کنید. زمان‌ها تقریبی هستند.", language)
            content.sound = .default
            content.userInfo = ["journeyURL": link.url?.absoluteString ?? ""]
            var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: departure)
            components.timeZone = .current
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)))
            await refresh()
            message = ProCopy.text("Departure reminder saved on this device.", "یادآوری حرکت در این دستگاه ذخیره شد.", language)
        } catch { message = ProCopy.text("Could not schedule a reminder. Please try again.", "یادآوری ثبت نشد. دوباره تلاش کنید.", language) }
    }
    func remove(_ link: JourneyLink) { remove(identifier(link)); message = nil }
    func remove(_ id: String) { center.removePendingNotificationRequests(withIdentifiers: [id]); scheduled.removeAll { $0.id == id } }
    private func identifier(_ link: JourneyLink) -> String {
        let key = link.networkID + "|" + link.origin + "|" + (link.via ?? "") + "|" + link.destination
        return prefix + SHA256.hash(data: Data(key.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}

struct DepartureRemindersView: View {
    @Environment(DepartureReminders.self) private var reminders
    @Environment(AppSettings.self) private var settings
    var body: some View {
        List {
            if reminders.scheduled.isEmpty {
                EmptyStateView(systemImage: "bell.badge", message: ProCopy.text("No departure reminders", "یادآوری حرکتی ثبت نشده", settings.language), description: ProCopy.text("Set an arrival time in a journey's Pro tools, then add a departure reminder.", "در ابزارهای پروِ سفر، زمان رسیدن را تعیین و یادآوری حرکت را اضافه کنید.", settings.language))
            }
            ForEach(reminders.scheduled) { reminder in
                VStack(alignment: .leading, spacing: 8) {
                    Text(reminder.title).font(.app(.headline))
                    Text(reminder.date, format: Date.FormatStyle(locale: settings.language.swiftUILocale, calendar: settings.language.calendar).month().day().hour().minute()).font(.app(.subheadline)).foregroundStyle(.secondary)
                }.padding(.vertical, 6)
            }.onDelete { offsets in for id in offsets.map({ reminders.scheduled[$0].id }) { reminders.remove(id) } }
            Text(ProCopy.text("Local notifications use your estimated departure time and do not monitor live train service. System notification settings control delivery.", "اعلان محلی بر اساس زمان حرکت تخمینی است و وضعیت زنده قطارها را بررسی نمی‌کند. تنظیمات اعلان دستگاه روی تحویل یادآوری اثر دارد.", settings.language))
                .font(.app(.caption)).foregroundStyle(.secondary)
        }.navigationTitle(ProCopy.text("Departure reminders", "یادآوری حرکت", settings.language))
            .task { await reminders.refresh() }
    }
}
