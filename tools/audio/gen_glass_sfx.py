"""Синтез звона бьющегося стекла: удар, звонкие осколки, россыпь по земле.
Запуск: python tools/audio/gen_glass_sfx.py"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "sfx", "glass"))
rng = np.random.default_rng(11)


def put(dst, src, at, gain=1.0):
    i = int(at * SR)
    n = min(len(src), len(dst) - i)
    if n > 0:
        dst[i:i + n] += src[:n] * gain


def ping(f, decay, sec=0.5):
    a = np.arange(int(SR * sec)) / SR
    x = sum(np.sin(2 * np.pi * f * k * a + rng.uniform(0, 6)) * np.exp(-a * decay * (0.7 + 0.5 * i)) / (i + 1)
            for i, k in enumerate((1.0, 1.52, 2.31, 2.87)) if f * k < 17000)
    return x * np.minimum(a / 0.0008, 1)


def crack(sec, lo, decay):
    n = int(SR * sec)
    f = np.fft.rfft(rng.standard_normal(n))
    fr = np.fft.rfftfreq(n, 1 / SR)
    x = np.fft.irfft(f / (1 + (lo / np.maximum(fr, 1)) ** 4) / (1 + (fr / 12000) ** 4), n)
    return x / np.abs(x).max() * np.exp(-np.arange(n) / SR * decay)


os.makedirs(OUT, exist_ok=True)
for k in range(3):
    x = np.zeros(int(SR * 1.1))
    put(x, crack(0.12, 1800, 45), 0, 1.0)
    put(x, crack(0.35, 4200, 14), 0.01, 0.45)
    for _ in range(14):
        put(x, ping(rng.uniform(2300, 6200), rng.uniform(14, 30)), abs(rng.normal(0, 0.05)), rng.uniform(0.08, 0.22))
    for _ in range(16):  # осколки долетают до земли
        put(x, ping(rng.uniform(3200, 8200), rng.uniform(28, 60), 0.25), rng.uniform(0.22, 0.85), rng.uniform(0.03, 0.12))
    x = x / np.abs(x).max() * 0.7
    x[-900:] *= np.linspace(1, 0, 900)
    with wave.open(os.path.join(OUT, f"glass_break_0{k + 1}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
