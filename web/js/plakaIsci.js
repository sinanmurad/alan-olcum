// Web Worker: OpenCV.js ile ArUco plaka tespiti. Ana iş parçacığını kilitlemez.
let cv = null;
let dedektor = null;

async function hazirla(adres) {
  importScripts(adres);
  let c = self.cv;
  if (c instanceof Promise) c = await c;
  if (!c.Mat) await new Promise((r) => (c.onRuntimeInitialized = r));
  cv = c;
  const sozluk = cv.getPredefinedDictionary(cv.DICT_4X4_50);
  dedektor = new cv.aruco_ArucoDetector(sozluk, new cv.aruco_DetectorParameters(), new cv.aruco_RefineParameters(10, 3, true));
}

self.onmessage = async (e) => {
  const m = e.data;
  try {
    if (m.tur === 'hazirla') {
      await hazirla(m.adres);
      self.postMessage({ tur: 'hazir' });
    } else if (m.tur === 'tespit') {
      const img = cv.matFromImageData(m.goruntu);
      const gri = new cv.Mat();
      cv.cvtColor(img, gri, cv.COLOR_RGBA2GRAY);
      const koseler = new cv.MatVector(), kimlik = new cv.Mat(), red = new cv.MatVector();
      dedektor.detectMarkers(gri, koseler, kimlik, red);
      const plakalar = [];
      for (let i = 0; i < kimlik.rows; i++) {
        plakalar.push({ id: kimlik.data32S[i], koseler: Array.from(koseler.get(i).data32F) });
      }
      [img, gri, kimlik].forEach((x) => x.delete());
      koseler.delete();
      red.delete();
      self.postMessage({ tur: 'sonuc', sira: m.sira, plakalar });
    }
  } catch (hata) {
    self.postMessage({ tur: 'hata', mesaj: String(hata) });
  }
};
