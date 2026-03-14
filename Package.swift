// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "MailAutomation",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MailAutomation", targets: ["MailAutomation"]),
    ],
    targets: [
        .target(name: "MailAutomation"),
        .testTarget(name: "MailAutomationTests", dependencies: ["MailAutomation"]),
    ]
)
