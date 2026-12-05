"""Çeşme sesleri (bu projede sentezlenir, lisans sorunu yok).

su.wav: 6 sn, döngüye uygun akan su; damla.wav: dokununca kısa şıpırtı.
Kullanım: python -m alanolcum.sesler ../ios/AlanOlcum/Kaynaklar/Ses
"""
from __future__ import annotations

import sys
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100


def _bant(x, a, b):
    return sosfilt(butter(4, [a, b], btype="band", fs=SR, output="sos"), x)


def _damlalar(n, adet, r, sure=(0.02, 0.07), frek=(700, 2600)):
    y = np.zeros(n)
    for _ in range(adet):
        t0 = r.integers(0, n - SR // 5)
        d = int(r.uniform(*sure) * SR)
        t = np.arange(d) / SR
        f0 = r.uniform(*frek)
        f = f0 * (1 + 1.8 * t / t[-1])                    # yükselen ton: "blup"
        faz = 2 * np.pi * np.cumsum(f) / SR
        y[t0:t0 + d] += np.sin(faz) * np.exp(-t * r.uniform(40, 90)) * r.uniform(0.15, 0.5)
    return y


def _yaz(yol: Path, x):
    x = x / (np.abs(x).max() + 1e-9) * 0.8
    with wave.open(str(yol), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def su(r) -> np.ndarray:
    sure = 6.0
    n = int(SR * (sure + 1))
    g = r.standard_normal(n)
    akis = _bant(g, 250, 4000) * 0.6 + _bant(g, 4000, 9000) * 0.12
    mod = 1 + 0.35 * _bant(r.standard_normal(n), 2, 12) / 0.05
    x = akis * np.clip(mod, 0.4, 1.8) + _damlalar(n, 90, r)
    # döngü: son 1 sn başa çapraz geçiş
    m = SR
    k = np.linspace(0, 1, m)
    bas = x[:m] * k + x[-m:] * (1 - k)
    return np.concatenate([bas, x[m:-m]])


def damla(r) -> np.ndarray:
    n = int(SR * 0.4)
    t = np.arange(n) / SR
    sicrama = _bant(r.standard_normal(n), 800, 7000) * np.exp(-t * 18)
    return sicrama * 0.7 + _damlalar(n, 5, r, frek=(900, 2000))


if __name__ == "__main__":
    hedef = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    hedef.mkdir(parents=True, exist_ok=True)
    r = np.random.default_rng(7)
    _yaz(hedef / "su.wav", su(r))
    _yaz(hedef / "damla.wav", damla(r))
    print("tamam")
