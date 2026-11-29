# Okey101 — Proje planı

Çalışma adı: **Okey101** (App Store adı henüz seçilmedi).

## Kararlar

| Konu | Karar |
|---|---|
| Platform | Yalnızca iOS (iPhone öncelikli, iPad sonra), doğrudan App Store |
| Dil | Swift 6, katı eşzamanlılık denetimi |
| Arayüz | SwiftUI; masa animasyonu ağırlaşırsa yalnızca masa SpriteKit'e geçer |
| En düşük iOS | 18.0 |
| Oyun motoru | `OkeyEngine/` — arayüzden bağımsız saf Swift, Swift Testing ile test edilir |
| Yerel kayıt | SwiftData (istatistik, ayarlar, yarım kalan oyun) |
| Çevrimiçi | Game Center (GameKit) gerçek zamanlı maç; ayrı sunucu yok. Masayı bir cihaz yönetir, kopan oyuncunun yerine bot geçer |
| Giriş | Game Center hesabı (ayrı üyelik yok) |
| Para kazanma | **Çipsiz.** Bahis/çip yok; puan, istatistik, liderlik tablosu. Satış: reklam kaldırma, tema, "Pro" paketi (StoreKit 2). Şansa bağlı satın alma yok |
| Hedef yaş sınırı | ~13+ (çipsiz olduğu için "simülasyon kumarı" değil) |
| Dağıtım | TestFlight → App Store; derleme Xcode Cloud |

## Aşamalar

1. **Motor** — taşlar, dağıtım, gösterge/okey, per doğrulama, el açma, puanlama, cezalar (testli).
2. **Tek oyunculu** — 3 botla oyun, masa ekranı, taş sürükleme/dizme, otomatik dizme.
3. **İlk TestFlight** — ayarlar, istatistik, ikon, gizlilik bildirimi.
4. **Çevrimiçi** — Game Center ile 4 kişilik masa, bot doldurma, liderlik tablosu.
5. **App Store** — ekran görüntüleri, açıklama, yaş anketi, AB tacir beyanı.
6. Sonra: eşli mod, iPad düzeni, temalar.

## App Store'da dikkat

- **4.3 (spam):** Çok sayıda okey uygulaması var. Fark: güçlü botlar, ayarlanabilir ev kuralları,
  tam çevrimdışı oyun, reklamsız temiz arayüz. Mevcut büyük okey oyunlarının adını/görünüşünü taklit etme.
- **Yaş anketi (2.3.6):** Dürüst doldurulacak; bahis olmadığı için "Simulated Gambling" = Yok.
- **5.3:** Paraya dönüşen hiçbir şey yok.
- **Gizlilik:** `PrivacyInfo.xcprivacy` ve App Store Connect veri etiketleri. Reklam eklenirse ATT izni gerekir.
- **AB:** App Store Connect'te DSA tacir bilgisi beyanı.

Kurallar: [KURALLAR.md](KURALLAR.md)
