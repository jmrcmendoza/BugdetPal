// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BudgetPal",
    products: [
        .library(
            name: "BudgetPalCore",
            targets: ["BudgetPalCore"]
        )
    ],
    targets: [
        .target(name: "BudgetPalCore"),
        .testTarget(
            name: "BudgetPalCoreTests",
            dependencies: ["BudgetPalCore"],
            resources: [.process("Fixtures")]
        )
    ]
)
