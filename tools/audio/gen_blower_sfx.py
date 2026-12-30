"""Голос Надувалы: вдох, выдох (ветер и фальшивая туба), сдувание шариком. Чистый синтез, нужен только numpy.

  python tools/audio/gen_blower_sfx.py

Длины по анимациям Blower.glb: inhale 1.40 с целиком; blow — с первого кадра blow, дуть начинает на 0.27 с;
deflate — с 1.33 с анимации blow, когда Надувалу закручивает.
"""
import wave
from pathlib import Path

import numpy as np

SR = 44100
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "sfx" / "enemies"
PEAK = 10 ** (-3 / 20)


def clock(seconds):
    return np.arange(int(round(seconds * SR))) / SR


def curve(t, *points):
    """Линия через точки (секунда, значение)"""
    return np.interp(t, [p[0] for p in points], [p[1] for p in points])


def sweep(x, freq, q):
    """Полосовой фильтр с едущей частотой"""
    low = band = 0.0
    out = np.empty(len(x))
    f = 2 * np.sin(np.pi * np.minimum(freq, 7000) / SR)
    for i in range(len(x)):
        low += f[i] * band
        band += f[i] * (x[i] - low - band / q)
        out[i] = band / q
    return out


def tone(pitch, bright, count=24):
    """Гармоники; bright (Гц) — до какой частоты они слышны, едет во времени"""
    phase = 2 * np.pi * np.cumsum(pitch) / SR
    return sum(np.sin(k * phase + 0.4 * k) / k ** 0.6 * np.exp(-(k * pitch / bright) ** 1.5) * (k * pitch < 12000) for k in range(1, count + 1))


def norm(x):
    return x / abs(x).max()


def save(name, x):
    x = x - x.mean()
    n = int(0.004 * SR)
    x[:n] *= np.linspace(0, 1, n)
    x[-3 * n:] *= np.linspace(1, 0, 3 * n)
    x = norm(x) * PEAK
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / name), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes((x * 32767).astype("<i2").tobytes())


def inhale(rng):
    t = clock(1.40)
    # три глотка воздуха, как в анимации
    gulp = curve(t, (0, 0), (0.10, 0.5), (0.36, 0.65), (0.42, 0.08), (0.56, 0.08), (0.64, 0.7), (0.90, 0.8), (0.96, 0.12), (1.06, 0.12), (1.14, 0.9), (1.33, 1.0), (1.36, 0), (1.40, 0))
    rise = curve(t, (0, 350), (0.40, 900), (0.56, 700), (0.92, 1700), (1.06, 1300), (1.36, 3200), (1.40, 3200))
    air = norm(sweep(rng.standard_normal(len(t)), rise, 2.2))
    pitch = curve(t, (0, 170), (0.40, 300), (0.56, 260), (0.92, 470), (1.06, 420), (1.36, 860), (1.40, 860)) * (1 + 0.025 * np.sin(2 * np.pi * 9 * t))
    squeak = norm(tone(pitch, pitch * 2.2, 5))
    pop = np.where(t > 1.35, np.sin(2 * np.pi * 240 * t) * np.exp(-(t - 1.35) * 90), 0)      # «ап!» — рот закрылся
    return gulp * (0.75 * air + 0.38 * squeak) + 0.5 * pop


def blow(rng):
    t = clock(1.50)
    s = 0.27
    hold = curve(t, (0, 0), (0.05, 0.10), (0.24, 0.16), (0.27, 0), (1.5, 0)) * norm(tone(curve(t, (0, 150), (0.27, 190), (1.5, 190)), 500 + 0 * t, 4))   # натужное «м-м»
    puff = np.where(t >= s, np.exp(-np.maximum(t - s, 0) * 22), 0) * norm(rng.standard_normal(len(t)))
    wind = norm(sweep(rng.standard_normal(len(t)), curve(t, (0, 500), (s, 500), (0.45, 1500), (0.95, 900), (1.33, 380), (1.5, 250)), 1.3)) * curve(t, (0, 0), (s, 0), (0.32, 1), (0.9, 0.75), (1.33, 0.35), (1.5, 0))
    # туба: вступает «бва», плывёт мимо ноты, киксует и сползает вниз
    note = curve(t, (0, 82), (0.42, 82), (0.50, 104), (0.86, 98), (0.88, 147), (0.95, 143), (0.97, 95), (1.15, 90), (1.42, 52), (1.5, 50))
    note = note * (1 + curve(t, (0, 0), (0.5, 0.01), (1.3, 0.05), (1.5, 0.05)) * np.sin(2 * np.pi * 6.5 * t))
    wah = curve(t, (0, 200), (0.42, 200), (0.56, 1300), (0.86, 800), (1.05, 1100), (1.42, 260), (1.5, 200)) * (1 + 0.25 * np.sin(2 * np.pi * 7.5 * t))   # раструб дрожит
    env = curve(t, (0, 0), (0.40, 0), (0.47, 1), (0.90, 0.85), (1.20, 0.8), (1.40, 0.35), (1.5, 0))
    lips = 1 - 0.30 * (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(note / 4) / SR))
    tuba = norm(tone(note, wah) + 0.45 * tone(note * 1.021, wah * 0.8)) * env * lips
    return np.tanh(1.4 * (0.95 * tuba + 0.42 * wind + 0.35 * puff + 0.25 * hold))


def deflate(rng):
    t = clock(1.10)
    pitch = curve(t, (0, 420), (0.12, 640), (0.55, 430), (0.85, 230), (1.02, 95), (1.10, 80)) * (1 + 0.10 * np.sin(2 * np.pi * np.cumsum(curve(t, (0, 13), (1.1, 5))) / SR))
    flap = 2 * np.pi * np.cumsum(curve(t, (0, 46), (0.6, 30), (1.1, 11))) / SR
    flutter = np.clip(0.55 + 0.75 * np.sin(flap), 0, 1)                                     # резинка хлопает
    rubber = norm(tone(pitch, pitch * 5, 14)) * flutter
    hiss = norm(sweep(rng.standard_normal(len(t)), curve(t, (0, 3800), (0.7, 2200), (1.1, 700)), 1.2)) * (0.5 + 0.5 * flutter)
    env = curve(t, (0, 0), (0.02, 1), (0.6, 0.8), (0.95, 0.45), (1.06, 0.2), (1.10, 0))
    return np.tanh(1.3 * env * (0.8 * rubber + 0.35 * hiss))


if __name__ == "__main__":
    for i, make in enumerate((inhale, blow, deflate)):
        save("blower_%s.wav" % make.__name__, make(np.random.default_rng(7 + i)))
