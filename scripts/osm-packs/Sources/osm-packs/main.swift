import Foundation
import MetroData
import MetroDomain

// Usage: swift run osm-packs <city> <metro|brt> <output.json>
// Fetches with the app's Overpass query, imports with the app's importer, and refuses to write a
// pack unless every line can be ridden end to end in both directions.
let args = CommandLine.arguments
guard args.count == 4, let city = OpenTransitCity(rawValue: args[1]), let mode = TransitPack.Metadata.Mode(rawValue: args[2]) else {
    print("usage: osm-packs <\(OpenTransitCity.allCases.map(\.rawValue).joined(separator: "|"))> <metro|brt> <output.json>"); exit(2)
}
let mirrors = ["https://overpass-api.de/api/interpreter", "https://maps.mail.ru/osm/tools/overpass/api/interpreter"]
var data: Data?
for mirror in mirrors where data == nil {
    var request = URLRequest(url: URL(string: mirror)!, timeoutInterval: 150)
    request.httpMethod = "POST"
    request.setValue("MetroHamrah-data/1.0", forHTTPHeaderField: "User-Agent")
    request.httpBody = "data=\(city.query(mode: mode))".addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "=")))!.data(using: .utf8)
    if let (body, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 { data = body }
    else { print("\(mirror) failed, trying next") }
}
guard let data else { print("all Overpass mirrors failed"); exit(1) }
let result = try OpenTransitImporter.decode(data, city: city, mode: mode)
let pack = result.pack
let engine = RoutingEngine(network: try pack.scopedNetwork())
var failures: [String] = []
for line in pack.lines {
    let a = "\(pack.metadata.id)::\(line.orderedStations.first!)", b = "\(pack.metadata.id)::\(line.orderedStations.last!)"
    for (from, to) in [(a, b), (b, a)] where (try? engine.route(from: from, to: to, mode: .fewestStops)) == nil {
        failures.append("line \(line.id): \(from) -> \(to)")
    }
}
// Every line must reach every other line, or an interchange went missing.
for a in pack.lines { for b in pack.lines where a.id < b.id {
    let from = "\(pack.metadata.id)::\(a.orderedStations.first!)", to = "\(pack.metadata.id)::\(b.orderedStations.first!)"
    if (try? engine.route(from: from, to: to, mode: .fewestStops)) == nil { failures.append("no transfer: line \(a.id) -> line \(b.id)") }
} }
let english = pack.stations.filter { $0.nameEN != $0.nameFA }.count
print("\(pack.metadata.id): \(pack.stations.count) stations, lines \(pack.lines.map { "\($0.id)(\($0.orderedStations.count))" }.joined(separator: " ")), English names \(english)/\(pack.stations.count), OSM \(pack.metadata.version)")
guard failures.isEmpty else { print("NOT WRITTEN, one-way or broken:\n" + failures.joined(separator: "\n")); exit(1) }
let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
try encoder.encode(pack).write(to: URL(fileURLWithPath: args[3]))
print("wrote \(args[3])")
