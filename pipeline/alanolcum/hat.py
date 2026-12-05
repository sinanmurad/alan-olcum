"""Tara → ölç → kontrol hattı. Merkezi algoritmanın uygulandığı tek yer."""

from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path

import numpy as np

from . import geometri, kareler, kurallar as K, metraj, olcek, plakalar


def _gozlemler(rec):
    """Kayıtlı her kare için (ad -> (R, t, kamera, merkez))."""
    sonuc = {}
    for img in rec.images.values():
        if not img.has_pose:
            continue
        poz = img.cam_from_world()
        sonuc[img.name] = (
            poz.rotation.matrix(),
            np.asarray(poz.translation),
            rec.cameras[img.camera_id],
            np.asarray(img.projection_center()),
        )
    return sonuc


def plakalari_ucgenle(tespitler, pozlar) -> dict[int, dict]:
    """Her plakanın 4 köşesini ayrı ayrı üçgenler; merkez ve kenar boyunu çıkarır."""
    gozlem: dict[int, list] = {}
    for ad, plakalar_ in tespitler.items():
        if ad not in pozlar:
            continue
        R, t, kam, _ = pozlar[ad]
        for pid, koseler in plakalar_.items():
            # OpenCV piksel merkezi 0'da, COLMAP'te 0.5'te: +0.5 kaydırma.
            xn = np.asarray(kam.cam_from_img(koseler + 0.5))
            gozlem.setdefault(pid, []).append((R, t, xn, float(kam.mean_focal_length())))

    sonuc = {}
    for pid, liste in sorted(gozlem.items()):
        if len(liste) < K.PLAKA_MIN_GORUNUM:
            sonuc[pid] = {"durum": "yetersiz", "gorunum": len(liste)}
            continue
        koseler3, hatalar = [], []
        for k in range(4):
            g = [geometri.Gozlem(R, t, xn[k], f) for R, t, xn, f in liste]
            X, h = geometri.ucgenle(g)
            koseler3.append(X)
            hatalar.append(h)
        koseler3 = np.array(koseler3)
        kenar = np.mean([np.linalg.norm(koseler3[i] - koseler3[(i + 1) % 4]) for i in range(4)])
        piksel = float(np.mean(hatalar))
        sonuc[pid] = {
            "durum": "tamam" if piksel <= K.UCGENLEME_MAKS_PIKSEL else "zayif",
            "gorunum": len(liste),
            "merkez": koseler3.mean(axis=0),
            "koseler": koseler3,
            "kenar_model": float(kenar),
            "piksel_hatasi": piksel,
        }
    return sonuc


def _isaretli_noktalar(noktalar: dict, pozlar) -> dict[str, np.ndarray]:
    """Kullanıcının 2–3 karede dokunduğu sınır köşelerini üçgenler (model koordinatı)."""
    sonuc = {}
    for ad, dokunuslar in noktalar.items():
        g = []
        for kare, u, v in dokunuslar:
            if kare not in pozlar:
                continue
            R, t, kam, _ = pozlar[kare]
            xn = np.asarray(kam.cam_from_img(np.array([[u + 0.5, v + 0.5]], dtype=float)))[0]
            g.append(geometri.Gozlem(R, t, xn, float(kam.mean_focal_length())))
        if len(g) < 2:
            raise ValueError(f"Sınır noktası {ad}: en az 2 kayıtlı karede işaretlenmeli.")
        sonuc[ad] = geometri.ucgenle(g)[0]
    return sonuc


