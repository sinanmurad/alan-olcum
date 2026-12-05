"""Metraj: sınır noktalarından alan, çevre, kenarlar.

Referans düzlem işaretlenen noktaların ortalama düzlemidir (yer çekimi değil).
Eğimli bir bahçede alan, eğimli yüzeyin alanıdır; "kot" değerleri bu düzleme
göre sapmadır, gerçek yükseklik farkı değildir. Yer çekimine göre kot için
telefonun hareket sensörü verisi gerekir (sonraki sürüm).
"""

from __future__ import annotations

import numpy as np
from shapely.geometry import Polygon

from . import kurallar as K


def hesapla(sinir: dict[str, np.ndarray], sira: list[str], kenar_kontrolleri: list[dict] | None = None) -> dict:
    """sinir: {ad: saha koordinatında 3D nokta (x, y, z metre)}; sira: poligon sırası."""
    if len(sira) < 3:
        raise ValueError("Sınır için en az 3 nokta gerekli.")
    P = np.array([sinir[a] for a in sira])
    poligon = Polygon(P[:, :2])
    if not poligon.is_valid:
        raise ValueError("Sınır noktalarının sırası kendini kesen bir şekil oluşturuyor; noktaları çevre sırasıyla ver.")

    kenarlar = []
    for i, a in enumerate(sira):
        b = sira[(i + 1) % len(sira)]
        d = sinir[b] - sinir[a]
        yatay = float(np.linalg.norm(d[:2]))
        kenarlar.append({
            "a": a,
            "b": b,
            "duzlemde_m": yatay,
            "uc_boyutlu_m": float(np.linalg.norm(d)),
            "duzlemden_sapma_farki_m": float(d[2]),
        })

    sonuc = {
        "alan_m2": float(poligon.area),
        "cevre_m": float(poligon.length),
        "kenarlar": kenarlar,
        "referans": "noktaların düzlemi",
        "noktalar": {a: {"x": float(p[0]), "y": float(p[1]), "duzlemden_sapma_m": float(p[2])} for a, p in sinir.items()},
        "duzlemden_sapma_araligi_m": float(P[:, 2].max() - P[:, 2].min()),
        "kenar_kontrolleri": [],
        "kenar_kabul": True,
    }

    for k in kenar_kontrolleri or []:
        # Şerit zemin boyunca çekildiği için eğik (3D) mesafeyle karşılaştırılır.
        olculen = float(np.linalg.norm(sinir[k["b"]] - sinir[k["a"]]))
        hata = olculen - k["m"]
        tamam = abs(hata) <= K.KENAR_MAKS_HATA_M
        sonuc["kenar_kontrolleri"].append({"a": k["a"], "b": k["b"], "serit_m": k["m"], "olculen_m": olculen, "hata_m": hata, "tamam": tamam})
        sonuc["kenar_kabul"] &= tamam
    return sonuc
