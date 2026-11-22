// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Hana",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "Hana", targets: ["Hana"])
    ],
    targets: [
        .executableTarget(
            name: "Hana",
            path: "Sources/Hana",
            swiftSettings: [
                .defaultIsolation(MainActor.self),
                .swiftLanguageMode(.v6),
            ]
        ),
        .testTarget(
            name: "HanaTests",
            dependencies: ["Hana"],
            path: "Tests/HanaTests",
            swiftSettings: [
                .defaultIsolation(MainActor.self),
                .swiftLanguageMode(.v6),
            ]
        ),
    ]
)
