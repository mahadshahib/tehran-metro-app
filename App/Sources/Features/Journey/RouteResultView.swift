import SwiftUI
import MetroDomain

/// Shows a planned journey as a full station-by-station timeline: board, every
/// stop ridden, each transfer station, and arrival — with line-colored track.
struct RouteResultView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var typeSize
    let route: Route
    /// Seconds from setting off until this ride starts; nil for a trip from history, which shows no clock times.
    var startsAfter: Double? = nil
    /// Off for one ride of a longer journey, whose card shows the arrival for all of it.
    var showsArrival = false

    @State private var expanded = true

    private var lang: AppLanguage { settings.language }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            summaryCard
            timelineCard
        }
    }

    /// News reports from 2023-24 give 60 to 120 minutes between trains; no current timetable was found.
    private var usesAirportTrain: Bool {
        model.activeNetwork == nil && route.legs.contains { !Set($0.stations).isDisjoint(with: ["Namayeshgah-e Shahr-e Aftab", "Emam Khomeini Airport", "Shahr-e Parand"]) }
    }

    // MARK: - Summary

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            HStack(spacing: DS.Spacing.s) {
                Image(systemName: "clock.fill").foregroundStyle(.tint)
                Text(Numerals.minutes(route.estimate.totalMinutes, language: lang))
                    .font(.app(.title3, weight: .bold))
                Text(Loc.approximate.string(for: lang))
                    .font(.app(.caption2)).foregroundStyle(.secondary)
                Spacer()
                if showsArrival { LeaveNowArrival(seconds: route.estimate.totalSeconds) }
            }
            HStack(spacing: DS.Spacing.m) {
                Label(Loc.stopsLabel(route.totalStops, language: lang), systemImage: "smallcircle.filled.circle")
                Label(Loc.transfersLabel(route.transferCount, language: lang), systemImage: "arrow.triangle.swap")
            }
            .font(.app(.subheadline)).foregroundStyle(.secondary)
            if startsAfter != nil && usesAirportTrain {
                Label(ProCopy.text("Airport and Parand trains can be an hour or more apart. This wait is not included; check the departure time first.", "قطارهای فرودگاه امام و پرند گاهی یک ساعت یا بیشتر با هم فاصله دارند. این انتظار در زمان بالا نیست؛ پیش از رفتن ساعت حرکت را بررسی کنید.", lang), systemImage: "clock.badge.exclamationmark")
                    .font(.app(.footnote)).foregroundStyle(.warning)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.l)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: DS.Radius.l, style: .continuous))
    }

    // MARK: - Timeline

    private var timelineCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(Loc.routeSteps.string(for: lang)).font(.app(.headline))
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                } label: {
                    Text((expanded ? Loc.hideStations : Loc.showStations).string(for: lang))
                        .font(.app(.footnote))
                }
            }
            .padding(.bottom, DS.Spacing.s)

            ForEach(Array(route.legs.enumerated()), id: \.offset) { index, leg in
                legBlock(index: index, leg: leg)
            }
            arriveRow
        }
        .padding(DS.Spacing.l)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: DS.Radius.l, style: .continuous))
    }

    @ViewBuilder
    private func legBlock(index: Int, leg: RouteLeg) -> some View {
        let color = Color(hex: leg.colorHex)
        // Leg header: which line, toward which terminal.
        let stacked = typeSize.isAccessibilitySize
        let row = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs)) : AnyLayout(HStackLayout(spacing: DS.Spacing.s))
        row {
            LineBadge(lineID: leg.line)
            HStack(spacing: DS.Spacing.s) {
                Image(systemName: "arrow.forward").font(.app(.caption2)).foregroundStyle(.secondary)
                    .accessibilityLabel(ProCopy.text("toward", "به سمت", lang))
                Text(name(leg.towardTerminal)).font(.app(.subheadline, weight: .medium)).lineLimit(stacked ? nil : 1)
            }
            if !stacked { Spacer() }
            Text(Loc.stopsLabel(leg.stopCount, language: lang))
                .font(.app(.caption)).foregroundStyle(.secondary)
        }
        .padding(.vertical, DS.Spacing.xs)
        .accessibilityElement(children: .combine)

        // Stations of this leg. First leg shows its origin; later legs reuse the
        // previous leg's transfer station, so skip their duplicated first stop.
        // The final leg's last stop is the destination, shown by `arriveRow`.
        let stations = visibleStations(index: index, leg: leg)
        ForEach(Array(stations.enumerated()), id: \.element) { offset, stationID in
            let isBoard = index == 0 && offset == 0
            let isLegEnd = stationID == leg.to
            let isJourneyTransfer = isLegEnd && index < route.legs.count - 1
            if expanded || isBoard || isJourneyTransfer {
                stopRow(stationID: stationID, color: color,
                        emphasized: isBoard || isJourneyTransfer,
                        role: isBoard ? .depart : (isJourneyTransfer ? .transfer(to: route.legs[index + 1].line, sameLine: route.legs[index + 1].line == leg.line) : .normal),
                        showTopLine: !isBoard,
                        showBottomLine: true)
            }
        }
    }

    private func visibleStations(index: Int, leg: RouteLeg) -> [StationID] {
        var stations = index == 0 ? leg.stations : Array(leg.stations.dropFirst())
        if index == route.legs.count - 1 { stations = Array(stations.dropLast()) }
        return stations
    }

    private enum StopRole { case depart, normal, transfer(to: LineID, sameLine: Bool), arrive }

    private func stopRow(stationID: StationID, color: Color, emphasized: Bool,
                         role: StopRole, showTopLine: Bool, showBottomLine: Bool) -> some View {
        let rowHeight: CGFloat = emphasized ? 46 : 32
        return HStack(alignment: .center, spacing: DS.Spacing.m) {
            trackCell(color: color, emphasized: emphasized,
                      showTopLine: showTopLine, showBottomLine: showBottomLine)
            VStack(alignment: .leading, spacing: 1) {
                Text(name(stationID))
                    .font(.app(emphasized ? .body : .subheadline, weight: emphasized ? .semibold : .regular))
                    .foregroundStyle(emphasized ? .primary : .secondary)
                switch role {
                case .depart:
                    Text(Loc.depart.string(for: lang)).font(.app(.caption2)).foregroundStyle(.secondary)
                case .transfer(let line, let sameLine):
                    HStack(spacing: DS.Spacing.xs) {
                        Text(sameLine ? ProCopy.text("Change trains on", "تعویض قطار در", lang) : Loc.transferTo.string(for: lang)).font(.app(.caption2)).foregroundStyle(.warning)
                        LineBadge(lineID: line, compact: true)
                    }
                case .arrive:
                    Text(Loc.arrive.string(for: lang)).font(.app(.caption2)).foregroundStyle(.success)
                case .normal:
                    if model.station(stationID)?.isInService == false {
                        Text(ProCopy.text("Closed; the train does not stop", "بسته است؛ قطار توقف نمی‌کند", lang)).font(.app(.caption2)).foregroundStyle(.warning)
                    }
                }
            }
            Spacer()
            if emphasized, let startsAfter, let stop = route.journeyStops.first(where: { $0.stationID == stationID }) {
                TimelineView(.everyMinute) { context in
                    Text(Numerals.approximateClock(context.date.addingTimeInterval(startsAfter + stop.elapsedSeconds), language: lang))
                        .font(.app(.footnote)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
        }
        .frame(minHeight: rowHeight)
        .fixedSize(horizontal: false, vertical: true)   // the track fills rows that grow with the text size
        .accessibilityElement(children: .combine)
    }

    private var arriveRow: some View {
        stopRow(stationID: route.destination, color: Color(hex: route.legs.last?.colorHex ?? "#34C759"),
                emphasized: true, role: .arrive, showTopLine: true, showBottomLine: false)
    }

    /// The vertical line + node drawn on the leading edge of each stop.
    private func trackCell(color: Color, emphasized: Bool, showTopLine: Bool,
                           showBottomLine: Bool) -> some View {
        ZStack {
            VStack(spacing: 0) {
                Rectangle().fill(showTopLine ? color : .clear)
                Rectangle().fill(showBottomLine ? color : .clear)
            }
            .frame(width: 5)
            Circle()
                .fill(emphasized ? color : Color(.systemBackground))
                .frame(width: emphasized ? 16 : 10, height: emphasized ? 16 : 10)
                .overlay(Circle().stroke(color, lineWidth: emphasized ? 0 : 3))
        }
        .frame(width: 22)
    }

    private func name(_ id: StationID) -> String {
        model.station(id).map { settings.stationName($0) } ?? id
    }
}
