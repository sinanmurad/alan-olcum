// Uygulama kabuğu: ekranlar, durum ve akış. Ekranlar hash ile yönlenir (#ana, #olcum/ID, #cekim/ID).
import { KURALLAR as K } from './kurallar.js';
import { db } from './db.js';
import { KareSecici, jpegYap } from './kareSecici.js';

const $ = (s, k = document) => k.querySelector(s);
const ekran = $('#ekran');
const yeniId = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
const sayi = (v) => parseFloat(String(v).replace(',', '.'));
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const RENKLER = ['#3ccf7e', '#ffcf4a', '#4ab8ff', '#ff6b9d', '#b388ff', '#ff8a4a', '#4affd8', '#ffffff'];
const renk = (i) => RENKLER[i % RENKLER.length];

// ---------- Yönlendirme ----------
async function yonlendir() {
  durdurKamera();
  ekran.onchange = null;
  const [ad, id] = location.hash.slice(1).split('/');
  if (ad === 'olcum' && id) return olcumEkrani(id);
  if (ad === 'cekim' && id) return cekimEkrani(id);
  return anaEkran();
}
window.addEventListener('hashchange', yonlendir);

// ---------- Ana ekran ----------
async function anaEkran() {
  const arVar = document.createElement('a').relList.supports('ar');
  const liste = (await db.taramalar()).filter((t) => t.tur === 'olcum').sort((a, b) => b.olusturma - a.olusturma);
  ekran.innerHTML = `
    <header><h1>Alan Ölçüm</h1><p class="ince">Ölç · tasarımı gerçek ölçüde gör</p></header>
    ${arVar ? '' : '<section class="kart"><p>Bu uygulama iPhone Safari için yapıldı. Bu sayfayı iPhone\'da Safari ile aç.</p></section>'}
    <section class="kart">
      <h2>Ölçüm</h2>
      <p class="ince">Kamerayı aç, ölçmek istediğin noktalara dokun, etrafında yavaşça dolaş. Sistem noktaları takip eder ve kaydeder.</p>
      <button class="ana-dugme" id="yeni">+ Yeni ölçüm</button>
      ${liste.map((t) => `
        <a class="satir" href="#olcum/${t.id}">
          <span><b>${esc(t.ad)}</b><br><span class="ince">${t.noktalar.length} nokta · ${t.kareSayisi} kare · ${new Date(t.olusturma).toLocaleString('tr-TR')}</span></span>
          <span>›</span>
        </a>`).join('')}
    </section>
    <section class="kart">
      <h2>Hologram: 2 × 2 m ölçek çerçevesi</h2>
      <p class="ince">Dokun, kamerayı yere tut. Kenar 2 m, kırmızı çentikler 50 cm, köşedeki direk 1 m. Şeritle karşılaştır.</p>
      <a rel="ar" href="ar/cetvel.usdz#allowsContentScaling=0"><img class="ar-resim" src="ar/cetvel.png" alt="2 × 2 m ölçek çerçevesi"></a>
    </section>
    <section class="kart">
      <h2>Hologram: 4 × 3 m örnek bahçe</h2>
      <p class="ince">Kırmızı direk başlangıç köşesi: sürükleyip gerçek bir köşeye getir, iki parmakla döndür. Ölçü hep 1:1.</p>
      <a rel="ar" href="ar/ornek_bahce.usdz#allowsContentScaling=0"><img class="ar-resim" src="ar/ornek_bahce.png" alt="4 × 3 m örnek bahçe"></a>
    </section>`;
  $('#yeni').onclick = async () => {
    const ad = prompt('Ölçüm adı (ör. Salon, Ahmet Bey bahçe)', '');
    if (!ad) return;
    const t = { id: yeniId(), ad, tur: 'olcum', olusturma: Date.now(), kareSayisi: 0, noktalar: [], gorunum: {}, mesafeler: [] };
    await db.taramaKaydet(t);
    location.hash = `#cekim/${t.id}`;
  };
}

