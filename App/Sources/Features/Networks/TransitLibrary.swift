import Foundation
import Observation
import MetroData
import MetroDomain

@MainActor @Observable final class TransitLibrary {
    private(set) var installed: [TransitPack.Metadata] = []
    private let directory: URL
    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("TransitNetworks", isDirectory: true)
        reload()
        // A city installed from an older app version gets the newer bundled data; a newer download is kept.
        for pack in Self.bundled {
            if let current = installed.first(where: { $0.id == pack.metadata.id }), current.version < pack.metadata.version {
                try? install(pack)
            }
        }
    }
    enum LibraryError: Error { case maximumNetworks, noBackup, invalidURL, oversizedDownload }
    func reload() {
        struct Header: Decodable { let metadata: TransitPack.Metadata }
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        installed = files.filter { $0.pathExtension == "json" }.prefix(20).compactMap { url in
            guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= TransitPack.maximumBytes,
                  let data = try? Data(contentsOf: url), let header = try? JSONDecoder().decode(Header.self, from: data),
                  url.deletingPathExtension().lastPathComponent == header.metadata.id else { return nil }
            return header.metadata
        }.sorted { $0.cityEN < $1.cityEN }
    }
    private nonisolated static let tehran = try? MetroDataLoader.loadBundledNetwork()
    private nonisolated static let tehranStations = tehran?.serviceStations ?? []
    private nonisolated static let bundledNetworks = bundled.compactMap { pack in (try? pack.network()).map { (pack, $0) } }
    static func isNearTehran(_ place: Coordinate) -> Bool { isNear(place, tehranStations) }
    private static func isNear(_ place: Coordinate, _ stations: [Station]) -> Bool {
        stations.contains { $0.coordinate.distance(to: place) < MetroNetwork.reach }
    }
    /// Bundled networks with a station within 20 km of a place, for riders whose app is set to another city.
    static func bundled(near place: Coordinate, in packs: [TransitPack] = bundled) -> [TransitPack] {
        packs.filter { isNear(place, $0.stations) }
    }
    /// The best match in each other city, for a search that finds nothing in the active one. A nil pack is Tehran.
    static func matches(_ query: String, outside activeID: String, in networks: [(TransitPack, MetroNetwork)] = bundledNetworks) -> [(pack: TransitPack?, station: Station)] {
        let inTehran = activeID == "tehran-metro" ? nil : tehran?.search(query, limit: 1).first
        return (inTehran.map { [(nil, $0)] } ?? []) + networks.filter { $0.0.metadata.id != activeID }
            .compactMap { pack, network in network.search(query, limit: 1).first.map { (pack, $0) } }
    }
    /// The saved copy of a bundled network, saving it first if needed.
    func ready(_ pack: TransitPack) throws -> TransitPack {
        if let saved = try? load(pack.metadata.id) { return saved }
        try install(pack)
        return pack
    }
    func load(_ id: String) throws -> TransitPack {
        guard installed.contains(where: { $0.id == id }) else { throw LibraryError.invalidURL }
        return try TransitPack.decode(Data(contentsOf: file(id)))
    }
    func install(_ pack: TransitPack) throws {
        _ = try pack.network()
        guard installed.contains(where: { $0.id == pack.metadata.id }) || installed.count < 20 else { throw LibraryError.maximumNetworks }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = file(pack.metadata.id)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(pack)
        guard data.count <= TransitPack.maximumBytes else { throw LibraryError.oversizedDownload }
        if let previous = try? Data(contentsOf: path) { try previous.write(to: backup(pack.metadata.id), options: .atomic) }
        try data.write(to: path, options: .atomic)
        reload()
    }
    func hasBackup(_ id: String) -> Bool { installed.contains { $0.id == id } && FileManager.default.fileExists(atPath: backup(id).path) }
    func rollback(_ id: String) throws -> TransitPack {
        guard hasBackup(id) else { throw LibraryError.noBackup }
        let data = try Data(contentsOf: backup(id))
        let pack = try TransitPack.decode(data)
        guard pack.metadata.id == id else { throw LibraryError.noBackup }
        try install(pack)
        return pack
    }
    func remove(_ id: String) throws {
        guard installed.contains(where: { $0.id == id }) else { return }
        try FileManager.default.removeItem(at: file(id))
        if hasBackup(id) { try FileManager.default.removeItem(at: backup(id)) }
        reload()
    }
    nonisolated static func decodeImport(_ data: Data) throws -> TransitPack {
        if let pack = try? TransitPack.decode(data) { return pack }
        return try TransitPack.tehran(from: data)
    }
    static func download(_ text: String) async throws -> TransitPack {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), url.scheme == "https", url.host != nil,
              url.user == nil, url.password == nil, url.fragment == nil else { throw LibraryError.invalidURL }
        var request = URLRequest(url: url); request.timeoutInterval = 45
        let data = try await downloadedData(request)
        return try await Task.detached(priority: .utility) { try decodeImport(data) }.value
    }
    /// City packs built by scripts/osm-packs and shipped in the app, so they work offline with no download.
    nonisolated static let bundled: [TransitPack] = (Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
        .filter { $0.lastPathComponent.hasSuffix("-metro.json") || $0.lastPathComponent.hasSuffix("-brt.json") }
        .compactMap { try? decodeImport(Data(contentsOf: $0)) }
        .sorted { ($0.metadata.cityEN, $0.metadata.mode.rawValue) < ($1.metadata.cityEN, $1.metadata.mode.rawValue) }

    static func downloadCity(_ city: OpenTransitCity, mode: TransitPack.Metadata.Mode) async throws -> OpenTransitImporter.Result {
        // The main Overpass server is often overloaded (502) or slow; the mirror answered when it did not.
        var lastError: Error = LibraryError.invalidURL
        for server in ["https://overpass-api.de/api/interpreter", "https://maps.mail.ru/osm/tools/overpass/api/interpreter"] {
            var components = URLComponents(string: server)!
            components.queryItems = [URLQueryItem(name: "data", value: city.query(mode: mode))]
            var request = URLRequest(url: components.url!); request.timeoutInterval = 120
            request.setValue("MetroHamrah/1.0 (on-demand public transport download)", forHTTPHeaderField: "User-Agent")
            do {
                let data = try await downloadedData(request)
                return try await Task.detached(priority: .utility) { try OpenTransitImporter.decode(data, city: city, mode: mode) }.value
            } catch { lastError = error }
        }
        throw lastError
    }
    func export(_ id: String) throws -> URL {
        let pack = try load(id)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("MetroNetworkExport-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(id + ".json")
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(pack).write(to: url, options: .atomic)
        return url
    }
    nonisolated private static func downloadedData(_ request: URLRequest) async throws -> Data {
        let session = URLSession(configuration: .ephemeral, delegate: NetworkDownloadGuard(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (local, response) = try await session.download(for: request)
        defer { try? FileManager.default.removeItem(at: local) }
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode), response.url?.scheme == "https" else { throw LibraryError.invalidURL }
        let size = try local.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? .max
        guard size <= TransitPack.maximumBytes else { throw LibraryError.oversizedDownload }
        return try Data(contentsOf: local)
    }
    private func file(_ id: String) -> URL { directory.appendingPathComponent(id).appendingPathExtension("json") }
    private func backup(_ id: String) -> URL { directory.appendingPathComponent(id).appendingPathExtension("backup") }
}

private final class NetworkDownloadGuard: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > Int64(TransitPack.maximumBytes) || totalBytesExpectedToWrite > Int64(TransitPack.maximumBytes) { downloadTask.cancel() }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url?.scheme == "https" ? request : nil)
    }
}
