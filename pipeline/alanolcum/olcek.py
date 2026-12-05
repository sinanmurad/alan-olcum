"""Ölçek ve kontrol: modeli metreye çevirir, fazla şerit mesafeleriyle doğrular.

- 1 şerit mesafesi: ölçek ondan gelir, kontrol yoktur ("doğrulanmadı").
- 2 ve üstü: sırayla dağıtılır; ilki ölçek, ikincisi kontrol, üçüncüsü ölçek...
  Kontrol mesafeleri ölçeğe hiç girmez.
"""

from __future__ import annotations

from dataclasses import dataclass, field

import numpy as np

from . import kurallar as K


@dataclass
class SeritMesafesi:
    a: str
    b: str
    m: float  # şeritle ölçülen, metre
    rol: str = ""  # "olcek" ya da "kontrol"


@dataclass
class OlcekSonucu:
    olcek: float
    kontroller: list[dict] = field(default_factory=list)
    olcek_grubu: list[dict] = field(default_factory=list)
    kontrol_rms: float | None = None
    durum: str = "dogrulanmadi"  # "dogrulandi" | "dogrulanmadi" | "hatali"
    sebepler: list[str] = field(default_factory=list)


def rolleri_ata(mesafeler: list[SeritMesafesi]) -> list[SeritMesafesi]:
    if all(m.rol for m in mesafeler):
        return mesafeler
    for i, m in enumerate(mesafeler):
        m.rol = "kontrol" if i % 2 == 1 else "olcek"
    return mesafeler


def _olcek(model: np.ndarray, serit: np.ndarray) -> float:
    return float((model @ serit) / (model @ model))


def hesapla(mesafeler: list[SeritMesafesi], model_mesafesi) -> OlcekSonucu:
    if len(mesafeler) < K.MIN_SERIT_MESAFESI:
        raise ValueError("Ölçek için en az 1 şerit mesafesi gerekli: işaretlediğin iki nokta arasını şeritle ölç.")
    mesafeler = rolleri_ata(mesafeler)
    olcek_grup = [m for m in mesafeler if m.rol == "olcek"]
    kontrol_grup = [m for m in mesafeler if m.rol == "kontrol"]

    dm = np.array([model_mesafesi(m.a, m.b) for m in olcek_grup])
    dt = np.array([m.m for m in olcek_grup])
    s = _olcek(dm, dt)
    sonuc = OlcekSonucu(olcek=s)
    for m, d in zip(olcek_grup, dm):
        sonuc.olcek_grubu.append({"a": m.a, "b": m.b, "serit_m": m.m, "olculen_m": s * d})

    if not kontrol_grup:
        sonuc.sebepler.append("Tek şerit mesafesi var; ölçek ondan alındı ama kontrol edilmedi. İkinci bir mesafe eklersen sonuç doğrulanır.")
        return sonuc

    hatalar = []
    for m in kontrol_grup:
        olculen = s * model_mesafesi(m.a, m.b)
        hata = olculen - m.m
        hatalar.append(hata)
        sonuc.kontroller.append({"a": m.a, "b": m.b, "serit_m": m.m, "olculen_m": olculen, "hata_m": hata})
        if abs(hata) > K.KONTROL_MAKS_HATA_M:
            sonuc.sebepler.append(f"Kontrol {m.a}–{m.b}: ölçülen {olculen:.3f} m, şerit {m.m:.3f} m (fark {hata*100:+.1f} cm).")
    sonuc.kontrol_rms = float(np.sqrt(np.mean(np.square(hatalar))))
    if sonuc.kontrol_rms > K.KONTROL_MAKS_RMS_M and not sonuc.sebepler:
        sonuc.sebepler.append(f"Kontrol mesafelerinin ortalama hatası {sonuc.kontrol_rms*100:.1f} cm.")
    sonuc.durum = "hatali" if sonuc.sebepler else "dogrulandi"
    return sonuc
