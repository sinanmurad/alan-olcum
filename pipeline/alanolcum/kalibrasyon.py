"""ChArUco tahtasıyla kamera kalibrasyonu.

Odak ve bozulma parametreleri tahtanın basılma ölçeğinden bağımsızdır;
bu yüzden tahtanın tam %100 basılması gerekmez. Ama kalibrasyon kareleri,
sahada kullanılacak çekim yoluyla (aynı site / aynı kamera, aynı lens)
çekilmelidir.
"""

from __future__ import annotations

from pathlib import Path

import cv2
import numpy as np

from .kareler import GORSEL_UZANTILARI, _olcekle

TAHTA_SOZLUGU = "DICT_5X5_100"  # plakalarla karışmasın diye farklı sözlük
TAHTA_KARE = (7, 5)
KARE_M = 0.035
ISARET_M = 0.026


def tahta() -> cv2.aruco.CharucoBoard:
    sozluk = cv2.aruco.getPredefinedDictionary(getattr(cv2.aruco, TAHTA_SOZLUGU))
    return cv2.aruco.CharucoBoard(TAHTA_KARE, KARE_M, ISARET_M, sozluk)


def kalibre(klasor: Path) -> dict:
    b = tahta()
    d = cv2.aruco.CharucoDetector(b)
    nesne, goruntu, boyut = [], [], None
    for p in sorted(klasor.iterdir()):
        if p.suffix not in GORSEL_UZANTILARI:
            continue
        g = cv2.imread(str(p))
        if g is None:
            continue
        g = _olcekle(g)  # sahadaki karelerle aynı çözünürlük
        gri = cv2.cvtColor(g, cv2.COLOR_BGR2GRAY)
        boyut = gri.shape[::-1]
        kose, kimlik, _, _ = d.detectBoard(gri)
        if kimlik is None or len(kimlik) < 8:
            continue
        o, i = b.matchImagePoints(kose, kimlik)
        nesne.append(o)
        goruntu.append(i)
    if len(nesne) < 10:
        raise RuntimeError(f"Yeterli kalibrasyon karesi yok ({len(nesne)}); tahtayı farklı açılardan en az 15 kez çek.")
    rms, Km, dist, _, _ = cv2.calibrateCamera(nesne, goruntu, boyut, None, None, flags=cv2.CALIB_FIX_K3)
    dist = dist.ravel()
    return {
        "genislik": boyut[0],
        "yukseklik": boyut[1],
        "rms_piksel": float(rms),
        "kare_sayisi": len(nesne),
        # COLMAP piksel merkezini 0.5 kabul eder; OpenCV 0 kabul eder.
        "opencv_params": [float(Km[0, 0]), float(Km[1, 1]), float(Km[0, 2]) + 0.5, float(Km[1, 2]) + 0.5, *map(float, dist[:4])],
    }
