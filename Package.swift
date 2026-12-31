// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KimoJenkins",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", exact: "0.12.1"),
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.65.0"),
    ],
    targets: [
        .executableTarget(
            name: "KimoJenkins",
            dependencies: [
                .product(name: "MCP", package: "swift-sdk"),
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "NIOHTTP1", package: "swift-nio"),
            ], resources: [.copy("JenkinsLogo.png")]),
        .testTarget(name: "KimoJenkinsTests", dependencies: ["KimoJenkins"]),
    ]
)
