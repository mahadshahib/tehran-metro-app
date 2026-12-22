import SwiftUI
import MetroDomain

/// A custom-drawn **schematic** metro diagram with evenly-spaced stations
/// (positions come from a cached force-directed layout, not raw geography — the
/// geographic map lives in the Nearby tab). Line-colored tracks, outlined nodes,
/// emphasized interchanges, labels, smooth pan/zoom, and tap-to-detail. Fully
/// offline; geography never mirrors in RTL — only the chrome does.
struct SchematicMapView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings

    @State private var zoom: CGFloat = 1
    @State private var lastZoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var lastPan: CGSize = .zero
    @State private var selected: StationID?
    @State private var selectedLine: LineID?
    @State private var mapSize: CGSize = .zero
    var plan: JourneyPlan? = nil
    var embedded = false
    private var routeStations: Set<StationID> { Set(plan?.rides.flatMap { $0.legs.flatMap(\.stations) } ?? []) }

    private let padding: CGFloat = 26
    // Built once and cached — rebuilding the projection every frame caused jank.
    @State private var layout: SchematicLayout?

    var body: some View {
        Group {
            if embedded { content } else { NavigationStack { content } }
        }
    }

    private var content: some View {
            GeometryReader { geo in
                let size = geo.size
                ZStack(alignment: .bottom) {
                    Canvas { ctx, _ in
                        if let layout { draw(&ctx, layout: layout, size: size) }
                    }
                        .background(mapBackground)
                        .contentShape(Rectangle())
                        .gesture(magnification)
                        .simultaneousGesture(drag)
                        .onTapGesture(count: 2) { location in zoomIn(at: location, size: size) }
                        .onTapGesture { location in
                            if let layout,
                               let id = layout.nearestStation(to: location, in: size, zoom: zoom, pan: pan, padding: padding) {
                                Haptics.selection()
                                selected = id
                            }
                        }
                        .environment(\.layoutDirection, .leftToRight)
                        // A drawing has nothing for VoiceOver to read; point to the list, which has every station.
                        .accessibilityElement()
                        .accessibilityLabel(ProCopy.text("Metro map", "نقشه مترو", settings.language))
                        .accessibilityHint(ProCopy.text("For station names, use the station list button at the top.", "برای نام ایستگاه‌ها از دکمه فهرست ایستگاه‌ها در بالا استفاده کنید.", settings.language))
                    if layout == nil {
                        ProgressView().controlSize(.large)
                    }
                }
                .task(id: plan) {
                    mapSize = size
                    await buildLayoutIfNeeded()
                    if plan != nil { fitRoute(in: size) }
                }
            }
            // The map runs under the tab bar; the credit must sit above it, so the inset comes after.
            .ignoresSafeArea(edges: .bottom)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 4) {
                    legend
                    if model.activeNetwork?.license.contains("OpenStreetMap") == true {
                        Link("© OpenStreetMap contributors · ODbL", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
                            .font(.app(.caption2)).padding(.horizontal, 10).padding(.vertical, 4).background(.regularMaterial, in: Capsule())
                    }
                }.padding(.bottom, 4)
            }
            .navigationTitle(Loc.tabMap.string(for: settings.language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink { StationExplorerView() } label: { Image(systemName: "list.bullet") }
                        .accessibilityLabel(ProCopy.text("Browse stations as a list", "نمایش فهرست ایستگاه‌ها", settings.language))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        withAnimation(.spring(duration: 0.35)) {
                            if plan != nil { fitRoute(in: mapSize) } else { resetView(); selectedLine = nil }
                        }
                    } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    .accessibilityLabel(Loc.recenter.string(for: settings.language))
                }
            }
            .sheet(item: Binding(get: { selected.map(Wrapped.init) }, set: { selected = $0?.id })) { w in
                NavigationStack {
                    StationDetailView(stationID: w.id)
                        .navigationDestination(for: NavTarget.self) { $0.destination }
                }
                    .presentationDetents([.medium, .large])
            }
    }

    /// Compute the (heavy) force-directed layout once, off the main thread.
    private func buildLayoutIfNeeded() async {
        guard layout == nil else { return }
        let computed = await model.schematicLayout()
        layout = computed
    }

    private var mapBackground: some View {
        LinearGradient(colors: [Color(.secondarySystemBackground), Color(.systemBackground)],
                       startPoint: .top, endPoint: .bottom)
    }

    // MARK: - Drawing

    private func draw(_ ctx: inout GraphicsContext, layout: SchematicLayout, size: CGSize) {
        let lineWidth = min(max(4 * zoom, 2.5), 9)

        // 1) Line tracks.
        for poly in layout.polylines {
            var path = Path()
            var started = false
            for id in poly.points {
                guard let p = layout.screenPoint(id, in: size, zoom: zoom, pan: pan, padding: padding) else { continue }
                if started { path.addLine(to: p) } else { path.move(to: p); started = true }
            }
            let opacity = plan != nil ? 0.15 : (selectedLine == nil || selectedLine == poly.line ? 1.0 : 0.12)
            ctx.stroke(path, with: .color(Color(hex: poly.colorHex).opacity(opacity)),
                       style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }

        // Draw each actual ride over the dimmed network, preserving branch geometry.
        for ride in plan?.rides ?? [] {
            for leg in ride.legs {
                var routePath = Path()
                for (index, id) in leg.stations.enumerated() {
                    guard let point = layout.screenPoint(id, in: size, zoom: zoom, pan: pan, padding: padding) else { continue }
                    if index == 0 { routePath.move(to: point) } else { routePath.addLine(to: point) }
                }
                ctx.stroke(routePath, with: .color(Color(hex: leg.colorHex)), style: StrokeStyle(lineWidth: lineWidth + 2, lineCap: .round, lineJoin: .round))
            }
        }

        // 2) Station nodes.
        for station in model.network.stations.values {
            guard let p = layout.screenPoint(station.id, in: size, zoom: zoom, pan: pan, padding: padding) else { continue }
            let isHighlighted = plan != nil ? routeStations.contains(station.id) : selectedLine.map { station.lines.contains($0) } ?? true
            ctx.opacity = isHighlighted ? 1 : 0.18
            let interchange = station.isInterchange
            let r: CGFloat = interchange ? min(max(5 * zoom, 4.5), 9) : min(max(3 * zoom, 2.5), 6)
            let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
            let color = station.lines.first.flatMap { model.line($0)?.colorHex }.map { Color(hex: $0) } ?? .gray
            // White core for contrast, colored (or dark) ring.
            ctx.fill(Path(ellipseIn: rect), with: .color(Color(.systemBackground)))
            ctx.stroke(Path(ellipseIn: rect),
                       with: .color(interchange ? .primary : color),
                       lineWidth: interchange ? 3 : 2.2)
        }

        ctx.opacity = 1
        // 3) Labels — interchanges + terminals always; others when zoomed in.
        let showAll = zoom >= 2.2
        let terminals = Set(model.network.sortedLines.flatMap(\.terminals))
        func rank(_ station: Station) -> Int { station.isInterchange ? 0 : terminals.contains(station.id) || routeStations.contains(station.id) ? 1 : 2 }
        // Most important names claim space first; a label that would overlap one already drawn is skipped.
        let ordered = model.network.stations.values.sorted { (rank($0), $0.id) < (rank($1), $1.id) }
        // Dots count as taken space for ordinary names, so they never sit on their line's next stops.
        // Interchange names skip that check: in a dense centre they would find no room at all.
        let dots: [CGRect] = model.network.stations.keys.compactMap { id in
            layout.screenPoint(id, in: size, zoom: zoom, pan: pan, padding: padding).map { CGRect(x: $0.x - 3, y: $0.y - 3, width: 6, height: 6) }
        }
        var placed: [CGRect] = []
        for station in ordered {
            let important = rank(station) < 2
            if plan != nil && !routeStations.contains(station.id) { continue }
            if let selectedLine, !station.lines.contains(selectedLine) { continue }
            guard showAll || important else { continue }
            guard let p = layout.screenPoint(station.id, in: size, zoom: zoom, pan: pan, padding: padding) else { continue }
            guard p.x > -40, p.x < size.width + 40, p.y > 0, p.y < size.height else { continue }
            drawLabel(&ctx, text: settings.stationName(station), at: p,
                      emphasized: station.isInterchange, placed: &placed, dots: station.isInterchange ? [] : dots, width: size.width)
        }
    }

    private func drawLabel(_ ctx: inout GraphicsContext, text: String, at point: CGPoint, emphasized: Bool, placed: inout [CGRect], dots: [CGRect], width: CGFloat) {
        let resolved = ctx.resolve(
            Text(text).font(.app(size: emphasized ? 11 : 10, weight: emphasized ? .semibold : .regular))
        )
        let textSize = resolved.measure(in: CGSize(width: 200, height: 40))
        // Try right of the dot, left, above, then below; a label must not run off screen.
        let w = textSize.width + 8, h = textSize.height + 4
        let candidates = [
            CGRect(x: point.x + 5, y: point.y - h / 2, width: w, height: h),
            CGRect(x: point.x - 5 - w, y: point.y - h / 2, width: w, height: h),
            CGRect(x: point.x - w / 2, y: point.y - 7 - h, width: w, height: h),
            CGRect(x: point.x - w / 2, y: point.y + 7, width: w, height: h),
        ]
        guard let pill = candidates.first(where: { c in c.minX >= 0 && c.maxX <= width && !(placed + dots).contains { $0.intersects(c) } }) else { return }
        placed.append(pill)
        ctx.fill(Path(roundedRect: pill, cornerRadius: 4),
                 with: .color(Color(.systemBackground).opacity(0.7)))
        ctx.draw(resolved, at: CGPoint(x: pill.minX + 4, y: pill.midY), anchor: .leading)
    }

    // MARK: - Legend

    private var legend: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Spacing.s) {
                ForEach(model.network.sortedLines) { line in
                    Button {
                        if plan == nil { withAnimation { selectedLine = selectedLine == line.id ? nil : line.id } }
                    } label: {
                    HStack(spacing: DS.Spacing.xs) {
                        Circle().fill(Color(hex: line.colorHex)).frame(width: 10, height: 10)
                        Text(Loc.lineName(line.id, language: settings.language))
                            .font(.app(.caption2, weight: .medium))
                    }
                    .padding(.horizontal, DS.Spacing.s)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().stroke(selectedLine == line.id ? Color.accentColor : .clear, lineWidth: 2))
                    }.buttonStyle(.plain)
                    .accessibilityAddTraits(selectedLine == line.id ? .isSelected : [])
                }
            }
            .padding(.horizontal, DS.Spacing.l)
            .padding(.bottom, DS.Spacing.m)
        }
    }

    // MARK: - Gestures

    private var magnification: some Gesture {
        MagnificationGesture()
            .onChanged { value in zoom = min(max(lastZoom * value, 0.8), 14) }
            .onEnded { _ in lastZoom = zoom }
    }

    private var drag: some Gesture {
        DragGesture()
            .onChanged { value in
                pan = CGSize(width: lastPan.width + value.translation.width,
                             height: lastPan.height + value.translation.height)
            }
            .onEnded { _ in lastPan = pan }
    }

    private func zoomIn(at location: CGPoint, size: CGSize) {
        withAnimation(.spring(duration: 0.3)) {
            if zoom > 1.5 {
                resetView()
            } else {
                // Zoom toward the tapped point, keeping it fixed on screen.
                let z0 = zoom, z1: CGFloat = 4
                let ratio = z1 / z0
                let cx = size.width / 2, cy = size.height / 2
                pan = CGSize(width: (location.x - cx) * (1 - ratio) + pan.width * ratio,
                             height: (location.y - cy) * (1 - ratio) + pan.height * ratio)
                zoom = z1; lastZoom = z1
                lastPan = pan
            }
        }
    }

    private func fitRoute(in size: CGSize) {
        guard let layout, !routeStations.isEmpty, size.width > 0, size.height > 0 else { resetView(); return }
        let points = routeStations.compactMap { layout.screenPoint($0, in: size, zoom: 1, pan: .zero, padding: padding) }
        guard let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
              let minY = points.map(\.y).min(), let maxY = points.map(\.y).max() else { return }
        let fit = min(8, max(1, min((size.width - 80) / max(40, maxX - minX), (size.height - 120) / max(40, maxY - minY))))
        zoom = fit; lastZoom = fit
        pan = CGSize(width: (size.width / 2 - (minX + maxX) / 2) * fit,
                     height: (size.height / 2 - (minY + maxY) / 2) * fit)
        lastPan = pan
    }

    private func resetView() {
        zoom = 1; lastZoom = 1; pan = .zero; lastPan = .zero
    }

    private struct Wrapped: Identifiable { let id: StationID }
}
