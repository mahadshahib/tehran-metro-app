import Foundation

/// Tehran Metro's usual hours. Reports agree on 5:30 for the first trains; the last ones are given as 22:00 or
/// 23:00 depending on the line, so this only says a trip *may* fall outside service.
public enum ServiceHours {
    private static let opening = 5 * 60 + 30, earliestClosing = 22 * 60
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tehran") ?? .current
        return calendar
    }()

    public static func mayBeClosed(departing date: Date, seconds: Double) -> Bool {
        [date, date.addingTimeInterval(seconds)].contains {
            let time = calendar.dateComponents([.hour, .minute], from: $0)
            let minute = (time.hour ?? 0) * 60 + (time.minute ?? 0)
            return minute < opening || minute >= earliestClosing
        }
    }
}
