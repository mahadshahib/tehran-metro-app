import SwiftUI
import MetroDomain

struct RoutePreferencesView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    let excludedLines: Set<LineID>
    let onChange: (Set<LineID>) -> Void
    @State private var expanded = false
    private func t(_ en: String, _ fa: String) -> String { ProCopy.text(en, fa, settings.language) }
    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 12) {
                Text(t("Select any lines you want to avoid. This is your preference, not live service information.", "خطوطی را که نمی‌خواهید سوار شوید انتخاب کنید. این انتخاب شماست، نه اطلاعات زنده وضعیت خطوط."))
                    .font(.app(.caption)).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], alignment: .leading, spacing: 8) {
                    ForEach(model.network.lines.keys.sorted(), id: \.self) { id in
                        Button {
                            var lines = excludedLines
                            if lines.contains(id) { lines.remove(id) } else { lines.insert(id) }
                            onChange(lines); Haptics.selection()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: excludedLines.contains(id) ? "minus.circle.fill" : "circle")
                                LineBadge(lineID: id, compact: true)
                                Text(Loc.lineName(id, language: settings.language)).font(.app(.caption))
                            }.frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(excludedLines.contains(id) ? .warning : .primary)
                                .background(excludedLines.contains(id) ? Color.orange.opacity(0.10) : Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                        }.buttonStyle(.plain)
                            .accessibilityLabel(t("Avoid ", "پرهیز از ") + Loc.lineName(id, language: settings.language))
                            .accessibilityAddTraits(excludedLines.contains(id) ? .isSelected : [])
                    }
                }
                if !excludedLines.isEmpty {
                    Button(t("Allow all lines", "استفاده از همه خطوط")) { onChange([]) }.font(.app(.subheadline))
                }
            }.padding(.top, 12)
        } label: {
            HStack {
                Label(t("Route preferences", "تنظیمات مسیر"), systemImage: "slider.horizontal.3")
                Spacer()
                if !excludedLines.isEmpty {
                    Text(Numerals.string(excludedLines.count, language: settings.language)).foregroundStyle(.warning)
                }
            }.font(.app(.subheadline, weight: .semibold))
        }.metroCard()
    }
}
