// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BudgetPal",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "BudgetPalCore",
            targets: ["BudgetPalCore"]
        ),
        .executable(
            name: "BudgetPalApp",
            targets: ["BudgetPalApp"]
        )
    ],
    targets: [
        .target(name: "BudgetPalCore"),
        .executableTarget(
            name: "BudgetPalApp",
            dependencies: ["BudgetPalCore"],
            exclude: ["Info.plist", "BudgetPal.entitlements", "Assets.xcassets"]
        ),
        .testTarget(
            name: "BudgetPalCoreTests",
            dependencies: ["BudgetPalCore"],
            resources: [.process("Fixtures")]
        ),
        .testTarget(
            name: "BudgetPalAppTests",
            dependencies: ["BudgetPalApp", "BudgetPalCore"]
        )
    ]
)
