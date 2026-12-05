"""Komut satırı.

Kullanım:
  python -m alanolcum olc TARAMA/kareler TARAMA/olcum.json --cikti sonuc/ [--kalibrasyon kalibrasyon.json]
  python -m alanolcum kalibre KALIBRASYON_KARELERI/ --cikti kalibrasyon.json
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path


def main() -> None:
    ap = argparse.ArgumentParser(prog="alanolcum")
    alt = ap.add_subparsers(dest="komut", required=True)

    o = alt.add_parser("olc", help="Tara, ölç, kontrol et")
    o.add_argument("girdi", type=Path, help="Kare klasörü (web uygulamasının dışa aktardığı)")
    o.add_argument("olcum", type=Path, help="Noktalar ve şerit mesafeleri (olcum.json)")
    o.add_argument("--cikti", type=Path, default=Path("sonuc"))
    o.add_argument("--kalibrasyon", type=Path)

    k = alt.add_parser("kalibre", help="ChArUco tahtasıyla kamera kalibrasyonu")
    k.add_argument("klasor", type=Path)
    k.add_argument("--cikti", type=Path, default=Path("kalibrasyon.json"))

    a = ap.parse_args()
    if a.komut == "olc":
        from .hat import olc

        r = olc(a.girdi, a.olcum, a.cikti, a.kalibrasyon)
        print(r["durum"].upper())
        for s in r.get("sebepler", []):
            print(" -", s)
        for m in r.get("mesafeler", []):
            print(f"{m['a']}–{m['b']}: {m['m']:.3f} m")
        if r.get("alan"):
            print(f"Alan {r['alan']['alan_m2']:.2f} m², çevre {r['alan']['cevre_m']:.2f} m")
        print(f"Rapor: {a.cikti / 'rapor.html'}")
    else:
        from .kalibrasyon import kalibre

        sonuc = kalibre(a.klasor)
        a.cikti.write_text(json.dumps(sonuc, indent=2))
        print(f"Yeniden izdüşüm hatası {sonuc['rms_piksel']:.3f} px → {a.cikti}")


if __name__ == "__main__":
    main()
