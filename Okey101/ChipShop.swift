import StoreKit
import SwiftUI

/// Gerçek parayla çip: App Store'dan ürünleri yükler, satın alır, imzalı işlemi sunucuya işletir.
/// İşlem ancak sunucu çipi ekledikten sonra kapatılır (`finish`); uygulama arada kapanırsa
/// bir dahaki açılışta (`processUnfinished`) yeniden denenir, sunucu aynı işlemi iki kez saymaz.
@MainActor @Observable
final class ChipShop {
    private(set) var products: [String: Product] = [:]
    private(set) var isPurchasing = false
    /// Kullanıcıya gösterilecek durum (ör. aile onayı bekleniyor).
    var notice: String?
    private var updates: Task<Void, Never>?

    /// Ürünler App Store'dan gelmedi (bağlantı yok ya da ürünler henüz açık değil).
    private(set) var loadFailed = false

    func load() async {
        guard products.isEmpty else { return }
        let loaded = (try? await Product.products(for: ChipStore.packs.map(\.productID))) ?? []
        products = Dictionary(uniqueKeysWithValues: loaded.map { ($0.id, $0) })
        loadFailed = loaded.isEmpty
    }

    func reload() async {
        products = [:]
        loadFailed = false
        await load()
    }

    /// Paketin en küçük pakete göre lira başına kaç yüzde fazla çip verdiği (gerçek fiyatlardan; %5 altı gösterilmez).
    func bonus(for pack: ChipPack) -> Int? {
        guard let base = ChipStore.packs.first, base != pack,
              let basePrice = products[base.productID]?.price, let price = products[pack.productID]?.price,
              basePrice > 0, price > 0 else { return nil }
        let perUnit = Double(pack.chips) / NSDecimalNumber(decimal: price).doubleValue
        let basePerUnit = Double(base.chips) / NSDecimalNumber(decimal: basePrice).doubleValue
        let percent = Int(((perUnit / basePerUnit - 1) * 100).rounded())
        return percent >= 5 ? percent : nil
    }

    func purchase(_ pack: ChipPack, account: Account) async {
        guard let product = products[pack.productID], let owner = account.accountID else { return }
        isPurchasing = true
        notice = nil
        defer { isPurchasing = false }
        do {
            switch try await product.purchase(options: [.appAccountToken(owner)]) {
            case let .success(result):
                await redeem(result, account: account)
            case .pending:
                notice = "Satın alma onay bekliyor; onaylanınca çiplerin eklenir."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            notice = "Satın alma tamamlanamadı."
        }
    }

    /// Yarım kalan satın almaları işler ve sonrakileri dinler (ör. aile onayıyla sonradan gelen).
    func start(account: Account) {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.unfinished {
                await self?.redeem(result, account: account)
            }
            for await result in Transaction.updates {
                await self?.redeem(result, account: account)
            }
        }
    }

    func stop() {
        updates?.cancel()
        updates = nil
    }

    private func redeem(_ result: VerificationResult<StoreKit.Transaction>, account: Account) async {
        guard case let .verified(transaction) = result, ChipStore.pack(transaction.productID) != nil else { return }
        // Başka bir hesap için alınmışsa o hesap girince işlenir.
        if let owner = transaction.appAccountToken, owner != account.accountID { return }
        if await account.redeem(result.jwsRepresentation) {
            await transaction.finish()
        }
    }
}
