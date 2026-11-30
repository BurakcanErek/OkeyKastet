// swift-tools-version: 6.0
// Okey Kastet çevrimiçi masa sunucusu. Oyun motorunu (`OkeyEngine`) uygulamayla ortak kullanır:
// kurallar tek yerde, sunucu hakemdir.
import PackageDescription

let package = Package(
    name: "KastetServer",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/vapor/vapor.git", from: "4.100.0"),
        .package(path: "../OkeyEngine"),
    ],
    targets: [
        .executableTarget(
            name: "KastetServer",
            dependencies: [
                .product(name: "Vapor", package: "vapor"),
                .product(name: "OkeyEngine", package: "OkeyEngine"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
