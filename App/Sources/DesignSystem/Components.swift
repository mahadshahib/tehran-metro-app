import SwiftUI
import MetroDomain

/// A line identifier badge: colored disc + the line number. Never encodes meaning
/// in color alone — the number is always shown (accessibility / colorblind safe).
struct LineBadge: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    let lineID: LineID
    var compact: Bool = false
    @ScaledMetric(relativeTo: .caption) private var compactSize = 20.0

    private var hex: String { model.line(lineID)?.colorHex ?? "#888888" }
    private var color: Color {
        Color(lineHex: hex)
    }

    var body: some View {
        let number = Numerals.string(lineID, language: settings.language)
        if compact {
            Text(number)
                .font(.app(.caption, weight: .bold))
                .foregroundStyle(Color.text(onHex: hex))
                .frame(width: compactSize, height: compactSize)
                .background(color, in: Circle())
                .accessibilityLabel(Loc.lineName(lineID, language: settings.language))
        } else {
            HStack(spacing: DS.Spacing.xs) {
                Circle().fill(color).frame(width: DS.Size.lineDot, height: DS.Size.lineDot)
                Text(Loc.lineName(lineID, language: settings.language))
                    .font(.app(.subheadline, weight: .medium))
            }
            .padding(.horizontal, DS.Spacing.s)
            .padding(.vertical, DS.Spacing.xs)
            .background(color.opacity(0.12), in: Capsule())
            .foregroundStyle(.primary)   // the dot carries the color; yellow text is unreadable
            .accessibilityElement(children: .combine)
        }
    }
}

/// A row representing a station: name, its line badges, and status indicators.
struct StationRow: View {
    @Environment(AppSettings.self) private var settings
    let station: Station
    var showLines: Bool = true
    /// What the rider typed, so a station found by another name says which one.
    var query = ""

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(settings.stationName(station))
                    .font(.app(.body, weight: .medium))
                    .foregroundStyle(.primary)
                if let other = station.otherName(matching: query) {
                    Text(other).font(.app(.caption)).foregroundStyle(.secondary)
                }
                NextStopLabel(station: station)
                HStack(spacing: DS.Spacing.s) {
                    if station.isInterchange {
                        Label(Loc.interchange.string(for: settings.language), systemImage: "arrow.triangle.swap")
                            .font(.app(.caption2))
                            .foregroundStyle(.secondary)
                    }
                    if !station.isInService {
                        Label(Loc.notInService.string(for: settings.language), systemImage: "exclamationmark.triangle")
                            .font(.app(.caption2))
                            .foregroundStyle(.warning)
                    }
                }
            }
            Spacer()
            if showLines {
                HStack(spacing: DS.Spacing.xs) {
                    ForEach(station.lines, id: \.self) { LineBadge(lineID: $0, compact: true) }
                }
            }
        }
        .padding(.vertical, DS.Spacing.xs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The app's empty state. ContentUnavailableView's built-in text ignores the app font, so its slots are filled here.
struct EmptyStateView: View {
    let systemImage: String
    let message: String
    var description: String? = nil
    var body: some View {
        ContentUnavailableView {
            Label { Text(message).font(.app(.title3, weight: .bold)) } icon: { Image(systemName: systemImage) }
        } description: {
            if let description { Text(description).font(.app(.subheadline)) }
        }
    }
}

/// A `List`/`Form` section header that uses the app font (SwiftUI's default
/// section header ignores the environment font, so we supply our own).
struct SectionHeaderLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.app(.footnote, weight: .semibold))
            .textCase(nil)
            .foregroundStyle(.secondary)
    }
}

/// "Next stop: …" under a stop that shares its name with another; nothing otherwise.
struct NextStopLabel: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    let station: Station

    var body: some View {
        let next = model.network.nextStopsIfNameShared(station)
        if !next.isEmpty {
            Text(ProCopy.text("Next stop: ", "ایستگاه بعدی: ", settings.language) + next.map(settings.stationName).joined(separator: " / "))
                .font(.app(.caption)).foregroundStyle(.secondary)
        }
    }
}
