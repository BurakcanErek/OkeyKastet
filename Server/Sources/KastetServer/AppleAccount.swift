import Foundation
import JWT
import Vapor

/// Apple ile girişin bağını kaldırma (hesap silinince Apple bunu ister).
///
/// Apple'a giden istekler bir "client secret" ile imzalanır; bunun için Apple Developer'dan
/// "Sign in with Apple" yetkili bir anahtar (.p8) gerekir. Ortam değişkenleri:
/// - `APPLE_TEAM_ID`: takım kimliği
/// - `APPLE_KEY_ID`: anahtar kimliği
/// - `APPLE_PRIVATE_KEY`: .p8 dosyasının içeriği (PEM)
/// Tanımlı değilse hesap yine silinir, yalnızca Apple'daki bağ kaldırılamaz (günlüğe yazılır).
enum AppleAccount {
    private static let teamID = Environment.get("APPLE_TEAM_ID")
    private static let keyID = Environment.get("APPLE_KEY_ID")
    private static let privateKey = Environment.get("APPLE_PRIVATE_KEY")

    static var isConfigured: Bool { teamID != nil && keyID != nil && privateKey != nil }

    /// Açılışta imza anahtarını yükler.
    static func configure(_ app: Application) async throws {
        guard let keyID, let privateKey else { return }
        let key = try ES256PrivateKey(pem: privateKey.replacingOccurrences(of: "\\n", with: "\n"))
        await app.jwt.keys.add(ecdsa: key, kid: JWKIdentifier(string: keyID))
    }

    private struct ClientSecret: JWTPayload {
        var iss: IssuerClaim
        var iat: IssuedAtClaim
        var exp: ExpirationClaim
        var aud: AudienceClaim
        var sub: SubjectClaim

        func verify(using _: some JWTAlgorithm) async throws {}
    }

    private struct TokenResponse: Content {
        let refresh_token: String?
        let id_token: String?
    }

    /// Yetki kodunu Apple'da jetona çevirir, kimliğin bu oyuncuya ait olduğunu doğrular ve bağı kaldırır.
    static func revoke(code: String, subject: String, on req: Request) async {
        guard isConfigured, let teamID, let keyID else {
            req.logger.warning("Apple bağı kaldırılamadı: APPLE_TEAM_ID / APPLE_KEY_ID / APPLE_PRIVATE_KEY tanımlı değil.")
            return
        }
        do {
            let now = Date()
            let secret = try await req.jwt.sign(
                ClientSecret(iss: .init(value: teamID), iat: .init(value: now), exp: .init(value: now.addingTimeInterval(300)),
                             aud: .init(value: ["https://appleid.apple.com"]), sub: .init(value: AccountRoutes.bundleID)),
                kid: JWKIdentifier(string: keyID))

            let tokens = try await req.client.post("https://appleid.apple.com/auth/token") { out in
                try out.content.encode([
                    "client_id": AccountRoutes.bundleID, "client_secret": secret,
                    "code": code, "grant_type": "authorization_code",
                ], as: .urlEncodedForm)
            }.content.decode(TokenResponse.self)

            guard let idToken = tokens.id_token, let refresh = tokens.refresh_token,
                  try await req.jwt.apple.verify(idToken, applicationIdentifier: AccountRoutes.bundleID).subject.value == subject
            else {
                req.logger.warning("Apple bağı kaldırılamadı: jeton alınamadı ya da başka bir hesaba ait.")
                return
            }
            let response = try await req.client.post("https://appleid.apple.com/auth/revoke") { out in
                try out.content.encode([
                    "client_id": AccountRoutes.bundleID, "client_secret": secret,
                    "token": refresh, "token_type_hint": "refresh_token",
                ], as: .urlEncodedForm)
            }
            if response.status != .ok {
                req.logger.warning("Apple bağı kaldırılamadı: \(response.status)")
            }
        } catch {
            req.logger.warning("Apple bağı kaldırılamadı: \(error)")
        }
    }
}
