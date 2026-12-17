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
| `APP_APPLE_ID` | App Store Connect'teki sayısal uygulama kimliği (gerçek satışları doğrulamak için) | `6740000000` |
| `APPLE_ROOT_CERTS` | Apple kök sertifikalarının klasörü (Docker imajında indirilir) | `AppleRootCerts` |

### Railway kurulumu
Depo kökündeki `Dockerfile` ve `.railway/railway.ts` kullanılır (Railway ayarları kodda; değiştirince
`railway config plan` → `railway config apply`; SDK: `npm i --prefix .railway`) (bağlam depo kökü; sunucu `OkeyEngine`'i de derler,
Apple kök sertifikalarını kalıba indirir).
1. New Project → **Deploy from GitHub repo** → `OkeyKastet`. Bölge: Avrupa (`europe-west4`); Hobby tek bölgeye izin verir,
   ABD bölgesi (`iad`) kapalı olmalı, yoksa dağıtım reddedilir.
2. Aynı projeye **+ Create → Database → PostgreSQL**.
3. Sunucu servisinde **Variables**: `DATABASE_URL` = `${{Postgres.DATABASE_URL}}?sslmode=disable` (iç ağ; Railway
   Postgres'in sertifikası kendinden imzalı, şifreleme açık kalırsa bağlanamaz) ve yukarıdaki diğerleri.
   `PORT` yazılmaz, Railway verir. `ALLOW_XCODE_PURCHASES` **asla** yazılmaz.
4. **Settings → Networking → Generate Domain** → adı `okeykastet` yap. Uygulamadaki adres
   `OnlineSession.productionAddress` (`wss://okeykastet.up.railway.app/ws`); başka ad alınırsa orayı da değiştir.
5. Deneme: `https://okeykastet.up.railway.app/health` → `ok`, `/gizlilik` açılmalı.
6. Hesap ayarlarında **Usage limit**: e-posta uyarısı 5 $, sert limit 10 $ (sert limitte servisler durur).

Yedek: `.github/workflows/db-backup.yml` her gün 03:00 UTC'de şifreli `pg_dump` alır (Actions → çalıştırma → Artifacts, 90 gün). Postgres'te TCP Proxy açık olmalı; secret `BACKUP_DATABASE_URL` = `DATABASE_PUBLIC_URL`. Sunucu taşınabilir (Docker + `DATABASE_URL`);
Railway yetmezse ilk seçenek Hetzner VPS. Alan adı alınmadı: uygulama `okeykastet.up.railway.app` adresine bağlı, sunucu taşınırsa uygulama da güncellenmeli.

### Apple anahtarı (.p8) nasıl alınır
1. developer.apple.com → Certificates, Identifiers & Profiles → **Keys** → **+**
2. Ad ver, **Sign in with Apple**'ı işaretle → Configure → Primary App ID: `com.burakcanerek.okeykastet`
3. Kaydet ve **.p8 dosyasını indir** (yalnızca bir kez indirilebilir). Key ID sayfada yazar.

Apple, "Apple ile giriş" kullanan uygulamada hesap silinince bu bağın kaldırılmasını ister.
Değişkenler yoksa hesap yine silinir, ama sunucu günlüğüne uyarı düşer.

## Gerçek parayla çip (App Store)

Uygulama dört tüketilebilir ürün satar (kimlikler `OkeyEngine` → `ChipStore.packs`):

> Silinen ürünün kimliği Apple'da bir daha kullanılamaz. İlk denemedeki `…okeykastet.chips.*` kimlikleri silindi; bu yüzden `…okeykastet.pack.*`.

| Ürün kimliği | Çip |
|---|---|
| `com.burakcanerek.okeykastet.pack.5000` | 5.000 |
| `com.burakcanerek.okeykastet.pack.15000` | 15.000 |
| `com.burakcanerek.okeykastet.pack.50000` | 50.000 |
| `com.burakcanerek.okeykastet.pack.150000` | 150.000 |

1. App Store Connect → **Anlaşmalar, Vergi ve Bankacılık**: *Ücretli Uygulamalar* anlaşmasını imzala, banka ve vergi bilgilerini gir (yoksa ürünler görünmez).
2. Uygulama → **Uygulama İçi Satın Almalar** → her ürünü *Tüketilebilir* olarak aynı kimlikle ekle, fiyat seç, Türkçe ad/açıklama ve inceleme ekran görüntüsü ekle.
3. İlk sürümle birlikte ürünleri incelemeye gönder.
4. Sunucu: `APP_APPLE_ID` gir; Docker imajı Apple kök sertifikalarını (apple.com/certificateauthority → AppleRootCA-G3.cer, AppleRootCA-G2.cer, AppleIncRootCertificate.cer) `AppleRootCerts/` klasörüne indirmeli.
5. TestFlight'ta satın almalar ücretsiz deneme (sandbox) olarak geçer; sunucu bunları da doğrular.

**Yerelde deneme (simülatör):** Xcode → Product → Scheme → Edit Scheme → Run → Options → *StoreKit Configuration*: `Okey101.storekit`.
Sunucuyu `ALLOW_XCODE_PURCHASES=1` ile başlat (bu imzasız deneme işlemlerini kabul eder; **yayında asla açma**).

## Kullanıcı içeriği (mesajlar, oyuncu adları) — Kural 1.2

Apple, kullanıcıların yazdığı içerik olan uygulamalarda şunları ister; hepsi var:
- Uygunsuz içerik süzgeci: `ProfanityFilter` (sunucu), kaba sözcükleri yıldızlar
- Şikayet: sohbet → … → Şikayet et (`reports` tablosu)
- Engelleme: arkadaş → … → Engelle ya da sohbetten
- İletişim adresi: gizlilik sayfasında (`CONTACT_EMAIL`)

**Şikayetlere 24 saat içinde bakılmalı.** Şimdilik veritabanından:
`select created_at, reporter, reported, reason, message_text from reports order by created_at desc;`
Gerekirse hesabı silmek: `delete from players where id = '…';`

## App Store Connect

- **Gizlilik politikası adresi:** `https://okeykastet.up.railway.app/gizlilik`
- **Destek adresi (Support URL):** `https://okeykastet.up.railway.app/destek`
- **Hesap silme:** Çevrimiçi → profil kartı → Hesabımı sil (Kural 5.1.1(v)).
- **İnceleme notu** (App Review Information → Notes; inceleyen tek başına deneyebilsin diye):
  > Offline mode (Çevrimdışı) is played against bots and needs no account.
  > Online: tap "Misafir olarak devam et" (Continue as guest) to play without signing in. New accounts start with chips.
  > Quick match (Hızlı maç): if no other players are waiting, the table starts with bots after 10 seconds, so the full
  > game can be tested alone. With only bots it is a practice game (no chips or rating change).
  > Private table (Arkadaş masası): the host can add bots to empty seats and start.
  > Table chat (speech bubble button next to 😊 at the table): free text to the other players at that table only.
  > Profanity is masked on the server, blocked players never receive each other's messages, and any player can
  > be muted or reported from the chat panel (people icon) or by long-pressing a message.
  > Quick match is free to enter: no chips are wagered or lost. The top two players receive a fixed chip reward.
  > Chips are only spent on cosmetic racks and extra turn time. They are virtual, cannot be cashed out or
  > transferred, and have no real-world value. There is no betting and no chance-based reward in the app.
- **Şifreleme (Export Compliance):** yalnızca HTTPS/WSS → standart şifreleme, muaf. Info'ya
  `ITSAppUsesNonExemptEncryption = NO` eklenebilir.

### Uygulama gizliliği (App Privacy) yanıtları
- **Takip (tracking):** Hayır.
- Toplanan veriler — hepsi **kullanıcıyla ilişkili**, amaç yalnızca **Uygulama işlevselliği**, takip için değil:
  - **İletişim bilgileri → Ad** (oyuncu adı; Apple'dan gelen ad ilk girişte öneri olarak kullanılır)
  - **Tanımlayıcılar → Kullanıcı kimliği** (hesap kimliği, Apple kullanıcı numarası)
  - **Kullanıcı içeriği → Oyun içeriği** (çip, reyting, oyun sayıları, ıstakalar)
  - **Kullanıcı içeriği → Diğer kullanıcı içeriği** (arkadaş sohbeti mesajları, şikayet edilen mesajlar)
  - **Satın almalar → Satın alma geçmişi** (çip paketleri; işlem numarası tekrar sayılmasın diye saklanır)
- Toplanmayanlar: e-posta, konum, kişiler, reklam verisi, tanılama, analiz.
- **Yaş derecelendirmesi:** *Simüle kumar* "Yok". Bireysel geliştirici hesabı simüle kumarlı uygulama
  yayınlayamaz (1.0 bu yüzden 2.3.6 ile durduruldu). Bu yüzden hızlı maçta bahis yok (giriş ücretsiz, ilk ikiye
  sabit ödül), şans çarkı kaldırıldı. Çip ile bahis ya da şansa dayalı ödül eklenirse derecelendirme değişir ve
  şirket (organization) hesabı gerekir.
