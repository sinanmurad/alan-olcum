"""Hızlı birim testleri. Çalıştır: python -m pytest tests"""

import numpy as np
import pytest

from alanolcum import geometri, metraj, olcek


def _kamera(C, hedef):
    z = hedef - C
    z /= np.linalg.norm(z)
    x = np.cross(z, [0, 0, 1.0])
    x /= np.linalg.norm(x)
    y = np.cross(z, x)
    R = np.vstack([x, y, z])
    return R, -R @ C


def _gozlemler(X, f=1000.0, gurultu=0.5, kayik=()):
    gen = np.random.default_rng(1)
    g = []
    merkezler = [[5, 0, 1.5], [0, 5, 1.5], [-3, -3, 1.6], [4, 4, 1.4], [6, 2, 1.5], [-2, 5, 1.5], [3, -4, 1.5], [-4, 1, 1.5]]
    for i, C in enumerate(merkezler):
        R, t = _kamera(np.array(C, float), np.asarray(X, float))
        Xc = R @ X + t
        xn = Xc[:2] / Xc[2] + gen.normal(0, gurultu / f, 2)
        if i in kayik:
            xn = xn + 25 / f  # takip kayması
        g.append(geometri.Gozlem(R, t, xn, f))
    return g


def test_ucgenleme_gurultulu():
    X = np.array([1.0, 2.0, 0.0])
    Y, hata = geometri.ucgenle(_gozlemler(X)[:4])
    assert np.linalg.norm(Y - X) < 0.01 and hata < 1.5


def test_saglam_ucgenleme_kaymayi_atar():
    X = np.array([1.0, 2.0, 0.0])
    g = _gozlemler(X, kayik=(1, 4))
    duz, _ = geometri.ucgenle(g)
    Y, hata, kullanilan = geometri.ucgenle_saglam(g, 4.0)
    assert 1 not in kullanilan and 4 not in kullanilan
    assert np.linalg.norm(Y - X) < np.linalg.norm(duz - X)
    assert np.linalg.norm(Y - X) < 0.01


P = {"A": np.array([0, 0, 0.0]), "B": np.array([8, 0, 0.0]), "C": np.array([8, 6, 0.0]), "D": np.array([0, 6, 0.0])}


def _gercek(a, b):
    return float(np.linalg.norm(P[a] - P[b]))


def _model(a, b):
    return _gercek(a, b) * 0.37


def test_tek_serit_dogrulanmadi():
    r = olcek.hesapla([olcek.SeritMesafesi("A", "B", 8.0)], _model)
    assert r.durum == "dogrulanmadi" and abs(r.olcek * 0.37 - 1) < 1e-9


def test_iki_serit_dogrulandi_ve_hatali():
    r = olcek.hesapla([olcek.SeritMesafesi("A", "B", 8.0), olcek.SeritMesafesi("B", "C", 6.0)], _model)
    assert r.durum == "dogrulandi"
    r = olcek.hesapla([olcek.SeritMesafesi("A", "B", 8.0), olcek.SeritMesafesi("B", "C", 6.05)], _model)
    assert r.durum == "hatali"


def test_seritsiz_hata_verir():
    with pytest.raises(ValueError):
        olcek.hesapla([], _model)


def test_metraj_dikdortgen():
    m = metraj.hesapla(P, ["A", "B", "C", "D"])
    assert abs(m["alan_m2"] - 48) < 1e-9 and abs(m["cevre_m"] - 28) < 1e-9
