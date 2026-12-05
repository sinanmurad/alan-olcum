"""Uçtan uca sentetik test: bilinen sahada nokta işaretleme + takip simülasyonu.

Gerçek noktaların her karedeki izdüşümüne takip gürültüsü (1.5 px) ve
%10 kaymış gözlem (20 px) eklenir; hat şerit mesafesiyle ölçeklenir ve
ölçülen mesafeler gerçeğiyle karşılaştırılır.

Çalıştır: python tests/uctan_uca.py /tmp/s  (kareler yoksa üretir, ~2 dk + SfM ~5 dk)
"""

from __future__ import annotations

import json
import sys
from itertools import combinations
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parent))

import sentetik  # noqa: E402
from alanolcum.hat import olc  # noqa: E402

GERCEK = {"P1": (0.0, 0.0), "P2": (8.0, 0.0), "P3": (8.0, 6.0), "P4": (0.0, 6.0), "P5": (4.0, 3.0)}


def gozlem_uret(klasor: Path, w=1280, h=960, f=930.0, tohum=1):
    rng = np.random.default_rng(tohum)
    K = np.array([[f, 0, w / 2], [0, f, h / 2], [0, 0, 1]])
    gozlem = {ad: [] for ad in GERCEK}
    for i, (R, t) in enumerate(sentetik.kamera_yolu(96)):  # 96 + 16 ortadan geçiş = 112 kare
        ad_kare = f"kare_{i:05d}.jpg"
        for ad, (x, y) in GERCEK.items():
            Xc = R @ np.array([x, y, 0.0]) + t
            if Xc[2] <= 0.3:
                continue
            u, v, s = K @ Xc
            u, v = u / s - 0.5, v / s - 0.5  # tarayıcı/OpenCV piksel kuralı
            if not (20 < u < w - 20 and 20 < v < h - 20):
                continue
            if np.hypot(*(Xc[:2] / Xc[2])) * f > 700:
                continue
            u, v = u + rng.normal(0, 1.5), v + rng.normal(0, 1.5)
            if rng.random() < 0.10:  # takip kayması
                u, v = u + 20 * rng.choice([-1, 1]), v + 20 * rng.choice([-1, 1])
            gozlem[ad].append([ad_kare, float(u), float(v)])
    return gozlem


def main(kok: Path):
    kareler = kok / "kareler"
    if not kareler.exists():
        sentetik.uret(kareler)
    olcum = {
        "noktalar": gozlem_uret(kareler),
        "mesafeler": [{"a": "P1", "b": "P2", "m": 8.0}, {"a": "P2", "b": "P3", "m": 6.0}],
        "sira": ["P1", "P2", "P3", "P4"],
    }
    (kok / "olcum.json").write_text(json.dumps(olcum))
    r = olc(kareler, kok / "olcum.json", kok / "sonuc", kok / "kalibrasyon.json")
    print("durum", r["durum"], r.get("sebepler"))
    print({ad: (n["durum"], n.get("kullanilan"), n["gorunum"]) for ad, n in r["noktalar"].items()})
    en_buyuk = 0.0
    for m in r["mesafeler"]:
        g = float(np.hypot(*(np.subtract(GERCEK[m["a"]], GERCEK[m["b"]]))))
        en_buyuk = max(en_buyuk, abs(m["m"] - g))
        print(f"{m['a']}–{m['b']}: ölçülen {m['m']:.4f}  gerçek {g:.4f}  fark {(m['m']-g)*1000:+.1f} mm")
    if r.get("alan"):
        print("alan", round(r["alan"]["alan_m2"], 3), "(gerçek 48)")
    print(f"EN BÜYÜK HATA {en_buyuk*1000:.1f} mm")


if __name__ == "__main__":
    main(Path(sys.argv[1] if len(sys.argv) > 1 else "/tmp/s"))
