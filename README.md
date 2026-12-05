# Alan Ölçüm

iPhone Safari'de çalışan ölçüm ve hologram sistemi.

- **Ölçüm:** Kamerayı açarsın, ölçmek istediğin noktalara dokunursun. Sistem her noktayı çevresinin dokusuyla birlikte takip eder ve arka planda kareleri kaydeder. Fotogrametri (COLMAP) noktaların 3D konumunu bulur; şeritle ölçülen bir mesafe ölçeği metreye oturtur, ikinci bir şerit mesafesi sonucu kontrol eder. Çıktı: noktalar arası tüm mesafeler, işaret sırasıyla çevre ve alan.
- **Hologram:** Tasarım gerçek ölçüsünde USDZ'ye çevrilir ve iPhone'un AR görüntüleyicisinde (ARKit) 1:1 açılır.

Tüm eşikler tek yerde: [`pipeline/alanolcum/kurallar.py`](pipeline/alanolcum/kurallar.py) ve [`web/js/kurallar.js`](web/js/kurallar.js).

## Parçalar

| Klasör | Ne yapar |
| --- | --- |
| `web/` | Safari uygulaması (PWA): kamera, nokta işaretleme + takip (OpenCV.js, Web Worker), kare seçimi, şerit girişi, hologram bağlantıları. Veriler cihazda (IndexedDB). |
| `pipeline/` | Python ölçüm hattı: COLMAP SfM → takipte kayan gözlemleri atan sağlam üçgenleme → şeritle ölçek + kontrol → rapor. `hologram.py` USDZ üretir. |

## Ölçüm hattını çalıştırma

Uygulamadaki **Gönder (ZIP)** dosyasını aç (geçici adım; sıradaki iş telefondan sunucuya otomatik gönderim):

```bash
cd pipeline
pip install -r requirements.txt
python -m alanolcum olc olcum/kareler olcum/olcum.json --cikti sonuc
# sonuc/rapor.html
```

## Testler

```bash
cd pipeline
python -m pytest tests            # birim testleri
python tests/uctan_uca.py /tmp/s  # sentetik saha, nokta takibi simülasyonu, uçtan uca (~10 dk)
```

Sonuçlar: [`docs/test-sonuclari.md`](docs/test-sonuclari.md).

## Web sitesi

GitHub Pages `main` dalının kökünden yayınlanır; kökteki `index.html` uygulamaya yönlendirir.
https://sinanmurad.github.io/alan-olcum/web/ · iPhone'da Safari → Paylaş → **Ana Ekrana Ekle**.
