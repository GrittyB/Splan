// swift-tools-version: 6.0
// SPM 清单：声明 SMPlan 可执行目标及其依赖（HotKey 用于全局热键）。
import PackageDescription

let package = Package(
    name: "SMPlan",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SMPlan", targets: ["SMPlan"])
    ],
    dependencies: [
        .package(url: "https://github.com/soffes/HotKey", from: "0.2.0"),
        .package(url: "https://github.com/swiftlang/swift-testing.git", from: "6.2.4")
    ],
    targets: [
        .executableTarget(
            name: "SMPlan",
            dependencies: ["HotKey"],
            path: "Sources/SMPlan"
        ),
        .testTarget(
            name: "SMPlanTests",
            dependencies: [
                "SMPlan",
                .product(name: "Testing", package: "swift-testing")
            ],
            path: "Tests/SMPlanTests"
        )
    ]
)
