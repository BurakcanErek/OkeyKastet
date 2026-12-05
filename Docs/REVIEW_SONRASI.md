# Review sonrası yapılacaklar

İlk sürüm App Store incelemesine gönderildi (Aralık 2026). Sonuç gelince bu listeye dönülecek.

## Review sırasında (kod gerektirmez)
- [ ] Railway sunucusu inceleme boyunca ayakta kalmalı: `/health` → `ok`. Kullanım limitine (10 $ sert limit) takılırsa servis durur ve ret sebebi olur.

## Ret gelirse ilk bakılacaklar
- [ ] **5.3 Kumar algısı:** Çip ya da sanal para IAP ile satılıyorsa review notuna "sanal para, nakde çevrilemez, gerçek ödül yok" yaz.
- [ ] **Yaş derecelendirmesi:** "Simulated Gambling" cevabı doğru mu?
- [ ] **App Privacy etiketleri:** Kodun gerçekte topladığı verilerle örtüşüyor mu?
- [ ] **Çevrimiçi mod:** Eşleşme bulunamazsa ne oluyor? Bot ile oynama seçeneği bunu kurtarır.

## Mağaza sayfası (ASO)
- [ ] Anahtar kelimeleri ("101 okey", "okey 101", "çanak okey") rakiplerle karşılaştır
- [ ] Ekran görüntülerini ve kısa bir tanıtım videosunu iyileştir
- [ ] Sonraki sürümün notlarını yaz

## Yayın sonrası altyapı
- [ ] Crash raporlaması (Crashlytics veya Sentry)
- [ ] Temel analytics: başlayan ve biten oyunlar, oyuncuların bıraktığı yer
- [ ] Oyunun içinden geri bildirim ve destek yolu
- [ ] Sunucunun yük altındaki davranışı ve Railway maliyet takibi

## Sonraki sürüm fikirleri
- [ ] Android sürümü
- [ ] Bot zorluk seviyeleri
- [ ] Günlük ödül
- [ ] Arkadaşla özel masa
- [ ] TestFlight ile küçük bir test grubu
