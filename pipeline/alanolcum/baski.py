"""Yazdırılacak PDF'ler: saha plakaları ve kamera kalibrasyon tahtası.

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

from . import kurallar as K
from .kalibrasyon import ISARET_M, KARE_M, TAHTA_KARE, tahta

PLAKA_ADEDI = 8


def _font() -> str:
    for yol in ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/usr/share/fonts/dejavu/DejaVuSans.ttf"):
        if Path(yol).exists():
            pdfmetrics.registerFont(TTFont("DV", yol))
            return "DV"
    return "Helvetica"


def _png(img) -> ImageReader:
    ok, buf = cv2.imencode(".png", img)
    return ImageReader(io.BytesIO(buf.tobytes()))


def _cetvel(c: canvas.Canvas, x: float, y: float, font: str) -> None:
    c.setLineWidth(0.8)
    c.line(x, y, x + 100 * mm, y)
    for i in range(11):
        h = 3 * mm if i % 5 == 0 else 1.5 * mm
        c.line(x + i * 10 * mm, y, x + i * 10 * mm, y + h)
    c.setFont(font, 9)
    c.drawString(x, y - 4 * mm, "Baskı kontrolü: bu çizgi cetvelle tam 10 cm olmalı. Değilse yazıcıda 'gerçek boyut / %100' seç.")


def plakalar(cikti: Path) -> Path:
    font = _font()
    sozluk = cv2.aruco.getPredefinedDictionary(getattr(cv2.aruco, K.PLAKA_SOZLUGU))
    kenar = K.PLAKA_KENAR_M * 1000 * mm
    w, h = A4
    yol = cikti / "plakalar_A4.pdf"
    c = canvas.Canvas(str(yol), pagesize=A4)

    # Kapak: kullanım
    c.setFont(font, 18)
    c.drawString(20 * mm, h - 30 * mm, "Alan ölçüm plakaları")
    c.setFont(font, 11)
    satirlar = [
        f"Her sayfada bir plaka var (M0–M{PLAKA_ADEDI - 1}). Siyah kare kenarı tam {K.PLAKA_KENAR_M*100:.0f} cm.",
        "1. Yazıcıda ölçeklendirmeyi kapat: 'Gerçek boyut' / '%100'. Mat kağıt kullan, parlak kağıt yansır.",
        "2. Her sayfadaki 10 cm çizgiyi cetvelle kontrol et.",
        "3. Kağıdı düz, sert bir zemine yapıştır (dekota, mukavva). Kıvrılmamalı.",
        "4. Sahada her plakanın yerine ince bir çivi ya da kazık çak, üstünü boyayla işaretle.",
        "   Kazıklar kalıcıdır: tasarımı göstermeye geldiğinde plakalar aynı kazıklara konur.",
        "5. Şeritle kazıktan kazığa ölç (plakaları koymadan önce). En az 4–5 mesafe yaz.",
        "6. Plakayı, kenarlardaki çentikler kazığın üstüne gelecek şekilde ortala.",
        "7. Plakaları alanın etrafına yay, en az birini ortaya koy. Hepsi aynı yöne bakmak zorunda değil.",
    ]
    for i, s in enumerate(satirlar):
        c.drawString(20 * mm, h - (45 + i * 8) * mm, s)
    _cetvel(c, 20 * mm, 40 * mm, font)
    c.showPage()

    for pid in range(PLAKA_ADEDI):
        piksel = 600
        img = cv2.aruco.generateImageMarker(sozluk, pid, piksel)
        x0, y0 = (w - kenar) / 2, (h - kenar) / 2 + 15 * mm
        c.drawImage(_png(img), x0, y0, kenar, kenar)
        # Merkez hizalama çentikleri (kenarların ortasında, kağıt kenarına doğru)
        cx, cy = w / 2, y0 + kenar / 2
        c.setLineWidth(1)
        for (ax, ay, bx, by) in [
            (cx, y0 + kenar + 3 * mm, cx, y0 + kenar + 12 * mm),
            (cx, y0 - 3 * mm, cx, y0 - 12 * mm),
            (x0 - 3 * mm, cy, x0 - 9 * mm, cy),
            (x0 + kenar + 3 * mm, cy, x0 + kenar + 9 * mm, cy),
        ]:
            c.line(ax, ay, bx, by)
        c.setFont(font, 28)
        c.drawCentredString(w / 2, y0 - 28 * mm, f"M{pid}")
        _cetvel(c, (w - 100 * mm) / 2, 25 * mm, font)
        c.showPage()
    c.save()
    return yol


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
    print(plakalar(hedef))
    print(kalibrasyon_tahtasi(hedef))
