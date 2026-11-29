import SwiftUI

/// "Nasıl oynanır": 101 Okey'in kısa kuralları.
struct RulesView: View {
    @Environment(\.dismiss) private var dismiss

    private let sections: [(String, [String])] = [
        ("Amaç", [
            "Elindeki taşları perlere dizip masaya indirmek ve son taşını atarak eli bitirmek.",
            "Belirlenen el sayısı sonunda toplam puanı en düşük olan kazanır.",
        ]),
        ("Taşlar ve okey", [
            "106 taş: 4 renk, 1'den 13'e, her taştan iki tane ve 2 sahte okey.",
            "Gösterge taşının aynı renkte bir üstü okeydir (13'ün üstü 1). Okey her taşın yerine geçer.",
            "Sahte okey (yıldızlı taş) joker değildir; okey taşının kendisi yerine kullanılır.",
        ]),
        ("Perler", [
            "Seri: aynı renkte art arda en az 3 taş (12-13-1 olmaz).",
            "Grup: aynı sayıda, farklı renklerde 3 veya 4 taş.",
            "Çift: aynı renk ve sayıda 2 taş.",
        ]),
        ("Tur", [
            "Ortadan taş çek ya da soldakinin attığı taşı al. Yerden aldığın taşı o turda bir perde kullanmalısın.",
            "İstersen per indir ya da masadaki perlere taş işle.",
            "Turu bir taş atarak bitir.",
        ]),
        ("El açma", [
            "Seri ve gruplarla açmak için indirdiğin perlerin toplamı en az 101 olmalı.",
            "Çiftle açmak için en az 5 çift gerekir.",
            "Açmadan masadaki perlere taş işleyemezsin.",
        ]),
        ("Puanlama", [
            "Bitiren −101 yazar. Elinde kalan taşların toplamını açanlar, 202'yi hiç açamayanlar yazar.",
            "Okey atarak ya da çiftten bitirmek puanları ikiye katlar.",
            "Okey ya da masaya işlenebilecek bir taş atmak 101 ceza yazar.",
        ]),
    ]

    var body: some View {
        NavigationStack {
            List(sections, id: \.0) { title, lines in
                Section(title) {
                    ForEach(lines, id: \.self) { Text($0) }
                }
            }
            .navigationTitle("Nasıl oynanır")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tamam") { dismiss() }
                }
            }
        }
    }
}
