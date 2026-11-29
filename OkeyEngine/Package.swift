// swift-tools-version: 6.0
// Oyun motoru. Uygulama hedefi bu kaynakları doğrudan derler; bu paket motoru
// simülatör açmadan `swift test` ile hızlıca test etmek içindir.
import PackageDescription

let package = Package(
    name: "OkeyEngine",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "OkeyEngine", targets: ["OkeyEngine"])],
    targets: [
        .target(name: "OkeyEngine"),
        .testTarget(name: "OkeyEngineTests", dependencies: ["OkeyEngine"]),
    ]
)
