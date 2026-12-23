import Foundation
import MetroDomain

public enum OpenTransitCity: String, CaseIterable, Sendable, Identifiable {
    case tehran, mashhad, shiraz, isfahan, tabriz, karaj
    public var id: String { rawValue }
    public var nameEN: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    public var nameFA: String {
        switch self { case .tehran: return "تهران"; case .mashhad: return "مشهد"; case .shiraz: return "شیراز"; case .isfahan: return "اصفهان"; case .tabriz: return "تبریز"; case .karaj: return "کرج" }
    }
    /// Search windows only, not assertions about transport coverage or service status.
    private var bbox: String {
        switch self {
        case .tehran: return "35.2,50.7,35.95,51.8"
        case .mashhad: return "36.05,59.25,36.5,59.85"
        case .shiraz: return "29.35,52.3,29.85,52.85"
        case .isfahan: return "32.4,51.3,32.95,51.95"
        case .tabriz: return "37.85,45.95,38.25,46.6"
        case .karaj: return "35.65,50.65,36.05,51.25"
        }
    }
    public func query(mode: TransitPack.Metadata.Mode) -> String {
        let routes: String
        // Some Iranian lines (e.g. Mashhad line 1) are mapped as light rail.
        if mode == .metro { routes = "rel[\"type\"=\"route\"][\"route\"~\"^(subway|light_rail)$\"](\(bbox))" }
        else {
            routes = "(rel[\"type\"=\"route\"][\"route\"=\"bus\"][\"network\"~\"BRT|تندرو|تند رو\",i](\(bbox));rel[\"type\"=\"route\"][\"route\"=\"bus\"][\"name\"~\"BRT|تندرو|تند رو\",i](\(bbox));)"
        }
        return "[out:json][timeout:90][maxsize:16777216];\(routes)->.routes;node(r.routes)->.stops;rel(bn.stops)[\"public_transport\"=\"stop_area\"]->.areas;rel(br.areas)[\"public_transport\"=\"stop_area_group\"]->.groups;(.routes;.stops;.areas;.groups;node(r.areas););out body center;"
    }
}

/// Converts explicit OSM PTv2 stop order into a directed, offline network.
/// Interchanges come only from explicit stop_area / stop_area_group relations:
/// no nearby/name-based merging, fabricated reverse edges or inferred transfers.
public enum OpenTransitImporter {
    public struct Result: Sendable { public let pack: TransitPack; public let includedRoutes: Int; public let skippedRoutes: Int }
    public enum ImportError: Error { case noUsableRoutes, invalidResponse }
    private struct Document: Decodable {
        struct Stamp: Decodable { let timestamp_osm_base: String? }
        let elements: [Element]
        let osm3s: Stamp?
        let remark: String?
    }
    private struct Member: Decodable { let type: String; let ref: Int64; let role: String }
    private struct Element: Decodable {
        struct Center: Decodable { let lat: Double; let lon: Double }
        let type: String
        let id: Int64
        let lat: Double?
        let lon: Double?
        let center: Center?
        let members: [Member]?
        let tags: [String: String]?
    }
    private struct RouteRecord { let lineKey: String; let color: String; let stops: [String]; let roundtrip: Bool }
    private struct StopRecord { let id: String; let nameEN: String; let nameFA: String; let coordinate: Coordinate; let facilities: Facilities }

