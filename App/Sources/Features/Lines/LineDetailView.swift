import SwiftUI
import MetroDomain

/// A line's stations in travel order, drawn as a vertical line diagram.
struct LineDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    let lineID: LineID

    private var line: Line? { model.line(lineID) }

    var body: some View {
        List {
            if let line {
                let terminals = Set(model.network.openTerminals(of: line))
                Section {
                    ForEach(Array(line.orderedStations.enumerated()), id: \.element) { index, stationID in
                        if let station = model.station(stationID) {
                            NavigationLink { StationDetailView(stationID: stationID) } label: {
                                StationLineRow(
                                    station: station,
                                    color: Color(lineHex: line.colorHex),
                                    isFirst: index == 0,
                                    isLast: index == line.orderedStations.count - 1,
                                    isTerminal: terminals.contains(stationID),
                                    otherLines: station.lines.filter { $0 != lineID }
                                )
                            }
                            .listRowInsets(EdgeInsets(top: 0, leading: DS.Spacing.l, bottom: 0, trailing: DS.Spacing.l))
                        }
                    }
                } header: {
                    // With a separate way back, each direction needs its name.
                    if line.branches.contains(where: line.isReturn) {
                        SectionHeaderLabel(direction(to: line.orderedStations.last))
                    }
                }
                ForEach(Array(line.branches.enumerated()), id: \.offset) { _, branch in
                    if branch.count > 1 {
                        Section(header: SectionHeaderLabel(direction(to: line.isReturn(branch) ? branch.last : branch.first))) {
                            ForEach(Array(branch.enumerated()), id: \.element) { index, stationID in
                                if let station = model.station(stationID) {
                                    NavigationLink { StationDetailView(stationID: stationID) } label: {
                                        StationLineRow(
                                            station: station,
                                            color: Color(lineHex: line.colorHex),
                                            isFirst: index == 0,
                                            isLast: index == branch.count - 1,
                                            isTerminal: terminals.contains(stationID),
                                            joinsMainLine: (index == 0 || index == branch.count - 1) && line.orderedStations.contains(stationID),
                                            otherLines: station.lines.filter { $0 != lineID }
                                        )
                                    }
                                    .listRowInsets(EdgeInsets(top: 0, leading: DS.Spacing.l, bottom: 0, trailing: DS.Spacing.l))
                                }
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(Loc.lineName(lineID, language: settings.language))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func direction(to terminal: StationID?) -> String {
        guard let terminal, let station = model.station(terminal) else {
            return Loc.line.string(for: settings.language)
        }
        return "\(Loc.toward.string(for: settings.language)) \(settings.stationName(station))"
    }
}

/// One station drawn with the connecting line-segment glyph on the leading edge.
private struct StationLineRow: View {
    @Environment(AppSettings.self) private var settings
    let station: Station
    let color: Color
    let isFirst: Bool
    let isLast: Bool
    let isTerminal: Bool
    /// The end of a branch that is on the main line: not where trains end.
    var joinsMainLine = false
    let otherLines: [LineID]

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            // Vertical line track with a node.
            ZStack {
                VStack(spacing: 0) {
                    Rectangle().fill(isFirst ? .clear : color).frame(width: 4)
                    Rectangle().fill(isLast ? .clear : color).frame(width: 4)
                }
                Circle()
                    .fill(station.isInterchange ? Color(.systemBackground) : color)
                    .frame(width: station.isInterchange ? DS.Size.interchangeNode : DS.Size.stationNode,
                           height: station.isInterchange ? DS.Size.interchangeNode : DS.Size.stationNode)
                    .overlay(Circle().stroke(color, lineWidth: station.isInterchange ? 3 : 0))
            }
            .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(settings.stationName(station))
                    .font(.app(.body, weight: isTerminal ? .semibold : .regular))
                    .strikethrough(!station.isInService)
                    .foregroundStyle(station.isInService ? .primary : .secondary)
                if isTerminal || joinsMainLine {
                    Text(isTerminal ? Loc.terminal.string(for: settings.language)
                         : ProCopy.text("Joins the main line", "اتصال به مسیر اصلی", settings.language))
                        .font(.app(.caption2)).foregroundStyle(.secondary)
                }
                if !station.isInService {
                    Text(Loc.notInService.string(for: settings.language))
                        .font(.app(.caption2)).foregroundStyle(.warning)
                }
            }
            // The track spans the whole row; padding lives on the text so the line has no gaps.
            .padding(.vertical, DS.Spacing.xs)
            .frame(minHeight: DS.Size.tapTarget)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            Spacer()
            HStack(spacing: DS.Spacing.xs) {
                ForEach(otherLines, id: \.self) { LineBadge(lineID: $0, compact: true) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
