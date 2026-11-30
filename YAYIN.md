# Yayın kontrol listesi

## Sunucu ortam değişkenleri

| Değişken | Ne için | Örnek |
|---|---|---|
| `DATABASE_URL` | Postgres (Railway kendisi verir) | `postgres://…` |
| `PORT` | Dinlenecek port (Railway kendisi verir) | `8080` |
| `CONTACT_EMAIL` | Gizlilik sayfasındaki iletişim adresi | `destek@alanadin.com` |
| `APPLE_TEAM_ID` | Hesap silinirken Apple bağını kaldırmak | `N8DWNK8AVL` |
| `APPLE_KEY_ID` | " | `ABC123DEFG` |
| `APPLE_PRIVATE_KEY` | .p8 dosyasının içeriği (satır sonları `\n` olabilir) | `-----BEGIN PRIVATE KEY-----\n…` |

### Apple anahtarı (.p8) nasıl alınır
1. developer.apple.com → Certificates, Identifiers & Profiles → **Keys** → **+**
2. Ad ver, **Sign in with Apple**'ı işaretle → Configure → Primary App ID: `com.burakcanerek.okey101`
3. Kaydet ve **.p8 dosyasını indir** (yalnızca bir kez indirilebilir). Key ID sayfada yazar.

Apple, "Apple ile giriş" kullanan uygulamada hesap silinince bu bağın kaldırılmasını ister.
Değişkenler yoksa hesap yine silinir, ama sunucu günlüğüne uyarı düşer.

## App Store Connect

- **Gizlilik politikası adresi:** `https://<sunucu-adresi>/gizlilik`
- **Hesap silme:** Çevrimiçi → profil kartı → Hesabımı sil (Kural 5.1.1(v)).
- **İnceleme notu:** "Çevrimiçi bölümünde *Misafir olarak devam et* ile giriş yapmadan deneyebilirsiniz. Hızlı maç
  için 4 gerçek oyuncu gerekir; özel masa da 4 kişiyle başlar. Çevrimdışı mod botlara karşıdır."
- **Şifreleme (Export Compliance):** yalnızca HTTPS/WSS → standart şifreleme, muaf. Info'ya
  `ITSAppUsesNonExemptEncryption = NO` eklenebilir.

### Uygulama gizliliği (App Privacy) yanıtları
- **Takip (tracking):** Hayır.
- Toplanan veriler — hepsi **kullanıcıyla ilişkili**, amaç yalnızca **Uygulama işlevselliği**, takip için değil:
  - **İletişim bilgileri → Ad** (oyuncu adı; Apple'dan gelen ad ilk girişte öneri olarak kullanılır)
  - **Tanımlayıcılar → Kullanıcı kimliği** (hesap kimliği, Apple kullanıcı numarası)
  - **Kullanıcı içeriği → Oyun içeriği** (çip, reyting, oyun sayıları, ıstakalar)
- Toplanmayanlar: e-posta, konum, kişiler, satın alma geçmişi, reklam verisi, tanılama, analiz.
