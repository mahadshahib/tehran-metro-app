// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "MetroCommerce", platforms: [.iOS(.v17), .macOS(.v13)], products: [.library(name: "MetroCommerce", targets: ["MetroCommerce"])], targets: [.target(name: "MetroCommerce"), .testTarget(name: "MetroCommerceTests", dependencies: ["MetroCommerce"])])
