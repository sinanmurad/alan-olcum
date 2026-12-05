// Merkezi kural seti (web tarafı). Ölçüm eşikleri pipeline/alanolcum/kurallar.py dosyasında.
export const KURALLAR = Object.freeze({
  noktaMinGorunum: 3, // her nokta en az bu kadar kaydedilen karede takip edilmeli
  minSeritMesafesi: 1, // ölçek için en az 1; 2 ve üstünde biri kontrol olur

  // Döngü ve kare seçimi
  analizAraligiMs: 150, // canlı görüntü bu aralıkla işlenir (takip + kare seçimi)
  analizGenislik: 320, // keskinlik/hareket ölçümü için küçültülmüş genişlik
  takipUzunKenar: 640, // nokta takibi bu çözünürlükte yapılır (küçük = hızlı harekete dayanıklı; sentetik testte hata <0.3 px)
  maksIleriGeri: 1.5, // ileri-geri takip farkı (takip pikseli); üstündeyse nokta "kayıp"
  minHareket: 9,
  maxBeklemeMs: 1500,
  minAralikMs: 500, // kareler arası en az süre
  minParlaklik: 45,
  keskinlikOrani: 0.6,
  kareJpegKalite: 0.92,
  hedefKareUzunKenar: 1920, // ölçüm hattı bundan büyük kareyi kabul etmez

  opencvAdresi: 'https://cdn.jsdelivr.net/npm/@techstark/opencv-js@5.0.0-release.1/dist/opencv.js',
  jszipAdresi: 'https://cdn.jsdelivr.net/npm/jszip@3.10.1/dist/jszip.min.js',
});