def olc(girdi: Path, mesafeler_yolu: Path, cikti: Path, kalibrasyon: Path | None = None, reconstruction=None) -> dict:
    cikti.mkdir(parents=True, exist_ok=True)
    girdi_json = json.loads(Path(mesafeler_yolu).read_text())
    rapor: dict = {"tarih": datetime.now().isoformat(timespec="seconds"), "kurallar": {
        "kontrol_maks_hata_m": K.KONTROL_MAKS_HATA_M,
        "kontrol_maks_rms_m": K.KONTROL_MAKS_RMS_M,
        "kenar_maks_hata_m": K.KENAR_MAKS_HATA_M,
    }}

    kare_klasoru = cikti / "kareler"
    if reconstruction is None:
        if girdi.is_dir():
            yollar = kareler.klasorden_sec(girdi, kare_klasoru)
        else:
            yollar = kareler.videodan_sec(girdi, kare_klasoru)
    else:
        yollar = sorted(girdi.glob("*.jpg"))
        kare_klasoru = girdi
    rapor["kare_sayisi"] = len(yollar)

    tespitler = plakalar.tespit_et(yollar)
    rapor["plaka_gorunumleri"] = plakalar.gorunum_sayilari(tespitler)

    if reconstruction is None:
        from . import sfm
        reconstruction = sfm.calistir(kare_klasoru, cikti / "sfm", kalibrasyon)
    pozlar = _gozlemler(reconstruction)
    rapor["kayitli_kare"] = len(pozlar)
    rapor["sfm_piksel_hatasi"] = float(reconstruction.compute_mean_reprojection_error())

    plaka3 = plakalari_ucgenle(tespitler, pozlar)
    rapor["plakalar"] = {
        f"M{pid}": {k: (v if not isinstance(v, np.ndarray) else None) for k, v in p.items() if k not in ("merkez", "koseler")}
        for pid, p in plaka3.items()
    }
    gecerli = {pid: p for pid, p in plaka3.items() if p["durum"] == "tamam"}

    serit = [olcek.SeritMesafesi(**m) for m in girdi_json["plaka_mesafeleri"]]
    # Yalnızca kullanıcının tanımladığı plakalar kullanılır; dokudan çıkan sahte tespitler elenir.
    tanimli = {m.a for m in serit} | {m.b for m in serit} | set(girdi_json.get("sinir", {}).get("plakalar", []))
    gecerli = {pid: p for pid, p in gecerli.items() if pid in tanimli}
    rapor["plakalar"] = {ad: p for ad, p in rapor["plakalar"].items() if int(ad[1:]) in tanimli}
    rapor["plaka_gorunumleri"] = {k: v for k, v in rapor["plaka_gorunumleri"].items() if k in tanimli}
    eksik = sorted(({m.a for m in serit} | {m.b for m in serit}) - set(gecerli))
    if eksik:
        rapor["kabul"] = False
        rapor["sebepler"] = [
            f"M{pid} yeterince görülmedi ya da konumu güvenilir değil; bu plakanın etrafında daha fazla açıdan çek."
            for pid in eksik
        ]
        return _bitir(rapor, cikti)

    def model_mesafesi(a, b):
        return float(np.linalg.norm(gecerli[a]["merkez"] - gecerli[b]["merkez"]))

    kenar_model = float(np.mean([p["kenar_model"] for p in gecerli.values()]))
    o = olcek.hesapla(serit, model_mesafesi, kenar_model)
    rapor["olcek"] = {
        "olcek": o.olcek,
        "olcek_grubu": o.olcek_grubu,
        "kontroller": o.kontroller,
        "kontrol_rms_m": o.kontrol_rms,
        "plaka_serit_olcek_farki": o.plaka_serit_farki,
    }

    kimlikler = sorted(gecerli)
    merkezler = np.array([gecerli[k]["merkez"] for k in kimlikler])
    kamera_merkezleri = np.array([p[3] for p in pozlar.values()])
    saha = geometri.saha_sistemi_kur(o.olcek, merkezler[0], merkezler[1], merkezler, kamera_merkezleri)
    rapor["plaka_konumlari"] = {f"M{k}": saha.donustur(gecerli[k]["merkez"]).round(4).tolist() for k in kimlikler}

    sebepler = list(o.sebepler)
    sinir_tanimi = girdi_json.get("sinir")
    if sinir_tanimi:
        sinir: dict[str, np.ndarray] = {}
        for pid in sinir_tanimi.get("plakalar", []):
            sinir[f"M{pid}"] = saha.donustur(gecerli[pid]["merkez"])
        for ad, X in _isaretli_noktalar(sinir_tanimi.get("noktalar", {}), pozlar).items():
            sinir[ad] = saha.donustur(X)
        sira = sinir_tanimi.get("sira") or [f"M{p}" for p in sinir_tanimi.get("plakalar", [])]
        m = metraj.hesapla(sinir, sira, girdi_json.get("kenar_kontrolleri"))
        rapor["metraj"] = m
        for k in m["kenar_kontrolleri"]:
            if not k["tamam"]:
                sebepler.append(f"Kenar {k['a']}–{k['b']}: şeritten {k['hata_m']*100:+.1f} cm farklı, sınır ±{K.KENAR_MAKS_HATA_M*100:.0f} cm.")

    rapor["kabul"] = not sebepler
    rapor["sebepler"] = sebepler
    if not rapor["kabul"]:
        rapor.pop("metraj", None)  # Kural: kontrolden geçmeyen tarama metraj vermez.
    return _bitir(rapor, cikti)


def _bitir(rapor: dict, cikti: Path) -> dict:
    from . import rapor as rapor_mod

    (cikti / "rapor.json").write_text(json.dumps(rapor, ensure_ascii=False, indent=2, default=float))
    (cikti / "rapor.html").write_text(rapor_mod.html(rapor), encoding="utf-8")
    return rapor
