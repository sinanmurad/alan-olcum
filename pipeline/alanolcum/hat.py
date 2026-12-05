"""Ölçüm hattı: kareler + işaretlenen noktalar + şerit → noktalar arası ölçüler.

Merkezi algoritma:
1. Kareler SfM'e (COLMAP) girer; her karenin kamera pozu bulunur.
2. Kullanıcının dokunup sistemin takip ettiği her nokta, gözlendiği
   karelerden sağlam (takip kaymasına dayanıklı) üçgenlemeyle 3D'ye taşınır.
3. Şerit mesafesi ölçeği metreye çevirir; fazla şerit mesafeleri kontroldür.
4. Noktalar arası tüm mesafeler, işaret sırasıyla çevre ve alan raporlanır.
"""

from __future__ import annotations

import json
from datetime import datetime
from itertools import combinations
from pathlib import Path

import numpy as np

from . import geometri, kareler, kurallar as K, metraj, olcek


def _pozlar(rec):
    sonuc = {}
    for img in rec.images.values():
        if not img.has_pose:
            continue
        poz = img.cam_from_world()
        sonuc[img.name] = (poz.rotation.matrix(), np.asarray(poz.translation), rec.cameras[img.camera_id])
    return sonuc


def noktalari_ucgenle(gozlemler: dict[str, list], pozlar) -> dict[str, dict]:
    """gozlemler: {ad: [[kare_adi, u, v], ...]} (OpenCV piksel koordinatı)."""
    sonuc = {}
    for ad, liste in gozlemler.items():
        g = []
        for kare, u, v in liste:
            if kare not in pozlar:
                continue
            R, t, kam = pozlar[kare]
            # OpenCV/tarayıcı piksel merkezi 0'da, COLMAP'te 0.5'te.
            xn = np.asarray(kam.cam_from_img(np.array([[u + 0.5, v + 0.5]], dtype=float)))[0]
            g.append(geometri.Gozlem(R, t, xn, float(kam.mean_focal_length())))
        if len(g) < 2:
            sonuc[ad] = {"durum": "yetersiz", "gorunum": len(g)}
            continue
        X, hata, kullanilan = geometri.ucgenle_saglam(g, K.GOZLEM_MAKS_PIKSEL)
        if len(kullanilan) < min(K.NOKTA_MIN_GORUNUM, len(g)) or len(kullanilan) < 2:
            durum = "yetersiz"
        elif hata > K.NOKTA_MAKS_ORT_PIKSEL or len(kullanilan) < K.NOKTA_MIN_GORUNUM or len(kullanilan) < K.NOKTA_MIN_TUTARLI_ORAN * len(g):
            durum = "zayif"
        else:
            durum = "tamam"
        sonuc[ad] = {"durum": durum, "gorunum": len(g), "kullanilan": len(kullanilan), "piksel_hatasi": hata, "X": X}
    return sonuc


def olc(kare_klasoru: Path, olcum_yolu: Path, cikti: Path, kalibrasyon: Path | None = None, reconstruction=None) -> dict:
    cikti.mkdir(parents=True, exist_ok=True)
    girdi = json.loads(Path(olcum_yolu).read_text())
    rapor: dict = {"tarih": datetime.now().isoformat(timespec="seconds")}

    if reconstruction is None:
        kare_klasoru = kareler.oldugu_gibi_hazirla(kare_klasoru, cikti / "kareler")
        from . import sfm

        reconstruction = sfm.calistir(kare_klasoru, cikti / "sfm", kalibrasyon)
    pozlar = _pozlar(reconstruction)
    rapor["kare_sayisi"] = len(list(Path(kare_klasoru).glob("*.jpg")))
    rapor["kayitli_kare"] = len(pozlar)

    noktalar = noktalari_ucgenle(girdi["noktalar"], pozlar)
    rapor["noktalar"] = {ad: {k: v for k, v in n.items() if k != "X"} for ad, n in noktalar.items()}
    gecerli = {ad: n["X"] for ad, n in noktalar.items() if n["durum"] in ("tamam", "zayif")}

    serit = [olcek.SeritMesafesi(m["a"], m["b"], float(m["m"])) for m in girdi.get("mesafeler", []) if m.get("m")]
    eksik = sorted({x for m in serit for x in (m.a, m.b)} - set(gecerli))
    if eksik:
        rapor["durum"] = "eksik"
        rapor["sebepler"] = [f"{ad} yeterince takip edilemedi; bu noktanın etrafında yavaşça dolaşarak tekrar işaretle." for ad in eksik]
        return _bitir(rapor, cikti)

    def model_mesafesi(a, b):
        return float(np.linalg.norm(gecerli[a] - gecerli[b]))

    o = olcek.hesapla(serit, model_mesafesi)
    rapor["olcek"] = {"olcek_grubu": o.olcek_grubu, "kontroller": o.kontroller, "kontrol_rms_m": o.kontrol_rms}
    rapor["durum"] = o.durum
    rapor["sebepler"] = o.sebepler

    adlar = [a for a in girdi.get("sira") or list(girdi["noktalar"]) if a in gecerli]
    rapor["mesafeler"] = [
        {"a": a, "b": b, "m": o.olcek * model_mesafesi(a, b)} for a, b in combinations(adlar, 2)
    ]
    if len(adlar) >= 3:
        P = np.array([gecerli[a] for a in adlar]) * o.olcek
        merkez, n = geometri.duzlem_oturt(P)
        x = P[1] - P[0]
        x -= (x @ n) * n
        x /= np.linalg.norm(x)
        R = np.vstack([x, np.cross(n, x), n])
        yerel = {a: R @ (p - P[0]) for a, p in zip(adlar, P)}
        try:
            rapor["alan"] = metraj.hesapla(yerel, adlar)
        except ValueError as e:
            rapor["alan_uyari"] = str(e)
    return _bitir(rapor, cikti)


def _bitir(rapor: dict, cikti: Path) -> dict:
    from . import rapor as rapor_mod

    (cikti / "rapor.json").write_text(json.dumps(rapor, ensure_ascii=False, indent=2, default=float))
    (cikti / "rapor.html").write_text(rapor_mod.html(rapor), encoding="utf-8")
    return rapor
