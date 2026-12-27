"""Синтез звуков Мраколайца: шёпот-вздох, крик тревоги, удар-поглощение.
Запуск: python tools/audio/gen_spirit_sfx.py"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "sfx", "spirit"))
rng = np.random.default_rng(11)


def noise(sec, lo, hi):
    n = int(SR * sec)
    f = np.fft.rfft(rng.standard_normal(n))
    fr = np.fft.rfftfreq(n, 1 / SR)
    f *= 1 / (1 + (lo / np.maximum(fr, 1)) ** 4) / (1 + (fr / hi) ** 4)
    x = np.fft.irfft(f, n)
    return x / np.abs(x).max()


def tone(freq):
    return np.sin(2 * np.pi * np.cumsum(freq) / SR)


def save(name, x, peak):
    x = x / np.abs(x).max() * peak
    n = int(SR * 0.02)
    x[-n:] *= np.linspace(1, 0, n)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


os.makedirs(OUT, exist_ok=True)
for k in range(2):  # шёпот: два вздоха с дрожью
    d = 1.5
    x = np.arange(int(SR * d)) / SR
    env = np.sin(np.pi * np.clip(x / d, 0, 1)) ** 2 * (0.6 + 0.4 * np.sin(2 * np.pi * (4.5 + k) * x))
    f = 95 + 12 * k + 9 * np.sin(2 * np.pi * 0.8 * x)
    save(f"spirit_whisper_{k + 1:02d}", noise(d, 500, 1700 + 400 * k) * env + 0.35 * tone(f) * env, 0.5)
d = 0.95  # тревога: диссонанс взлетает вверх
x = np.arange(int(SR * d)) / SR
f = 260 + 620 * (x / d) ** 0.45 + 14 * np.sin(2 * np.pi * 17 * x)
env = np.minimum(x / 0.03, 1) * np.exp(-x * 2.6)
save("spirit_notice", (np.tanh(2.2 * (tone(f) + 0.8 * tone(f * 1.06) + 0.5 * tone(f * 0.5))) + 0.6 * noise(d, 900, 4200)) * env, 0.75)
d = 1.2  # поглощение: всасывание и низкий удар
x = np.arange(int(SR * d)) / SR
rise = np.where(x < 0.28, (x / 0.28) ** 3, 0)
hit = np.where(x >= 0.28, np.exp(-(x - 0.28) * 5), 0)
low = tone(np.where(x < 0.28, 90, 42 + 80 * np.exp(-np.clip(x - 0.28, 0, None) * 14)))
save("spirit_kill", noise(d, 300, 2600) * (rise * 0.8 + hit * 0.35) + low * hit * 1.4, 0.85)
print(os.listdir(OUT))
