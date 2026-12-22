import SwiftUI
import MetroDomain

/// Shown when a trip may start before the first train or end after the last one. Tehran only.
struct ServiceHoursNote: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    /// nil means leaving now.
    var departure: Date? = nil
    let seconds: Double
    var body: some View {
        if model.activeNetwork == nil {
            TimelineView(.everyMinute) { context in
                if ServiceHours.mayBeClosed(departing: departure ?? context.date, seconds: seconds) {
                    Label(ProCopy.text("The metro may be closed at that time. Trains usually run from 5:30 until 22:00 or 23:00, depending on the line.",
                                       "شاید مترو در این ساعت تعطیل باشد. قطارها معمولاً از ۵:۳۰ تا ۲۲ یا ۲۳ حرکت می‌کنند و این ساعت در هر خط فرق دارد.", settings.language), systemImage: "moon.zzz.fill")
                        .font(.app(.footnote)).foregroundStyle(.warning).frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("journey.hours")
                }
            }
        }
    }
}
