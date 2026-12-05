"""Kalibrasyon: bilinen kamerayla çizilen ChArUco karelerinden odak geri bulunmalı."""

import cv2
import numpy as np

from alanolcum.kalibrasyon import KARE_M, TAHTA_KARE, kalibre, tahta


def test_kalibrasyon_odagi_bulur(tmp_path):
    w, h, f = 1280, 960, 1000.0
    K = np.array([[f, 0, w / 2 - 0.5], [0, f, h / 2 - 0.5], [0, 0, 1]])
    px_m = 2000  # tahta görüntüsü: metre başına piksel
    gen, yuk = TAHTA_KARE[0] * KARE_M, TAHTA_KARE[1] * KARE_M
    img = tahta().generateImage((int(gen * px_m), int(yuk * px_m)), marginSize=0)
    img = cv2.copyMakeBorder(img, 40, 40, 40, 40, cv2.BORDER_CONSTANT, value=255)
    rng = np.random.default_rng(3)
    for i in range(16):
        rvec = rng.uniform(-0.5, 0.5, 3)
        R, _ = cv2.Rodrigues(rvec)
        t = np.array([rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), rng.uniform(0.35, 0.55)])
        # Tahta düzlemi: (u/px_m, v/px_m, 0), merkezlenmiş
        S = np.array([[1 / px_m, 0, -(gen / 2 + 40 / px_m)], [0, 1 / px_m, -(yuk / 2 + 40 / px_m)], [0, 0, 1]])
        H = K @ np.column_stack([R[:, 0], R[:, 1], t]) @ S
        kare = cv2.warpPerspective(img, H, (w, h), borderValue=128)
        cv2.imwrite(str(tmp_path / f"k{i:02d}.png"), kare)
    sonuc = kalibre(tmp_path)
    fx, fy, cx, cy = sonuc["opencv_params"][:4]
    assert abs(fx - f) / f < 0.01 and abs(fy - f) / f < 0.01
    assert abs(cx - w / 2) < 3 and abs(cy - h / 2) < 3
