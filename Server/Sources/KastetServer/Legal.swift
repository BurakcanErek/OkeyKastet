import Vapor

/// Gizlilik politikası: `GET /gizlilik` (App Store'a bu adres verilir). `/privacy` aynı sayfaya gider.
/// İletişim adresi `CONTACT_EMAIL` ortam değişkeninden okunur.
struct LegalRoutes: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        routes.get("gizlilik", use: privacy)
        routes.get("privacy") { req in req.redirect(to: "/gizlilik") }
    }

    func privacy(req: Request) -> Response {
        let contact = Environment.get("CONTACT_EMAIL").map {
            "<p>Soruların ve taleplerin için: <a href=\"mailto:\($0)\">\($0)</a></p>"
        } ?? ""
        let html = Self.page.replacingOccurrences(of: "{{CONTACT}}", with: contact)
        var headers = HTTPHeaders()
        headers.contentType = .html
        return Response(status: .ok, headers: headers, body: .init(string: html))
    }

    private static let page = """
    <!doctype html>
    <html lang="tr">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Okey Kastet — Gizlilik Politikası</title>
    <style>
    body { font: 16px/1.6 -apple-system, system-ui, sans-serif; max-width: 680px; margin: 0 auto; padding: 32px 20px 64px;
           color: #2b1d12; background: #f7f1e6; }
    h1 { font-size: 26px; margin-bottom: 4px; } h2 { font-size: 18px; margin-top: 28px; }
    .date { color: #8a6a3a; margin-top: 0; } li { margin: 4px 0; } a { color: #8a5a1a; }
    </style>
    </head>
    <body>
    <h1>Okey Kastet — Gizlilik Politikası</h1>
    <p class="date">Son güncelleme: 30 Kasım 2026</p>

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
    <li><b>Sıralama:</b> hızlı maç oynadıysan adın, avatarın ve reytingin genel sıralamada herkese görünür.</li>
    <li><b>Satın almalar:</b> App Store'dan çip aldığında işlem numarası, paket ve tarih (aynı satın alma iki kez
    sayılmasın diye). Ödeme bilgilerini yalnızca Apple işler; kart bilgilerini görmeyiz.</li>
    </ul>
    <p>Masadaki hamleler yalnızca oyun sürerken sunucunun belleğinde tutulur ve kaydedilmez.</p>

    <h2>Toplamadıklarımız</h2>
    <p>Konum, rehber, fotoğraf, reklam kimliği ya da cihazlar arası izleme verisi toplamıyoruz. Uygulamada reklam ve
    üçüncü taraf analiz aracı yok. Bilgilerini kimseye satmıyor ve paylaşmıyoruz.</p>

    <h2>Neden kullanıyoruz</h2>
    <p>Yalnızca oyunu çalıştırmak için: seni tanımak, masada adını göstermek, çiplerini ve reytingini saklamak,
    hızlı maçta eşleştirmek.</p>

    <h2>Nerede ve ne kadar süre</h2>
    <p>Bilgiler oyun sunucumuzun barındırma hizmetinde, şifreli bağlantıyla taşınır ve saklanır. Hesabını silene kadar
    tutulur.</p>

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
