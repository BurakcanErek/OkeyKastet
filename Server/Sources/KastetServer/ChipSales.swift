import AppStoreServerLibrary
import Fluent
import Foundation
import OkeyEngine
import Vapor

/// App Store'dan gerçek parayla alınan çip.
///
/// Uygulama satın alınca App Store'un imzaladığı işlemi (JWS) gönderir; sunucu imzayı Apple'ın kök
/// sertifikalarıyla doğrular, ürünü ve hesabı denetler, aynı işlem iki kez işlenmesin diye kaydeder.
///
/// Ortam değişkenleri:
/// - `APPLE_ROOT_CERTS`: Apple kök sertifikalarının (.cer) bulunduğu klasör (varsayılan `AppleRootCerts`)
/// - `APP_APPLE_ID`: App Store Connect'teki sayısal uygulama kimliği; App Store'daki gerçek satışlar için gerekli
/// - `ALLOW_XCODE_PURCHASES=1`: yalnızca yerelde: Xcode'daki deneme satın almalarını (imzasız) kabul et
struct ChipSales: Sendable {
    private let verifiers: [SignedDataVerifier]

    init(logger: Logger) {
        let bundleID = AccountRoutes.bundleID
        let folder = Environment.get("APPLE_ROOT_CERTS") ?? "AppleRootCerts"
        let roots = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [])
            .filter { $0.hasSuffix(".cer") }
            .compactMap { FileManager.default.contents(atPath: "\(folder)/\($0)") }
        let appAppleID = Environment.get("APP_APPLE_ID").flatMap(Int64.init)

        var verifiers: [SignedDataVerifier] = []
        if !roots.isEmpty {
            if let appAppleID,
               let production = try? SignedDataVerifier(rootCertificates: roots, bundleId: bundleID, appAppleId: appAppleID,
                                                        environment: .production, enableOnlineChecks: true) {
                verifiers.append(production)
            }
            // TestFlight ve deneme hesaplarının satın almaları.
            if let sandbox = try? SignedDataVerifier(rootCertificates: roots, bundleId: bundleID, appAppleId: appAppleID,
                                                     environment: .sandbox, enableOnlineChecks: true) {
                verifiers.append(sandbox)
            }
        } else {
            logger.warning("Apple kök sertifikaları bulunamadı (\(folder)); App Store satın almaları doğrulanamaz.")
        }
        if Environment.get("ALLOW_XCODE_PURCHASES") == "1",
           let xcode = try? SignedDataVerifier(rootCertificates: [], bundleId: bundleID, appAppleId: nil,
                                               environment: .xcode, enableOnlineChecks: false) {
            logger.warning("Xcode deneme satın almaları kabul ediliyor (yalnızca yerelde kullan).")
            verifiers.append(xcode)
        }
        self.verifiers = verifiers
    }

    /// İmzalı işlemi doğrular; geçerli değilse nil.
    func verify(_ signed: String) async -> JWSTransactionDecodedPayload? {
        for verifier in verifiers {
            if case let .valid(transaction) = await verifier.verifyAndDecodeTransaction(signedTransaction: signed) {
                return transaction
            }
        }
        return nil
    }
}

/// İşlenmiş App Store işlemleri: aynı işlem iki kez çip vermesin.
final class ChipPurchase: Model, @unchecked Sendable {
    static let schema = "chip_purchases"

    @ID(key: .id) var id: UUID?
    @Field(key: "transaction_id") var transactionID: String
    @Field(key: "player_id") var playerID: UUID
    @Field(key: "product_id") var productID: String
    @Field(key: "chips") var chips: Int
    @Field(key: "environment") var environment: String
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?

    init() {}

    init(transactionID: String, playerID: UUID, productID: String, chips: Int, environment: String) {
        self.transactionID = transactionID
        self.playerID = playerID
        self.productID = productID
        self.chips = chips
        self.environment = environment
    }
}

struct CreateChipPurchases: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema(ChipPurchase.schema)
            .id()
            .field("transaction_id", .string, .required)
            .field("player_id", .uuid, .required)
            .field("product_id", .string, .required)
            .field("chips", .int, .required)
            .field("environment", .string, .required)
            .field("created_at", .datetime)
            .unique(on: "transaction_id")
            .create()
    }

    func revert(on database: Database) async throws {
        try await database.schema(ChipPurchase.schema).delete()
    }
}

/// `POST /shop/chips` → güncel profil.
struct ChipRoutes: RouteCollection {
    let sales: ChipSales

    func boot(routes: RoutesBuilder) throws {
        routes.grouped("shop").post("chips", use: redeem)
    }

    func redeem(req: Request) async throws -> PlayerProfile {
        let id = try await req.player().requireID()
        let body = try req.content.decode(ChipRedemption.self)
        guard let transaction = await sales.verify(body.signedTransaction),
              let transactionID = transaction.transactionId,
              let productID = transaction.productId,
              let pack = ChipStore.pack(productID) else {
            throw Abort(.badRequest, reason: "Satın alma doğrulanamadı.")
        }
        guard transaction.revocationDate == nil else {
            throw Abort(.badRequest, reason: "Bu satın alma iade edilmiş.")
        }
        // Satın alma hangi hesaptan başlatıldıysa çip ona gider.
        if let owner = transaction.appAccountToken, owner != id {
            throw Abort(.forbidden, reason: "Bu satın alma başka bir hesaba ait.")
        }
        let quantity = max(1, Int(transaction.quantity ?? 1))
        return try await req.db.transaction { db in
            guard let player = try await Player.find(id, on: db) else { throw Abort(.unauthorized) }
            // Daha önce işlendiyse yalnızca profili döner: uygulama işlemi kapatabilir.
            if try await ChipPurchase.query(on: db).filter(\.$transactionID == transactionID).first() == nil {
                try await ChipPurchase(transactionID: transactionID, playerID: id, productID: productID,
                                       chips: pack.chips * quantity,
                                       environment: transaction.rawEnvironment ?? "").create(on: db)
                player.chips += pack.chips * quantity
                try await player.save(on: db)
            }
            return player.profile
        }
    }
}
