"""Ölçek ve kontrol: modelin metreye çevrilmesi ve doğrulanması.

Şerit mesafeleri iki gruba ayrılır. Ölçek grubu ölçeği belirler, kontrol
grubu ölçeğe hiç girmez ve yalnızca doğrulama için kullanılır.
"""

from __future__ import annotations

from dataclasses import dataclass, field

import numpy as np

from . import kurallar as K


@dataclass
class SeritMesafesi:
    a: int
    b: int
    m: float  # şeritle ölçülen, metre
    rol: str = ""  # "olcek" ya da "kontrol"


@dataclass
class OlcekSonucu:
    olcek: float
    kontroller: list[dict] = field(default_factory=list)
    olcek_grubu: list[dict] = field(default_factory=list)
    kontrol_rms: float = 0.0
    plaka_olcegi: float | None = None
    plaka_serit_farki: float | None = None
    kabul: bool = False
    sebepler: list[str] = field(default_factory=list)


def rolleri_ata(mesafeler: list[SeritMesafesi]) -> list[SeritMesafesi]:
    """Rol verilmemişse sırayla dağıtır: tek sıradakiler kontrol olur."""
    if all(m.rol for m in mesafeler):
        return mesafeler
    for i, m in enumerate(mesafeler):
        m.rol = "kontrol" if i % 2 == 1 else "olcek"
    return mesafeler


def _olcek(model: np.ndarray, serit: np.ndarray) -> float:
    return float((model @ serit) / (model @ model))


def hesapla(
    mesafeler: list[SeritMesafesi],
    model_mesafesi,  # (a, b) -> model birimi cinsinden mesafe
    plaka_kenar_model: float | None = None,  # plaka kenarının model birimindeki ortalaması
) -> OlcekSonucu:
    sebepler: list[str] = []
    if len(mesafeler) < K.MIN_SERIT_MESAFESI:
        raise ValueError(f"En az {K.MIN_SERIT_MESAFESI} şerit mesafesi gerekli, {len(mesafeler)} verildi.")
    mesafeler = rolleri_ata(mesafeler)
    olcek_grup = [m for m in mesafeler if m.rol == "olcek"]
    kontrol_grup = [m for m in mesafeler if m.rol == "kontrol"]
    if len(kontrol_grup) < K.MIN_KONTROL_MESAFESI:
        raise ValueError(f"En az {K.MIN_KONTROL_MESAFESI} kontrol mesafesi gerekli.")
    if len(olcek_grup) < 2:
        raise ValueError("En az 2 ölçek mesafesi gerekli.")

    dm = np.array([model_mesafesi(m.a, m.b) for m in olcek_grup])
    dt = np.array([m.m for m in olcek_grup])
    s = _olcek(dm, dt)

    sonuc = OlcekSonucu(olcek=s)

    # Ölçek grubunda tek tek dışarıda bırakma: hatalı şerit okumasını yakalar.
    for i, m in enumerate(olcek_grup):
        maske = np.arange(len(olcek_grup)) != i
        s_i = _olcek(dm[maske], dt[maske])
        hata = s_i * dm[i] - m.m
        sonuc.olcek_grubu.append({"a": m.a, "b": m.b, "serit_m": m.m, "model_m": s * dm[i], "disarida_birakma_hatasi_m": hata})
    # Tek bir hatalı okuma diğerlerini de etkiler; en çok sapanı şüpheli olarak bildir.
    supheli = max(sonuc.olcek_grubu, key=lambda x: abs(x["disarida_birakma_hatasi_m"]))
    if abs(supheli["disarida_birakma_hatasi_m"]) > K.KONTROL_MAKS_HATA_M:
        sebepler.append(
            f"M{supheli['a']}–M{supheli['b']} şerit okuması diğerleriyle uyumsuz "
            f"({supheli['disarida_birakma_hatasi_m']*100:+.1f} cm); bu mesafeyi yeniden ölç."
        )

    hatalar = []
    for m in kontrol_grup:
        olculen = s * model_mesafesi(m.a, m.b)
        hata = olculen - m.m
        hatalar.append(hata)
        sonuc.kontroller.append({"a": m.a, "b": m.b, "serit_m": m.m, "olculen_m": olculen, "hata_m": hata})
        if abs(hata) > K.KONTROL_MAKS_HATA_M:
            sebepler.append(f"Kontrol M{m.a}–M{m.b}: hata {hata*100:+.1f} cm, sınır ±{K.KONTROL_MAKS_HATA_M*100:.0f} cm.")
    sonuc.kontrol_rms = float(np.sqrt(np.mean(np.square(hatalar))))
    if sonuc.kontrol_rms > K.KONTROL_MAKS_RMS_M:
        sebepler.append(f"Kontrol ortalama karesel hatası {sonuc.kontrol_rms*100:.1f} cm, sınır {K.KONTROL_MAKS_RMS_M*100:.0f} cm.")

    if plaka_kenar_model:
        sonuc.plaka_olcegi = K.PLAKA_KENAR_M / plaka_kenar_model
        sonuc.plaka_serit_farki = sonuc.plaka_olcegi / s - 1
        if abs(sonuc.plaka_serit_farki) > K.PLAKA_SERIT_OLCEK_MAKS_FARK:
            sebepler.append(
                f"Plaka boyundan çıkan ölçek şeritten %{sonuc.plaka_serit_farki*100:+.1f} farklı. "
                "Plakalar %100 ölçekte basılmamış olabilir; bir plakanın kenarını cetvelle ölç."
            )

    sonuc.sebepler = sebepler
    sonuc.kabul = not sebepler
    return sonuc
