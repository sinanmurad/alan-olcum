# Test sonuçları

Tarih: 2026-12-05. Ölçüm sonuçları **sentetik** sahnede; gerçek sahada henüz denenmedi.

## Nokta işaretleme ile ölçüm (uçtan uca, sentetik)

8×6 m saha, 5 nokta (4 köşe + orta). 112 kare (1280×960). Her noktanın her karedeki gözlemine takip gürültüsü (1.5 px) ve gözlemlerin %10'una 20 px takip kayması eklendi. Ölçek tek şerit mesafesinden (P1–P2 = 8 m), kontrol ikinci mesafeden (P2–P3 = 6 m).

| Mesafe | Gerçek | Ölçülen | Fark |
| --- | --- | --- | --- |
| P1–P3 | 10.000 m | 9.998 m | −1.6 mm |
| P1–P4 | 6.000 m | 6.001 m | +0.6 mm |
| P2–P3 (kontrol) | 6.000 m | 5.998 m | −1.7 mm |
| P2–P4 | 10.000 m | 10.002 m | +1.8 mm |
| P3–P4 | 8.000 m | 8.001 m | +1.1 mm |

Alan 47.999 m² (gerçek 48). Sağlam üçgenleme kaymış gözlemleri ayıkladı (her noktada ~%88 gözlem kullanıldı). Sonuç: DOĞRULANDI.

Gerçek sahada lens bozulması, hareket bulanıklığı, ışık ve gerçek takip hatası olacak; bu sayılar yöntemin matematiğini doğrular, sahadaki doğruluğu değil.

## Nokta takibi (tarayıcı)

- Python'da aynı algoritma, kayan/dönen/yakınlaşan görüntüde: nokta görüş alanından çıkana kadar takip, en büyük hata 0.25 px (1280 px görüntüde).
- Chrome (sahte kamera) ile uçtan uca: iki nokta işaretlendi, 24 karenin 22'sinde P1 takip edildi, ZIP'te gözlemler ve şerit mesafesi doğru yazıldı. iPhone Safari'de henüz denenmedi.

## Hologram

2×2 m ölçek çerçevesi ve 4×3 m örnek bahçe iPhone'da AR görüntüleyicide açıldı (kullanıcı ekran görüntüsü). Ölçek doğruluğu (şeritle karşılaştırma) henüz ölçülmedi.
