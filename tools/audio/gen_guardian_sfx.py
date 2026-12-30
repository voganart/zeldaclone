"""Звуки Древнего Стража: гул каменной волны и скрежет перед быстрым ударом.
Запуск: python tools/audio/gen_guardian_sfx.py"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "sfx", "guardian"))
rng = np.random.default_rng(31)


def band(n, lo, hi):
    f = np.fft.rfft(rng.standard_normal(n))
    fr = np.maximum(np.fft.rfftfreq(n, 1 / SR), 1)
    x = np.fft.irfft(f / (1 + (lo / fr) ** 4) / (1 + (fr / hi) ** 4), n)
    return x / np.abs(x).max()


def knock(f, decay, sec=0.3):
    """Глухой удар камня: короткий тон с падающей высотой и щелчок."""
    a = np.arange(int(SR * sec)) / SR
    tone = np.sin(2 * np.pi * (f * a + f * 0.25 * (1 - np.exp(-a * 40)) / 40)) * np.exp(-a * decay)
    return tone + band(len(a), f * 2, f * 9) * np.exp(-a * decay * 2.2) * 0.8


def put(dst, src, at, gain):
    i = int(at * SR)
    n = min(len(src), len(dst) - i)
    if n > 0:
        dst[i:i + n] += src[:n] * gain


def save(name, x, peak):
    x = x / np.abs(x).max() * peak
    x[-1500:] *= np.linspace(1, 0, 1500)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


os.makedirs(OUT, exist_ok=True)

# Волна: низкий гул, плиты стучат одна за другой, потрескивает огонь
n = int(SR * 2.6)
t = np.arange(n) / SR
env = np.minimum(t / 0.05, 1) * np.clip((2.6 - t) / 0.9, 0, 1) ** 1.3
x = band(n, 35, 170) * 0.9 * (0.75 + 0.25 * np.sin(2 * np.pi * 9 * t)) + band(n, 300, 1100) * 0.16
at = 0.0
while at < 2.3:
    put(x, knock(rng.uniform(75, 190), rng.uniform(16, 30)), at, rng.uniform(0.25, 0.6))
    at += rng.uniform(0.035, 0.085)
for _ in range(90):
    put(x, band(int(SR * 0.012), 1800, 7000) * np.linspace(1, 0, int(SR * 0.012)), rng.uniform(0, 2.4), rng.uniform(0.05, 0.22))
save("guardian_wave", x * env, 0.72)

# Замах: каменный скрежет ползёт вверх и обрывается перед самым ударом
for k in range(2):
    n = int(SR * 0.5)
    t = np.arange(n) / SR
    u = t / 0.5
    rasp = np.zeros(n)
    phase = np.cumsum(38 + 95 * u ** 1.6 + 6 * band(n, 2, 14)) / SR
    pulse = np.exp(-(phase % 1.0) * 5.0)
    rasp = band(n, 260 + 60 * k, 2400) * pulse + band(n, 90, 320) * pulse * 0.9
    save("guardian_windup_0%d" % (k + 1), rasp * np.minimum(t / 0.04, 1) * (0.35 + 0.65 * u) * np.clip((0.5 - t) / 0.05, 0, 1), 0.6)
print("ok")
