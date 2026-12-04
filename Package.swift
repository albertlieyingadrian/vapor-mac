// swift-tools-version: 6.0
import PackageDescription

var dependencies: [Package.Dependency] = []
var products: [Product] = [
    .library(name: "VaporMacCore", targets: ["VaporMacCore"]),
]
var targets: [Target] = [
    .target(name: "VaporMacCore"),
    .testTarget(
        name: "VaporMacCoreTests",
        dependencies: ["VaporMacCore"],
        resources: [.copy("Fixtures")]
    ),
]

#if os(macOS)
dependencies.append(.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.6.4"))
products.append(.executable(name: "Vapor", targets: ["VaporApp"]))
targets.append(
    .executableTarget(
        name: "VaporApp",
        dependencies: [
            "VaporMacCore",
            .product(name: "Sparkle", package: "Sparkle"),
        ]
    )
)
#endif

let package = Package(
    name: "VaporMac",
    platforms: [
        .macOS(.v14),
    ],
    products: products,
    dependencies: dependencies,
    targets: targets
)
