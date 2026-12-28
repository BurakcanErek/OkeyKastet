import Crypto
import Foundation
import OkeyEngine
import Vapor

/// AdMob anahtarları yalnızca Google'ın sabit adresinden alınır. İstek
/// içindeki anahtar numarası bir adres veya bir güven kaynağı değildir.
actor GoogleRewardKeys {
    private struct KeyList: Decodable {
        struct Entry: Decodable { let keyId: Int64; let pem: String }
        let keys: [Entry]
    }
    private var keys: [Int64: P256.Signing.PublicKey] = [:]
    private var refreshed = Date.distantPast
    private var loading: Task<[Int64: P256.Signing.PublicKey], Error>?

    func key(_ id: Int64, using client: any Vapor.Client) async throws -> P256.Signing.PublicKey {
        let age = Date.now.timeIntervalSince(refreshed)
        if age < 3600, let key = keys[id] { return key }
        if age < 60 { throw Abort(.forbidden) }
        if loading == nil {
            loading = Task {
                let response = try await client.get("https://www.gstatic.com/admob/reward/verifier-keys.json")
                guard response.status == .ok else { throw Abort(.serviceUnavailable) }
                let entries = try response.content.decode(KeyList.self).keys
                var keys: [Int64: P256.Signing.PublicKey] = [:]
                for entry in entries {
                    keys[entry.keyId] = try P256.Signing.PublicKey(pemRepresentation: entry.pem)
                }
                guard !keys.isEmpty else { throw Abort(.serviceUnavailable) }
                return keys
            }
        }
        guard let task = loading else { throw Abort(.serviceUnavailable) }
        defer { loading = nil }
        do {
            keys = try await task.value
            refreshed = .now
        } catch {
            if age < 86_400, let key = keys[id] { return key }
            throw Abort(.serviceUnavailable)
        }
        guard let key = keys[id] else { throw Abort(.forbidden) }
        return key
    }
}

/// Google imzayı son iki parametreden önce gelen ham sorgu üzerinde üretir.
/// URL kodlaması ve parametrelerin sırası imza denetiminden önce değişmez.
struct AdCallback {
    let keyID: Int64
    private let content: String
    private let signature: P256.Signing.ECDSASignature

    init(query: String) throws {
        let fields = query.split(separator: "&", omittingEmptySubsequences: false)
        guard query.utf8.count <= 8192, fields.count > 2,
              fields[fields.count - 2].hasPrefix("signature="),
              let last = fields.last, last.hasPrefix("key_id="),
              let id = Int64(last.dropFirst(7)) else { throw Abort(.badRequest) }
        var encoded = fields[fields.count - 2].dropFirst(10).removingPercentEncoding ?? ""
        encoded = encoded.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        encoded += String(repeating: "=", count: (4 - encoded.count % 4) % 4)
        guard let data = Data(base64Encoded: encoded),
              let parsed = try? P256.Signing.ECDSASignature(derRepresentation: data)
        else { throw Abort(.forbidden) }
        keyID = id
        signature = parsed
        content = fields.dropLast(2).joined(separator: "&")
    }

    struct Reward {
        let ticket: UUID
        let transaction: String
        let time: Date
    }

    func verified(key: P256.Signing.PublicKey, unit: String) throws -> Reward? {
        guard key.isValidSignature(signature, for: Data(content.utf8)) else { throw Abort(.forbidden) }
        var fields = [String: String]()
        for part in content.split(separator: "&") {
            let pair = part.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.count == 2, let name = pair[0].removingPercentEncoding,
                  let value = pair[1].removingPercentEncoding, fields[name] == nil,
                  name != "signature", name != "key_id" else { throw Abort(.badRequest) }
            fields[name] = value
        }
        // İmzalı AdMob panel denemesi hiçbir oyuncuya çip vermez.
        if fields["custom_data"] == "verify" { return nil }
        guard fields["ad_unit"] == unit, fields["reward_item"] == "chip",
              fields["reward_amount"] == String(Chips.adReward),
              let text = fields["custom_data"], let ticket = UUID(uuidString: text),
              let transaction = fields["transaction_id"], (1...128).contains(transaction.utf8.count),
              let epoch = fields["timestamp"].flatMap(Int64.init), epoch > 0
        else { throw Abort(.forbidden) }
        let divisor: Double = epoch >= 1_000_000_000_000_000 ? 1_000_000 : 1_000
        return Reward(ticket: ticket, transaction: transaction, time: Date(timeIntervalSince1970: Double(epoch) / divisor))
    }
}
