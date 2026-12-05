// Merkezi kural seti (web tarafı). pipeline/alanolcum/kurallar.py ile aynı değerler.
export const KURALLAR = Object.freeze({
  plakaSozlugu: 'DICT_4X4_50',
  plakaKenarM: 0.16,
  plakaMinGorunum: 3, // her plaka en az bu kadar farklı karede görülmeli
  minSeritMesafesi: 4,

  // Kare seçimi
  analizAraligiMs: 200, // canlı görüntü bu aralıkla değerlendirilir
  analizGenislik: 320, // keskinlik/hareket ölçümü için küçültülmüş genişlik
  minHareket: 9, // son kareden bu kadar (ortalama gri fark) değişmeden yeni kare alınmaz
  maxBeklemeMs: 1500, // keskin kare varsa en geç bu sürede bir kare alınır
  minAralikMs: 500, // iki kare arasında en az bu süre (saniyede en fazla 2 kare; ölçüm hattıyla aynı)
  minParlaklik: 45, // ortalama gri bunun altındaysa kare alınmaz (karanlık / kamera açılıyor)
  keskinlikOrani: 0.6, // son keskinlik ortalamasının altındaki kareler bulanık sayılır
  kareJpegKalite: 0.92,
  hedefKareUzunKenar: 1920,

  // Plaka tespiti (yalnızca canlı rehber için; ölçüm hattı kendi tespitini yapar)
  tespitUzunKenar: 1280,
  opencvAdresi: 'https://cdn.jsdelivr.net/npm/@techstark/opencv-js@5.0.0-release.1/dist/opencv.js',
  jszipAdresi: 'https://cdn.jsdelivr.net/npm/jszip@3.10.1/dist/jszip.min.js',
});
