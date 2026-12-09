// swift-tools-version: 6.0

import PackageDescription

// Every type is `@available(iOS 26.0, *)`; the iOS 18 floor lets apps with a lower
// deployment target link it and gate it with `if #available(iOS 26.0, *)`.
let package = Package(
    name: "Tabs",
    platforms: [.iOS(.v18)],
    products: [
        .library(name: "Tabs", targets: ["Tabs"])
    ],
    targets: [
        .target(name: "Tabs", path: "Sources/Tabs")
    ]
)
