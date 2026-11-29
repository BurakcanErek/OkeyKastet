# 101 Okey — Oyun kuralları (motorun uyduğu kurallar)

101'in resmi bir kural kitabı yok. Aşağıdaki temel kurallar kaynaklarda ortaktır
(ana kaynak: pagat.com/rummy/okey101.html). Kaynakların ayrıştığı yerler **Ev kuralı** olarak
işaretli; motorda `HouseRules` ile ayarlanabilir, buradaki değer varsayılandır.

## Taşlar
- 106 taş: 4 renk (kırmızı, sarı, mavi, siyah) × 1–13 × 2 adet = 104, artı 2 sahte okey.

## Dağıtım
- Gösterge rastgele seçilen bir sayılı taştır (sahte okey gösterge olamaz), açık durur.
- Başlayan oyuncuya 22, diğer üçüne 21 taş. Kalan 20 taş kapalı ortada.
- Oyun saat yönünün tersine döner; her elde dağıtan bir sonraki oyuncuya geçer.

## Okey
- Okey, göstergeyle aynı renkte bir üst sayıdır; gösterge 13 ise okey aynı rengin 1'idir.
- Okey (2 adet) her taşın yerine geçebilir.
- Sahte okey joker değildir; yalnızca okey taşının kendisi (o renk ve sayı) yerine kullanılır.
- Masaya konan okey yerinde kalır; gerçek taşla değiştirilip geri alınamaz.

## Perler
- **Seri:** aynı renkte art arda en az 3 taş. 1 yalnızca en alttadır (1-2-3 olur, 12-13-1 olmaz).
- **Grup:** aynı sayıda, hepsi farklı renkte 3 veya 4 taş.
- **Çift:** aynı renk ve sayıda 2 taş. Çift uzatılamaz.

## Tur
1. Ortadan kapalı taş çek **ya da** soldakinin attığı taşı al. Yerden alınan taş o turda hemen
   bir pere kullanılmalıdır (açmamış oyuncu için açılış perinin içinde olmalıdır).
2. İstersen el aç / masadaki perlere taş işle.
3. Tam bir taş at. Bitişte de son taş atılır; elin tamamı yere indirilemez.

## El açma
- **Seri/grupla:** tek turda elden en az **101** puanlık per. Taş değeri = üstündeki sayı;
  okey yerine geçtiği taşın değerini alır.
- **Çiftle:** tek turda elden en az **5 çift**. Taş değeri önemsiz.
- Açmadan masadaki perlere taş işlenemez. Açtıktan sonra aynı turda işlenebilir (101'e sayılmaz).
- Seri/grupla açan çift indiremez. Çiftle açan yeni seri/grup indiremez, ama masadaki seri/gruplara işleyebilir.
- 21 taşın hepsini (son taş atılarak) tek seferde elden seri/grupla indiren 101 şartı aranmadan biter.

## El sonu
- **Bitiş:** son taşını atan oyuncu kazanır.
- **Taş biterse:** puan yazılmaz; elinde okey olan, **her okey için** 101 ceza yazar (Ev kuralı).
  Aynı dağıtıcı tekrar dağıtır.
- **Herkes çiftle açarsa:** aynı şekilde puansız biter.

## Puanlama
Çarpan `k`: normal bitiş 1, okey atarak bitiş ×2, çiftten bitiş ×2 (ikisi birden ×4).

| Kim | Puan |
|---|---|
| Bitiren | −101 × k |
| Seri/grupla açmış kaybeden | elde kalanların toplamı × k |
| Çiftle açmış kaybeden | elde kalanların toplamı × 2 × k |
| Hiç açmamış kaybeden | 202 × k |

- Elde kalan okey 101 sayılır ve çarpana girer (Ev kuralı).
- Çiftten okeyle bitişte açmamış oyuncu 808 yazar. Ev kuralı: pagat bu durumda 404 yazıyor,
  burada katlamanın tutarlılığı için 808 seçildi.
- **Elden bitme** (kimse açmadan 21 taşı birden indirip bitirmek): bitiren −202, diğerleri 404;
  okey atarak bitirirse −404 / 808.
- Oyun belirlenen el sayısı kadar sürer; toplamı en düşük olan kazanır.

## Cezalar (+101)
- Okey atmak (bitiş taşı hariç; Ev kuralı: okeyle bitiş zaten ×2 çarpan alıyor).
- İşlek taş atmak: masadaki bir pere işlenebilecek taşı atmak (açmamış oyuncu için de geçerli; bitiş taşı hariç).
- 101'e / 5 çifte ulaşmadan açmaya kalkıp geri almak.
  Uygulamada arayüz geçersiz açılışa izin vermediği için bu ceza oluşmaz.

## İleride
- Eşli (2'ye 2) mod: takım arkadaşları karşılıklı oturur, puanlar takım olarak toplanır.
