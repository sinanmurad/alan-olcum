// Web Worker: OpenCV.js ile nokta takibi.
// Her işaretli nokta, çevresindeki 5×5 çapa noktasıyla birlikte takip edilir (Lucas-Kanade,
// ileri-geri kontrollü). Noktanın hareketi, tutarlı çapaların ortanca kaymasıdır; böylece
// dokunulan yer dokusuz olsa bile çevresinin dokusu üzerinden izlenir.
let cv = null;
let onceki = null;
const noktalar = new Map(); // ad -> { x, y, ok, capalar: [{x, y}] }

const IZGARA_ADIM = 7; // takip pikseli
const IZGARA_YARICAP = 2; // 5×5
const MIN_CAPA = 5;
const TUTARLILIK = 2.0; // piksel: ortancadan bu kadar sapan çapa atılır

async function hazirla(adres) {
  importScripts(adres);
  let c = self.cv;
  if (c instanceof Promise) c = await c;
  if (!c.Mat) await new Promise((r) => (c.onRuntimeInitialized = r));
  cv = c;
}

function gri(imgData) {
  const rgba = cv.matFromImageData(imgData);
  const g = new cv.Mat();
  cv.cvtColor(rgba, g, cv.COLOR_RGBA2GRAY);
  rgba.delete();
  return g;
}

function izgara(x, y) {
  const c = [];
  for (let i = -IZGARA_YARICAP; i <= IZGARA_YARICAP; i++)
    for (let j = -IZGARA_YARICAP; j <= IZGARA_YARICAP; j++) c.push({ x: x + i * IZGARA_ADIM, y: y + j * IZGARA_ADIM });
  return c;
}

function lk(a, b, pts) {
  const n = pts.length;
  const p0 = cv.matFromArray(n, 1, cv.CV_32FC2, pts.flatMap((p) => [p.x, p.y]));
  const p1 = new cv.Mat(), st = new cv.Mat(), err = new cv.Mat();
  cv.calcOpticalFlowPyrLK(a, b, p0, p1, st, err, new cv.Size(31, 31), 5,
    new cv.TermCriteria(cv.TERM_CRITERIA_EPS | cv.TERM_CRITERIA_COUNT, 30, 0.01));
  const s = [];
  for (let i = 0; i < n; i++) s.push({ x: p1.data32F[2 * i], y: p1.data32F[2 * i + 1], ok: st.data[i] === 1 });
  [p0, p1, st, err].forEach((m) => m.delete());
  return s;
}

const ortanca = (d) => { const s = [...d].sort((a, b) => a - b); return s[Math.floor(s.length / 2)]; };

function takipEt(a, b, maksIleriGeri) {
  const izlenen = [...noktalar.values()].filter((p) => p.ok);
  if (!izlenen.length) return;
  const tum = izlenen.flatMap((p) => p.capalar);
  const ileri = lk(a, b, tum);
  const geri = lk(b, a, ileri);
  let k = 0;
  for (const p of izlenen) {
    const dx = [], dy = [], yeni = [];
    for (const c of p.capalar) {
      const f = ileri[k], g = geri[k];
      k++;
      if (f.ok && g.ok && Math.hypot(g.x - c.x, g.y - c.y) < maksIleriGeri) {
        dx.push(f.x - c.x);
        dy.push(f.y - c.y);
        yeni.push(f);
      }
    }
    if (dx.length < MIN_CAPA) { p.ok = false; continue; }
    const mx = ortanca(dx), my = ortanca(dy);
    const tutarli = yeni.filter((_, i) => Math.hypot(dx[i] - mx, dy[i] - my) < TUTARLILIK);
    if (tutarli.length < MIN_CAPA) { p.ok = false; continue; }
    p.x += mx;
    p.y += my;
    p.ok = p.x >= 0 && p.y >= 0 && p.x < b.cols && p.y < b.rows;
    p.capalar = tutarli.length >= 12 ? tutarli : izgara(p.x, p.y);
  }
}

self.onmessage = async (e) => {
  const m = e.data;
  try {
    if (m.tur === 'hazirla') {
      await hazirla(m.adres);
      self.postMessage({ tur: 'hazir' });
      return;
    }
    if (m.tur === 'izle') {
      const simdiki = gri(m.goruntu);
      if (onceki && onceki.rows === simdiki.rows && onceki.cols === simdiki.cols) takipEt(onceki, simdiki, m.maksIleriGeri);
      for (const y of m.yeni) noktalar.set(y.ad, { x: y.x, y: y.y, ok: true, capalar: izgara(y.x, y.y) });
      if (onceki) onceki.delete();
      onceki = simdiki;
      self.postMessage({ tur: 'izlendi', noktalar: [...noktalar].map(([ad, p]) => ({ ad, x: p.x, y: p.y, ok: p.ok })) });
    } else if (m.tur === 'sifirla') {
      noktalar.clear();
      if (onceki) { onceki.delete(); onceki = null; }
    }
  } catch (hata) {
    self.postMessage({ tur: 'hata', mesaj: String(hata) });
  }
};
