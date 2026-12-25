// swift-tools-version:6.2
import PackageDescription

// Consistent with SwiftLintRuleStudio: explicit Swift 6 language mode + the
// MemberImportVisibility upcoming feature. MainActor default isolation is NOT
// applied here — config parsing feeds the background AST engine.
let swiftSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
    name: "SwiftProjectLintConfig",
    platforms: [
        .macOS(.v26),
        .iOS(.v26),
    ],
    products: [
        .library(
            name: "SwiftProjectLintConfig",
            targets: ["SwiftProjectLintConfig"]
        ),
    ],
    dependencies: [
        .package(path: "../SwiftProjectLintModels"),
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.0.0"),
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "603.0.2"),
    ],
    targets: [
        .target(
            name: "SwiftProjectLintConfig",
            dependencies: [
                "SwiftProjectLintModels",
                .product(name: "Yams", package: "Yams"),
                // Suppression comments are read from the syntax tree, so text in a string is never
                // mistaken for one.
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftParser", package: "swift-syntax"),
            ],
            path: "Sources/SwiftProjectLintConfig",
            swiftSettings: swiftSettings
        ),
    ]
)
