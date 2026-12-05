"""Yüksek objeler kütüphanesi (sistem tarifi, Saha 2 / 10): ağaç, çalı, pergola, mobilya, aydınlatma.

Not: gerçekçi (fotogrametrik, CC0) modeller gercekci.py ile Poly Haven'dan gelir; burada yalnız
onların karşılığı olmayan türler kalır (zeytin, palmiye, mazı, çalı, lavanta, pergola, şezlong, bolar).

Her model: birim metre, Y yukarı, tabanı orijinde (zemine oturur), gerçek boyunda.
Uygulama modeli kullanıcının verdiği boya göre ölçekler. Bu ilk set şematik ama ölçek ve oranları gerçek;
ileride aynı dosya adlarıyla gerçekçi (fotogrametri / CC0) modeller konunca kod değişmeden yerine geçer.

Kullanım: python -m alanolcum.kutuphane ../ios/AlanOlcum/Kaynaklar/Kutuphane
"""

from __future__ import annotations

import math
import random
import sys
import tempfile
from pathlib import Path

from .hologram import Sahne

GOVDE = (0.36, 0.25, 0.16)
YAPRAK = (0.22, 0.42, 0.18)
ZEYTIN = (0.45, 0.52, 0.36)
KOYU = (0.10, 0.28, 0.14)
AHSAP = (0.55, 0.38, 0.22)
METAL = (0.18, 0.18, 0.2)


def _elips(s: Sahne, cx, cy, cz, r, oran_y, m):
    g = s.kure(cx, cy, cz, r, m, n=14, m=9)
    pts = g.GetPointsAttr().Get()
    g.GetPointsAttr().Set([(p[0], cy + (p[1] - cy) * oran_y, p[2]) for p in pts])


def _tac(s: Sahne, merkez_y, yaricap, renk_ad, renk, adet, tohum):
    r = random.Random(tohum)
    m = s.malzeme(renk_ad, renk)
    for _ in range(adet):
        a = r.uniform(0, 2 * math.pi)
        d = r.uniform(0, yaricap * 0.55)
        _elips(s, d * math.cos(a), merkez_y + r.uniform(-0.25, 0.25) * yaricap, d * math.sin(a),
               yaricap * r.uniform(0.45, 0.65), r.uniform(0.75, 0.95), m)


def zeytin(s):
    s.silindir(0, 0, 0, 1.3, 0.12, s.malzeme("govde", GOVDE))
    _tac(s, 2.0, 1.4, "zeytin", ZEYTIN, 9, 1)


def yaprakli_agac(s):
    s.silindir(0, 0, 0, 1.9, 0.15, s.malzeme("govde", GOVDE))
    _tac(s, 3.1, 1.6, "yaprak", YAPRAK, 11, 2)


def palmiye(s):
    s.silindir(0, 0, 0, 4.2, 0.17, s.malzeme("govde", (0.48, 0.38, 0.26)))
    m = s.malzeme("yaprak", (0.25, 0.48, 0.2))
    for k in range(10):
        a = 2 * math.pi * k / 10
        for j in range(6):  # sarkan yaprak: uca doğru alçalan kutu dizisi
            d0, d1 = j * 0.3, (j + 1) * 0.3
            y = 4.25 - 0.04 * j * j
            w = 0.16 * (1 - j / 7)
            cx, cz = math.cos(a) * (d0 + d1) / 2, math.sin(a) * (d0 + d1) / 2
            s.kutu(cx - 0.15, y - 0.02, cz - w, cx + 0.15, y + 0.02, cz + w, m)


def mazi(s):
    s.silindir(0, 0, 0, 0.3, 0.06, s.malzeme("govde", GOVDE))
    _elips(s, 0, 1.4, 0, 0.5, 2.3, s.malzeme("koyu", KOYU))


def cali(s):
    _tac(s, 0.4, 0.55, "yaprak", YAPRAK, 6, 3)


def lavanta(s):
    yesil = s.malzeme("lavanta_yaprak", (0.45, 0.55, 0.45))
    mor = s.malzeme("lavanta_cicek", (0.52, 0.42, 0.75))
    _elips(s, 0, 0.18, 0, 0.35, 0.55, yesil)
    r = random.Random(4)
    for _ in range(18):
        a, d = r.uniform(0, 2 * math.pi), r.uniform(0, 0.3)
        _elips(s, d * math.cos(a), 0.4 + r.uniform(0, 0.08), d * math.sin(a), 0.05, 2.0, mor)


def pergola(s):
    m = s.malzeme("ahsap", AHSAP)
    g, d, h = 3.0, 3.0, 2.5
    for x in (-g / 2, g / 2 - 0.12):
        for z in (-d / 2, d / 2 - 0.12):
            s.kutu(x, 0, z, x + 0.12, h, z + 0.12, m)
    for z in (-d / 2, d / 2 - 0.12):
        s.kutu(-g / 2 - 0.2, h, z, g / 2 + 0.2, h + 0.18, z + 0.12, m)
    k = 0
    while -d / 2 - 0.2 + k * 0.35 < d / 2 + 0.2:
        z = -d / 2 - 0.2 + k * 0.35
        s.kutu(-g / 2 - 0.3, h + 0.18, z, g / 2 + 0.3, h + 0.3, z + 0.06, m)
        k += 1


