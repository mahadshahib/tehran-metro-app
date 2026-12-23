import SwiftUI
import UIKit
import MetroDomain

/// A self-contained itinerary that can be saved in Files or shared without a connection.
@MainActor enum JourneyPDF {
    static func create(_ plan: JourneyPlan, model: AppModel, settings: AppSettings) throws -> URL {
        let language = settings.language
        let footerName = ProCopy.text("Metro Hamrah", "مترو همراه", language)
        func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, language) }
        func name(_ id: StationID) -> String { model.station(id).map { settings.stationName($0) } ?? id }
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 40
        let width = page.width - margin * 2
        let renderer = UIGraphicsPDFRenderer(bounds: page, format: UIGraphicsPDFRendererFormat())
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("MetroItineraries", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("Metro-Journey-" + UUID().uuidString.prefix(8) + ".pdf")
        try renderer.writePDF(to: url) { context in
            var y: CGFloat = margin
            var pageNumber = 0
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = language == .farsi ? .right : .left
            paragraph.baseWritingDirection = language == .farsi ? .rightToLeft : .leftToRight
            paragraph.lineSpacing = 4
            func attributes(_ size: CGFloat, _ bold: Bool, _ color: UIColor) -> [NSAttributedString.Key: Any] {
                let fontName = bold ? "YekanBakh-Bold" : "YekanBakh-Regular"
                return [.font: UIFont(name: fontName, size: size) ?? UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular),
                        .foregroundColor: color, .paragraphStyle: paragraph]
            }
            func newPage() {
                context.beginPage(); pageNumber += 1; y = margin
                UIColor.white.setFill(); context.cgContext.fill(page)
                let footer = NSAttributedString(string: footerName + " · " + Numerals.string(pageNumber, language: language), attributes: attributes(9, false, .darkGray))
                footer.draw(in: CGRect(x: margin, y: page.height - 35, width: width, height: 20))
            }
            func text(_ value: String, size: CGFloat = 12, bold: Bool = false, color: UIColor = .black, space: CGFloat = 9) {
                let attributed = NSAttributedString(string: value, attributes: attributes(size, bold, color))
                let height = ceil(attributed.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
                if y + height > page.height - 65 { newPage() }
                attributed.draw(with: CGRect(x: margin, y: y, width: width, height: height + 2), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                y += height + space
            }
            newPage()
            text(t("Your journey", "راهنمای سفر شما"), size: 24, bold: true, color: UIColor(red: 0.07, green: 0.23, blue: 0.22, alpha: 1))
            text(name(plan.origin) + language.arrow + name(plan.destination), size: 18, bold: true)
            if let via = plan.via { text(t("Stopover: ", "توقف در ") + name(via) + " · " + Numerals.minutes(plan.stopoverMinutes, language: language)) }
            text("≈ " + Numerals.minutes(plan.totalMinutes, language: language) + " · " + Loc.stopsLabel(plan.totalStops, language: language) + " · " + Loc.transfersLabel(plan.transferCount, language: language), bold: true)
            text(t("Travel times are estimates. This is not a timetable or live service report. Walking to the station and extra waiting may take longer.", "زمان سفر تخمینی است؛ این راهنما جدول حرکت یا گزارش زنده وضعیت خطوط نیست. پیاده‌روی تا ایستگاه و انتظار بیشتر می‌تواند سفر را طولانی‌تر کند."), size: 10, color: .darkGray, space: 18)
            for (rideIndex, ride) in plan.rides.enumerated() {
                if plan.rides.count > 1 { text(t("Ride ", "بخش ") + Numerals.string(rideIndex + 1, language: language), size: 16, bold: true) }
                if let note = RouteFormatter.infrequentTrainNote(ride, model: model, language: language) { text(note, size: 11, bold: true, color: UIColor(red: 0.7, green: 0.33, blue: 0, alpha: 1), space: 14) }
                for leg in ride.legs {
                    text(Loc.lineName(leg.line, language: language) + " · " + Loc.toward.string(for: language) + " " + name(leg.towardTerminal), size: 14, bold: true)
                    text(name(leg.from) + language.arrow + name(leg.to) + " · " + Loc.stopsLabel(leg.stopCount, language: language), size: 12)
                    for (index, station) in leg.stations.enumerated() {
                        text(Numerals.string(index + 1, language: language) + ". " + name(station)
                             + (model.station(station)?.isInService == false ? " · " + t("Closed; the train does not stop", "بسته است؛ قطار توقف نمی‌کند") : ""), size: 11, space: 5)
                    }
                    y += 10
                }
                if rideIndex < plan.rides.count - 1 { text(t("Planned stopover: ", "توقف برنامه‌ریزی‌شده: ") + Numerals.minutes(plan.stopoverMinutes, language: language), size: 12, bold: true, space: 18) }
            }
            text(t("Created: ", "زمان تهیه: ") + Date.now.formatted(Date.FormatStyle(locale: settings.language.swiftUILocale, calendar: settings.language.calendar).year().month().day().hour().minute()), size: 9, color: .darkGray)
            if let source = model.activeNetwork {
                text(source.license + "\n" + source.sourceURL, size: 9, color: .darkGray)
            } else {
                text("Network data · ODbL-1.0\nhttps://github.com/mahadshahib/tehran-metro-app", size: 9, color: .darkGray)
            }
            if let link = JourneyLink(networkID: model.activeNetworkID, origin: plan.origin, destination: plan.destination, via: plan.via, stopoverMinutes: plan.stopoverMinutes, mode: plan.mode).url {
                text(t("Open in Metro: ", "بازکردن در مترو: ") + link.absoluteString, size: 8, color: .darkGray)
            }
        }
        return url
    }
}

struct ExportJourneyButton: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    let plan: JourneyPlan
    @State private var export: File?
    @State private var error = false
    var body: some View {
        Button {
            do { export = File(url: try JourneyPDF.create(plan, model: model, settings: settings)) } catch { self.error = true }
        } label: {
            Label(ProCopy.text("Save offline itinerary as PDF", "ذخیره راهنمای سفر به‌صورت PDF", settings.language), systemImage: "doc.richtext")
        }.font(.app(.subheadline))
            .sheet(item: $export) { file in ActivitySheet(items: [file.url]) }
            .alert(ProCopy.text("Could not export this journey", "خروجی سفر آماده نشد", settings.language), isPresented: $error) {
                Button(ProCopy.text("OK", "باشه", settings.language), role: .cancel) {}
            }
    }
    private struct File: Identifiable { let url: URL; var id: String { url.path } }
}
