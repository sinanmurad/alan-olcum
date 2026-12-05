# Test sonuçları

Tarih: 2026-12-05. Tüm testler **sentetik** sahnede yapıldı; gerçek saha testi henüz yok.

## Sentetik saha

8×6 m dikdörtgen sınır (M0–M3), ortada M4, 16 cm plakalar. Dokulu zemin + iki duvar, ışın izleme ile çizilmiş 112 kare (1280×960, f = 930 px): sahanın 2–3 m dışından iki tur ve ortadan bir geçiş. Görüntülerde gürültü var; mercek bozulması, hareket bulanıklığı ve ışık değişimi yok, yani gerçek sahadan daha kolay bir durum.

| Durum | Kontrol hataları | Kenar kontrolleri | Alan / çevre | Sonuç |
| --- | --- | --- | --- | --- |
| Kalibrasyonlu, 16 cm plaka | −0.4, +0.6, −0.1 mm (RMS 0.4 mm) | +1.2, −0.4, −1.4 mm | 48.00 m² / 28.00 m | KABUL |
| Kalibrasyonlu, sıralı eşleştirme zorlandı (büyük tarama yolu) | +4.5, +1.2, +5.1 mm | +2.1, +4.5, −2.6 mm | 48.02 m² / — | KABUL |
| Kalibrasyonsuz, 20 cm plaka (önceki sürüm) | +2.5, +0.9, −0.1 mm (RMS 1.5 mm) | −0.1, +2.5, +0.1 mm | 48.01 m² / 28.00 m | KABUL |
| Web sitesinden çekilip dışa aktarılan ZIP | +1.8, +0.8, −0.6 mm (RMS 1.2 mm) | — | — | RED (beklenen: plakalar 20 cm çizilmiş, kural 16 cm; ölçek farkı %−19.4 yakalandı) |

## Red mekanizması

| Senaryo | Beklenen | Sonuç |
| --- | --- | --- |
| Bir kontrol mesafesine +5 cm hata | RED | RED: "Kontrol M1–M2: hata −4.8 cm" |
| Bir ölçek mesafesine +6 cm okuma hatası | RED + hatalı mesafeyi göster | RED: M0–M1 şüpheli olarak bildirildi |
| Plaka yanlış ölçekte basılmış | RED | RED: plaka/şerit ölçek farkı |
| Ortadaki plaka yalnızca 2 karede görüldü | RED | RED: "M4 yeterince görülmedi" |

## Web uygulaması

Chrome (başsız, sahte kamera = sentetik kareler) ile uçtan uca: tarama oluşturma, mesafe girişi, çekim, canlı plaka sayacı (OpenCV.js işçi), ZIP dışa aktarma (iki adımlı: hazırla, sonra paylaş). 45 sn'de 70 kare seçildi. iPhone Safari'de henüz denenmedi; özellikle paylaşım menüsü ve kamera çözünürlüğü telefonda doğrulanmalı.

Ölçüler plaka düzlemine göredir; yer çekimine göre kot bu sürümde yok.
