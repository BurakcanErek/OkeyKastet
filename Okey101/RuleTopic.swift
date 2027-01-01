import SwiftUI

/// Kastet'in kısa kuralları (Docs/KASTET.md), konu konu. Menü panelinin Kurallar sekmesinde gösterilir.
struct RuleTopic: Identifiable {
    let title: String
    let icon: String
    /// Ayarlar listesinde başlığın altındaki tek satır.
    let summary: String
    let lines: [String]

    var id: String { title }

    static let all: [RuleTopic] = [
        RuleTopic(title: "Amaç", icon: "flag.checkered", summary: "Bütün taşları yere aç, en az cezayı yaz", lines: [
            "Elindeki bütün taşları yere açarak ya da işleyerek bitirmek.",
            "Bitiren −50 yazar; diğerleri ellerinde kalan sayıların toplamını yazar. Okey 25 sayılır.",
            "Belirlenen el sayısı sonunda toplamı en düşük olan kazanır.",
        ]),
        RuleTopic(title: "Eşli Kastet", icon: "person.2.fill", summary: "Hızlı maçta veya özel masada ikiye iki oyna", lines: [
            "Eşli hızlı maçta Rastgele eş bul ile tek başına sıraya gir. Arkadaşla oyna ile bir arkadaşını seç. Daveti kabul edince birlikte rakip ararsınız.",
            "Boş koltuklara bot oturur. Çip ve reyting için iki takımda da en az bir gerçek oyuncu hamle yapmalı. Hamle yapmazsan ödül alamazsın.",
            "Çevrimiçi ekranda Eşli 2×2 ile masa kur. Bir arkadaşını eş olarak çağırabilir ya da masaya katılan birini Eş seç ile karşına alabilirsin.",
            "Karşındaki oyuncu eşin. Herkes yalnızca kendi ıstakasını görür. Sıra ve per kuralları aynıdır.",
            "Takım puanınız ikinizin puanlarının toplamıdır. Örneğin sen bitirirsen ve eşinde 30 puan kalırsa bu el takımınıza −20 yazılır.",
            "Son elin ardından toplamı düşük olan takım kazanır. Puanlar eşitse maç berabere biter.",
        ]),
        RuleTopic(title: "Taşlar ve okey", icon: "square.stack.3d.up", summary: "106 taş, 14'er dağıtılır; gösterge okeyi belirler", lines: [
            "106 taş: 4 renk, 1'den 13'e, her taştan iki tane ve 2 sahte okey. Herkese 14 taş dağıtılır.",
            "Gösterge yalnızca okeyi belirler: göstergenin aynı renkte bir üstü okeydir (13'ün üstü 1).",
            "Okey her taşın yerine geçer ve kapalı, pirinç çerçeveli gösterilir. Sahte okey (yıldızlı taş) okey taşının kendisi yerine kullanılır.",
        ]),
        RuleTopic(title: "Tur", icon: "arrow.triangle.2.circlepath", summary: "Ya aç/işle ya da çek; taş atma yok", lines: [
            "Sıran gelince ya yere per açar/işlersin ya da ortadan taş çekersin; ikisi aynı turda olmaz.",
            "Açabileceğin per olsa da istersen açmadan taş çekebilirsin.",
            "Taş atma yoktur. Masaya taş koyduysan \"Tamam\" ile sırayı devredersin; taş çekince sıra kendiliğinden geçer.",
            "En fazla 22 taşa kadar çekebilirsin; 22 taşın varken per açabilir ya da pas geçebilirsin.",
        ]),
        RuleTopic(title: "Masa herkesin", icon: "person.3", summary: "Yerdeki perleri bölüp birleştirerek yeniden düzenle", lines: [
            "Yere açılan bütün taşlar ortaktır. Perleri bölebilir, birleştirebilir, taşları başka perlere taşıyabilirsin; yeter ki turun sonunda masadaki her per geçerli olsun.",
            "Örnek: yerde siyah 5-6-7-8 varken elinde kırmızı 5 ve mavi 5 varsa, siyah 5'i alıp üç 5'li grup kurabilirsin.",
            "Örnek: yerde siyah 5-6-7-8-9 varken elinde siyah 7 varsa, 8 ve 9'u alıp 7-8-9 kurabilirsin.",
            "Turun sonunda masadaki her per geçerli olmalı ve elinden en az bir taş masaya inmiş olmalı.",
            "Masadaki taşlar ele geri alınamaz.",
        ]),
        RuleTopic(title: "Perler", icon: "rectangle.split.3x1", summary: "Seri, grup ve 26 seri alanı dolunca çift", lines: [
            "Seri: aynı renkte art arda en az 3 taş (12-13-1 olmaz).",
            "Grup: aynı sayıda, farklı renklerde 3 veya 4 taş.",
            "Çift: masada 26 seri açılmışsa çiftler çift alanına açılabilir; çift alanındaki taşlar yer değiştirmez.",
        ]),
        RuleTopic(title: "El kapanırsa", icon: "hourglass.bottomhalf.filled", summary: "Taşlar biter, herkes pas geçerse", lines: [
            "Taşlar biter ve herkes art arda pas geçerse el kapanır; kimse −50 almaz, herkes elinde kalanı yazar.",
        ]),
    ]
}