// ---------- Ölçüm ekranı ----------
function durumlar(t) {
  const d = [{ tamam: t.noktalar.length >= 2, metin: `En az 2 nokta işaretlendi (${t.noktalar.length})` }];
  for (const n of t.noktalar) {
    const g = t.gorunum[n.ad] || 0;
    d.push({ tamam: g >= K.noktaMinGorunum, metin: `${n.ad} en az ${K.noktaMinGorunum} karede takip edildi (${g})` });
  }
  const serit = t.mesafeler.filter((m) => m.m > 0 && m.a !== m.b).length;
  d.push({ tamam: serit >= 1, metin: `En az 1 şerit mesafesi (${serit})` });
  d.push({ tamam: serit >= 2, metin: 'İkinci şerit mesafesi (önerilir: sonucu doğrular)' });
  return d;
}

async function olcumEkrani(id) {
  const t = await db.tarama(id);
  if (!t) return (location.hash = '#ana');
  const adlar = t.noktalar.map((n) => n.ad);
  const secenek = (sec) => adlar.map((a) => `<option ${a === sec ? 'selected' : ''}>${a}</option>`).join('');
  ekran.innerHTML = `
    <header><a href="#ana" class="geri">‹ Geri</a><h1>${esc(t.ad)}</h1>
      <p class="ince">${t.noktalar.length} nokta · ${t.kareSayisi} kare</p></header>
    <section class="kart">
      <h2>Noktalar</h2>
      ${t.noktalar.length ? t.noktalar.map((n, i) => `<span class="cip" style="border-color:${renk(i)}">${n.ad} · ${t.gorunum[n.ad] || 0} kare</span>`).join(' ') : '<p class="ince">Henüz nokta yok. Çekimde ekrana dokunarak işaretle.</p>'}
    </section>
    <section class="kart">
      <h2>Şerit mesafeleri</h2>
      <p class="ince">İşaretlediğin iki nokta arasını şeritle ölç, buraya yaz. Biri ölçeği verir; ikincisi sonucu kontrol eder.</p>
      <div id="mesafeler">
        ${t.mesafeler.map((m, i) => `
          <div class="mesafe" data-i="${i}">
            <select class="a">${secenek(m.a)}</select><span>–</span>
            <select class="b">${secenek(m.b)}</select>
            <input class="m" inputmode="decimal" placeholder="metre" value="${Number.isFinite(m.m) ? m.m : ''}">
            <button class="sil" aria-label="Sil">×</button>
          </div>`).join('')}
      </div>
      <button class="ikincil" id="mesafeEkle" ${adlar.length >= 2 ? '' : 'disabled'}>+ Mesafe ekle</button>
    </section>
    <section class="kart">
      <h2>Durum</h2>
      <ul class="durum">${durumlar(t).map((k) => `<li class="${k.tamam ? 'ok' : 'eksik'}">${k.tamam ? '✓' : '•'} ${esc(k.metin)}</li>`).join('')}</ul>
      <button class="ana-dugme" id="cek">${t.kareSayisi ? 'Çekime devam et' : 'Çekime başla'}</button>
      <button class="ikincil" id="aktar" ${t.kareSayisi ? '' : 'disabled'}>Gönder (ZIP)</button>
      <button class="tehlike" id="sil">Ölçümü sil</button>
    </section>`;

  const kaydet = async () => {
    t.mesafeler = [...ekran.querySelectorAll('#mesafeler .mesafe')].map((r) => ({ a: $('.a', r).value, b: $('.b', r).value, m: sayi($('.m', r).value) }));
    await db.taramaKaydet(t);
  };
  ekran.onchange = kaydet;
  ekran.querySelectorAll('.sil').forEach((b) => (b.onclick = async () => { b.parentElement.remove(); await kaydet(); olcumEkrani(id); }));
  $('#mesafeEkle').onclick = async () => { await kaydet(); t.mesafeler.push({ a: adlar[0], b: adlar[1], m: NaN }); await db.taramaKaydet(t); olcumEkrani(id); };
  $('#cek').onclick = async () => { await kaydet(); location.hash = `#cekim/${id}`; };
  $('#aktar').onclick = async () => {
    await kaydet();
    const d = $('#aktar');
    d.disabled = true;
    d.textContent = 'Hazırlanıyor…';
    const dosya = await zipHazirla(t);
    d.disabled = false;
    d.textContent = `Paylaş (${(dosya.size / 1e6).toFixed(0)} MB)`;
    d.onclick = () => paylas(dosya, t.ad); // Safari paylaşımı ancak dokunuştan hemen sonra açar
  };
  $('#sil').onclick = async () => { if (confirm('Bu ölçüm ve tüm kareleri silinsin mi?')) { await db.taramaSil(id); location.hash = '#ana'; } };
}

