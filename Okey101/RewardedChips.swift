import Foundation
import GoogleMobileAds
import Observation
import UIKit
import UserMessagingPlatform

/// Sadece oyuncu ödül teklifini kabul edince izin akışı ve reklam yüklemesi başlar.
@MainActor @Observable
final class RewardedChips: NSObject, FullScreenContentDelegate {
    private static let testPublisher = "ca-app-pub-3940256099942544"
    private static let unit = Bundle.main.object(forInfoDictionaryKey: "RewardedAdUnitID") as? String ?? ""
    private static let app = Bundle.main.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String ?? ""
    static var demo: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }
    static var enabled: Bool {
        if demo { return unit == testPublisher + "/1712485313" && app == testPublisher + "~1458002511" }
        let pieces = app.split(separator: "~")
        return pieces.count == 2 && app.hasPrefix("ca-app-pub-") && !app.hasPrefix(testPublisher)
            && unit.hasPrefix(String(pieces[0]) + "/") && unit.split(separator: "/").count == 2
    }

    enum Phase { case idle, preparing, showing, confirming }
    private(set) var phase: Phase = .idle
    private(set) var used = 0
    private var matchingUnit = false
    var available: Bool { Self.enabled && (Self.demo || matchingUnit) }
    private(set) var privacyOptions = false
    var notice: String?
    private var owner: UUID?
    private var pending: String?
    private var earned = false
    @ObservationIgnored private var ad: RewardedAd?
    @ObservationIgnored private weak var account: Account?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var checkTask: Task<Void, Never>?
    private static var started = false

    var exhausted: Bool { used >= Chips.adsPerDay }
    var isBusy: Bool { phase != .idle }
    var label: String {
        if phase == .confirming { return "Ödül doğrulanıyor…" }
        if phase == .preparing { return "Hazırlanıyor…" }
        if phase == .showing { return "Reklam oynatılıyor…" }
        if exhausted { return "Bugün tamamlandı" }
        return Self.demo ? "Test reklamı" : "Reklam izle"
    }

    func refresh(_ account: Account, reset: Bool = false) async {
        guard Self.enabled else { return }
        let id = account.accountID
        if owner != id {
            cancel()
            owner = id
            matchingUnit = false
            used = 0
            notice = nil
            pending = nil
        }
        self.account = account
        guard let id, !isBusy else { return }
        if Self.demo {
            if reset { used = 0 }
            return
        }
        let response = try? await account.adStatus(ticket: pending)
        guard account.accountID == id, !isBusy, !Task.isCancelled else { return }
        matchingUnit = response?.adUnitID == Self.unit
        if let status = response {
            used = status.used
            if status.credited {
                pending = nil
                account.updateChips(status.balance)
                notice = "\(Chips.adReward) çip hesabına eklendi."
            }
        }
    }

    func cancel() {
        loadTask?.cancel()
        checkTask?.cancel()
        loadTask = nil
        checkTask = nil
        ad = nil
        phase = .idle
    }

    func watch(_ account: Account) {
        guard available, !isBusy, !exhausted, let id = account.accountID, owner == id else { return }
        self.account = account
        owner = id
        notice = nil
        earned = false
        phase = .preparing
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await requestPermission()
                try Task.checkCancellation()
                if !Self.started {
                    let config = MobileAds.shared.requestConfiguration
                    config.publisherPrivacyPersonalizationState = .disabled
                    config.setPublisherFirstPartyIDEnabled(false)
                    config.maxAdContentRating = .general
                    _ = await MobileAds.shared.start()
                    Self.started = true
                }
                try Task.checkCancellation()
                let loaded = try await RewardedAd.load(with: Self.unit, request: Request())
                try Task.checkCancellation()
                guard account.accountID == id else { cancel(); return }
                if !Self.demo {
                    let status = try await account.adStatus(issue: true)
                    try Task.checkCancellation()
                    used = status.used
                    guard status.adUnitID == Self.unit, let ticket = status.ticket, !exhausted else {
                        matchingUnit = status.adUnitID == Self.unit
                        phase = .idle
                        return
                    }
                    pending = ticket
                    let options = ServerSideVerificationOptions()
                    options.customRewardText = ticket
                    loaded.serverSideVerificationOptions = options
                }
                guard account.accountID == id, UIApplication.shared.applicationState == .active else {
                    cancel()
                    return
                }
                try loaded.canPresent(from: nil)
                ad = loaded
                loaded.fullScreenContentDelegate = self
                phase = .showing
                loaded.present(from: nil) { [weak self] in self?.earned = true }
            } catch {
                guard !Task.isCancelled else { return }
                ad = nil
                phase = .idle
                notice = "Şu anda reklam gösterilemiyor. Daha sonra tekrar deneyebilirsin."
                await refresh(account)
            }
        }
    }

    private func requestPermission() async throws {
        let info = ConsentInformation.shared
        try await withCheckedThrowingContinuation { (result: CheckedContinuation<Void, Error>) in
            info.requestConsentInfoUpdate(with: RequestParameters()) { error in
                if let error { result.resume(throwing: error) }
                else { result.resume() }
            }
        }
        try Task.checkCancellation()
        privacyOptions = info.privacyOptionsRequirementStatus == .required
        try await ConsentForm.loadAndPresentIfRequired(from: nil)
        guard info.canRequestAds else { throw CancellationError() }
    }

    func showPrivacy() async {
        do { try await ConsentForm.presentPrivacyOptionsForm(from: nil) }
        catch { notice = "Gizlilik seçenekleri şu anda açılamıyor." }
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        self.ad = nil
        phase = .idle
        notice = "Reklam açılamadı. Ödül hakkın duruyor."
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        self.ad = nil
        phase = .idle
        guard let account, let owner, account.accountID == owner else { return }
        guard earned else {
            notice = "Reklamı tamamlamadığın için ödül hakkın duruyor."
            return
        }
        if Self.demo {
            used += 1
            notice = "Test tamamlandı. Gerçek bakiyen değişmedi."
            return
        }
        guard let ticket = pending else { return }
        phase = .confirming
        checkTask = Task { [weak self] in
            for seconds in [0, 1, 2, 3, 5, 8] {
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled, account.accountID == owner else { return }
                guard let result = try? await account.adStatus(ticket: ticket),
                      !Task.isCancelled, account.accountID == owner, result.credited else { continue }
                self?.used = result.used
                self?.pending = nil
                account.updateChips(result.balance)
                self?.notice = "\(Chips.adReward) çip hesabına eklendi."
                self?.phase = .idle
                return
            }
            guard !Task.isCancelled else { return }
            self?.phase = .idle
            self?.notice = "Google doğrulaması bekleniyor. Onay gelince çiplerin hesabına eklenecek."
        }
    }
}
