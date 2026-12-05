"""Yazdırılacak PDF: kamera kalibrasyon tahtası (isteğe bağlı).

Kullanım: python -m alanolcum.baski ../baski
"""

from __future__ import annotations

import io
import sys
from pathlib import Path

import cv2
from reportlab.lib.pagesizes import A4, landscape
from reportlab.lib.units import mm
from reportlab.lib.utils import ImageReader
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas

from .kalibrasyon import ISARET_M, KARE_M, TAHTA_KARE, tahta

def _font() -> str:
    for yol in ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/usr/share/fonts/dejavu/DejaVuSans.ttf"):
        if Path(yol).exists():
            pdfmetrics.registerFont(TTFont("DV", yol))
            return "DV"
    return "Helvetica"


def _png(img) -> ImageReader:
    ok, buf = cv2.imencode(".png", img)
    return ImageReader(io.BytesIO(buf.tobytes()))


def kalibrasyon_tahtasi(cikti: Path) -> Path:
    font = _font()
    w, h = landscape(A4)
    b = tahta()
    gen_mm = TAHTA_KARE[0] * KARE_M * 1000
    yuk_mm = TAHTA_KARE[1] * KARE_M * 1000
    img = b.generateImage((int(gen_mm * 10), int(yuk_mm * 10)), marginSize=0)
    yol = cikti / "kalibrasyon_tahtasi_A4.pdf"
    c = canvas.Canvas(str(yol), pagesize=(w, h))
    c.drawImage(_png(img), (w - gen_mm * mm) / 2, (h - yuk_mm * mm) / 2 + 8 * mm, gen_mm * mm, yuk_mm * mm)
    c.setFont(font, 10)
    c.drawString(
        20 * mm, 12 * mm,
        "Kamera kalibrasyonu: tahtayı düz bir yere koy, sahadaki çekimle aynı kamerayla 15–25 kare çek "
        "(farklı açılar, köşeler dahil).",
    )
    c.showPage()
    c.save()
    return yol


if __name__ == "__main__":
    hedef = Path(sys.argv[1] if len(sys.argv) > 1 else "baski")
    hedef.mkdir(parents=True, exist_ok=True)
    print(kalibrasyon_tahtasi(hedef))
