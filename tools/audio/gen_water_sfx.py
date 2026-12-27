"""Синтез звуков воды и осыпающихся камней: плеск, «бульк», укус пираньи, камни.
Запуск: python tools/audio/gen_water_sfx.py"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "sfx", "water"))
rng = np.random.default_rng(7)


def t(sec):
    return np.arange(int(SR * sec)) / SR


def noise(sec, lo, hi):
    n = int(SR * sec)
    f = np.fft.rfft(rng.standard_normal(n))
    fr = np.fft.rfftfreq(n, 1 / SR)
    f *= 1 / (1 + (lo / np.maximum(fr, 1)) ** 4) / (1 + (fr / hi) ** 4)
    x = np.fft.irfft(f, n)
    return x / np.abs(x).max()


def chirp(sec, f0, f1, decay):
    x = t(sec)
    f = f0 + (f1 - f0) * (x / sec) ** 0.6
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-x * decay) * np.minimum(x / 0.004, 1)


def put(dst, src, at, gain=1.0):
    i = int(at * SR)
    n = min(len(src), len(dst) - i)
    dst[i:i + n] += src[:n] * gain


def save(name, x, peak):
    x = x / np.abs(x).max() * peak
    fade = int(SR * 0.01)
    x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


os.makedirs(OUT, exist_ok=True)
for k in range(3):  # плеск: шлепок + брызги + пузыри
    x = np.zeros(int(SR * 0.7))
    a = t(0.7)
    put(x, noise(0.7, 500, 5200 + 900 * k) * np.exp(-a * 9) * np.minimum(a / 0.008, 1), 0)
    put(x, noise(0.25, 90, 420) * np.exp(-t(0.25) * 20), 0, 0.8)
    for _ in range(6):
        f = rng.uniform(500, 1300)
        put(x, chirp(0.07, f, f * 1.7, 45), rng.uniform(0.08, 0.45), 0.22)
    save(f"splash_0{k + 1}", x, 0.7)

x = np.zeros(int(SR * 0.45))  # «бульк» вниз
put(x, chirp(0.16, 170, 520, 14), 0)
put(x, chirp(0.09, 420, 900, 30), 0.17, 0.5)
put(x, chirp(0.07, 600, 1200, 40), 0.27, 0.28)
save("bulk_down", x, 0.75)
x = np.zeros(int(SR * 0.4))  # «бульк» вверх, выныривание
put(x, chirp(0.12, 300, 950, 18), 0)
put(x, noise(0.3, 900, 5000) * np.exp(-t(0.3) * 16), 0.05, 0.35)
save("bulk_up", x, 0.65)

for k in range(3):  # укус: щелчок зубов + короткий хруст
    x = np.zeros(int(SR * 0.16))
    put(x, noise(0.03, 1500, 7000) * np.exp(-t(0.03) * 160), 0)
    put(x, chirp(0.08, 330 + 50 * k, 130, 50), 0, 0.9)
    put(x, noise(0.05, 700, 3200) * np.exp(-t(0.05) * 90), 0.025, 0.6)
    save(f"chomp_0{k + 1}", x, 0.7)

x = np.zeros(int(SR * 1.0))  # камни осыпаются
put(x, noise(0.35, 60, 500) * np.exp(-t(0.35) * 12), 0, 1.0)
for _ in range(34):
    f = rng.uniform(500, 2200)
    put(x, noise(0.05, f, f * 2.2) * np.exp(-t(0.05) * 90), 0.75 * rng.random() ** 1.8, rng.uniform(0.15, 0.6))
save("stone_crumble", x, 0.75)
x = np.zeros(int(SR * 0.6))  # предупреждение: мелкий дробный стук
for i in range(9):
    f = rng.uniform(900, 1700)
    put(x, noise(0.03, f, f * 2) * np.exp(-t(0.03) * 140), i * 0.062, 0.4 + i * 0.07)
save("stone_rattle", x, 0.5)
print("ok", sorted(os.listdir(OUT)))
