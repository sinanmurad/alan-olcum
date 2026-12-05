// Uygulama kabuğu: ekranlar, durum ve akış. Ekranlar hash ile yönlenir (#ana, #tarama/ID, #cekim/ID).
import { KURALLAR as K } from './kurallar.js';
import { db } from './db.js';
import { KareSecici, kareYakala } from './kareSecici.js';

const $ = (s, k = document) => k.querySelector(s);
const ekran = $('#ekran');
const PLAKA_SAYISI = 8;

const yeniId = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
const sayi = (v) => parseFloat(String(v).replace(',', '.'));
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

// ---------- Yönlendirme ----------
async function yonlendir() {
  durdurKamera();
  const [ad, id] = location.hash.slice(1).split('/');
  if (ad === 'tarama' && id) return taramaEkrani(id);
  if (ad === 'cekim' && id) return cekimEkrani(id);
  if (ad === 'rehber') return rehberEkrani();
  return anaEkran();
}
window.addEventListener('hashchange', yonlendir);

// ---------- Ana ekran: hologram testi ----------
async function anaEkran() {
  ekran.onchange = null;
  const arVar = document.createElement('a').relList.supports('ar');
  ekran.innerHTML = `
    <header><h1>Alan Ölçüm</h1><p class="ince">Hologram testi · gerçek ölçek</p></header>
    ${arVar ? '' : '<section class="kart"><p>Bu test iPhone Safari\'de çalışır. Bu sayfayı iPhone\'da Safari ile aç.</p></section>'}
    <section class="kart">
      <h2>1. Ölçek testi: 2 × 2 m çerçeve</h2>
      <p class="ince">Resme dokun. Kamerayı yere tut, birkaç saniye gezdir; çerçeve zemine oturur. Yanına şerit metre koy: çerçevenin kenarı tam 2 m, kırmızı çentikler 50 cm aralıklı, köşedeki direk 1 m. Şeritle aradaki farkı bana yaz.</p>
      <a rel="ar" href="ar/cetvel.usdz#allowsContentScaling=0"><img class="ar-resim" src="ar/cetvel.png" alt="2 × 2 m ölçek çerçevesi"></a>
    </section>
    <section class="kart">
      <h2>2. Örnek tasarım: 4 × 3 m bahçe</h2>
      <p class="ince">Çim, 1 m taş yol, iki ağaç, bank, bordür. Kırmızı direk başlangıç köşesi: sürükleyip gerçek bir köşeye getir, iki parmakla döndür. Büyütüp küçültme kapalı, ölçü hep 1:1.</p>
      <a rel="ar" href="ar/ornek_bahce.usdz#allowsContentScaling=0"><img class="ar-resim" src="ar/ornek_bahce.png" alt="4 × 3 m örnek bahçe"></a>
    </section>
    <section class="kart">
      <p class="ince">Sıradaki adım: plakasız ölçüm (kamerayla tara, ölçü otomatik çıksın) ve kendi tasarımını yükleme.</p>
    </section>`;
}

async function yeniTarama(tur) {
  const ad = prompt(tur === 'kalibrasyon' ? 'Kalibrasyon adı' : 'Saha adı (ör. Ahmet Bey bahçe)', tur === 'kalibrasyon' ? 'iPhone kalibrasyonu' : '');
  if (!ad) return;
  const t = { id: yeniId(), ad, tur, olusturma: Date.now(), kareSayisi: 0, mesafeler: [], sinir: '', kenarlar: [], gorunum: {} };
  await db.taramaKaydet(t);
  location.hash = `#tarama/${t.id}`;
}

