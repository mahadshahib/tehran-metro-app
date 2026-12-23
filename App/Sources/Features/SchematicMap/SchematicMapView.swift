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
    @Environment(LocationManager.self) private var location
    @Environment(\.openURL) private var openURL

    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @GestureState private var pinching = false
    // How much of the current pinch and drag is already applied. Both can run in one touch, so each adds only its own change.
    @State private var pinch: (start: CGPoint, scale: CGFloat) = (.zero, 1)
    @State private var dragged: (start: CGPoint, by: CGSize) = (.zero, .zero)
    @State private var selected: StationID?
    @State private var selectedLine: LineID?
    @State private var mapSize: CGSize = .zero
    /// The station closest to the rider, once they ask for it.
    @State private var nearest: StationID?
    @State private var isLocating = false
    @State private var locationProblem: String?
    var plan: JourneyPlan? = nil
    var embedded = false
    /// Opens centered on this station, with a ring around it.
    var focus: StationID? = nil
    private var ringed: StationID? { nearest ?? focus }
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
                        // Drawn under the legend and tab bar too, but laid out in the visible part above them.
                        .ignoresSafeArea(edges: .bottom)
                        .background(mapBackground.ignoresSafeArea(edges: .bottom))
                        .contentShape(Rectangle())
                        .gesture(magnification(size: size))
                        .simultaneousGesture(drag(size: size))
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
                .onChange(of: size, initial: true) { _, size in mapSize = size }
                .task(id: plan) {
                    await buildLayoutIfNeeded()
                    if plan != nil { fit(routeStations, in: size) } else { showFocus(in: size) }
                }
            }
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
                if plan == nil && focus == nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { findNearest() } label: { Image(systemName: nearest == nil ? "location" : "location.fill") }
                            .accessibilityLabel(ProCopy.text("Show the station nearest to me", "نمایش نزدیک‌ترین ایستگاه به من", settings.language))
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        withMotion(.spring(duration: 0.35)) {
                            if plan != nil { fit(routeStations, in: mapSize) } else { resetView(); selectedLine = nil; nearest = nil; showFocus(in: mapSize) }
                        }
                    } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                    .accessibilityLabel(Loc.recenter.string(for: settings.language))
                }
            }
            .modifier(TracksLocation(active: isLocating))
            .onChange(of: location.fixedAt) { showNearestIfAsked() }
            .onChange(of: location.failedAt) { if isLocating { giveUp(Loc.locationUnavailable.string(for: settings.language)) } }
            .onChange(of: location.isDenied) { _, denied in if denied && isLocating { giveUp(locationOff) } }
            .alert(locationProblem ?? "", isPresented: Binding(get: { locationProblem != nil }, set: { if !$0 { locationProblem = nil } })) {
                if location.isDenied {
                    Button(ProCopy.text("Allow location in Settings", "فعال‌کردن موقعیت مکانی در تنظیمات", settings.language)) {
                        openURL(URL(string: UIApplication.openSettingsURLString)!)
                    }
                }
                Button(ProCopy.text("OK", "باشه", settings.language), role: .cancel) {}
            }
            .sheet(item: Binding(get: { selected.map(Wrapped.init) }, set: { selected = $0?.id })) { w in
                NavigationStack {
                    StationDetailView(stationID: w.id)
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
            func track(_ ids: ArraySlice<StationID>) -> Path {
                var path = Path()
                path.addLines(ids.compactMap { layout.screenPoint($0, in: size, zoom: zoom, pan: pan, padding: padding) })
                return path
            }
            func isOpen(_ id: StationID) -> Bool { model.station(id)?.isInService == true }
            // Trains don't reach stations past the last open one, so that part is only dashed.
            let first = poly.points.firstIndex(where: isOpen) ?? 0, last = poly.points.lastIndex(where: isOpen) ?? poly.points.count - 1
            let opacity = plan != nil ? 0.15 : (selectedLine == nil || selectedLine == poly.line ? 1.0 : 0.12)
            let color = GraphicsContext.Shading.color(Color(lineHex: poly.colorHex).opacity(opacity))
            for unopened in [poly.points.prefix(first + 1), poly.points.suffix(from: last)] where unopened.count > 1 {
                ctx.stroke(track(unopened), with: color, style: StrokeStyle(lineWidth: lineWidth / 2, dash: [lineWidth, lineWidth]))
            }
            ctx.stroke(track(poly.points[first...last]), with: color,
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
                ctx.stroke(routePath, with: .color(Color(lineHex: leg.colorHex)), style: StrokeStyle(lineWidth: lineWidth + 2, lineCap: .round, lineJoin: .round))
            }
        }

        // 2) Station nodes.
        for station in model.network.stations.values {
            guard let p = layout.screenPoint(station.id, in: size, zoom: zoom, pan: pan, padding: padding) else { continue }
            let isHighlighted = plan != nil ? routeStations.contains(station.id) : selectedLine.map { station.lines.contains($0) } ?? true
            ctx.opacity = !isHighlighted ? 0.18 : station.isInService ? 1 : 0.4
            let interchange = station.isInterchange
            let r = dotRadius(interchange: interchange)
            let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
            let color = station.lines.first.flatMap { model.line($0)?.colorHex }.map { Color(lineHex: $0) } ?? .gray
            // White core for contrast, colored (or dark) ring.
            ctx.fill(Path(ellipseIn: rect), with: .color(Color(.systemBackground)))
            ctx.stroke(Path(ellipseIn: rect),
                       with: .color(interchange ? .primary : color),
                       lineWidth: interchange ? 3 : 2.2)
        }

        ctx.opacity = 1
        if let ringed, let p = layout.screenPoint(ringed, in: size, zoom: zoom, pan: pan, padding: padding) {
            ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 15, y: p.y - 15, width: 30, height: 30)), with: .color(.accentColor), lineWidth: 4)
        }
        // 3) Labels — interchanges + terminals always; others when zoomed in, or when the whole network has room for them.
        let showAll = zoom >= 2.2 || model.network.stations.count <= 45
        let terminals = Set(model.network.sortedLines.flatMap(model.network.openTerminals))
        func rank(_ station: Station) -> Int { station.id == ringed ? -1 : terminals.contains(station.id) ? 0 : station.isInterchange || routeStations.contains(station.id) ? 1 : 2 }
        // Most important names claim space first; a label that would overlap one already drawn is skipped.
        let ordered = model.network.stations.values.sorted { (rank($0), $0.id) < (rank($1), $1.id) }
        // Dots count as taken space for ordinary names, so they never sit on their line's next stops.
        // Interchange names may cover one or two of them, never another interchange: a dense centre has no free room.
        let visible = CGRect(origin: .zero, size: size).insetBy(dx: -4, dy: -4)
        let shownStations = (selectedLine.flatMap { model.line($0)?.allStations } ?? Array(model.network.stations.keys)).filter {
            layout.screenPoint($0, in: size, zoom: zoom, pan: pan, padding: padding).map(visible.contains) ?? false
        }
        let dots: [CGRect] = shownStations.compactMap { id in
            layout.screenPoint(id, in: size, zoom: zoom, pan: pan, padding: padding).map { CGRect(x: $0.x - 3, y: $0.y - 3, width: 6, height: 6) }
        }
        let hubs: [CGRect] = shownStations.compactMap { id in
            guard model.network.stations[id]?.isInterchange == true else { return nil }
            return layout.screenPoint(id, in: size, zoom: zoom, pan: pan, padding: padding).map { CGRect(x: $0.x - 3, y: $0.y - 3, width: 6, height: 6) }
        }
        // Points along the lines: between two equally free spots, a name takes the one that covers less of a line.
        var track: [CGPoint] = []
        for poly in layout.polylines where selectedLine == nil || selectedLine == poly.line {
            let points = poly.points.compactMap { layout.screenPoint($0, in: size, zoom: zoom, pan: pan, padding: padding) }
            for (a, b) in zip(points, points.dropFirst()) {
                // Off-screen lines can't be covered, and this runs on every frame of a pan.
                guard max(a.x, b.x) > 0, min(a.x, b.x) < size.width, max(a.y, b.y) > 0, min(a.y, b.y) < size.height else { continue }
                let steps = min(max(Int(hypot(b.x - a.x, b.y - a.y) / 14), 1), 40)
                for i in 0..<steps {
                    let t = CGFloat(i) / CGFloat(steps)
                    track.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                }
            }
        }
        var placed: [CGRect] = []
        for station in ordered {
            let important = rank(station) < 2
            if plan != nil && !routeStations.contains(station.id) { continue }
            if let selectedLine, !station.lines.contains(selectedLine) { continue }
            guard showAll || important else { continue }
            guard let p = layout.screenPoint(station.id, in: size, zoom: zoom, pan: pan, padding: padding) else { continue }
            guard CGRect(origin: .zero, size: size).contains(p) else { continue }
            drawLabel(&ctx, text: settings.stationName(station), at: p, dimmed: !station.isInService,
                      emphasized: station.isInterchange, terminal: terminals.contains(station.id), placed: &placed, dots: dots, hubs: hubs, track: track, width: size.width)
        }
    }

    private func dotRadius(interchange: Bool) -> CGFloat {
        interchange ? min(max(5 * zoom, 4.5), 9) : min(max(3 * zoom, 2.5), 6)
    }

    private func drawLabel(_ ctx: inout GraphicsContext, text: String, at point: CGPoint, dimmed: Bool, emphasized: Bool, terminal: Bool, placed: inout [CGRect], dots: [CGRect], hubs: [CGRect], track: [CGPoint], width: CGFloat) {
        let resolved = ctx.resolve(
            Text(text).font(.app(size: emphasized ? 11 : 10, weight: emphasized ? .semibold : .regular))
                .foregroundStyle(dimmed ? .secondary : .primary)
        )
        // A long name at the end of a line goes on two lines when one doesn't fit.
        for maxWidth in terminal ? [200.0, 100] : [200] {
            let textSize = resolved.measure(in: CGSize(width: maxWidth, height: 40))
            // Try right of the dot, left, above, below, then the corners (for a line that runs diagonally); a label must not run off screen.
            let w = textSize.width + 8, h = textSize.height + 4
            let centeredX = min(max(point.x - w / 2, 0), max(width - w, 0))
            let gap = max(5, dotRadius(interchange: emphasized) + 1), corner = gap - 2
            var candidates = [
                CGRect(x: point.x + gap, y: point.y - h / 2, width: w, height: h),
                CGRect(x: point.x - gap - w, y: point.y - h / 2, width: w, height: h),
                CGRect(x: centeredX, y: point.y - gap - 2 - h, width: w, height: h),
                CGRect(x: centeredX, y: point.y + gap + 2, width: w, height: h),
                CGRect(x: point.x + corner, y: point.y - corner - 1 - h, width: w, height: h),
                CGRect(x: point.x - corner - w, y: point.y + corner + 1, width: w, height: h),
                CGRect(x: point.x - corner - w, y: point.y - corner - 1 - h, width: w, height: h),
                CGRect(x: point.x + corner, y: point.y + corner + 1, width: w, height: h),
            ]
            // The end of a line is always worth naming, even a little further from its dot.
            if terminal {
                for gap in [18.0, 30] {
                    candidates.append(CGRect(x: centeredX, y: point.y - gap - h, width: w, height: h))
                    candidates.append(CGRect(x: centeredX, y: point.y + gap, width: w, height: h))
                }
            }
            func covered(_ c: CGRect) -> Int { dots.count { $0.intersects(c) } }
            let free = candidates.filter { c in c.minX >= 0 && c.maxX <= width && !(placed + hubs).contains { $0.intersects(c) } }
            let costs = free.map { (pill: $0, dots: covered($0)) }
            guard let fewest = costs.map(\.dots).min(), fewest <= (emphasized ? 2 : 0) else { continue }
            let best = costs.filter { $0.dots == fewest }.map(\.pill)
            let pill = best.count == 1 ? best[0] : best.map { c in (c, track.count { c.contains($0) }) }.min { $0.1 < $1.1 }!.0
            placed.append(pill)
            ctx.fill(Path(roundedRect: pill, cornerRadius: 4),
                     with: .color(Color(.systemBackground).opacity(0.7)))
            ctx.draw(resolved, in: pill.insetBy(dx: 4, dy: 2))
            return
        }
    }

    // MARK: - Legend

    private var legend: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Spacing.s) {
                ForEach(model.network.sortedLines) { line in
                    Button {
                        guard plan == nil else { return }
                        withMotion {
                            selectedLine = selectedLine == line.id ? nil : line.id
                            fit(selectedLine == nil ? [] : Set(line.allStations), in: mapSize)
                        }
                    } label: {
                    HStack(spacing: DS.Spacing.xs) {
                        Circle().fill(Color(lineHex: line.colorHex)).frame(width: 10, height: 10)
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

    private func magnification(size: CGSize) -> some Gesture {
        MagnifyGesture()
            .updating($pinching) { _, state, _ in state = true }
            .onChanged { value in
                if pinch.start != value.startLocation { pinch = (value.startLocation, 1) }
                setZoom(zoom * value.magnification / pinch.scale, around: value.startLocation, size: size)
                pinch.scale = value.magnification
            }
            .onEnded { _ in pinch.scale = 1 }
    }

    private func drag(size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                if dragged.start != value.startLocation { dragged = (value.startLocation, .zero) }
                defer { dragged.by = value.translation }
                guard !pinching else { return }   // a pinching finger also counts as a drag and would pull the map off the pinch
                setPan(CGSize(width: pan.width + value.translation.width - dragged.by.width,
                              height: pan.height + value.translation.height - dragged.by.height), size: size)
            }
            .onEnded { _ in dragged.by = .zero }
    }

    /// Zooms while keeping the map point under `anchor` where it is on screen.
    private func setZoom(_ newZoom: CGFloat, around anchor: CGPoint, size: CGSize) {
        let clamped = min(max(newZoom, 0.8), 14), ratio = clamped / zoom
        zoom = clamped
        setPan(CGSize(width: (anchor.x - size.width / 2) * (1 - ratio) + pan.width * ratio,
                      height: (anchor.y - size.height / 2) * (1 - ratio) + pan.height * ratio), size: size)
    }

    /// Always leaves a station on screen, so the map can't be dragged out of sight.
    private func setPan(_ newPan: CGSize, size: CGSize) {
        pan = newPan
        guard let layout else { return }
        let visible = CGRect(origin: .zero, size: size).insetBy(dx: min(40, size.width / 4), dy: min(40, size.height / 4))
        let points = model.network.stations.keys.compactMap { layout.screenPoint($0, in: size, zoom: zoom, pan: newPan, padding: padding) }
        func distance(_ p: CGPoint) -> CGFloat { hypot(p.x - visible.midX, p.y - visible.midY) }
        guard !points.contains(where: visible.contains), let nearest = points.min(by: { distance($0) < distance($1) }) else { return }
        pan.width += min(max(nearest.x, visible.minX), visible.maxX) - nearest.x
        pan.height += min(max(nearest.y, visible.minY), visible.maxY) - nearest.y
    }

    private func zoomIn(at location: CGPoint, size: CGSize) {
        withMotion(.spring(duration: 0.3)) {
            if zoom > 1.5 { resetView() } else { setZoom(4, around: location, size: size) }
        }
    }

    private func fit(_ stations: Set<StationID>, in size: CGSize) {
        guard let layout, !stations.isEmpty, size.width > 0, size.height > 0 else { resetView(); return }
        let points = stations.compactMap { layout.screenPoint($0, in: size, zoom: 1, pan: .zero, padding: padding) }
        guard let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
              let minY = points.map(\.y).min(), let maxY = points.map(\.y).max() else { return }
        let fit = min(8, max(1, min((size.width - 80) / max(40, maxX - minX), (size.height - 120) / max(40, maxY - minY))))
        zoom = fit
        pan = CGSize(width: (size.width / 2 - (minX + maxX) / 2) * fit,
                     height: (size.height / 2 - (minY + maxY) / 2) * fit)
    }

    private func findNearest() {
        Haptics.tap()
        guard !location.isDenied else { giveUp(locationOff); return }
        isLocating = true
        showNearestIfAsked()
    }

    private func showNearestIfAsked() {
        guard isLocating, location.isFresh, let here = location.lastCoordinate else { return }
        guard let station = model.network.nearestStation(to: here) else {
            giveUp(ProCopy.text("You're far from this network, so no station is within reach.", "از این شبکه دور هستید و ایستگاهی در نزدیکی شما نیست.", settings.language))
            return
        }
        isLocating = false
        selectedLine = nil
        nearest = station.id
        withMotion(.spring(duration: 0.35)) { showFocus(in: mapSize) }
    }

    private var locationOff: String {
        ProCopy.text("Location access is off, so the map can't show your nearest station.", "دسترسی به موقعیت مکانی خاموش است و نقشه نمی‌تواند نزدیک‌ترین ایستگاه را نشان دهد.", settings.language)
    }

    private func giveUp(_ problem: String) {
        isLocating = false
        locationProblem = problem
    }

    private func showFocus(in size: CGSize) {
        guard let ringed, let p = layout?.screenPoint(ringed, in: size, zoom: 1, pan: .zero, padding: padding) else { return }
        zoom = 4
        pan = CGSize(width: (size.width / 2 - p.x) * 4, height: (size.height / 2 - p.y) * 4)
    }

    private func resetView() {
        zoom = 1; pan = .zero
    }

    private struct Wrapped: Identifiable { let id: StationID }
}
