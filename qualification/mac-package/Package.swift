// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "Probe",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Probe", targets: ["Probe"])],
    targets: [.target(name: "ProbeC"), .executableTarget(name: "Probe", dependencies: ["ProbeC"], resources: [.process("Shaders")])]
)