// ---------- Tarama ekranı ----------
async function taramaEkrani(id) {
  const t = await db.tarama(id);
  if (!t) return (location.hash = '#ana');
  const saha = t.tur === 'saha';
  const plakaSecenek = (sec) => Array.from({ length: PLAKA_SAYISI }, (_, i) => `<option value="${i}" ${+sec === i ? 'selected' : ''}>M${i}</option>`).join('');
  const kontrol = kontrolEt(t);

  ekran.innerHTML = `
    <header><a href="#ana" class="geri">‹ Taramalar</a><h1>${esc(t.ad)}</h1>
      <p class="ince">${t.tur === 'kalibrasyon' ? 'Kalibrasyon' : 'Saha'} · ${t.kareSayisi} kare</p></header>
    ${saha ? `
    <section class="kart">
      <h2>Şerit mesafeleri (kazıktan kazığa)</h2>
      <p class="ince">En az ${K.minSeritMesafesi} mesafe. Yarısı ölçek, yarısı kontrol için kullanılır.</p>
      <div id="mesafeler">
        ${t.mesafeler.map((m, i) => `
          <div class="mesafe" data-i="${i}">
            <select class="a">${plakaSecenek(m.a)}</select><span>–</span>
            <select class="b">${plakaSecenek(m.b)}</select>
            <input class="m" inputmode="decimal" placeholder="metre" value="${Number.isFinite(m.m) ? m.m : ''}">
            <button class="sil" aria-label="Sil">×</button>
          </div>`).join('')}
      </div>
      <button class="ikincil" id="mesafeEkle">+ Mesafe ekle</button>
    </section>
    <section class="kart">
      <h2>Sınır</h2>
      <p class="ince">Sınır köşesindeki plakalar, çevre sırasıyla (ör. 0,1,2,3).</p>
      <input id="sinir" inputmode="numeric" placeholder="0,1,2,3" value="${esc(t.sinir)}">
      <h2>Kenar kontrolleri (isteğe bağlı)</h2>
      <p class="ince">Sınır kenarlarını şeritle ölç, buraya yaz. Rapordaki kenar boyuyla karşılaştırılır.</p>
      <div id="kenarlar">
        ${t.kenarlar.map((m, i) => `
          <div class="mesafe" data-i="${i}">
            <select class="a">${plakaSecenek(m.a)}</select><span>–</span>
            <select class="b">${plakaSecenek(m.b)}</select>
            <input class="m" inputmode="decimal" placeholder="metre" value="${Number.isFinite(m.m) ? m.m : ''}">
            <button class="sil" aria-label="Sil">×</button>
          </div>`).join('')}
      </div>
      <button class="ikincil" id="kenarEkle">+ Kenar ekle</button>
    </section>` : `
    <section class="kart"><p>Tahtayı düz bir yere koy. Etrafında dolaşarak farklı açılardan çek: yakından, uzaktan, eğik, köşeler dahil. 15–25 kare yeterli.</p></section>`}
    <section class="kart">
      <h2>Durum</h2>
      <ul class="durum">${kontrol.map((k) => `<li class="${k.tamam ? 'ok' : 'eksik'}">${k.tamam ? '✓' : '•'} ${esc(k.metin)}</li>`).join('')}</ul>
      <button class="ana-dugme" id="cek">${t.kareSayisi ? 'Çekime devam et' : 'Çekime başla'}</button>
      <button class="ikincil" id="aktar" ${t.kareSayisi ? '' : 'disabled'}>Dışa aktar (ZIP)</button>
      <button class="tehlike" id="sil">Taramayı sil</button>
    </section>`;

  const kaydet = async () => {
    const oku = (sel) => [...ekran.querySelectorAll(`${sel} .mesafe`)].map((r) => ({ a: +$('.a', r).value, b: +$('.b', r).value, m: sayi($('.m', r).value) }));
    if (saha) {
      t.mesafeler = oku('#mesafeler');
      t.kenarlar = oku('#kenarlar');
      t.sinir = $('#sinir').value;
    }
    await db.taramaKaydet(t);
  };
  ekran.onchange = kaydet; // tek dinleyici: ekran yeniden çizilince birikmez
  ekran.querySelectorAll('.sil').forEach((b) => (b.onclick = async () => { b.parentElement.remove(); await kaydet(); taramaEkrani(id); }));
  if (saha) {
    $('#mesafeEkle').onclick = async () => { await kaydet(); t.mesafeler.push({ a: 0, b: 1, m: '' }); await db.taramaKaydet(t); taramaEkrani(id); };
    $('#kenarEkle').onclick = async () => { await kaydet(); t.kenarlar.push({ a: 0, b: 1, m: '' }); await db.taramaKaydet(t); taramaEkrani(id); };
  }
  $('#cek').onclick = async () => { await kaydet(); location.hash = `#cekim/${id}`; };
  $('#aktar').onclick = async () => {
    await kaydet();
    const d = $('#aktar');
    d.disabled = true;
    d.textContent = 'ZIP hazırlanıyor…';
    const dosya = await zipHazirla(t);
    d.disabled = false;
    d.textContent = `Paylaş / Kaydet (${(dosya.size / 1e6).toFixed(0)} MB)`;
    // Safari paylaşımı ancak dokunuşun hemen ardından açar: ikinci dokunuş doğrudan paylaşır.
    d.onclick = () => paylas(dosya, t.ad);
  };
  $('#sil').onclick = async () => { if (confirm('Bu tarama ve tüm kareleri silinsin mi?')) { await db.taramaSil(id); location.hash = '#ana'; } };
}

function beklenenPlakalar(t) {
  const s = new Set();
  t.mesafeler.forEach((m) => { s.add(m.a); s.add(m.b); });
  sinirListesi(t).forEach((p) => s.add(p));
  return [...s].sort((a, b) => a - b);
}
const sinirListesi = (t) => String(t.sinir || '').split(/[,\s]+/).filter(Boolean).map(Number).filter((n) => Number.isInteger(n));