    public static func decode(_ data: Data, city: OpenTransitCity, mode: TransitPack.Metadata.Mode) throws -> Result {
        guard data.count <= TransitPack.maximumBytes else { throw TransitPack.ValidationError.tooLarge }
        let document = try JSONDecoder().decode(Document.self, from: data)
        guard document.remark == nil, document.elements.count <= 30000 else { throw ImportError.invalidResponse }
        let nodes = Dictionary(document.elements.filter { $0.type == "node" }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let areas = document.elements.filter { $0.type == "relation" && $0.tags?["public_transport"] == "stop_area" }.sorted { $0.id < $1.id }
        var areaForNode: [Int64: Element] = [:]
        var ambiguousAreas = Set<Int64>()
        for area in areas {
            for member in area.members ?? [] where member.type == "node" {
                if let previous = areaForNode[member.ref], previous.id != area.id {
                    ambiguousAreas.insert(member.ref)
                    areaForNode.removeValue(forKey: member.ref)
                    continue
                }
                if !ambiguousAreas.contains(member.ref) { areaForNode[member.ref] = area }
            }
        }
        // A stop_area_group joins one interchange's per-line areas; an area in two groups is left alone.
        var groupForArea: [Int64: Element] = [:]
        var ambiguousGroups = Set<Int64>()
        for group in document.elements.filter({ $0.type == "relation" && $0.tags?["public_transport"] == "stop_area_group" }).sorted(by: { $0.id < $1.id }) {
            for member in group.members ?? [] where member.type == "relation" {
                if groupForArea[member.ref] != nil || ambiguousGroups.contains(member.ref) { ambiguousGroups.insert(member.ref); groupForArea.removeValue(forKey: member.ref) }
                else { groupForArea[member.ref] = group }
            }
        }
        let usedAreas = Set(areaForNode.values.map(\.id))
        /// Grouped areas share the lowest id among the areas that hold this network's stops, so one of the old ids survives.
        func stationID(_ area: Element) -> String {
            guard let group = groupForArea[area.id] else { return "area-\(area.id)" }
            let first = (group.members ?? []).filter { $0.type == "relation" && groupForArea[$0.ref]?.id == group.id && usedAreas.contains($0.ref) }.map(\.ref).min() ?? area.id
            return "area-\(first)"
        }
        let relations = document.elements.filter { $0.type == "relation" && $0.tags?["type"] == "route" && (mode == .metro ? ["subway", "light_rail"] : ["bus"]).contains($0.tags?["route"] ?? "") }.sorted { $0.id < $1.id }
        var stops: [String: StopRecord] = [:]
        var records: [RouteRecord] = []
        for relation in relations {
            let tags = relation.tags ?? [:]
            guard tags["public_transport:version"] == "2", !inactive(tags) else { continue }
            if mode == .brt {
                let description = [tags["network"], tags["name"]].compactMap { $0 }.joined(separator: " ").lowercased()
                guard description.contains("brt") || description.contains("تندرو") || description.contains("تند رو") else { continue }
            }
            let members = relation.members ?? []
            let positions = members.filter { $0.type == "node" && ["stop", "stop_entry_only", "stop_exit_only"].contains($0.role) }
            let platforms = members.filter { $0.type == "node" && ["platform", "platform_entry_only", "platform_exit_only"].contains($0.role) }
            /// Ordered stops from one member list, or nil if any stop is unusable (never bridged over).
            func extract(_ selected: [Member]) -> (ordered: [String], stops: [StopRecord])? {
                guard selected.count >= 2 else { return nil }
                var ordered: [String] = []
                var routeStops: [StopRecord] = []
                for member in selected {
                    guard let node = nodes[member.ref], !inactive(node.tags ?? [:]), let lat = node.lat, let lon = node.lon else { return nil }
                    let area = areaForNode[node.id]
                    let sourceTags = (area?.tags ?? [:]).merging(node.tags ?? [:]) { area, _ in area }
                    guard let display = sourceTags["name"] ?? sourceTags["name:fa"] ?? sourceTags["name:en"], !display.isEmpty else { return nil }
                    let id = area.map(stationID) ?? "node-\(node.id)"
                    if ordered.last == id { continue }
                    // An explicit round trip may list its first stop again at the end; the closing edge is added below.
                    if tags["roundtrip"] == "yes", ordered.count > 1, ordered.first == id { continue }
                    ordered.append(id)
                    func flag(_ value: String?) -> Bool? { value == "yes" ? true : value == "no" ? false : nil }
                    routeStops.append(StopRecord(id: id, nameEN: stationName(sourceTags["name:en"] ?? display), nameFA: stationName(sourceTags["name:fa"] ?? display),
                                                  coordinate: Coordinate(latitude: area?.center?.lat ?? lat, longitude: area?.center?.lon ?? lon),
                                                  facilities: Facilities(restroom: flag(sourceTags["toilets"]), tactilePaving: flag(sourceTags["tactile_paving"]))))
                }
                // Circular routes repeat a stop and are skipped rather than guessed.
                return ordered.count >= 2 && Set(ordered).count == ordered.count ? (ordered, routeStops) : nil
            }
            // Bus stop positions are often unnamed while their platforms are named.
            guard let (ordered, routeStops) = extract(positions) ?? extract(platforms) else { continue }
            for stop in routeStops { stops[stop.id] = stop }
            guard let reference = tags["ref"], let number = lineNumber(reference) else { continue }
            let key = String(number)
            let color = hexColor(tags["colour"] ?? tags["color"], line: number)
            records.append(RouteRecord(lineKey: key, color: color, stops: ordered, roundtrip: tags["roundtrip"] == "yes"))
        }
        guard !records.isEmpty else { throw ImportError.noUsableRoutes }
        let keys = Set(records.map(\.lineKey)).sorted()
        guard keys.count <= 100 else { throw ImportError.invalidResponse }
        let lineIDs = Dictionary(uniqueKeysWithValues: keys.map { ($0, Int($0)!) })
        var stationLines: [String: Set<Int>] = [:]
        var neighbors: [String: Set<String>] = [:]
        var lines: [Line] = []
        for key in keys {
            let variants = records.filter { $0.lineKey == key }.sorted { $0.stops.count > $1.stops.count }
            let lineID = lineIDs[key]!
            for record in variants {
                for stop in record.stops { stationLines[stop, default: []].insert(lineID) }
                for (from, to) in zip(record.stops, record.stops.dropFirst()) { neighbors[from, default: []].insert(to) }
                if record.roundtrip, let last = record.stops.last, let first = record.stops.first { neighbors[last, default: []].insert(first) }
            }
            let trunk = variants[0].stops
            let branches = variants.dropFirst().map(\.stops).filter { $0 != trunk && $0 != Array(trunk.reversed()) }
            let terminals = Set(variants.flatMap { [$0.stops.first!, $0.stops.last!] }).sorted()
            lines.append(Line(id: lineID, colorHex: variants[0].color, orderedStations: trunk, branches: branches, terminals: terminals))
        }
        let stations = stops.values.filter { stationLines[$0.id] != nil }.map { stop in
            Station(id: stop.id, nameEN: stop.nameEN, nameFA: stop.nameFA, lines: stationLines[stop.id]!.sorted(), coordinate: stop.coordinate, addressFA: nil,
                    isInService: true, neighbors: (neighbors[stop.id] ?? []).sorted(), facilities: stop.facilities)
        }.sorted { $0.id < $1.id }
        let version = document.osm3s?.timestamp_osm_base ?? "OpenStreetMap import"
        let pack = TransitPack(metadata: .init(id: city.id + "-" + mode.rawValue + "-osm", cityEN: city.nameEN, cityFA: city.nameFA, mode: mode,
                                              version: version, sourceURL: "https://www.openstreetmap.org/copyright", license: "© OpenStreetMap contributors · ODbL-1.0", publishedAt: document.osm3s?.timestamp_osm_base), stations: stations, lines: lines)
        _ = try pack.network()
        return Result(pack: pack, includedRoutes: records.count, skippedRoutes: relations.count - records.count)
    }
    /// Misspelled words in OpenStreetMap's stop names (Mashhad BRT and Tabriz, December 2026), which search would otherwise miss.
    private static let misspelled = ["بزرگره": "بزرگراه", "تقاظع": "تقاطع", "محیدیه": "مجیدیه", "خیابن": "خیابان", "شعید": "شهید", "ساعتت": "ساعت", "Hosein": "Hossein", "Khayam": "Khayyam"]

    /// OSM names often repeat the obvious ("ایستگاه مترو X", "X Metro Station"); the app already says it's a station.
    static func stationName(_ name: String) -> String {
        var value = name.trimmingCharacters(in: .whitespaces)
        for prefix in ["ایستگاه متروی ", "ایستگاه مترو ", "ایستگاه قطار شهری ", "ایستگاه "] where value.hasPrefix(prefix) {
            value = String(value.dropFirst(prefix.count)); break
        }
        for suffix in [" metro station", " bus stop", " bus station", " brt station", " station"] where value.lowercased().hasSuffix(suffix) {
            value = String(value.dropLast(suffix.count)); break
        }
        if value.hasSuffix(" (ع)") { value = String(value.dropLast(4)) }   // only some stops of a crossing have it
        value = value.trimmingCharacters(in: .whitespaces).split(separator: " ").map { misspelled[String($0)] ?? String($0) }.joined(separator: " ")
        return value.isEmpty ? name : value
    }
    private static func lineNumber(_ reference: String) -> Int? {
        var value = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["BRT", "EXP-", "EXP", "Line ", "خط "] where value.lowercased().hasPrefix(prefix.lowercased()) {
            value = String(value.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            break
        }
        guard !value.isEmpty, value.allSatisfy({ $0.wholeNumberValue != nil }),
              let number = Int(value.compactMap(\.wholeNumberValue).map(String.init).joined()), (1...10000).contains(number) else { return nil }
        return number
    }

    private static func inactive(_ tags: [String: String]) -> Bool {
        ["proposed", "construction", "disused", "abandoned"].contains(tags["state"] ?? "")
            || ["construction", "disused", "abandoned"].contains(tags["railway"] ?? "")
            || tags["construction"] == "yes" || tags["disused"] == "yes" || tags["proposed"] == "yes"
    }
    /// Lines without an OSM colour still need to be told apart on the map.
    private static let palette = ["#E0001F", "#2F4389", "#007E46", "#F59E0B", "#7F0B74", "#0EA5E9", "#DB2777", "#65A30D", "#EA580C", "#6366F1"]
    private static func hexColor(_ value: String?, line: Int) -> String {
        let fallback = palette[(line - 1) % palette.count]
        guard let value else { return fallback }
        if value.count == 7 && value.first == "#" && value.dropFirst().allSatisfy(\.isHexDigit) { return value }
        return ["red": "#E0001F", "blue": "#2F4389", "green": "#007E46", "yellow": "#F8E100", "purple": "#7F0B74", "orange": "#F97316" ][value.lowercased()] ?? fallback
    }
}
