"""ArUco plaka tespiti."""

from __future__ import annotations

from pathlib import Path

import cv2
import numpy as np

from . import kurallar as K


def dedektor() -> cv2.aruco.ArucoDetector:
    sozluk = cv2.aruco.getPredefinedDictionary(getattr(cv2.aruco, K.PLAKA_SOZLUGU))
    p = cv2.aruco.DetectorParameters()
    p.cornerRefinementMethod = cv2.aruco.CORNER_REFINE_SUBPIX
    p.cornerRefinementWinSize = 5
    p.cornerRefinementMaxIterations = 50
    p.cornerRefinementMinAccuracy = 0.01
    return cv2.aruco.ArucoDetector(sozluk, p)


def tespit_et(goruntu_yollari: list[Path]) -> dict[str, dict[int, np.ndarray]]:
    """Her kare için {plaka_id: 4x2 köşe pikselleri} döndürür.

    Köşe sırası OpenCV'nin sırasıdır: sol üst, sağ üst, sağ alt, sol alt
    (plakanın kendi baskı yönüne göre).
    """
    d = dedektor()
    sonuc: dict[str, dict[int, np.ndarray]] = {}
    for yol in goruntu_yollari:
        gri = cv2.imread(str(yol), cv2.IMREAD_GRAYSCALE)
        if gri is None:
            continue
        koseler, kimlikler, _ = d.detectMarkers(gri)
        if kimlikler is None:
            continue
        sonuc[yol.name] = {
            int(k): c.reshape(4, 2).astype(np.float64)
            for k, c in zip(kimlikler.ravel(), koseler)
        }
    return sonuc


def gorunum_sayilari(tespitler: dict[str, dict[int, np.ndarray]]) -> dict[int, int]:
    say: dict[int, int] = {}
    for plakalar in tespitler.values():
        for k in plakalar:
            say[k] = say.get(k, 0) + 1
    return dict(sorted(say.items()))