function kontrolEt(t) {
  if (t.tur === 'kalibrasyon') return [{ tamam: t.kareSayisi >= 15, metin: `En az 15 kare (${t.kareSayisi})` }];
  const gecerli = t.mesafeler.filter((m) => m.m > 0 && m.a !== m.b);
  const sonuc = [{ tamam: gecerli.length >= K.minSeritMesafesi, metin: `En az ${K.minSeritMesafesi} şerit mesafesi (${gecerli.length})` }];
  const sinir = sinirListesi(t);
  sonuc.push({ tamam: sinir.length >= 3, metin: 'Sınır en az 3 plaka' });
  for (const p of beklenenPlakalar(t)) {
    const n = t.gorunum?.[p] || 0;
    sonuc.push({ tamam: n >= K.plakaMinGorunum, metin: `M${p} en az ${K.plakaMinGorunum} karede görüldü (${n})` });
  }
  return sonuc;
}

// ---------- Çekim ekranı ----------
let akis = null;
let dongu = null;
function durdurKamera() {
  if (dongu) clearTimeout(dongu);
  dongu = null;
  if (akis) akis.getTracks().forEach((t) => t.stop());
  akis = null;
  document.body.classList.remove('tam');
}

let isci = null;
let isciHazir = null;
function plakaIscisi() {
  if (isci) return isciHazir;
  isci = new Worker('js/plakaIsci.js');
  isciHazir = new Promise((coz) => {
    isci.addEventListener('message', function ilk(e) {
      if (e.data.tur === 'hazir' || e.data.tur === 'hata') { isci.removeEventListener('message', ilk); coz(e.data.tur === 'hazir'); }
    });
  });
  isci.postMessage({ tur: 'hazirla', adres: K.opencvAdresi });
  return isciHazir;
}

async function cekimEkrani(id) {
  ekran.onchange = null;
  const t = await db.tarama(id);
  if (!t) return (location.hash = '#ana');
  document.body.classList.add('tam');
  const beklenen = t.tur === 'saha' ? beklenenPlakalar(t) : [];
  ekran.innerHTML = `
    <div class="kamera">
      <video id="video" playsinline muted autoplay></video>
      <div class="hud ust">
        <span id="sayac">${t.kareSayisi} kare</span>
        <span id="plakalar"></span>
      </div>
      <div class="hud orta" id="uyari"></div>
      <div class="hud alt">
        <p class="ince" id="ipucu">${t.tur === 'saha' ? 'Yürüyerek çek, yerinde dönme. Telefonu 2–3 m önündeki zemine, hafif içeri çevir.' : 'Tahtanın etrafında dolaş; farklı açılar.'}</p>
        <button class="ana-dugme" id="bitir">Bitir</button>
      </div>
    </div>`;
  $('#bitir').onclick = () => (location.hash = `#tarama/${id}`);

  try {
    akis = await navigator.mediaDevices.getUserMedia({
      audio: false,
      video: { facingMode: { ideal: 'environment' }, width: { ideal: 3840 }, height: { ideal: 2160 } },
    });
  } catch (e) {
    $('#uyari').textContent = 'Kamera açılamadı: Safari ayarlarından bu siteye kamera izni ver.';
    return;
  }
  const video = $('#video');
  video.srcObject = akis;
  await video.play();
  const ayar = akis.getVideoTracks()[0].getSettings();
  t.kamera = { genislik: ayar.width, yukseklik: ayar.height, cihaz: navigator.userAgent };

  const secici = new KareSecici();
  // Plaka sayacı arka planda yüklenir; çekim beklemeden başlar.
  let isciVar = false;
  if (t.tur === 'saha') {
    const durum = $('#uyari');
    durum.textContent = 'Plaka sayacı yükleniyor… çekim başladı.';
    Promise.race([plakaIscisi(), new Promise((r) => setTimeout(() => r(false), 30000))]).then((hazir) => {
      if (!akis) return;
      if (!hazir) { $('#ipucu').textContent += ' (Plaka sayacı yüklenemedi; kareler yine de kaydediliyor.)'; return; }
      isciVar = true;
      if (durum.textContent.startsWith('Plaka sayacı')) durum.textContent = '';
      isci.onmessage = async (e) => {
        if (e.data.tur !== 'sonuc') return;
        for (const p of e.data.plakalar) t.gorunum[p.id] = (t.gorunum[p.id] || 0) + 1;
        await db.taramaKaydet(t);
        plakaGoster();
      };
    });
  }
  const plakaGoster = () => {
    const ids = [...new Set([...beklenen, ...Object.keys(t.gorunum).map(Number)])].filter((p) => p < PLAKA_SAYISI).sort((a, b) => a - b);
    $('#plakalar').innerHTML = ids.map((p) => {
      const n = t.gorunum[p] || 0;
      return `<span class="cip ${n >= K.plakaMinGorunum ? 'ok' : ''}">M${p} ${n}</span>`;
    }).join('');
  };
  plakaGoster();

  const adim = async () => {
    if (!akis) return;
    const d = secici.degerlendir(video, performance.now());
    if (d.uyari || !$('#uyari').textContent.startsWith('Plaka sayacı')) $('#uyari').textContent = d.uyari || '';
    if (d.al) {
      const { blob, genislik, yukseklik } = await kareYakala(video);
      const sira = t.kareSayisi;
      await db.kareEkle(t.id, sira, blob, { genislik, yukseklik, zaman: Date.now() });
      t.kareSayisi += 1;
      await db.taramaKaydet(t);
      $('#sayac').textContent = `${t.kareSayisi} kare`;
      flas();
      if (isciVar) isci.postMessage({ tur: 'tespit', sira, goruntu: kucukGoruntu(video) });
    }
    dongu = setTimeout(adim, K.analizAraligiMs);
  };
  adim();
}

