"""Saf geometri: üçgenleme, düzlem oturtma, saha koordinat sistemi.

Bu modül pycolmap'e bağlı değildir; testlerde bilinen pozlarla sınanır.
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np


@dataclass
class Gozlem:
    R: np.ndarray  # 3x3, dünya -> kamera
    t: np.ndarray  # 3, dünya -> kamera
    xn: np.ndarray  # 2, bozulması giderilmiş normalize görüntü koordinatı
    odak: float  # piksel cinsinden odak (hata raporu için)


def _izdusum(g: Gozlem, X: np.ndarray) -> np.ndarray:
    Xc = g.R @ X + g.t
    return Xc[:2] / Xc[2]


def ucgenle(gozlemler: list[Gozlem]) -> tuple[np.ndarray, float]:
    """DLT + Gauss-Newton ile 3D nokta. (nokta, ortalama piksel hatası) döndürür."""
    if len(gozlemler) < 2:
        raise ValueError("Üçgenleme için en az 2 görünüm gerekir.")
    A = []
    for g in gozlemler:
        P = np.hstack([g.R, g.t.reshape(3, 1)])
        x, y = g.xn
        A.append(x * P[2] - P[0])
        A.append(y * P[2] - P[1])
    _, _, Vt = np.linalg.svd(np.asarray(A))
    X = Vt[-1]
    X = X[:3] / X[3]

    for _ in range(10):
        J, r = [], []
        for g in gozlemler:
            Xc = g.R @ X + g.t
            z = Xc[2]
            r.extend((Xc[:2] / z - g.xn) * g.odak)
            dx = np.array([[1 / z, 0, -Xc[0] / z**2], [0, 1 / z, -Xc[1] / z**2]]) @ g.R
            J.extend(dx * g.odak)
        J, r = np.asarray(J), np.asarray(r)
        try:
            adim = np.linalg.lstsq(J, -r, rcond=None)[0]
        except np.linalg.LinAlgError:
            break
        X = X + adim
        if np.linalg.norm(adim) < 1e-10:
            break
    hatalar = [np.linalg.norm((_izdusum(g, X) - g.xn) * g.odak) for g in gozlemler]
    return X, float(np.mean(hatalar))


def ucgenle_saglam(gozlemler: list[Gozlem], esik_piksel: float) -> tuple[np.ndarray, float, list[int]]:
    """Takip kaymasına dayanıklı üçgenleme: gözlem çiftlerinden aday üretir,
    en çok gözlemle uyuşanı seçer, yalnızca uyuşanlarla yeniden çözer.
    (nokta, ortalama piksel hatası, kullanılan gözlem indeksleri) döndürür."""
    n = len(gozlemler)
    if n < 2:
        raise ValueError("Üçgenleme için en az 2 görünüm gerekir.")
    if n == 2:
        X, h = ucgenle(gozlemler)
        return X, h, [0, 1]

    def hatalar(X):
        return np.array([np.linalg.norm((_izdusum(g, X) - g.xn) * g.odak) if (g.R @ X + g.t)[2] > 0 else np.inf for g in gozlemler])

    en_iyi = None
    ciftler = [(i, j) for i in range(n) for j in range(i + 1, n)]
    if len(ciftler) > 200:
        rng = np.random.default_rng(0)
        ciftler = [ciftler[k] for k in rng.choice(len(ciftler), 200, replace=False)]
    for i, j in ciftler:
        try:
            X, _ = ucgenle([gozlemler[i], gozlemler[j]])
        except Exception:
            continue
        uyan = np.flatnonzero(hatalar(X) < esik_piksel)
        if en_iyi is None or len(uyan) > len(en_iyi):
            en_iyi = uyan
    if en_iyi is None or len(en_iyi) < 2:
        X, h = ucgenle(gozlemler)
        return X, h, list(range(n))
    X, _ = ucgenle([gozlemler[k] for k in en_iyi])
    son = np.flatnonzero(hatalar(X) < esik_piksel)
    if len(son) >= 2:
        X, _ = ucgenle([gozlemler[k] for k in son])
        en_iyi = son
    return X, float(np.mean(hatalar(X)[en_iyi])), [int(k) for k in en_iyi]


def duzlem_oturt(noktalar: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """En küçük kareler düzlemi: (merkez, birim normal)."""
    merkez = noktalar.mean(axis=0)
    _, _, Vt = np.linalg.svd(noktalar - merkez)
    return merkez, Vt[-1]


@dataclass
class SahaSistemi:
    """Model koordinatından saha koordinatına benzerlik dönüşümü: x_saha = s * R (x - o)."""

    olcek: float
    R: np.ndarray
    orijin: np.ndarray

    def donustur(self, X: np.ndarray) -> np.ndarray:
        return self.olcek * (np.asarray(X) - self.orijin) @ self.R.T


def saha_sistemi_kur(
    olcek: float,
    orijin_nokta: np.ndarray,
    x_yonu_nokta: np.ndarray,
    zemin_noktalari: np.ndarray,
    kamera_merkezleri: np.ndarray,
) -> SahaSistemi:
    """Orijin = ilk nokta, z = noktaların düzleminin normali (kameralara doğru), x = ikinci noktaya."""
    _, n = duzlem_oturt(zemin_noktalari)
    if np.mean((kamera_merkezleri - orijin_nokta) @ n) < 0:
        n = -n
    x = x_yonu_nokta - orijin_nokta
    x = x - (x @ n) * n
    x /= np.linalg.norm(x)
    y = np.cross(n, x)
    R = np.vstack([x, y, n])
    return SahaSistemi(olcek, R, orijin_nokta)
