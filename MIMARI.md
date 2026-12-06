# Alan Ölçüm — Katmanlı mimari

Bina gibi: alttaki kat üsttekini taşır, üstteki alttakini bilmeden yaşayamaz ama alttaki üsttekini hiç bilmez.

```
Katman 3 · Ekranlar        ios/AlanOlcum/Katman3_Ekranlar/
   Proje         AnaEkran (projeler) → ProjeEkrani (4 adım)
   Adim1_Olc     OlcumEkrani (sahada ölçüm) · HalihazirEkrani (sınır, kot, eğim, su yönü, mevcut ögeler, fotoğraflar)
   Adim2_Ciz     BolgeEditoru (Zemin · Alan çiz · Yol çiz · GPT görseli) · GptGorselEkrani · PlanGorseliEkrani
   Adim3_Altyapi AltyapiEkrani (zemin hazırlığı, drenaj, sulama, aydınlatma, hafriyat)
   Adim3_Teklif  TeklifEkrani (PDF)
   Adim4_Sunum   SunumEkrani (teklif, müşteriye link, 3B, AR, PDF / DXF / OBJ)
   Goster        SahaGosterimi (AR), TasarimUcBoyut (3B), MusteriLinkiEkrani
   Ortak         PlanCizimleri (halihazır PDF), HalihazirCizim (plan katmanları)
        │ yalnızca gösterir, dokunuşu alır
Katman 2 · Motor           ios/AlanOlcum/Katman2_Motor/
   Proje         ProjeHesap: plan koordinatı, arazi analizi, altyapı, tüm teklif kalemleri, katmanlı DXF
   Olcum         ARKit ölçüm modeli, nişan/zemin kilidi
   Tasarim       malzeme kataloğu, dokular, bölge → 3B döşeme, yapay zekâ bölütleme, GPT plan görseli/istem, müşteri linki, otomatik donatı
   Saha          AR ekleri, USDZ, kütüphane objeleri, foto yakalama
        │
Katman 1 · Veri            ios/AlanOlcum/Katman1_Veri/
   Depo          olcum.json (mevcut ögeler, altyapı seçimleri, GPT listesi isteğe bağlı alanlar: eski kayıtlar açılır)
        │
Katman 0 · Çekirdek        ios/Paketler/AlanCekirdek/  (platformsuz, `swift test` ile sınanır)
   Olcum, Plan, Iyilestirme  ölçüm matematiği, kot yüzeyi, hafriyat, DXF
   Arazi                     eğim düzlemi, su yönü, en alçak kenar; Altyapi metrajı; DXF.katmanli
   Bolge, Tasarim            plan ekseni, görünen alan, çizim → bölge, metraj, GPT listesi okuma
   Homografi                 görseli plana oturtma
   Ekler (Teklif)            teklif toplamı, KDV, işçilik
```

## Kullanıcının akışı (Netcad mantığı: halihazır → proje)

1. **Halihazır** — sınır köşeleri, kotlar (yürürken otomatik), eğim ve su yönü; kalacak ağaç, duvar, rögar, kapı, merdiven
   planda işaretlenir; fotoğraflar çekildikleri yerde belge olarak durur.
2. **Proje** — peyzaj halihazırın üstüne çizilir (Zemin, Alan çiz, Yol çiz; yol genişliği cm yazılır). GPT görseli:
   ölçülü plan + istem → ChatGPT görseli ve malzeme listesi → görsel köşelerinden plana oturur, altlık olur, bölgeler çıkarılır.
3. **Altyapı** — zemin hazırlığı, drenaj (en alçak kenar), sulama, aydınlatma kablosu, hafriyat; planda ayrı renk.
4. **Sunum** — teklif (proje + altyapı + GPT adetleri), müşteriye link, 3B, AR; PDF, katmanlı DXF (Netcad/AutoCAD), OBJ.
## Kurallar

- Geometri ve hesap Katman 0'da yazılır ve test edilir (`AkisTests`: sınır → zemin → yol → alan → metraj → teklif).
- Ekran yeni hesap yazmaz; Katman 0 fonksiyonunu çağırır.
- Kayıt biçimine eklenen alan isteğe bağlıdır (`?`): eski ölçümler açılmaya devam eder.
- Derleme: önce GitHub Actions yeşil, sonra tek Codemagic derlemesi.
