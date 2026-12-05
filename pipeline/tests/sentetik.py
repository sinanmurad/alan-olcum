"""Bilinen ölçülü sentetik saha üretir: dokulu zemin, iki duvar, zeminde görünür işaretler.

Işın izleme ile bir yürüyüş turu boyunca kareler çizilir. Gerçek ölçüler
bilindiği için hattın uçtan uca doğruluğu sınanabilir.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import cv2
import numpy as np


PIKSEL_M = 0.005  # doku çözünürlüğü: 1 piksel = 5 mm


def _doku(gen: np.random.Generator, h: int, w: int, renk) -> np.ndarray:
    t = np.zeros((h, w), np.float32)
    for olcek, agirlik in [(128, 0.4), (32, 0.3), (8, 0.2), (2, 0.1)]:
        kucuk = gen.random((max(2, h // olcek), max(2, w // olcek))).astype(np.float32)
        t += agirlik * cv2.resize(kucuk, (w, h), interpolation=cv2.INTER_CUBIC)
    t = (t - t.min()) / (t.max() - t.min())
    img = np.stack([t * renk[0], t * renk[1], t * renk[2]], -1) + 40
    # Rastgele lekeler: SIFT için köşe benzeri ayırt edici noktalar.
    for _ in range(h * w // 3600):
        cv2.circle(img, (int(gen.integers(w)), int(gen.integers(h))), int(gen.integers(4, 14)),
                   [float(c) for c in gen.integers(0, 255, 3)], -1)
    return np.clip(img, 0, 255).astype(np.uint8)


def _plaka_ciz(doku: np.ndarray, sozluk, pid: int, merkez_px, kenar_px: int) -> None:
    beyaz = int(kenar_px * 1.4)
    isaret = cv2.aruco.generateImageMarker(sozluk, pid, kenar_px)
    blok = np.full((beyaz, beyaz), 255, np.uint8)
    o = (beyaz - kenar_px) // 2
    blok[o:o + kenar_px, o:o + kenar_px] = isaret
    # Doku satırları +y yönünde artar; yukarıdan bakınca ayna olmaması için dikey çevir.
    blok = np.flipud(blok)
    cx, cy = merkez_px
    y0, x0 = cy - beyaz // 2, cx - beyaz // 2
    doku[y0:y0 + beyaz, x0:x0 + beyaz] = blok[..., None]


class Duzlem:
    """Dokulu dikdörtgen düzlem: köşe P0, kenar vektörleri U ve V (metre)."""

    def __init__(self, P0, U, V, doku):
        self.P0, self.U, self.V, self.doku = map(np.asarray, (P0, U, V, doku))
        self.n = np.cross(self.U, self.V)
        self.n /= np.linalg.norm(self.n)

    def kes(self, C, D):
        payda = D @ self.n
        with np.errstate(divide="ignore", invalid="ignore"):
            t = ((self.P0 - C) @ self.n) / payda
        X = C + D * t[..., None]
        rel = X - self.P0
        u = rel @ self.U / (self.U @ self.U)
        v = rel @ self.V / (self.V @ self.V)
        gecerli = (t > 0.05) & (u >= 0) & (u <= 1) & (v >= 0) & (v <= 1)
        h, w = self.doku.shape[:2]
        return np.where(gecerli, t, np.inf), (u * (w - 1)).astype(np.float32), (v * (h - 1)).astype(np.float32)


def sahne_kur(tohum: int = 7):
    gen = np.random.default_rng(tohum)
    sozluk = cv2.aruco.getPredefinedDictionary(cv2.aruco.DICT_4X4_50)
    x0, y0, x1, y1 = -6.0, -6.0, 14.0, 12.0
    zemin = _doku(gen, int((y1 - y0) / PIKSEL_M), int((x1 - x0) / PIKSEL_M), (70, 150, 60))
    plakalar = {0: (0.0, 0.0), 1: (8.0, 0.0), 2: (8.0, 6.0), 3: (0.0, 6.0), 4: (4.0, 3.0)}
    for pid, (x, y) in plakalar.items():
        _plaka_ciz(zemin, sozluk, pid, (int((x - x0) / PIKSEL_M), int((y - y0) / PIKSEL_M)), int(0.16 / PIKSEL_M))  # zeminde görünür işaretler (kullanıcının dokunacağı yerler)
    duzlemler = [
        Duzlem([x0, y0, 0], [x1 - x0, 0, 0], [0, y1 - y0, 0], zemin),
        Duzlem([x0, y1, 3.0], [x1 - x0, 0, 0], [0, 0, -3.0], _doku(gen, 300, 2000, (160, 120, 90))),
        Duzlem([x0, y0, 3.0], [0, y1 - y0, 0], [0, 0, -3.0], _doku(gen, 300, 1800, (120, 120, 150))),
    ]
    return duzlemler, plakalar


def kamera_yolu(n: int = 96):
    """Sahanın ~2.5 m dışından iki tur (önce yere eğik, sonra ortaya bakarak) ve ortadan bir geçiş."""
    merkez = np.array([4.0, 3.0, 0.0])
    pozlar = []
    yarim = n // 2
    for i in range(n):
        tur = i // yarim
        a = 2 * np.pi * (i % yarim) / yarim + tur * 0.07
        C = np.array([4.0 + 6.5 * np.cos(a), 3.0 + 5.5 * np.sin(a), 1.5 + 0.1 * np.sin(5 * a)])
        ic = merkez - C
        ic[2] = 0
        ic /= np.linalg.norm(ic)
        if tur == 0:
            # Yürüme yönüne ve hafif içeri bakarak, 3 m önündeki zemine.
            yon = np.array([-6.5 * np.sin(a), 5.5 * np.cos(a), 0])
            yon /= np.linalg.norm(yon)
            bakis = yon + 0.7 * ic
            hedef = np.array([C[0], C[1], 0]) + 3.0 * bakis / np.linalg.norm(bakis)
        else:
            hedef = np.array([C[0], C[1], 0]) + ic * 6.0
        z = hedef - C
        z /= np.linalg.norm(z)
        x = np.cross(z, [0, 0, 1.0])
        x /= np.linalg.norm(x)
        y = np.cross(z, x)
        R = np.vstack([x, y, z])  # dünya -> kamera (OpenCV: x sağ, y aşağı, z ileri)
        pozlar.append((R, -R @ C))
    # Üçüncü geçiş: ortadaki plakanın yanından, sahanın içinden yürüyüş.
    for i in range(16):
        C = np.array([-0.5 + 9.0 * i / 15, 1.8, 1.5])
        hedef = np.array([C[0] + 2.0, 3.0, 0.0])
        z = hedef - C
        z /= np.linalg.norm(z)
        x = np.cross(z, [0, 0, 1.0])
        x /= np.linalg.norm(x)
        y = np.cross(z, x)
        R = np.vstack([x, y, z])
        pozlar.append((R, -R @ C))
    return pozlar


def ciz(duzlemler, R, t, K, w, h, ss: int = 2, tohum: int = 0) -> np.ndarray:
    W, H = w * ss, h * ss
    u, v = np.meshgrid(np.arange(W) + 0.5, np.arange(H) + 0.5)
    Ks = K.copy()
    Ks[:2] *= ss
    dirs_c = np.stack([(u - Ks[0, 2]) / Ks[0, 0], (v - Ks[1, 2]) / Ks[1, 1], np.ones_like(u)], -1)
    D = dirs_c @ R  # kamera -> dünya yönü (R^T d)
    C = -R.T @ t
    en_yakin = np.full((H, W), np.inf)
    goruntu = np.full((H, W, 3), 200, np.uint8)
    for d in duzlemler:
        tt, mu, mv = d.kes(C, D)
        ornek = cv2.remap(d.doku, mu, mv, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
        yakin = tt < en_yakin
        goruntu[yakin] = ornek[yakin]
        en_yakin = np.minimum(en_yakin, tt)
    goruntu = cv2.resize(goruntu, (w, h), interpolation=cv2.INTER_AREA)
    gurultu = np.random.default_rng(tohum).normal(0, 2.0, goruntu.shape)
    return np.clip(goruntu + gurultu, 0, 255).astype(np.uint8)


def uret(klasor: Path, n: int = 96, w: int = 1280, h: int = 960, f: float = 930.0) -> dict:
    klasor.mkdir(parents=True, exist_ok=True)
    duzlemler, plakalar = sahne_kur()
    K = np.array([[f, 0, w / 2], [0, f, h / 2], [0, 0, 1]])
    for i, (R, t) in enumerate(kamera_yolu(n)):
        cv2.imwrite(str(klasor / f"kare_{i:05d}.jpg"), ciz(duzlemler, R, t, K, w, h, tohum=i), [cv2.IMWRITE_JPEG_QUALITY, 92])

    def d(a, b):
        return float(np.hypot(plakalar[a][0] - plakalar[b][0], plakalar[a][1] - plakalar[b][1]))

    mesafeler = {
        "plaka_mesafeleri": [
            {"a": 0, "b": 1, "m": d(0, 1)},
            {"a": 1, "b": 2, "m": d(1, 2)},
            {"a": 2, "b": 3, "m": d(2, 3)},
            {"a": 0, "b": 2, "m": d(0, 2)},
            {"a": 3, "b": 0, "m": d(3, 0)},
            {"a": 1, "b": 4, "m": d(1, 4)},
        ],
        "sinir": {"plakalar": [0, 1, 2, 3]},
        "kenar_kontrolleri": [{"a": "M0", "b": "M1", "m": 8.0}, {"a": "M1", "b": "M2", "m": 6.0}, {"a": "M2", "b": "M3", "m": 8.0}],
    }
    (klasor.parent / "mesafeler.json").write_text(json.dumps(mesafeler, indent=2))
    kal = {"genislik": w, "yukseklik": h, "rms_piksel": 0.0, "kare_sayisi": 0, "opencv_params": [f, f, w / 2, h / 2, 0, 0, 0, 0]}
    (klasor.parent / "kalibrasyon.json").write_text(json.dumps(kal))
    return {"alan_m2": 48.0, "cevre_m": 28.0}


if __name__ == "__main__":
    import sys

    print(uret(Path(sys.argv[1] if len(sys.argv) > 1 else "/tmp/sentetik/kareler")))