// ---------- Çekim ekranı ----------
let akis = null;
let calisiyor = false;
function durdurKamera() {
  calisiyor = false;
  if (akis) akis.getTracks().forEach((t) => t.stop());
  akis = null;
  document.body.classList.remove('tam');
}

let isci = null;
let isciHazir = null;
function izIscisi() {
  if (isciHazir) return isciHazir;
  isci = new Worker('js/izIsci.js');
  isciHazir = new Promise((coz) => {
    const ilk = (e) => { if (e.data.tur === 'hazir' || e.data.tur === 'hata') { isci.removeEventListener('message', ilk); coz(e.data.tur === 'hazir'); } };
    isci.addEventListener('message', ilk);
  });
  isci.postMessage({ tur: 'hazirla', adres: K.opencvAdresi });
  return isciHazir;
}
function izle(goruntu, noktalar) {
  return new Promise((coz) => {
    const cevap = (e) => { if (e.data.tur === 'izlendi' || e.data.tur === 'hata') { isci.removeEventListener('message', cevap); coz(e.data.noktalar || []); } };
    isci.addEventListener('message', cevap);
    isci.postMessage({ tur: 'izle', goruntu, yeni: noktalar, maksIleriGeri: K.maksIleriGeri });
  });
}

async function cekimEkrani(id) {
  const t = await db.tarama(id);
  if (!t) return (location.hash = '#ana');
  document.body.classList.add('tam');
  ekran.innerHTML = `
    <div class="kamera">
      <video id="video" playsinline muted autoplay></video>
      <canvas id="katman"></canvas>
      <div class="hud ust"><span id="sayac">${t.kareSayisi} kare</span><span id="cipler"></span></div>
      <div class="hud orta" id="uyari">Takip yükleniyor…</div>
      <div class="hud alt">
        <p class="ince" id="ipucu">Ölçmek istediğin noktaya dokun. Sonra noktayı ekranda tutarak etrafında yavaşça dolaş.</p>
        <button class="ana-dugme" id="bitir">Bitir</button>
      </div>
    </div>`;
  $('#bitir').onclick = () => (location.hash = `#olcum/${id}`);

  try {
    akis = await navigator.mediaDevices.getUserMedia({ audio: false, video: { facingMode: { ideal: 'environment' }, width: { ideal: 3840 }, height: { ideal: 2160 } } });
  } catch (e) {
    $('#uyari').textContent = 'Kamera açılamadı: Safari ayarlarından bu siteye kamera izni ver.';
    return;
  }
  const video = $('#video');
  video.srcObject = akis;
  await video.play();
  calisiyor = true;
  const ayar = akis.getVideoTracks()[0].getSettings();
  t.kamera = { genislik: ayar.width, yukseklik: ayar.height, cihaz: navigator.userAgent };

  // Tam kare tuvali (kaydedilen JPEG) ve takip tuvali aynı andan üretilir.
  const f = Math.min(1, K.hedefKareUzunKenar / Math.max(video.videoWidth, video.videoHeight));
  const tam = document.createElement('canvas');
  tam.width = Math.round(video.videoWidth * f);
  tam.height = Math.round(video.videoHeight * f);
  const tamCtx = tam.getContext('2d');
  const tf = K.takipUzunKenar / Math.max(tam.width, tam.height);
  const iz = document.createElement('canvas');
  iz.width = Math.round(tam.width * tf);
  iz.height = Math.round(tam.height * tf);
  const izCtx = iz.getContext('2d', { willReadFrequently: true });

  const katman = $('#katman');
  const kCtx = katman.getContext('2d');
  const secici = new KareSecici();
  let izler = {}; // ad -> {x, y, ok} (takip koordinatında)
  let bekleyen = []; // bu karede dokunulanlar
  let zorla = false;
  let secili = null; // yeniden işaretlenecek nokta adı

  // Ekran (object-fit: cover) ile takip koordinatı arasında dönüşüm
  const olcu = () => {
    const r = katman.getBoundingClientRect();
    const s = Math.max(r.width / iz.width, r.height / iz.height);
    return { r, s, ox: (r.width - iz.width * s) / 2, oy: (r.height - iz.height * s) / 2 };
  };

  const ciplerCiz = () => {
    $('#cipler').innerHTML = t.noktalar.map((n, i) => {
      const takipte = izler[n.ad]?.ok;
      return `<button class="cip nokta-cip ${secili === n.ad ? 'secili' : ''} ${takipte ? '' : 'kayip'}" data-ad="${n.ad}" style="border-color:${renk(i)}">${n.ad} ${t.gorunum[n.ad] || 0}</button>`;
    }).join('');
    $('#cipler').querySelectorAll('.nokta-cip').forEach((b) => (b.onclick = (e) => {
      e.stopPropagation();
      secili = secili === b.dataset.ad ? null : b.dataset.ad;
      $('#ipucu').textContent = secili ? `${secili} noktasının görüntüdeki yerine dokun.` : 'Ölçmek istediğin noktaya dokun. Sonra noktayı ekranda tutarak etrafında yavaşça dolaş.';
      ciplerCiz();
    }));
  };
  ciplerCiz();

  katman.addEventListener('pointerdown', async (e) => {
    if (!(await isciHazir)) return;
    const { r, s, ox, oy } = olcu();
    const x = (e.clientX - r.left - ox) / s;
    const y = (e.clientY - r.top - oy) / s;
    if (x < 0 || y < 0 || x >= iz.width || y >= iz.height) return;
    let ad = secili;
    if (!ad) {
      ad = `P${t.noktalar.length + 1}`;
      t.noktalar.push({ ad });
    }
    secili = null;
    bekleyen = bekleyen.filter((p) => p.ad !== ad).concat([{ ad, x, y }]);
    zorla = true;
    $('#ipucu').textContent = `${ad} işaretlendi. Noktayı ekranda tutarak etrafında dolaş.`;
    ciplerCiz();
  });

  const hazir = await Promise.race([izIscisi(), new Promise((r) => setTimeout(() => r(false), 40000))]);
  if (hazir) isci.postMessage({ tur: 'sifirla' }); // önceki çekimin takip durumu taşınmasın
  $('#uyari').textContent = hazir ? '' : 'Takip yüklenemedi; internet bağlantını kontrol et.';
  if (!hazir) return;

  const ciz = () => {
    const { r, s, ox, oy } = olcu();
    katman.width = r.width * devicePixelRatio;
    katman.height = r.height * devicePixelRatio;
    kCtx.setTransform(devicePixelRatio, 0, 0, devicePixelRatio, 0, 0);
    kCtx.clearRect(0, 0, r.width, r.height);
    t.noktalar.forEach((n, i) => {
      const p = izler[n.ad];
      if (!p?.ok) return;
      const X = ox + p.x * s, Y = oy + p.y * s;
      kCtx.strokeStyle = renk(i);
      kCtx.lineWidth = 2.5;
      kCtx.beginPath();
      kCtx.arc(X, Y, 14, 0, Math.PI * 2);
      kCtx.moveTo(X - 22, Y); kCtx.lineTo(X - 6, Y); kCtx.moveTo(X + 6, Y); kCtx.lineTo(X + 22, Y);
      kCtx.moveTo(X, Y - 22); kCtx.lineTo(X, Y - 6); kCtx.moveTo(X, Y + 6); kCtx.lineTo(X, Y + 22);
      kCtx.stroke();
      kCtx.fillStyle = renk(i);
      kCtx.font = '600 15px -apple-system, system-ui';
      kCtx.fillText(n.ad, X + 18, Y - 16);
    });
  };

  while (calisiyor) {
    const bas = performance.now();
    tamCtx.drawImage(video, 0, 0, tam.width, tam.height);
    izCtx.drawImage(tam, 0, 0, iz.width, iz.height);
    const gonder = bekleyen;
    bekleyen = [];
    const sonuc = await izle(izCtx.getImageData(0, 0, iz.width, iz.height), gonder);
    const yeni = {};
    for (const p of sonuc) yeni[p.ad] = p;
    for (const n of t.noktalar) if (!yeni[n.ad]) yeni[n.ad] = { ok: false };
    izler = yeni;

    const d = secici.degerlendir(tam, bas, zorla);
    if (d.uyari || !$('#uyari').textContent.startsWith('Takip yüklenemedi')) $('#uyari').textContent = d.uyari || '';
    if (d.al) {
      zorla = false;
      const noktalar = {};
      for (const [ad, p] of Object.entries(izler)) if (p.ok) noktalar[ad] = [p.x / tf, p.y / tf];
      const blob = await jpegYap(tam);
      await db.kareEkle(t.id, t.kareSayisi, blob, { genislik: tam.width, yukseklik: tam.height, zaman: Date.now(), noktalar });
      for (const ad of Object.keys(noktalar)) t.gorunum[ad] = (t.gorunum[ad] || 0) + 1;
      t.kareSayisi += 1;
      await db.taramaKaydet(t);
      $('#sayac').textContent = `${t.kareSayisi} kare`;
      flas();
    }
    ciz();
    ciplerCiz();
    const kalan = K.analizAraligiMs - (performance.now() - bas);
    if (kalan > 0) await new Promise((r) => setTimeout(r, kalan));
  }
}