def sezlong(s):
    m = s.malzeme("ahsap", AHSAP)
    minder = s.malzeme("minder", (0.92, 0.9, 0.85))
    s.kutu(-0.33, 0.0, -0.95, 0.33, 0.3, 0.95, m)
    s.kutu(-0.31, 0.3, -0.25, 0.31, 0.36, 0.93, minder)
    # yükseltilmiş sırt: eğik yerine basamaklı
    for j in range(5):
        s.kutu(-0.31, 0.3 + j * 0.1, -0.93 + j * 0.08, 0.31, 0.38 + j * 0.1, -0.25 + j * 0.0, minder)


def bank(s):
    m = s.malzeme("ahsap", AHSAP)
    ayak = s.malzeme("metal", METAL)
    for x in (-0.75, 0.7):
        s.kutu(x, 0, -0.22, x + 0.05, 0.43, 0.22, ayak)
    s.kutu(-0.8, 0.43, -0.22, 0.8, 0.48, 0.22, m)
    s.kutu(-0.8, 0.48, 0.17, 0.8, 0.85, 0.22, m)


def aydinlatma_direk(s):
    m = s.malzeme("metal", METAL)
    s.silindir(0, 0, 0, 3.0, 0.05, m)
    s.kutu(-0.15, 3.0, -0.15, 0.15, 3.3, 0.15, s.malzeme("lamba", (0.95, 0.92, 0.75)))


def aydinlatma_bolar(s):
    s.silindir(0, 0, 0, 0.7, 0.08, s.malzeme("metal", METAL))
    s.silindir(0, 0, 0.7, 0.8, 0.085, s.malzeme("lamba", (0.95, 0.92, 0.75)))


def saksi(s):
    s.silindir(0, 0, 0, 0.5, 0.3, s.malzeme("saksi", (0.62, 0.38, 0.28)))
    _tac(s, 0.85, 0.45, "yaprak", YAPRAK, 5, 5)


def _torna(s: Sahne, profil, malzeme, n=40):
    """Profil (yarıçap, y) çizgisini Y ekseni etrafında döndürür (çanak, kase)."""
    p = [(r * math.cos(2 * math.pi * k / n), y, r * math.sin(2 * math.pi * k / n)) for r, y in profil for k in range(n)]
    f = []
    for i in range(len(profil) - 1):
        f += [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for k in range(n)]
    return s._mesh(p, f, malzeme)


def cesme(s):
    """Taş çanaklı çeşme (iki kademe). Su yüzeyi ayrı parça: uygulama akan suyu ve dokunmayı buna göre kurar."""
    tas = s.malzeme("tas", (0.30, 0.30, 0.31), puruz=0.9)
    su = s.malzeme("su", (0.35, 0.55, 0.65), puruz=0.05, opaklik=0.75)
    # alt çanak: dış yüz, ağız, iç yüz
    _torna(s, [(0.18, 0.0), (0.30, 0.12), (0.52, 0.28), (0.62, 0.50), (0.64, 0.55), (0.58, 0.55), (0.50, 0.36), (0.25, 0.25), (0.0, 0.24)], tas)
    s.silindir(0, 0, 0.44, 0.45, 0.585, su)            # alt su yüzeyi (y ≈ 0.45)
    s.silindir(0, 0, 0.24, 0.80, 0.09, tas)            # orta ayak
    _torna(s, [(0.06, 0.78), (0.20, 0.84), (0.28, 0.95), (0.29, 0.98), (0.25, 0.98), (0.18, 0.90), (0.0, 0.88)], tas)
    s.silindir(0, 0, 0.94, 0.95, 0.245, su)            # üst su yüzeyi
    s.silindir(0, 0, 0.88, 1.05, 0.025, tas)           # fıskiye borusu


MODELLER = {
    "zeytin": zeytin,
    "palmiye": palmiye,
    "mazi": mazi,
    "cali": cali,
    "lavanta": lavanta,
    "pergola": pergola,
    "sezlong": sezlong,
    "aydinlatma_bolar": aydinlatma_bolar,
    "cesme": cesme,
}


def uret(cikti: Path) -> list[Path]:
    cikti.mkdir(parents=True, exist_ok=True)
    sonuc = []
    with tempfile.TemporaryDirectory() as g:
        for ad, f in MODELLER.items():
            s = Sahne(Path(g) / f"{ad}.usdc", ad)
            f(s)
            hedef = cikti / f"{ad}.usdz"
            s.paketle(hedef)
            sonuc.append(hedef)
    return sonuc


if __name__ == "__main__":
    for p in uret(Path(sys.argv[1] if len(sys.argv) > 1 else "kutuphane")):
        print(p, p.stat().st_size // 1024, "KB")
