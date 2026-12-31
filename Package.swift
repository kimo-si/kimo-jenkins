// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KimoJenkins",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "KimoJenkins", resources: [.copy("JenkinsLogo.png")]),
        .testTarget(name: "KimoJenkinsTests", dependencies: ["KimoJenkins"])
    ]
)