function flas() {
  const v = $('.kamera');
  if (!v) return;
  v.classList.add('flas');
  setTimeout(() => v.classList.remove('flas'), 120);
}

// ---------- Dışa aktarma ----------
async function jszip() {
  if (window.JSZip) return window.JSZip;
  await new Promise((coz, red) => {
    const s = document.createElement('script');
    s.src = K.jszipAdresi;
    s.onload = coz;
    s.onerror = red;
    document.head.appendChild(s);
  });
  return window.JSZip;
}

async function zipHazirla(t) {
  const Zip = await jszip();
  const zip = new Zip();
  const kareler = (await db.kareler(t.id)).sort((a, b) => a.sira - b.sira);
  const klasor = zip.folder('kareler');
  const gozlem = Object.fromEntries(t.noktalar.map((n) => [n.ad, []]));
  for (const k of kareler) {
    const ad = `kare_${String(k.sira).padStart(5, '0')}.jpg`;
    klasor.file(ad, k.blob);
    for (const [n, [u, v]] of Object.entries(k.meta?.noktalar || {})) gozlem[n]?.push([ad, u, v]);
  }
  zip.file('olcum.json', JSON.stringify({
    noktalar: gozlem,
    mesafeler: t.mesafeler.filter((m) => m.m > 0 && m.a !== m.b).map(({ a, b, m }) => ({ a, b, m })),
    sira: t.noktalar.map((n) => n.ad),
  }, null, 2));
  zip.file('meta.json', JSON.stringify({ ad: t.ad, tarih: new Date(t.olusturma).toISOString(), kamera: t.kamera, kareSayisi: kareler.length, gorunum: t.gorunum }, null, 2));
  const blob = await zip.generateAsync({ type: 'blob', compression: 'STORE' });
  const dosyaAdi = `${t.ad.replace(/[^\p{L}\p{N} _-]/gu, '').trim().replace(/\s+/g, '_') || 'olcum'}.zip`;
  return new File([blob], dosyaAdi, { type: 'application/zip' });
}

async function paylas(dosya, baslik) {
  if (navigator.canShare && navigator.canShare({ files: [dosya] })) {
    try { await navigator.share({ files: [dosya], title: baslik }); return; } catch (e) { if (e.name === 'AbortError') return; }
  }
  const a = document.createElement('a');
  a.href = URL.createObjectURL(dosya);
  a.download = dosya.name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 10000);
}

// ---------- Başlat ----------
if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(() => {});
yonlendir();
