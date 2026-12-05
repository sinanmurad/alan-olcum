"""Merkezi kural seti.

Sistemin tüm eşikleri ve sabitleri burada durur. Başka hiçbir dosya kendi
sayısını uydurmaz; hepsi buradan okur. Saha testlerinde ayar gerekirse
yalnızca bu dosya değişir.

Ana kural: ölçü yalnızca plakalarla ölçeklenmiş ve şerit kontrol
mesafeleriyle doğrulanmış modelden alınır. Kontrolden geçmeyen tarama
rapor üretmez.
"""

# --- Plakalar -------------------------------------------------------------
# OpenCV ArUco sözlüğü. 4x4_50: büyük hücreler, uzaktan bile okunur.
PLAKA_SOZLUGU = "DICT_4X4_50"
# Basılı plakanın siyah kare kenarı (metre). A4 kağıtta etrafında beyaz pay
# kalsın diye 16 cm. PDF bu ölçüyle basılır.
PLAKA_KENAR_M = 0.16
# Bir plakanın 3D konumu için gereken en az farklı kare sayısı.
PLAKA_MIN_GORUNUM = 3

# --- Kare seçimi ----------------------------------------------------------
# Videodan saniyede seçilecek kare sayısı (yürüyerek çekim için).
HEDEF_KARE_HIZI = 2.0
# En bulanık karelerin bu yüzdesi atılır.
BULANIK_ATILAN_YUZDE = 20
# Bir taramada kullanılacak en fazla kare; fazlası eşit aralıkla seyreltilir.
MAKS_KARE = 300
# Kare seçerken görüntünün uzun kenarı (piksel). SfM için yeterli, hızlı.
KARE_UZUN_KENAR = 1920

# --- SfM ------------------------------------------------------------------
# Bu sayıya kadar karede tüm çiftler eşleştirilir; üstünde sıralı eşleştirme.
TAM_ESLESTIRME_SINIRI = 150
# Sıralı eşleştirmede her karenin eşleştiği komşu sayısı.
SIRALI_KOMSU = 15

# --- Kabul kuralı ---------------------------------------------------------
# Her kontrol mesafesinin hatası bu değeri geçemez.
KONTROL_MAKS_HATA_M = 0.03
# Kontrol mesafelerinin ortalama karesel hatası bu değeri geçemez.
KONTROL_MAKS_RMS_M = 0.02
# Şeritle ölçülen gerçek sınır kenarı ile rapor arasındaki en büyük fark.
KENAR_MAKS_HATA_M = 0.05
# En az şerit mesafesi: en az 2 ölçek + en az 2 kontrol.
MIN_SERIT_MESAFESI = 4
MIN_KONTROL_MESAFESI = 2
# Plaka boyundan çıkan ölçek ile şerit ölçeği arasındaki izin verilen fark.
# Aşılırsa plaka yanlış ölçekte basılmış ya da bir şerit okuması hatalı demektir.
PLAKA_SERIT_OLCEK_MAKS_FARK = 0.02  # yüzde 2
# Üçgenlemede kabul edilen en büyük ortalama yeniden izdüşüm hatası (piksel).
UCGENLEME_MAKS_PIKSEL = 2.0
