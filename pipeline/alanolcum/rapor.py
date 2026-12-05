"""Türkçe HTML raporu."""

from __future__ import annotations

import html as _h


def _cm(m: float) -> str:
    return f"{m*100:+.1f} cm"


def html(r: dict) -> str:
    kabul = r.get("kabul", False)
    parcalar = [
        "<!doctype html><html lang='tr'><head><meta charset='utf-8'>",
        "<meta name='viewport' content='width=device-width,initial-scale=1'>",
        "<title>Metraj raporu</title><style>",
        "body{font:15px/1.5 -apple-system,system-ui,sans-serif;max-width:760px;margin:24px auto;padding:0 16px;color:#1d1d1f}",
        "table{border-collapse:collapse;width:100%;margin:8px 0 20px}td,th{border-bottom:1px solid #ddd;padding:6px 8px;text-align:left}",
        "th{font-weight:600}.ok{color:#1a7f37}.red{color:#c62828}.kutu{padding:12px 16px;border-radius:10px;margin:16px 0}",
        ".kutu.ok{background:#e8f5e9}.kutu.red{background:#fdecea}h2{margin-top:28px}",
        "</style></head><body>",
        f"<h1>Metraj raporu</h1><p>{_h.escape(r.get('tarih', ''))} · {r.get('kare_sayisi', 0)} kare, {r.get('kayitli_kare', 0)} kayıtlı</p>",
    ]
    if kabul:
        parcalar.append("<div class='kutu ok'><b>KABUL.</b> Tüm kontrol mesafeleri sınır içinde.</div>")
    else:
        parcalar.append("<div class='kutu red'><b>RED — yeniden çek.</b> Bu taramadan metraj verilmez.<ul>")
        parcalar += [f"<li>{_h.escape(s)}</li>" for s in r.get("sebepler", [])]
        parcalar.append("</ul></div>")

    m = r.get("metraj")
    if m:
        parcalar.append("<h2>Metraj</h2><table>")
        parcalar.append(f"<tr><th>Alan</th><td>{m['alan_m2']:.2f} m²</td></tr>")
        parcalar.append(f"<tr><th>Çevre</th><td>{m['cevre_m']:.2f} m</td></tr>")
        parcalar.append(f"<tr><th>Kot aralığı</th><td>{m['kot_araligi_m']*100:.1f} cm</td></tr></table>")
        parcalar.append("<h2>Kenarlar</h2><table><tr><th>Kenar</th><th>Yatay (m)</th><th>Eğik (m)</th><th>Kot farkı</th><th>Eğim</th></tr>")
        for k in m["kenarlar"]:
            parcalar.append(
                f"<tr><td>{k['a']}–{k['b']}</td><td>{k['yatay_m']:.3f}</td><td>{k['egik_m']:.3f}</td>"
                f"<td>{k['kot_farki_m']*100:+.1f} cm</td><td>%{k['egim_yuzde']:.1f}</td></tr>"
            )
        parcalar.append("</table>")

    o = r.get("olcek")
    if o:
        parcalar.append("<h2>Kontrol mesafeleri</h2><p>Bu mesafeler ölçeğe girmedi; yalnızca doğrulama için kullanıldı.</p>")
        parcalar.append("<table><tr><th>Mesafe</th><th>Şerit (m)</th><th>Ölçülen (m)</th><th>Hata</th></tr>")
        for k in o["kontroller"]:
            sinif = "ok" if abs(k["hata_m"]) <= r["kurallar"]["kontrol_maks_hata_m"] else "red"
            parcalar.append(
                f"<tr><td>M{k['a']}–M{k['b']}</td><td>{k['serit_m']:.3f}</td><td>{k['olculen_m']:.3f}</td>"
                f"<td class='{sinif}'>{_cm(k['hata_m'])}</td></tr>"
            )
        parcalar.append(f"</table><p>Ortalama karesel hata: {o['kontrol_rms_m']*100:.1f} cm</p>")
        if m and m.get("kenar_kontrolleri"):
            parcalar.append("<h2>Kenar kontrolleri</h2><table><tr><th>Kenar</th><th>Şerit (m)</th><th>Ölçülen (m)</th><th>Hata</th></tr>")
            for k in m["kenar_kontrolleri"]:
                sinif = "ok" if k["tamam"] else "red"
                parcalar.append(
                    f"<tr><td>{k['a']}–{k['b']}</td><td>{k['serit_m']:.3f}</td><td>{k['olculen_m']:.3f}</td>"
                    f"<td class='{sinif}'>{_cm(k['hata_m'])}</td></tr>"
                )
            parcalar.append("</table>")
        if o.get("plaka_serit_olcek_farki") is not None:
            parcalar.append(f"<p>Plaka boyu ile şerit ölçeği farkı: %{o['plaka_serit_olcek_farki']*100:+.2f}</p>")

    parcalar.append("<h2>Plakalar</h2><table><tr><th>Plaka</th><th>Görünüm</th><th>Durum</th></tr>")
    for ad, p in r.get("plakalar", {}).items():
        parcalar.append(f"<tr><td>{ad}</td><td>{p.get('gorunum')}</td><td>{p.get('durum')}</td></tr>")
    parcalar.append("</table></body></html>")
    return "".join(parcalar)
