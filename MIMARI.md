# Alan Ölçüm — Katmanlı mimari

Bina gibi: alttaki kat üsttekini taşır, üstteki alttakini bilmeden yaşayamaz ama alttaki üsttekini hiç bilmez.

```
Katman 3 · Ekranlar        ios/AlanOlcum/Katman3_Ekranlar/
   Proje        AnaEkran (proje listesi) → ProjeEkrani (3 adım)
   Adim1_Olc    OlcumEkrani            — köşeleri işaretle, kot otomatik
   Adim2_Ciz    BolgeEditoru           — Zemin · Alan çiz · Yol çiz · Fotoğrafta
                FotoCizimEkrani        — sahadaki fotoğrafın üstünde işaretle
   Adim3_Teklif TeklifEkrani, MetrajEkrani
   Goster       SahaGosterimi (AR), TasarimUcBoyut (3B)
   DigerAraclar OlcumDetay (PDF/DXF, hafriyat), konsept, fotoğraf ekle
        │ yalnızca gösterir, dokunuşu alır
Katman 2 · Motor           ios/AlanOlcum/Katman2_Motor/
   Olcum        ARKit ölçüm modeli, nişan/zemin kilidi
   Tasarim      malzeme kataloğu, doku üretimi, bölge → 3B döşeme, yapay zekâ bölütleme
   Saha         AR'da gösterim ekleri, USDZ, kütüphane objeleri, foto yakalama
        │
Katman 1 · Veri            ios/AlanOlcum/Katman1_Veri/
   Depo         olcum.json okuma/yazma, yedek, geri yükleme (eski kayıtlar açılır)
        │
Katman 0 · Çekirdek        ios/Paketler/AlanCekirdek/  (platformsuz, `swift test` ile sınanır)
   Olcum, Plan, Iyilestirme  ölçüm matematiği, kot yüzeyi, hafriyat
   Bolge                     plan ekseni, kesişim, görünen alan, ızgara bölgesi
   Tasarim  (Cizim, Metraj)  parmak izi → bölge (alan, yol, fotoğraftan), metraj kalemleri
   Ekler    (Teklif)         teklif toplamı, KDV, işçilik
```

## Kullanıcının akışı

1. **Ölç** — sınır köşeleri; kotlar yürürken otomatik toplanır. Arada birkaç fotoğraf çek.
2. **Çiz** — "Zemin" ile ana zemini seç; "Alan çiz" ile çevresini çiz, "Yol çiz" ile ortasından çizgi çek,
   "Fotoğrafta" ile sahadaki fotoğrafın üstünde işaretle. Bırakınca malzeme seçici açılır; çizilen tüm parçalara uygulanır.
   Yanlışsa sağ üstte **Geri al**.
3. **Teklif** — metraj bölgelerden kendiliğinden çıkar; fiyatı bir kez gir, PDF gönder.

Gösterim (3B, AR) ve diğer araçlar bu üç adımın dışında, ayrı.

## Kurallar

- Geometri ve hesap Katman 0'da yazılır ve test edilir (`AkisTests`: sınır → zemin → yol → alan → metraj → teklif).
- Ekran yeni hesap yazmaz; Katman 0 fonksiyonunu çağırır.
- Kayıt biçimine eklenen alan isteğe bağlıdır (`?`): eski ölçümler açılmaya devam eder.
- Derleme: önce GitHub Actions yeşil, sonra tek Codemagic derlemesi.
