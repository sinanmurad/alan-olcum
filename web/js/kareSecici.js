// Kare seçimi: keskin, aydınlık ve yeni (hareket etmiş) kareleri seçer.
// Tüm ölçümler aynı tuvalden (o anki tam kare) yapılır; böylece kaydedilen JPEG ile
// takip edilen nokta konumları aynı ana aittir.
import { KURALLAR as K } from './kurallar.js';

export class KareSecici {
  constructor() {
    this.c = document.createElement('canvas');
    this.ctx = this.c.getContext('2d', { willReadFrequently: true });
    this.sonGri = null;
    this.sonZaman = -1e9;
    this.keskinlikOrt = 0;
  }

  degerlendir(kaynak, simdi, zorla = false) {
    const w = K.analizGenislik;
    const h = Math.round((kaynak.height / kaynak.width) * w);
    this.c.width = w;
    this.c.height = h;
    this.ctx.drawImage(kaynak, 0, 0, w, h);
    const rgba = this.ctx.getImageData(0, 0, w, h).data;
    const gri = new Float32Array(w * h);
    let toplam = 0;
    for (let i = 0, j = 0; i < gri.length; i++, j += 4) {
      gri[i] = 0.299 * rgba[j] + 0.587 * rgba[j + 1] + 0.114 * rgba[j + 2];
      toplam += gri[i];
    }
    if (toplam / gri.length < K.minParlaklik) return { al: false, uyari: 'Ortam çok karanlık: ışığı aç ya da gündüz çek.' };

    const keskinlik = laplacianVaryans(gri, w, h);
    this.keskinlikOrt = this.keskinlikOrt ? this.keskinlikOrt * 0.9 + keskinlik * 0.1 : keskinlik;
    const keskin = keskinlik >= this.keskinlikOrt * K.keskinlikOrani;

    let hareket = Infinity;
    if (this.sonGri && this.sonGri.length === gri.length) {
      let t = 0;
      for (let i = 0; i < gri.length; i++) t += Math.abs(gri[i] - this.sonGri[i]);
      hareket = t / gri.length;
    }
    const sureDoldu = simdi - this.sonZaman >= K.minAralikMs;
    const yeterliHareket = hareket >= K.minHareket;
    const uzunBekleme = simdi - this.sonZaman > K.maxBeklemeMs && hareket > K.minHareket * 0.4;
    const al = (zorla && keskin) || (keskin && sureDoldu && (yeterliHareket || uzunBekleme));
    if (al) {
      this.sonGri = gri;
      this.sonZaman = simdi;
    }
    return { al, uyari: keskin ? '' : 'Görüntü bulanık: daha yavaş hareket et.' };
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

export function jpegYap(tuval) {
  return new Promise((coz) => tuval.toBlob((b) => coz(b), 'image/jpeg', K.kareJpegKalite));
}
