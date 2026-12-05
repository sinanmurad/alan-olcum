"""Hızlı birim testleri: üçgenleme, ölçek/kontrol, metraj. Çalıştır: python -m pytest tests"""

import numpy as np
import pytest

from alanolcum import geometri, kurallar as K, metraj, olcek


def _kamera(C, hedef):
    z = hedef - C
    z /= np.linalg.norm(z)
    x = np.cross(z, [0, 0, 1.0])
    x /= np.linalg.norm(x)
    y = np.cross(z, x)
    R = np.vstack([x, y, z])
    return R, -R @ C


def test_ucgenleme_gurultulu():
    gen = np.random.default_rng(1)
    X = np.array([1.0, 2.0, 0.0])
    f = 1000.0
    g = []
    for C in ([5, 0, 1.5], [0, 5, 1.5], [-3, -3, 1.6], [4, 4, 1.4]):
        R, t = _kamera(np.array(C, float), np.array([1, 2, 0.0]))
        Xc = R @ X + t
        xn = Xc[:2] / Xc[2] + gen.normal(0, 0.5 / f, 2)  # 0.5 piksel gürültü
        g.append(geometri.Gozlem(R, t, xn, f))
    Y, hata = geometri.ucgenle(g)
    assert np.linalg.norm(Y - X) < 0.01
    assert hata < 1.5


def _mesafeler(gercek, sapma=None):
    ciftler = [(0, 1), (1, 2), (2, 3), (0, 2), (3, 0), (1, 3)]
    sapma = sapma or {}
    return [olcek.SeritMesafesi(a, b, gercek(a, b) + sapma.get(i, 0.0)) for i, (a, b) in enumerate(ciftler)]


def test_olcek_kabul_ve_red():
    P = {0: np.array([0, 0, 0.0]), 1: np.array([8, 0, 0.0]), 2: np.array([8, 6, 0.0]), 3: np.array([0, 6, 0.0])}
    model_olcegi = 0.37  # model birimi = gerçek * 0.37

    def gercek(a, b):
        return float(np.linalg.norm(P[a] - P[b]))

    def model(a, b):
        return gercek(a, b) * model_olcegi

    r = olcek.hesapla(_mesafeler(gercek), model, K.PLAKA_KENAR_M * model_olcegi)
    assert r.kabul and abs(r.olcek - 1 / model_olcegi) < 1e-9

    # Kontrol mesafesinde 5 cm hata -> RED
    r = olcek.hesapla(_mesafeler(gercek, {1: 0.05}), model)
    assert not r.kabul

    # Ölçek mesafesinde 6 cm okuma hatası -> o mesafe şüpheli olarak bildirilir
    r = olcek.hesapla(_mesafeler(gercek, {0: 0.06}), model)
    assert not r.kabul and any("M0–M1" in s for s in r.sebepler)

    # Plaka yanlış ölçekte basılmış (%95) -> RED
    r = olcek.hesapla(_mesafeler(gercek), model, 0.95 * K.PLAKA_KENAR_M * model_olcegi)
    assert not r.kabul


def test_az_mesafe_hata_verir():
    with pytest.raises(ValueError):
        olcek.hesapla([olcek.SeritMesafesi(0, 1, 1.0)] * 3, lambda a, b: 1.0)


def test_metraj_dikdortgen():
    s = {"A": np.array([0, 0, 0.0]), "B": np.array([8, 0, 0.0]), "C": np.array([8, 6, 0.4]), "D": np.array([0, 6, 0.4])}
    m = metraj.hesapla(s, ["A", "B", "C", "D"], [{"a": "A", "b": "B", "m": 8.01}])
    assert abs(m["alan_m2"] - 48) < 1e-9
    assert abs(m["cevre_m"] - 28) < 1e-9
    assert abs(m["duzlemden_sapma_araligi_m"] - 0.4) < 1e-9
    assert m["kenar_kabul"]


def test_saha_sistemi_eksenleri():
    o = np.array([1.0, 1.0, 1.0])
    x = o + np.array([2.0, 0, 0])
    zemin = np.array([o, x, o + [0, 3, 0], o + [2, 3, 0]])
    s = geometri.saha_sistemi_kur(2.0, o, x, zemin, np.array([[0, 0, 5.0]]))
    assert np.allclose(s.donustur(x), [4, 0, 0])
    assert np.allclose(s.donustur(o + [0, 3, 0]), [0, 6, 0])
