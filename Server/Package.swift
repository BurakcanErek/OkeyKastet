// swift-tools-version: 6.0
// Okey Kastet çevrimiçi masa sunucusu. Oyun motorunu (`OkeyEngine`) uygulamayla ortak kullanır:
// kurallar tek yerde, sunucu hakemdir.
import PackageDescription

let package = Package(
    name: "KastetServer",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/vapor/vapor.git", from: "4.100.0"),
        .package(url: "https://github.com/vapor/fluent.git", from: "4.12.0"),
        .package(url: "https://github.com/vapor/fluent-sqlite-driver.git", from: "4.8.0"),
        .package(url: "https://github.com/vapor/fluent-postgres-driver.git", from: "2.10.0"),
        .package(url: "https://github.com/vapor/jwt.git", from: "5.0.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "3.15.1"),
        .package(url: "https://github.com/vapor/sql-kit.git", from: "3.36.0"),
        .package(url: "https://github.com/apple/app-store-server-library-swift.git", from: "6.0.0"),
        .package(path: "../OkeyEngine"),
    ],
    targets: [
        .executableTarget(
            name: "KastetServer",
            dependencies: [
                .product(name: "Vapor", package: "vapor"),
                .product(name: "Fluent", package: "fluent"),
                .product(name: "FluentSQLiteDriver", package: "fluent-sqlite-driver"),
                .product(name: "FluentPostgresDriver", package: "fluent-postgres-driver"),
                .product(name: "JWT", package: "jwt"),
                .product(name: "Crypto", package: "swift-crypto"),
                .product(name: "SQLKit", package: "sql-kit"),
                .product(name: "AppStoreServerLibrary", package: "app-store-server-library-swift"),
                .product(name: "OkeyEngine", package: "OkeyEngine"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "KastetServerTests", dependencies: [
            "KastetServer",
            .product(name: "OkeyEngine", package: "OkeyEngine"),
            .product(name: "Crypto", package: "swift-crypto"),
            .product(name: "FluentSQLiteDriver", package: "fluent-sqlite-driver"),
            .product(name: "Vapor", package: "vapor"),
        ]),
    ]
)
