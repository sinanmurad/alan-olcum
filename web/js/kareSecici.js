// Canlı görüntüden keskin ve yeni (hareket etmiş) kareleri seçer.
import { KURALLAR as K } from './kurallar.js';

export class KareSecici {
  constructor() {
    const c = document.createElement('canvas');
    this.c = c;
    this.ctx = c.getContext('2d', { willReadFrequently: true });
    this.sonGri = null; // son alınan karenin küçük gri hali
    this.sonZaman = 0;
    this.keskinlikOrt = 0;
  }

  // video karesinden { al: bool, keskinlik, hareket, uyari } döndürür
  degerlendir(video, simdi) {
    const w = K.analizGenislik;
    const h = Math.round((video.videoHeight / video.videoWidth) * w);
    if (!h) return { al: false };
    this.c.width = w;
    this.c.height = h;
    this.ctx.drawImage(video, 0, 0, w, h);
    const rgba = this.ctx.getImageData(0, 0, w, h).data;
    const gri = new Float32Array(w * h);
    for (let i = 0, j = 0; i < gri.length; i++, j += 4) gri[i] = 0.299 * rgba[j] + 0.587 * rgba[j + 1] + 0.114 * rgba[j + 2];

    let toplam = 0;
    for (let i = 0; i < gri.length; i++) toplam += gri[i];
    if (toplam / gri.length < K.minParlaklik) {
      return { al: false, uyari: 'Ortam çok karanlık: ölçüm için gün ışığında çek.' };
    }
    const keskinlik = laplacianVaryans(gri, w, h);
    this.keskinlikOrt = this.keskinlikOrt ? this.keskinlikOrt * 0.9 + keskinlik * 0.1 : keskinlik;
    const keskin = keskinlik >= this.keskinlikOrt * K.keskinlikOrani;

    let hareket = Infinity;
    if (this.sonGri && this.sonGri.length === gri.length) {
      let t = 0;
      for (let i = 0; i < gri.length; i++) t += Math.abs(gri[i] - this.sonGri[i]);
      hareket = t / gri.length;
    }

    const yeterliHareket = hareket >= K.minHareket;
    const uzunBekleme = simdi - this.sonZaman > K.maxBeklemeMs && hareket > K.minHareket * 0.4;
    const al = keskin && simdi - this.sonZaman >= K.minAralikMs && (yeterliHareket || uzunBekleme);
    let uyari = '';
    if (!keskin) uyari = 'Görüntü bulanık: daha yavaş hareket et.';
    if (al) {
      this.sonGri = gri;
      this.sonZaman = simdi;
    }
    return { al, keskinlik, hareket, uyari };
  }
}

function laplacianVaryans(g, w, h) {
  let t = 0, t2 = 0, n = 0;
  for (let y = 1; y < h - 1; y++) {
    for (let x = 1; x < w - 1; x++) {
      const i = y * w + x;
      const l = g[i - 1] + g[i + 1] + g[i - w] + g[i + w] - 4 * g[i];
      t += l;
      t2 += l * l;
      n++;
    }
  }
  const ort = t / n;
  return t2 / n - ort * ort;
}

// Videonun tam çözünürlüklü karesini JPEG olarak alır (uzun kenar en fazla hedefKareUzunKenar).
export function kareYakala(video) {
  const uzun = Math.max(video.videoWidth, video.videoHeight);
  const f = Math.min(1, K.hedefKareUzunKenar / uzun);
  const c = document.createElement('canvas');
  c.width = Math.round(video.videoWidth * f);
  c.height = Math.round(video.videoHeight * f);
  c.getContext('2d').drawImage(video, 0, 0, c.width, c.height);
  return new Promise((coz) => c.toBlob((b) => coz({ blob: b, genislik: c.width, yukseklik: c.height }), 'image/jpeg', K.kareJpegKalite));
}
