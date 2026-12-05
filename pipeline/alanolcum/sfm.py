"""COLMAP ile yapıdan hareket (SfM): kamera pozlarını ve seyrek modeli çıkarır."""

from __future__ import annotations

import json
from pathlib import Path

import cv2
import pycolmap

from . import kurallar as K


def calistir(kare_klasoru: Path, calisma: Path, kalibrasyon: Path | None = None) -> pycolmap.Reconstruction:
    calisma.mkdir(parents=True, exist_ok=True)
    db = calisma / "database.db"
    if db.exists():
        db.unlink()
    seyrek = calisma / "seyrek"
    seyrek.mkdir(exist_ok=True)

    boyutlar = {cv2.imread(str(p)).shape[:2] for p in sorted(kare_klasoru.glob("*.jpg"))}
    if len(boyutlar) > 1:
        raise RuntimeError("Karelerin boyutu farklı: çekim sırasında telefon döndürülmüş. Telefonu tek yönde (dikey ya da yatay) tutarak yeniden çek.")
    (yukseklik, genislik), = boyutlar

    okuyucu = pycolmap.ImageReaderOptions()
    sabit_kamera = False
    if kalibrasyon is not None:
        k = json.loads(Path(kalibrasyon).read_text())
        if (k["genislik"], k["yukseklik"]) != (genislik, yukseklik):
            raise RuntimeError(
                f"Kalibrasyon {k['genislik']}×{k['yukseklik']} için yapılmış, kareler {genislik}×{yukseklik}. "
                "Kalibrasyonu sahadaki çekimle aynı yönde (dikey/yatay) ve aynı siteyle yap."
            )
        okuyucu.camera_model = "OPENCV"
        okuyucu.camera_params = ",".join(str(v) for v in k["opencv_params"])
        sabit_kamera = True
    else:
        # Kalibrasyon yoksa daha az parametreli model; COLMAP kendisi tahmin eder.
        okuyucu.camera_model = "SIMPLE_RADIAL"

    cikarim = pycolmap.FeatureExtractionOptions()
    cikarim.use_gpu = False
    pycolmap.extract_features(
        db,
        kare_klasoru,
        camera_mode=pycolmap.CameraMode.SINGLE,
        reader_options=okuyucu,
        extraction_options=cikarim,
        device=pycolmap.Device.cpu,
    )

    kare_sayisi = len(list(kare_klasoru.glob("*.jpg")))
    eslesme = pycolmap.FeatureMatchingOptions()
    eslesme.use_gpu = False
    if kare_sayisi <= K.TAM_ESLESTIRME_SINIRI:
        pycolmap.match_exhaustive(db, matching_options=eslesme, device=pycolmap.Device.cpu)
    else:
        cift = pycolmap.SequentialPairingOptions()
        cift.overlap = K.SIRALI_KOMSU
        pycolmap.match_sequential(db, matching_options=eslesme, pairing_options=cift, device=pycolmap.Device.cpu)

    secenek = pycolmap.IncrementalPipelineOptions()
    if sabit_kamera:
        secenek.ba_refine_focal_length = False
        secenek.ba_refine_principal_point = False
        secenek.ba_refine_extra_params = False
    modeller = pycolmap.incremental_mapping(db, kare_klasoru, seyrek, options=secenek)
    if not modeller:
        raise RuntimeError("SfM başarısız: kareler birbirine bağlanamadı. Daha yavaş ve örtüşmeli çekim gerekli.")
    en_buyuk = max(modeller.values(), key=lambda r: r.num_reg_images())
    return en_buyuk
