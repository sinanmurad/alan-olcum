"""Türkçe HTML raporu."""

from __future__ import annotations

import html as _h

DURUM = {
    "dogrulandi": ("ok", "DOĞRULANDI", "Kontrol mesafeleri sınır içinde."),
    "dogrulanmadi": ("uyari", "ÖLÇÜLDÜ, DOĞRULANMADI", "Ölçek tek şerit mesafesinden alındı; kontrol mesafesi yok."),
    "hatali": ("red", "KONTROLDEN GEÇMEDİ", "Kontrol mesafesi şeritle uyuşmuyor; ölçüler güvenilir değil."),
    "eksik": ("red", "EKSİK", "Bazı noktalar yeterince takip edilemedi."),
}


def html(r: dict) -> str:
    sinif, baslik, aciklama = DURUM.get(r.get("durum", "eksik"), DURUM["eksik"])
    p = [
        "<!doctype html><html lang='tr'><head><meta charset='utf-8'>",
        "<meta name='viewport' content='width=device-width,initial-scale=1'><title>Ölçüm raporu</title><style>",
        "body{font:15px/1.5 -apple-system,system-ui,sans-serif;max-width:760px;margin:24px auto;padding:0 16px;color:#1d1d1f}",
        "table{border-collapse:collapse;width:100%;margin:8px 0 20px}td,th{border-bottom:1px solid #ddd;padding:6px 8px;text-align:left}",
        ".kutu{padding:12px 16px;border-radius:10px;margin:16px 0}.ok{background:#e8f5e9}.uyari{background:#fff6e0}.red{background:#fdecea}",
        "</style></head><body>",
        f"<h1>Ölçüm raporu</h1><p>{_h.escape(r.get('tarih', ''))} · {r.get('kare_sayisi', 0)} kare, {r.get('kayitli_kare', 0)} kayıtlı</p>",
        f"<div class='kutu {sinif}'><b>{baslik}.</b> {aciklama}",
    ]
    if r.get("sebepler"):
        p.append("<ul>" + "".join(f"<li>{_h.escape(s)}</li>" for s in r["sebepler"]) + "</ul>")
    p.append("</div>")

    if r.get("mesafeler"):
        p.append("<h2>Noktalar arası mesafeler</h2><table><tr><th>Noktalar</th><th>Mesafe</th></tr>")
        p += [f"<tr><td>{m['a']}–{m['b']}</td><td>{m['m']:.3f} m</td></tr>" for m in r["mesafeler"]]
        p.append("</table>")
    a = r.get("alan")
    if a:
        p.append(f"<h2>Alan (işaret sırasıyla)</h2><table><tr><th>Alan</th><td>{a['alan_m2']:.2f} m²</td></tr>"
                 f"<tr><th>Çevre</th><td>{a['cevre_m']:.2f} m</td></tr></table>")
    o = r.get("olcek")
    if o:
        p.append("<h2>Şerit mesafeleri</h2><table><tr><th>Noktalar</th><th>Rol</th><th>Şerit</th><th>Ölçülen</th></tr>")
        p += [f"<tr><td>{m['a']}–{m['b']}</td><td>ölçek</td><td>{m['serit_m']:.3f} m</td><td>{m['olculen_m']:.3f} m</td></tr>" for m in o["olcek_grubu"]]
        p += [f"<tr><td>{m['a']}–{m['b']}</td><td>kontrol</td><td>{m['serit_m']:.3f} m</td><td>{m['olculen_m']:.3f} m ({m['hata_m']*100:+.1f} cm)</td></tr>" for m in o["kontroller"]]
        p.append("</table>")
    p.append("<h2>Noktalar</h2><table><tr><th>Nokta</th><th>Görüldüğü kare</th><th>Kullanılan</th><th>Durum</th></tr>")
    for ad, n in r.get("noktalar", {}).items():
        p.append(f"<tr><td>{ad}</td><td>{n.get('gorunum')}</td><td>{n.get('kullanilan', '–')}</td><td>{n.get('durum')}</td></tr>")
    p.append("</table></body></html>")
    return "".join(p)
