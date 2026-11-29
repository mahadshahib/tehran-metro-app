// swift-tools-version:5.9
import PackageDescription

// Builds the city packs bundled in the app from OpenStreetMap, using the app's own importer.
let package = Package(
    name: "osm-packs",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../Packages/MetroData")],
    targets: [.executableTarget(name: "osm-packs", dependencies: [.product(name: "MetroData", package: "MetroData")])]
)
