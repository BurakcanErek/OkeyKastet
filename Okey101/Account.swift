import AuthenticationServices
import Foundation
import Security

/// Çevrimiçi hesap: giriş (Apple ya da misafir), profil, çip ve günlük hediye.
/// Oturum anahtarı ve misafir anahtarı Anahtar Zinciri'nde saklanır.
@MainActor @Observable
final class Account {
    private(set) var profile: PlayerProfile? {
        // Seçili ıstaka cihazda da tutulur: oyun ekranı ve çevrimdışı oyun oradan okur.
        didSet {
            guard let profile else { return }
            UserDefaults.standard.set(profile.equipped(.rack), forKey: RackSkin.storageKey)
            UserDefaults.standard.set(profile.equipped(.table), forKey: TableSkin.storageKey)
            UserDefaults.standard.set(profile.equipped(.tiles), forKey: TileSkin.storageKey)
        }
    }
    /// Sunucuyla konuşulurken (giriş, kaydetme...).
    private(set) var isBusy = false
    /// Son hata (kullanıcıya gösterilir).
    var error: String?
    /// Kayıtlı oturum denenip bitti mi (açılışta profil yüklenirken giriş ekranı yanıp sönmesin).
    private(set) var restored = false

    /// WebSocket'te `auth` mesajıyla gönderilen oturum anahtarı.
    private(set) var token: String? = Keychain.read(Keychain.sessionKey)

    var isSignedIn: Bool { profile != nil && token != nil }
    /// Arkadaşlar, istekler ve masaya çağrılar (profil ekranındayken düzenli tazelenir).
    private(set) var friends: FriendsResponse?
    /// Son yüklenen sıralama.
    private(set) var leaderboard: Leaderboard?
    /// Yazışmalar (Mesajlar sekmesi).
    private(set) var conversations: [Conversation]?
    /// Hesap kimliği (App Store satın alımında `appAccountToken`).
    var accountID: UUID? { profile?.id.flatMap(UUID.init(uuidString:)) }

    // MARK: - Giriş

    /// Açılışta kayıtlı oturumla profili yükler.
    func restore() async {
        defer { restored = true }
        guard token != nil, profile == nil else { return }
        await request { try await self.call("GET", "me", as: PlayerProfile.self) }
            .map { profile = $0 }
    }

    func signInAsGuest(name: String?) async {
        let secret = Keychain.read(Keychain.guestKey) ?? {
            let created = Self.randomSecret()
            Keychain.write(created, for: Keychain.guestKey)
            return created
        }()
        await signIn(path: "auth/guest", AuthRequest(credential: secret, name: name))
    }

