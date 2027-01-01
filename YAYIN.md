# Yayın kontrol listesi

## 1.0.6 (13)

- [x] Çiple fırlatmayı destekleyen sunucu `8d7a7de` ile yayımlandı. Eski sunucuya bağlanan uygulama fırlatma düğmelerini gizler.
- [x] [Türkçe mağaza metinleri](AppStore/metin.md) ve aşağıdaki inceleme notu 1.0.6 için güncellendi.
- [x] Oyun motorundaki 63 ve sunucudaki 22 test geçti. İmzalı arşivde sürüm numarası, Release reklam kimlikleri ve üç gizlilik dosyası doğrulandı.
- [ ] İki gerçek cihazla canlı sunucuda su balonu, domates ve terliği dene. Sesleri ve çip düşüşünü kontrol et. 1.0.5 kullanan rakip kendisine atılanı görmez.
- [x] Arşiv App Store Connect’e yüklendi. Yenilikler metni, açıklama ve inceleme notu 1.0.6 sürümüne kaydedildi.
- [x] Yaş derecelendirmesi yanıtları gözden geçirildi ve değiştirilmedi (13+). Fırlatma, oyuncu kartında oynayan şaka amaçlı bir animasyon.
- [x] 1.0.6 (13) 1 Ocak 2027’de Apple incelemesine gönderildi; onaydan sonra otomatik yayımlanır. [İnceleme durumu](https://appstoreconnect.apple.com/apps/6841455806/distribution/reviewsubmissions/details/35580663-8449-4089-a5cc-dfeac7cfb98a)
- [ ] 1.0.6 mağazada göründüğünde `prod` dalını `dev` ile eşitle.

## 1.0.5 (12)

- [x] Eşli hızlı maç sunucusu `092cfc1` ile güncellendi. 1.0.4 bağlantısı ve özel masalar canlı sunucuda, puanlı maçlar yerelde denendi.
- [x] Oyun motorundaki 58 test geçti. İmzalı arşivde Release reklam kimlikleri ve üç gizlilik dosyası doğrulandı.
- [x] [Türkçe mağaza metinleri](AppStore/metin.md) ve inceleme notu kaydedildi. iPhone ve iPad için yedişer ekran görüntüsü korundu.
- [x] 1.0.5 (12) Apple incelemesine gönderildi. [İnceleme durumu](https://appstoreconnect.apple.com/apps/6841455806/distribution/reviewsubmissions/details/b4da44d2-cf0e-4f2e-a1e6-630f3f0360f8)
- [x] [App Store Connect](https://appstoreconnect.apple.com/apps/6841455806/distribution/ios/version/inflight) üzerinde 1.0.5 (12) için Apple onayından sonra otomatik yayın etkinleştirildi ve doğrulandı.

## 1.0.4 (11) hazırlığı

- [ ] App Store Connect’te [Okey Kastet](https://appstoreconnect.apple.com/apps/6841455806/distribution/ios/version/deliverable) için 1.0.4 taslağını kontrol et. [Mağaza metinleri](AppStore/metin.md) ve aşağıdaki inceleme notunu bu sürüme kaydet. Destek ve pazarlama adreslerini ayrı alanlara gir. Mevcut iPhone ve iPad görsellerindeki ödül tutarlarına bak.
- [ ] Reklam içeriğini yaş derecelendirmesinde **Advertising** alanında belirt. Sohbet ve oyuncu içerikleriyle ilgili yanıtları koru. Gizlilik beyanını aşağıdaki tabloyla ve arşivin gizlilik raporuyla karşılaştır.
- [ ] Eşli mod ile günlük 500 çip için sunucu güncellemesini uygun zamanda yayımla. 28 Aralık’ta yalnızca AdMob değişiklikleri yayımlandı. Canlı sunucuda eski istemciyle klasik masayı, yeni istemciyle eşli masa ve günlük hediye tutarını doğrula.
- [ ] AdMob izin mesajlarını ve reklam filtrelerini kontrol et. Test reklamında iptal, tam izleme, limit ve hata durumlarını dene. Günlük hediye için reklam gerekmemeli. Test reklamı gerçek bakiyeyi değiştirmemeli.
- [ ] Arşiv alındığında 1.0.4 (11) numarasını, uygulama ve SDK gizlilik dosyalarını ve Release reklam kimliklerini kontrol et. TestFlight’ta maç sonunda birinciyi, eşitliği ve oyuncunun kendi sırasını dene.
- [ ] Mağazada geliştirici web sitesi göründükten sonra AdMob’da uygulama doğrulamasını yeniden başlat.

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
| `ADMOB_REWARDED_UNIT_ID` | Ödül doğrulaması için tam birim kimliği | `ca-app-pub-4711758304938274/6519817367` |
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
- **Pazarlama adresi (Marketing URL)** olarak `https://okeykastet.up.railway.app/destek` gir. Mağaza sayfasında “Geliştirici Web Sitesi” bağlantısının görünmesi AdMob doğrulaması için gerekli.
- **Hesap silme:** Çevrimiçi → profil kartı → Hesabımı sil (Kural 5.1.1(v)).
- **İnceleme notu** (App Review Information → Notes; inceleyen tek başına deneyebilsin diye):
  > No login credentials are required. Choose “Çevrimdışı” for offline play against bots. For online play, tap “Çevrimiçi” and “Misafir olarak devam et” to continue as a guest.
  >
  > New in 1.0.6: During an online match, tap an opponent’s player card to throw a water balloon (50 chips), a tomato (75) or a slipper (100). This is a short comic animation. It does not affect the match, score or rating. There is a three-second wait between throws. It works only on human opponents, so please use two devices. Continue as a guest on both, create a table with “Klasik” under “Arkadaşlarınla oyna” on one, and join with the four-letter code on the other. Fill the remaining seats with “+ Bot” and start the game. New guest accounts have 1,000 chips. Players who have blocked each other cannot throw items at each other, and items thrown by a muted player are hidden.
  >
  > Team quick match: On the online home screen, select “Eşli hızlı maç” and then “Rastgele eş bul” to try a free 2v2 quick match on one device. Bots fill empty seats after 10 seconds. To play on the same team as a friend, choose “Arkadaşla oyna” and invite an in-game friend. Once they accept, the game searches for opponents. Both players need version 1.0.5 or later for this invitation.
  >
  > To preview cosmetics, open “Mağaza” and tap the image of a rack, tile set or table. No purchase is required.
  >
  > To test a private 2v2 game, choose “Eşli 2×2” under “Arkadaşlarınla oyna”. Tap “+ Bot” in each empty seat, then “Eşli oyunu başlat”. Opposite seats form a team. The lower combined score wins. Private games do not affect rating or award chips.
  >
  > “Hızlı maç” fills empty seats with bots after 10 seconds. A solo match against bots is practice. In solo quick matches, rewards depend on rank and the number of active players. In team quick matches, at least one human on each team must play a turn for rewards to apply. Entry is free. Chips cannot be wagered, transferred or redeemed for money. They buy cosmetic items, extra turn time and the throwable items described above.
  >
  > In “Profil”, the daily gift grants 500 chips without ads. When available, “Reklam izle” offers an optional rewarded ad. A completed ad grants 100 chips after server verification, up to three times a day. No ads interrupt gameplay. Tap the avatar to access “Reklam bildir” to report an ad or “Hesabımı sil” to delete the account.
  >
  > The server filters profanity. Players can mute or report other players in table chat and block users in messaging.
- **Şifreleme (Export Compliance):** yalnızca HTTPS/WSS → standart şifreleme, muaf. Info'ya
  `ITSAppUsesNonExemptEncryption = NO` eklenebilir.

### Ödüllü reklamlar

- Okey Kastet (iOS, App Store 6841455806) için [AdMob reklam birimi](https://admob.google.com/v2/apps/2078485801/adunits/6519817367/edit) “Okey Kastet - Ekstra Çip” olarak kayıtlı. Ödül `100`, türü `chip`. Reklam kapsülleri kapalı.
- Railway’deki `ADMOB_REWARDED_UNIT_ID` ile iOS Release kimliği aynı olmalı. Uygulama yalnızca oturum açıldığında sunucudan eşleşen birim kimliğini alırsa ödül teklifini gösterir. Sunucuda bu değişkeni kaldırmak yeni ödül biletlerini ve doğrulamayı kapatır.
- AdMob sunucu tarafı doğrulama adresi `https://okeykastet.up.railway.app/admob/ssv` olarak kaydedildi. Google'ın imzalı konsol testi 28 Aralık 2026'da geçti. Tekrar denemek için özel veriye `verify` yaz. Bu değer imza kontrolünden geçer ve kimseye çip vermez.
- Xcode’da Okey101 hedefinin Release uygulama kimliği `ca-app-pub-4711758304938274~2078485801`. Debug yalnızca Google test reklamını gösterir ve gerçek çip vermez.
- [app-ads.txt](https://okeykastet.up.railway.app/app-ads.txt) düz metin olarak `google.com, pub-4711758304938274, DIRECT, f08c47fec0942fa0` satırını döndürmeli. Mağazada pazarlama adresi yayımlandıktan sonra AdMob’da uygulamayı doğrula ve inceleme durumunu kontrol et. [Google kurulum kılavuzu](https://support.google.com/admob/answer/9363762?hl=tr)
- 1.0.3 sürümünde yalnızca destek URL’si kayıtlı ve Marketing URL alanı kilitli. Sonraki sürümün tüm mağaza dillerine pazarlama adresini ekle. Yeni sürüm mağazada göründüğünde [AdMob uygulama doğrulamasını](https://admob.google.com/v2/apps/2078485801/verify) yeniden çalıştır.
- Türkiye saatiyle günlük üç tamamlanmış reklam sınırı uygulanır. 500 çiplik günlük hediye bağımsızdır. Reklam açılmadan hemen önce sunucunun ürettiği bilet Google’a özel veri olarak verilir.
- Yayından önce AdMob'daki Gizlilik ve mesajlaşma ayarlarını, yaşa uygun içerik filtrelerini ve destek sayfasındaki reklam bildirim bağlantısını kontrol et. Testlerde canlı reklamları kullanma.
- [Google iOS kurulumu](https://developers.google.com/admob/ios/quick-start) · [Sunucu doğrulaması](https://developers.google.com/admob/ios/ssv) · [İzin yönetimi](https://developers.google.com/admob/ios/privacy)

### Uygulama gizliliği (App Privacy)

- Reklam isteği kişiselleştirme kapalı şekilde çalışır. Reklamı izlemek veya ödül almak takip iznine bağlı değildir. Yayından önce gerçek SDK ve hesap ayarlarına göre takip ve veri kullanım beyanlarını kontrol et.
- Oyun işlevleri için hesapla ilişkili veriler
  - **İletişim bilgileri → Ad** (oyuncu adı; Apple'dan gelen ad ilk girişte öneri olarak kullanılır)
  - **Tanımlayıcılar → Kullanıcı kimliği** (hesap kimliği, Apple kullanıcı numarası)
  - **Kullanıcı içeriği → Oyun içeriği** (çip, reyting, oyun sayıları, ıstakalar)
  - **Kullanıcı içeriği → E-postalar veya Kısa Mesajlar** (saklanan arkadaş mesajları ve şikâyete eklenen mesajlar)
  - **Kullanıcı içeriği → Diğer kullanıcı içeriği** (oyuncuların yazdığı diğer serbest metinler)
  - Oyun içi arkadaş listesini Apple’ın **Contacts** tanımındaki sosyal bağlantılar açısından değerlendir. Uygulama telefon rehberini okumuyor.
  - **Satın almalar → Satın alma geçmişi** (çip paketleri; işlem numarası tekrar sayılmasın diye saklanır)
- Reklam SDK’sının etkisini [Google’ın App Store veri açıklamaları](https://developers.google.com/admob/ios/privacy/data-disclosure) ve Xcode gizlilik raporuyla incele. Yaklaşık konum, cihaz tanımlayıcıları, reklam ve kullanım verileri, tanılama ve üçüncü taraf reklam amaçlarını App Store Connect beyanlarına yansıt. Reklamlı sürümde mağaza açıklamasını ve gizlilik politikasını birlikte güncelle.

#### SDK dosyalarında bildirilen veri türleri

Google Mobile Ads 13.13.0 ile UMP 3.1.0 dosyalarının birleşik özeti aşağıda. Bu tablo [Apple’ın gizlilik sorularını](https://developer.apple.com/app-store/app-privacy-details/) yanıtlarken kullanılan bir kontrol listesi. Yayından önce seçili SDK ayarları ve uygulamanın kendi sunucusunda tuttuğu reklam ödülü kayıtlarıyla karşılaştır.

| Veri türü | SDK’da kimlikle ilişkili | SDK’da takip | SDK’ların belirttiği amaçlar |
|---|---|---|---|
| Yaklaşık konum | Evet | Hayır | Üçüncü taraf reklamları, geliştirici reklamları, analiz, uygulama işlevi |
| Cihaz kimliği | Evet | Evet | Üçüncü taraf reklamları, geliştirici reklamları, analiz |
| Ürün etkileşimi | Evet | Hayır | Üçüncü taraf reklamları, geliştirici reklamları, analiz, uygulama işlevi |
| Reklam verileri | Evet | Hayır | Üçüncü taraf reklamları, geliştirici reklamları, analiz |
| Çökme verileri | Hayır | Hayır | Analiz |
| Performans verileri | Hayır | Hayır | Üçüncü taraf reklamları, geliştirici reklamları, analiz, uygulama işlevi |
| Diğer tanılama verileri | Hayır | Hayır | Üçüncü taraf reklamları, geliştirici reklamları, analiz |

Uygulamada kişiselleştirme ve yayıncının birinci taraf kimliği kapalı. ATT izni istenmiyor. Cihaz kimliği satırını gerçek veri akışıyla doğrula. Takip yapılacaksa izin verilmeden önce takip başlamamalı. Ödül bileti, işlem numarası ve tarih hesapla ilişkili. Reklam verilerinde uygulama işlevi amacını da değerlendir.

Uygulamanın PrivacyInfo.xcprivacy dosyasındaki CA92.1, oyunun kendi tercihleri ve kayıtları için kullandığı UserDefaults erişimini açıklar. SDK dosyaları arşivde ayrıca bulunmalı.

- **Yaş derecelendirmesi:** *Simüle kumar* "Yok". Bireysel geliştirici hesabı simüle kumarlı uygulama
  yayınlayamaz (1.0 bu yüzden 2.3.6 ile durduruldu). Bu yüzden hızlı maçta bahis yok (giriş ücretsiz, ilk ikiye
  sabit ödül), şans çarkı kaldırıldı. Çip ile bahis ya da şansa dayalı ödül eklenirse derecelendirme değişir ve
  şirket (organization) hesabı gerekir.
