import Vapor

/// Gizlilik politikası: `GET /gizlilik`, destek sayfası: `GET /destek` (App Store'a bu adresler verilir).
/// `/privacy` ve `/support` aynı sayfalara gider. İletişim adresi `CONTACT_EMAIL` ortam değişkeninden okunur.
struct LegalRoutes: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        routes.get("app-ads.txt") { _ in
            "google.com, pub-4711758304938274, DIRECT, f08c47fec0942fa0\n"
        }
        routes.get("gizlilik") { _ in Self.render(Self.page) }
        routes.get("privacy") { req in req.redirect(to: "/gizlilik") }
        routes.get("destek") { _ in Self.render(Self.supportPage) }
        routes.get("support") { req in req.redirect(to: "/destek") }
    }

    private static func render(_ page: String) -> Response {
        let contact = Environment.get("CONTACT_EMAIL").map {
            "<p>Soruların ve taleplerin için: <a href=\"mailto:\($0)\">\($0)</a></p>"
        } ?? ""
        let html = page.replacingOccurrences(of: "{{CONTACT}}", with: contact)
        var headers = HTTPHeaders()
        headers.contentType = .html
        return Response(status: .ok, headers: headers, body: .init(string: html))
    }

    private static let style = """
    <style>
    body { font: 16px/1.6 -apple-system, system-ui, sans-serif; max-width: 680px; margin: 0 auto; padding: 32px 20px 64px;
           color: #2b1d12; background: #f7f1e6; }
    h1 { font-size: 26px; margin-bottom: 4px; } h2 { font-size: 18px; margin-top: 28px; }
    .date { color: #8a6a3a; margin-top: 0; } li { margin: 4px 0; } a { color: #8a5a1a; }
    </style>
    """

    private static let supportPage = """
    <!doctype html>
    <html lang="tr">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Okey Kastet — Destek</title>
    \(style)
    </head>
    <body>
    <h1>Okey Kastet — Destek</h1>
    <p class="date">Sorun mu yaşıyorsun? Aşağıdakilere göz at, çözülmezse bize yaz.</p>

    <h2>Çevrimiçi masaya bağlanamıyorum</h2>
    <p>İnternet bağlantını kontrol et ve uygulamayı kapatıp yeniden aç. Oyun sırasında bağlantın koparsa
    uygulama masaya kendiliğinden geri bağlanır; o arada senin yerine bot oynar.</p>

    <h2>Aldığım çipler hesabıma geçmedi</h2>
    <p>Uygulamayı kapatıp yeniden aç ve çevrimiçi bölümüne gir; tamamlanmamış satın almalar o sırada yeniden
    denenir. Yine gelmediyse satın alma tarihini ve paketi yazarak bize ulaş. Para iadesi Apple üzerinden
    <a href="https://reportaproblem.apple.com">reportaproblem.apple.com</a> adresinden istenir.</p>

    <h2>Uygunsuz davranan bir oyuncu var</h2>
    <p>Sohbette ya da oyuncunun profilinde <b>Şikayet et</b> ve <b>Engelle</b> seçeneklerini kullan.
    Şikayetler 24 saat içinde incelenir.</p>

    <h2>Uygunsuz bir reklamı bildirmek istiyorum</h2>
    <p>Aşağıdaki iletişim bağlantısından reklamın adını, yaklaşık gösterim saatini ve ne olduğunu
    bize yazabilirsin. Şifre veya ödeme bilgisi gönderme.</p>
    {{CONTACT}}

    <h2>Hesabımı silmek istiyorum</h2>
    <p>Uygulamada <b>Çevrimiçi → profil kartı → Hesabımı sil</b>. Hesabın ve bütün bilgilerin kalıcı olarak silinir.</p>

    <h2>Gizlilik</h2>
    <p><a href="/gizlilik">Gizlilik politikası</a></p>
    {{CONTACT}}
    </body>
    </html>
    """

    private static let page = """
    <!doctype html>
    <html lang="tr">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Okey Kastet — Gizlilik Politikası</title>
    \(style)
    </head>
    <body>
    <h1>Okey Kastet — Gizlilik Politikası</h1>
    <p class="date">Son güncelleme: 28 Aralık 2026</p>

    <p>Okey Kastet'i çevrimdışı oynarken hiçbir veri cihazından çıkmaz. Bu sayfa, çevrimiçi oyun için
    açtığın hesapta neyi neden tuttuğumuzu anlatır.</p>

    <h2>Topladığımız bilgiler</h2>
    <ul>
    <li><b>Hesap:</b> oyuncu adın ve avatar rengin.</li>
    <li><b>Apple ile giriş:</b> Apple'ın bu uygulamaya özel verdiği kimlik numarası. E-posta adresini istemiyoruz;
    adın yalnızca ilk girişte, oyuncu adını önermek için kullanılır.</li>
    <li><b>Misafir girişi:</b> telefonunda rastgele üretilen bir anahtar. Sunucuda yalnızca geri çözülemeyen özeti saklanır.</li>
    <li><b>Oyun bilgileri:</b> çip bakiyen, reytingin, oynadığın ve kazandığın oyun sayısı, sahip olduğun ıstakalar ve
    günlük hediyeyi en son ne zaman aldığın.</li>
    <li><b>Arkadaşlar:</b> arkadaş kodun, arkadaş listen ve istekler; arkadaşlarına "çevrimiçi" görünmen için
    uygulamada en son ne zaman görüldüğün. Arkadaşların adını, avatarını, reytingini ve oyun sayılarını görür.</li>
    <li><b>Mesajlar:</b> arkadaşlarınla yazıştığın mesajlar, yalnızca ikinizin görmesi için saklanır. Kaba sözcükler
    otomatik olarak yıldızlanır. Bir oyuncuyu şikayet edersen şikayet nedeni ve ilgili mesaj incelemek üzere saklanır.
    İstediğin oyuncuyu engelleyebilirsin.</li>
    <li><b>Masa sohbeti:</b> oyun sırasında masaya yazdıkların yalnızca o masadaki oyunculara anında iletilir ve
    sunucuda saklanmaz. Kaba sözcükler otomatik olarak yıldızlanır; engellediğin ya da seni engelleyen oyuncuyla
    mesajlarınız birbirinize gitmez. Masada bir oyuncuyu susturabilirsin. Şikayet edersen şikayet nedeni ve o
    oyuncunun masadaki son mesajları incelemek üzere saklanır.</li>
    <li><b>Sıralama:</b> hızlı maç oynadıysan adın, avatarın ve reytingin genel sıralamada herkese görünür.</li>
    <li><b>Satın almalar:</b> App Store'dan çip aldığında işlem numarası, paket ve tarih (aynı satın alma iki kez
    sayılmasın diye). Ödeme bilgilerini yalnızca Apple işler; kart bilgilerini görmeyiz.</li>
    </ul>
    <p>Masadaki hamleler yalnızca oyun sürerken sunucunun belleğinde tutulur ve kaydedilmez.</p>

    <h2>İsteğe bağlı reklamlar</h2>
    <p>Çevrimiçi profilde reklam ödülü sunuluyorsa reklam izleyerek ek çip kazanmayı seçebilirsin.
    Oyuna girmek ve günlük hediyeyi almak için reklam izlemen gerekmez.</p>
    <p>Reklam izlemeyi seçtiğinde Google AdMob ve Google’ın izin yönetimi hizmetleri devreye girer.
    Kişiselleştirilmemiş reklam isteriz. Google reklam sunma, ölçüm, tanılama ve sahteciliği önleme
    amacıyla IP adresi ve bu adresten tahmin edilen yaklaşık konum, cihaz tanımlayıcıları,
    uygulama ve reklam etkileşimleri ile performans ve hata bilgilerini işleyebilir.
    <a href="https://policies.google.com/technologies/partner-sites?hl=tr">Google’ın veri kullanımını incele</a>.
    Seçim gereken bölgelerde profilindeki Reklam gizliliği düğmesiyle tercihlerini değiştirebilirsin.</p>
    <p>Ödülü doğrulamak için Google’a rastgele bir bilet kodu göndeririz. Hesabında bilet kodunu,
    işlem numarasını ve tarihini tutarız. Böylece aynı ödül iki kere yüklenmez.
    Rehberine ve fotoğraflarına erişmeyiz.</p>

    <h2>Neden kullanıyoruz</h2>
    <p>Hesabını tanımak, masada adını göstermek, çiplerini ve reytingini saklamak, hızlı maçta
    eşleştirmek ve seçtiğin reklamların ödüllerini doğrulamak için kullanırız.</p>

    <h2>Nerede ve ne kadar süre</h2>
    <p>Bilgiler oyun sunucumuzun barındırma hizmetinde, şifreli bağlantıyla taşınır ve saklanır. Hesabını silene kadar
    tutulur. Veri kaybına karşı günlük yedek alınır; yedekler şifrelenir ve 90 gün sonra kendiliğinden silinir.</p>

    <h2>Hesabını silmek</h2>
    <p>Uygulamada <b>Çevrimiçi → profil kartı → Hesabımı sil</b> adımlarıyla hesabını ve bütün bilgilerini kalıcı olarak
    silebilirsin. Apple ile girdiysen Apple'daki bağlantı da kaldırılır. Misafir hesabı telefona bağlıdır; uygulamayı
    silersen o hesaba bir daha ulaşılamaz.</p>

    <h2>Hakların</h2>
    <p>6698 sayılı Kişisel Verilerin Korunması Kanunu kapsamında bilgilerine erişme, düzeltilmesini ya da silinmesini
    isteme hakkın var. Adını uygulamadan değiştirebilir, hesabını uygulamadan silebilirsin.</p>
    {{CONTACT}}
    </body>
    </html>
    """
}