    /// "Apple ile giriş" düğmesinin sonucu.
    func signInWithApple(_ result: Result<ASAuthorization, Error>, fallbackName: String?) async {
        switch result {
        case let .success(authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.identityToken, let identity = String(data: data, encoding: .utf8) else {
                error = "Apple girişi tamamlanamadı."
                return
            }
            // Ad yalnızca ilk girişte gelir.
            let name = credential.fullName?.givenName.flatMap { $0.isEmpty ? nil : $0 } ?? fallbackName
            await signIn(path: "auth/apple", AuthRequest(credential: identity, name: name))
        case let .failure(failure):
            if (failure as? ASAuthorizationError)?.code != .canceled {
                error = "Apple girişi tamamlanamadı."
            }
        }
    }

    /// Misafir hesabını Apple kimliğine bağlar; çipler ve ıstakalar korunur.
    func linkApple(_ result: Result<ASAuthorization, Error>) async {
        guard let identity = appleIdentity(result) else { return }
        guard let response = await request({
            try await self.call("POST", "auth/link", body: AuthRequest(credential: identity, name: nil), as: AuthResponse.self)
        }) else { return }
        Keychain.write(response.token, for: Keychain.sessionKey)
        // Misafir anahtarı artık bu hesabı açmaz; bir dahaki misafir girişi yeni hesap açar.
        Keychain.delete(Keychain.guestKey)
        token = response.token
        profile = response.profile
    }

    /// Hesabı kalıcı olarak siler. Apple hesabında yeni bir Apple onayı gerekir (Apple'daki bağ da kaldırılır).
    /// Başarılıysa true döner.
    func deleteAccount(_ apple: Result<ASAuthorization, Error>?) async -> Bool {
        var code: String?
        if let apple {
            guard case let .success(authorization) = apple,
                  let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.authorizationCode else {
                if case let .failure(failure) = apple, (failure as? ASAuthorizationError)?.code == .canceled { return false }
                error = "Apple onayı alınamadı."
                return false
            }
            code = String(data: data, encoding: .utf8)
        }
        guard await request({
            try await self.call("POST", "me/delete", body: AccountDeletion(appleCode: code), as: Nothing.self)
        }) != nil else { return false }
        signOut()
        Keychain.delete(Keychain.guestKey)
        return true
    }

    private func appleIdentity(_ result: Result<ASAuthorization, Error>) -> String? {
        switch result {
        case let .success(authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.identityToken, let identity = String(data: data, encoding: .utf8) else {
                error = "Apple girişi tamamlanamadı."
                return nil
            }
            return identity
        case let .failure(failure):
            if (failure as? ASAuthorizationError)?.code != .canceled {
                error = "Apple girişi tamamlanamadı."
            }
            return nil
        }
    }

    /// Çıkış: oturum silinir. Misafir anahtarı kalır, misafir girişi aynı hesaba döner.
    func signOut() {
        Keychain.delete(Keychain.sessionKey)
        token = nil
        profile = nil
        friends = nil
        leaderboard = nil
        conversations = nil
    }

    private func signIn(path: String, _ body: AuthRequest) async {
        guard let response = await request({ try await self.call("POST", path, body: body, as: AuthResponse.self) }) else {
            return
        }
        Keychain.write(response.token, for: Keychain.sessionKey)
        token = response.token
        profile = response.profile
    }

    // MARK: - Profil

    func update(name: String? = nil, avatar: Int? = nil, equip: ShopRef? = nil) async {
        await request {
            try await self.call("PATCH", "me", body: ProfileUpdate(name: name, avatar: avatar, equip: equip), as: PlayerProfile.self)
        }
        .map { profile = $0 }
    }

    // MARK: - Arkadaşlar ve sıralama

    /// Sessizce tazeler (hata göstermez): arka planda düzenli çağrılır.
    func refreshFriends() async {
        guard token != nil else { return }
        if let fresh = try? await call("GET", "friends", as: FriendsResponse.self) { friends = fresh }
    }

    /// Arkadaş koduyla ya da (masada tanışılan oyuncu için) hesap kimliğiyle istek gönderir; başarılıysa true.
    func addFriend(code: String = "", id: String? = nil) async -> Bool {
        guard let fresh = await request({
            try await self.call("POST", "friends/add", body: FriendAdd(code: code, id: id), as: FriendsResponse.self)
        }) else { return false }
        friends = fresh
        return true
    }

    func acceptFriend(_ id: String) async {
        await request { try await self.call("POST", "friends/accept", body: FriendAction(id: id), as: FriendsResponse.self) }
            .map { friends = $0 }
    }

    /// İsteği reddeder, gönderilen isteği geri çeker ya da arkadaşlıktan çıkarır.
    func removeFriend(_ id: String) async {
        await request { try await self.call("POST", "friends/remove", body: FriendAction(id: id), as: FriendsResponse.self) }
            .map { friends = $0 }
    }

    func declinePaired(_ invite: QuickInvite) async {
        _ = try? await call("POST", "friends/decline-paired", body: FriendAction(id: invite.id), as: Nothing.self)
        await refreshFriends()
    }

    /// Arkadaşı özel masaya çağırır; başarılıysa true.
    func inviteFriend(_ id: String, code: String, asPartner: Bool = false) async -> Bool {
        await request({
            let invite = FriendInvite(id: id, code: code, asPartner: asPartner ? true : nil)
            return try await self.call("POST", "friends/invite", body: invite, as: Nothing.self)
        }) != nil
    }

    // MARK: - Mesajlar

    /// Yazışmaları sessizce tazeler.
    func loadConversations() async {
        guard token != nil else { return }
        if let fresh = try? await call("GET", "conversations", as: [Conversation].self) { conversations = fresh }
    }

    /// Toplam okunmamış mesaj.
    var unreadTotal: Int { friends?.unread.values.reduce(0, +) ?? 0 }

    /// Yazışma geçmişi (`after`: bu andan sonrakiler). Sessizdir: düzenli çağrılır.
    func messages(with friend: String, after: Double? = nil) async -> [ChatMessage]? {
        let path = after.map { "messages/\(friend)?after=\($0)" } ?? "messages/\(friend)"
        return try? await call("GET", path, as: [ChatMessage].self)
    }

    func send(_ text: String, to friend: String) async -> ChatMessage? {
        await request { try await self.call("POST", "messages", body: SendMessage(to: friend, text: text), as: ChatMessage.self) }
    }

    /// Engeller: arkadaşlık biter, yazışma kapanır.
    func block(_ id: String) async -> Bool {
        guard await request({ try await self.call("POST", "friends/block", body: FriendAction(id: id), as: Nothing.self) }) != nil
        else { return false }
        await refreshFriends()
        return true
    }

    func report(_ id: String, messageID: String?, reason: String) async -> Bool {
        await request({
            try await self.call("POST", "reports", body: Report(id: id, messageID: messageID, reason: reason), as: Nothing.self)
        }) != nil
    }

    func loadLeaderboard() async {
        await request { try await self.call("GET", "leaderboard", as: Leaderboard.self) }
            .map { leaderboard = $0 }
    }

    // MARK: - Mağaza

    /// App Store'un imzalı satın alma işlemini sunucuya işletir; çip eklendiyse (ya da daha önce eklenmişse) true.
    func redeem(_ signedTransaction: String) async -> Bool {
        guard let fresh = await request({
            try await self.call("POST", "shop/chips", body: ChipRedemption(signedTransaction: signedTransaction),
                                as: PlayerProfile.self)
        }) else { return false }
        profile = fresh
        return true
    }

    /// Ürünü çiple satın alır; alınan ürün hemen kullanılır.
    func buy(_ item: ShopItem) async {
        await request { try await self.call("POST", "shop/buy", body: item.ref, as: PlayerProfile.self) }
            .map { profile = $0 }
    }

    func claimDaily() async {
        await request { try await self.call("POST", "me/daily", as: PlayerProfile.self) }
            .map { profile = $0 }
    }

    /// İstemci bakiyeyi artıramaz. Reklam tamamlandığında Google'ın
    /// sunucuya ilettiği doğrulanmış işlem beklenir.
    func adStatus(ticket: String? = nil, issue: Bool = false) async throws -> AdRewardStatus {
        let path = "me/rewarded" + (ticket.map { "?ticket=\($0)" } ?? "")
        return try await call(issue ? "POST" : "GET", path, as: AdRewardStatus.self)
    }

    /// Profili sunucudan tazeler (ör. masadan dönünce).
    func refresh() async {
        guard token != nil else { return }
        if let fresh = try? await call("GET", "me", as: PlayerProfile.self) { profile = fresh }
    }

    /// Masada değişen çip bakiyesi (ör. ek süre alındı).
    func updateChips(_ value: Int) {
        profile?.chips = value
    }

    /// Hızlı maç sonucu gelen güncel profil.
    func apply(_ result: MatchResult) {
        profile = result.profile
    }

    // MARK: - HTTP

    private struct ServerError: Decodable, Error {
        let reason: String
    }

    private struct Unauthorized: Error {}

    /// Gövdesi olmayan yanıt (204).
    private struct Nothing: Decodable {}

    @discardableResult
    private func request<T>(_ work: @escaping () async throws -> T) async -> T? {
        isBusy = true
        error = nil
        defer { isBusy = false }
        do {
            return try await work()
        } catch is Unauthorized {
            signOut()
            error = "Oturumun sona erdi; yeniden giriş yap."
        } catch let failure as ServerError {
            error = failure.reason
        } catch {
            self.error = "Sunucuya ulaşılamadı."
        }
        return nil
    }

    private func call<T: Decodable>(_ method: String, _ path: String, body: (any Encodable)? = nil,
                                    as type: T.Type) async throws -> T {
        // "yol?sorgu": sorgu kısmı yola eklenirse kaçışlanır, ayrı verilir.
        let parts = path.split(separator: "?", maxSplits: 1).map(String.init)
        var url = Self.baseURL.appending(path: parts[0])
        if parts.count == 2, var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            components.percentEncodedQuery = parts[1]
            url = components.url ?? url
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401, ["me", "shop", "friends", "leaderboard", "messages", "reports", "conversations"].contains(where: path.hasPrefix) { throw Unauthorized() }
        guard (200..<300).contains(status) else {
            throw (try? JSONDecoder().decode(ServerError.self, from: data)) ?? ServerError(reason: "Sunucu hatası (\(status)).")
        }
        if let nothing = Nothing() as? T { return nothing }
        return try JSONDecoder().decode(T.self, from: data)
    }

    /// Sunucunun gizlilik politikası sayfası.
    static var privacyURL: URL { baseURL.appending(path: "gizlilik") }

    /// WebSocket adresinden HTTP adresi: ws://h:p/ws → http://h:p
    static var baseURL: URL {
        var components = URLComponents(url: OnlineSession.serverURL, resolvingAgainstBaseURL: false)!
        components.scheme = components.scheme == "wss" ? "https" : "http"
        components.path = ""
        return components.url!
    }

    private static func randomSecret() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}

/// Anahtar Zinciri'nde küçük metinler (yalnızca bu cihazda, kilit açıldıktan sonra okunur).
enum Keychain {
    static let sessionKey = "oturum"
    static let guestKey = "misafir"
    private static let service = "com.burakcanerek.okeykastet.hesap"

    static func read(_ key: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: key, kSecReturnData as String: true]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ value: String, for key: String) {
        delete(key)
        let item: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: key, kSecValueData as String: Data(value.utf8),
                                   kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        SecItemAdd(item as CFDictionary, nil)
    }

    static func delete(_ key: String) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: key]
        SecItemDelete(query as CFDictionary)
    }
}