function kucukGoruntu(video) {
  const uzun = Math.max(video.videoWidth, video.videoHeight);
  const f = Math.min(1, K.tespitUzunKenar / uzun);
  const c = document.createElement('canvas');
  c.width = Math.round(video.videoWidth * f);
  c.height = Math.round(video.videoHeight * f);
  const ctx = c.getContext('2d');
  ctx.drawImage(video, 0, 0, c.width, c.height);
  return ctx.getImageData(0, 0, c.width, c.height);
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
  kareler.forEach((k) => klasor.file(`kare_${String(k.sira).padStart(5, '0')}.jpg`, k.blob));
  if (t.tur === 'saha') {
    const sinir = sinirListesi(t);
    zip.file('mesafeler.json', JSON.stringify({
      plaka_mesafeleri: t.mesafeler.filter((m) => m.m > 0).map(({ a, b, m }) => ({ a, b, m })),
      sinir: { plakalar: sinir },
      kenar_kontrolleri: t.kenarlar.filter((m) => m.m > 0).map(({ a, b, m }) => ({ a: `M${a}`, b: `M${b}`, m })),
    }, null, 2));
  }
  zip.file('meta.json', JSON.stringify({ ad: t.ad, tur: t.tur, tarih: new Date(t.olusturma).toISOString(), kamera: t.kamera, kareSayisi: kareler.length, plakaGorunum: t.gorunum }, null, 2));
  const blob = await zip.generateAsync({ type: 'blob', compression: 'STORE' });
  const dosyaAdi = `${t.ad.replace(/[^\p{L}\p{N} _-]/gu, '').trim().replace(/\s+/g, '_') || 'tarama'}.zip`;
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

// ---------- Rehber ----------
function rehberEkrani() {
  ekran.innerHTML = `
    <header><a href="#ana" class="geri">‹ Geri</a><h1>Sahada nasıl çekilir</h1></header>
    <section class="kart rehber">
      <ol>
        <li><b>Kazıkları çak.</b> Sınır köşelerine ve ortaya birer çivi/kazık. Üstünü boyayla işaretle; tasarımı göstermeye gelince aynı noktalar kullanılır.</li>
        <li><b>Şeritle ölç.</b> Kazıktan kazığa en az ${K.minSeritMesafesi} mesafe (ör. M0–M1, M1–M2, M2–M3, M0–M2, M1–M3). Her birini iki kez oku.</li>
        <li><b>Plakaları koy.</b> Çentikler kazığa gelecek şekilde ortala. Kağıt düz olmalı, rüzgârda kalkmamalı.</li>
        <li><b>Yürüyerek çek.</b> Alanın 2–3 m dışından yavaşça bir tur at; telefon önündeki zemine, hafif içeri dönük. Sonra ikinci turda sahanın ortasına bakarak dolaş. Son olarak ortadaki plakanın 1–2 m yanından geçerek sahayı bir kez boydan boya yürü.</li>
        <li><b>Yerinde dönme.</b> Fotogrametri derinliği farklı noktalardan bakarak hesaplar.</li>
        <li><b>Plaka sayacı yeşil olana kadar</b> eksik plakaların yanından geç.</li>
        <li><b>Sınır kenarlarını da ölç</b> (isteğe bağlı ama önerilir): rapordaki kenar boyları bunlarla kontrol edilir.</li>
      </ol>
    </section>`;
}

// ---------- Başlat ----------
if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(() => {});
yonlendir();
