"""Merkezi kural seti.

Sistemin tüm eşikleri burada durur; başka hiçbir dosya kendi sayısını
uydurmaz. Saha testlerinde ayar gerekirse yalnızca bu dosya değişir.

Akış: kullanıcı kamerayla dolaşırken ölçmek istediği noktalara dokunur,
sistem noktaları karelerde takip eder. Fotogrametri noktaların 3D yerini
bulur; şeritle ölçülen mesafe(ler) ölçeği metreye oturtur. Birden fazla
şerit mesafesi varsa fazlası kontrol için kullanılır.
"""

# --- Noktalar -------------------------------------------------------------
# Bir noktanın 3D konumu için gereken en az farklı kare sayısı.
NOKTA_MIN_GORUNUM = 3
# Üçgenlemede bir gözlemi geçerli saymak için en büyük yeniden izdüşüm hatası (piksel).
# Takip kaymasına karşı: bunun üstündeki gözlemler atılır.
GOZLEM_MAKS_PIKSEL = 4.0
# Geçerli gözlemlerin ortalama hatası bunun üstündeyse nokta "zayıf" sayılır.
NOKTA_MAKS_ORT_PIKSEL = 2.0
# Gözlemlerin en az bu oranı birbiriyle tutarlı olmalı; değilse takip çoğunlukla kaymış demektir.
NOKTA_MIN_TUTARLI_ORAN = 0.5

# --- Kare seçimi ----------------------------------------------------------
HEDEF_KARE_HIZI = 2.0  # videodan saniyede seçilecek kare
BULANIK_ATILAN_YUZDE = 20  # en bulanık karelerin bu yüzdesi atılır
MAKS_KARE = 300  # fazlası eşit aralıkla seyreltilir
KARE_UZUN_KENAR = 1920  # piksel

# --- SfM ------------------------------------------------------------------
TAM_ESLESTIRME_SINIRI = 150  # bu sayıya kadar karede tüm çiftler eşleştirilir
SIRALI_KOMSU = 15

# --- Ölçek ve kontrol -----------------------------------------------------
# Ölçek için en az 1 şerit mesafesi gerekir. 2 ve üstünde biri kontrol olur.
MIN_SERIT_MESAFESI = 1
# Bir kontrol mesafesinin hatası bu değeri geçerse sonuç "hatalı" olur.
KONTROL_MAKS_HATA_M = 0.03
KONTROL_MAKS_RMS_M = 0.02
