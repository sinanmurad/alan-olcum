"""Kare seçimi: videodan ya da klasörden keskin kareleri seçer."""

from __future__ import annotations

import shutil
from pathlib import Path

import cv2
import numpy as np

from . import kurallar as K

GORSEL_UZANTILARI = {".jpg", ".jpeg", ".png", ".heic", ".JPG", ".JPEG", ".PNG"}


def keskinlik(gri: np.ndarray) -> float:
    """Laplacian varyansı: büyükse görüntü keskindir."""
    kucuk = cv2.resize(gri, None, fx=0.5, fy=0.5, interpolation=cv2.INTER_AREA)
    return float(cv2.Laplacian(kucuk, cv2.CV_64F).var())


def _olcekle(goruntu: np.ndarray) -> np.ndarray:
    h, w = goruntu.shape[:2]
    uzun = max(h, w)
    if uzun <= K.KARE_UZUN_KENAR:
        return goruntu
    f = K.KARE_UZUN_KENAR / uzun
    return cv2.resize(goruntu, (round(w * f), round(h * f)), interpolation=cv2.INTER_AREA)


def videodan_sec(video: Path, cikti: Path) -> list[Path]:
    """Her zaman penceresinden en keskin kareyi alır, en bulanıkları atar."""
    cap = cv2.VideoCapture(str(video))
    if not cap.isOpened():
        raise RuntimeError(f"Video açılamadı: {video}")
    fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
    pencere = max(1, round(fps / K.HEDEF_KARE_HIZI))

    adaylar: list[tuple[float, np.ndarray]] = []
    en_iyi: tuple[float, np.ndarray] | None = None
    i = 0
    while True:
        ok, kare = cap.read()
        if not ok:
            break
        kare = _olcekle(kare)
        s = keskinlik(cv2.cvtColor(kare, cv2.COLOR_BGR2GRAY))
        if en_iyi is None or s > en_iyi[0]:
            en_iyi = (s, kare)
        i += 1
        if i % pencere == 0:
            adaylar.append(en_iyi)
            en_iyi = None
    if en_iyi is not None:
        adaylar.append(en_iyi)
    cap.release()
    return _bulaniklari_at_ve_yaz(adaylar, cikti)


def klasorden_sec(klasor: Path, cikti: Path) -> list[Path]:
    """Web sitesinin dışa aktardığı kareler zaten seçilmiştir; yalnızca bulanıkları atar."""
    dosyalar = sorted(p for p in klasor.iterdir() if p.suffix in GORSEL_UZANTILARI)
    adaylar = []
    for p in dosyalar:
        g = cv2.imread(str(p))
        if g is None:
            continue
        g = _olcekle(g)
        adaylar.append((keskinlik(cv2.cvtColor(g, cv2.COLOR_BGR2GRAY)), g))
    return _bulaniklari_at_ve_yaz(adaylar, cikti)


def _bulaniklari_at_ve_yaz(adaylar, cikti: Path) -> list[Path]:
    if not adaylar:
        raise RuntimeError("Hiç kare bulunamadı.")
    esik = np.percentile([s for s, _ in adaylar], K.BULANIK_ATILAN_YUZDE)
    if len(adaylar) > K.MAKS_KARE:
        adim = len(adaylar) / K.MAKS_KARE
        adaylar = [adaylar[int(i * adim)] for i in range(K.MAKS_KARE)]
    if cikti.exists():
        shutil.rmtree(cikti)
    cikti.mkdir(parents=True)
    yollar = []
    for n, (s, g) in enumerate(adaylar):
        if s < esik and len(adaylar) > 10:
            continue
        yol = cikti / f"kare_{n:05d}.jpg"
        cv2.imwrite(str(yol), g, [cv2.IMWRITE_JPEG_QUALITY, 95])
        yollar.append(yol)
    return yollar


def oldugu_gibi_hazirla(klasor: Path, cikti: Path) -> Path:
    """Web uygulamasının kareleri: adları korunur (nokta gözlemleri bu adlara bağlı), seçim yapılmaz.

    Kareler en fazla KARE_UZUN_KENAR boyunda olmalı; değilse gözlem koordinatları kayardı.
    """
    if cikti.exists():
        shutil.rmtree(cikti)
    cikti.mkdir(parents=True)
    for p in sorted(klasor.iterdir()):
        if p.suffix not in GORSEL_UZANTILARI:
            continue
        g = cv2.imread(str(p))
        if g is None:
            continue
        if max(g.shape[:2]) > K.KARE_UZUN_KENAR:
            raise ValueError(f"{p.name} {g.shape[1]}×{g.shape[0]}: kareler en fazla {K.KARE_UZUN_KENAR} piksel olmalı.")
        shutil.copy2(p, cikti / p.name)
    return cikti
