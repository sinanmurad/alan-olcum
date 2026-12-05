# Alan Ölçüm

iPhone ile sahayı tara, metrajı ±3 cm hedefle çıkar, sonucu şerit kontrol mesafeleriyle doğrula. Sonraki fazda hazırlanan tasarım AR'da sahaya 1:1 oturtulacak.

**Ana kural:** ölçü yalnızca plakalarla ölçeklenmiş ve kontrol mesafeleriyle doğrulanmış modelden alınır. Kontrolden geçmeyen tarama metraj vermez, "yeniden çek" der. Tüm eşikler tek dosyada: [`pipeline/alanolcum/kurallar.py`](pipeline/alanolcum/kurallar.py) (web tarafı: [`web/js/kurallar.js`](web/js/kurallar.js)).

Mimari ve algoritma dokümanı: https://claude.ai/artifact/Nc5MXKntGmiJfkw4b6jy19

## Parçalar

| Klasör | Ne yapar |
| --- | --- |
| `web/` | iPhone Safari'de çalışan çekim uygulaması (PWA). Kamera, otomatik kare seçimi (saniyede en fazla 2 kare), canlı plaka sayacı, şerit mesafesi girişi, ZIP dışa aktarma. Veriler cihazda (IndexedDB) saklanır. |
| `pipeline/` | Python ölçüm hattı: kare seçimi → ArUco tespiti → COLMAP SfM → plaka üçgenleme → ölçek + kontrol → metraj → HTML/JSON rapor. |
| `baski/` | Yazdırılacak PDF'ler: 8 saha plakası (A4, 16 cm) ve kamera kalibrasyon tahtası. |

## Sahada akış

1. `baski/plakalar_A4.pdf` dosyasını **%100 ölçekte** yazdır, sert zemine yapıştır.
2. Sınır köşelerine ve ortaya kazık/çivi çak. Kazıktan kazığa en az 4–5 mesafeyi şeritle ölç.
3. Plakaları kazıklara ortala.
4. Siteyi aç → **Yeni saha taraması** → mesafeleri ve sınır sırasını gir → **Çekime başla**.
5. Alanın 2–3 m dışından yürüyerek iki tur at, sonra ortadaki plakanın yanından geçerek sahayı boydan boya yürü. Plaka çipleri yeşil olana kadar devam et.
6. **Dışa aktar (ZIP)** → dosyayı bilgisayara gönder.

## Ölçüm hattını çalıştırma

```bash
cd pipeline
pip install -r requirements.txt
unzip tarama.zip -d tarama
python -m alanolcum olc tarama/kareler tarama/mesafeler.json --cikti sonuc --kalibrasyon kalibrasyon.json
# sonuc/rapor.html
```

Kalibrasyon (bir kez): sitede **Kamera kalibrasyonu çek** ile `baski/kalibrasyon_tahtasi_A4.pdf` tahtasını 15–25 kez çek, ZIP'i aç:

```bash
python -m alanolcum kalibre kalibrasyon/kareler --cikti kalibrasyon.json
```

Kalibrasyonsuz da çalışır (COLMAP kamerayı kendisi tahmin eder). Gerçek iPhone'da hangisinin daha doğru olduğu ilk saha testinde ikisi de çalıştırılarak karşılaştırılacak. Kalibrasyon ve saha çekimi aynı yönde (dikey ya da yatay) yapılmalı; hat farklıysa durur.

## Testler

```bash
cd pipeline
python -m pytest tests                  # hızlı birim testleri
python tests/sentetik.py /tmp/s/kareler # bilinen ölçülü sentetik saha üretir (+ mesafeler.json, kalibrasyon.json)
python -m alanolcum olc /tmp/s/kareler /tmp/s/mesafeler.json --cikti /tmp/s/sonuc --kalibrasyon /tmp/s/kalibrasyon.json
```

Sentetik saha: 8×6 m dikdörtgen, 5 plaka, 112 kare. Tüm sonuçlar sentetik; gerçek sahada henüz denenmedi. Sonuçlar [`docs/test-sonuclari.md`](docs/test-sonuclari.md) dosyasında.

## Web sitesi

GitHub Pages `main` dalının kökünden yayınlanır; kökteki `index.html` uygulamaya (`web/`) yönlendirir.
Adres: https://sinanmurad.github.io/alan-olcum/ (doğrudan: https://sinanmurad.github.io/alan-olcum/web/).
iPhone'da Safari → Paylaş → **Ana Ekrana Ekle**.
