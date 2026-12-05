// swift-tools-version:5.9
import PackageDescription

// Platformdan bağımsız ölçüm matematiği. ARKit'e bağlı değildir; CI'da `swift test` ile sınanır.
let package = Package(
    name: "AlanCekirdek",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "AlanCekirdek", targets: ["AlanCekirdek"])],
    targets: [
        .target(name: "AlanCekirdek"),
        .testTarget(name: "AlanCekirdekTests", dependencies: ["AlanCekirdek"]),
    ]
)
