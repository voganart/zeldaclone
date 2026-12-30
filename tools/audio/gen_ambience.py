"""Фон локаций: петли-подложки и отдельные звуки природы. Нужны numpy и ffmpeg.

  python tools/audio/gen_ambience.py [имя ...]

Птицы, сова, шелест листвы и вода вырезаны из записей в assets/audio, ветер, сверчки,
капли и лягушки синтезированы. Петли собираются по кругу, поэтому стыка в них нет.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
AUDIO = ROOT / "assets" / "audio"
OUT = AUDIO / "ambience"
SR = 44100
FOREST = "AMBForst_Spring Afternoon.wav"
NIGHT = "BIRDPrey_Spring Night Deciduous Fores.wav"
BROOK = "WATRFlow_Babbling Brook, Snow.mp3"

BED_LUFS = -26.0 # все петли одной громкости, поэтому в таблице уровня цифры сравнимы
SPOT_PEAK = 0.5

# Удачные отрезки записей, секунды
BIRDS = [(3.35, 6.1), (11.3, 13.85), (16.1, 18.9), (22.2, 24.9), (33.3, 35.75), (38.3, 41.45), (56.1, 57.45), (61.9, 65.25)]
OWLS = [(0.0, 1.2), (4.9, 6.65), (16.1, 18.0), (19.75, 21.4), (44.45, 45.85)]
RUSTLE = (21.0, 31.0)


def read(name):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(AUDIO / name), "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)


def write(name, x):
    OUT.mkdir(parents=True, exist_ok=True)
    channels = 1 if x.ndim == 1 else 2
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(channels), "-i", "-", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "4", str(OUT / f"{name}.ogg")], input=x.astype(np.float32).tobytes(), check=True)
    print("%-14s %6.2f s  peak %.2f  rms %.1f" % (name, len(x) / SR, abs(x).max(), 20 * np.log10(x.std())))


def lufs(x):
    log = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-af", "ebur128", "-f", "null", "-"], input=x.astype(np.float32).tobytes(), capture_output=True, check=True).stderr.decode()
    return float(log[log.rindex("I:") + 2:].split()[0])


def bed(name, x):
    x = x * 10 ** ((BED_LUFS - lufs(x)) / 20)
    write(name, np.clip(x, -0.95, 0.95))


def spot(name, x, peak=SPOT_PEAK, fade_in=0.03, fade_out=0.15):
    x = x.copy()
    a, b = int(fade_in * SR), int(fade_out * SR)
    x[:a] *= np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    x[-b:] *= np.cos(np.linspace(0, np.pi / 2, b)) ** 2
    write(name, x * peak / abs(x).max())


# Фильтр через спектр замкнут по кругу и не ломает стык петли
def band(x, lo, hi, slope=4):
    fr = np.fft.rfftfreq(len(x), 1 / SR)
    gain = 1 / (1 + (lo / np.maximum(fr, 0.01)) ** slope) / (1 + (fr / hi) ** slope)
    return np.fft.irfft((np.fft.rfft(x, axis=0).T * gain).T, len(x), axis=0)


def cut(x, a, b):
    return x[int(a * SR):int(b * SR)]


# Хвост после конца петли вливается в её начало
def loop(x, seconds, fade):
    n, f = int(seconds * SR), int(fade * SR)
    y = x[:n].copy()
    k = np.linspace(0, 1, f)[:, None]
    y[:f] = x[:f] * np.sqrt(k) + x[n:n + f] * np.sqrt(1 - k)
    return y


# Плавная случайная кривая 0..1, замкнутая по кругу
def drift(rng, seconds, period):
    n = int(seconds * SR)
    points = max(3, round(seconds / period))
    at = np.arange(n) / n * points
    values = rng.random(points)
    i = at.astype(int)
    k = (1 - np.cos((at - i) * np.pi)) / 2
    return values[i] * (1 - k) + values[(i + 1) % points] * k


def pink(rng, n):
    f = np.fft.rfft(rng.standard_normal((n, 2)), axis=0)
    f /= np.sqrt(np.maximum(np.arange(len(f)), 1))[:, None]
    x = np.fft.irfft(f, n, axis=0)
    return x / x.std()


# Бесконечная фактура: случайные куски записи внахлёст
def grains(rng, source, seconds, size, overlap=4):
    n = int(seconds * SR)
    y = np.zeros((n, 2))
    count = int(seconds / size * overlap)
    length = int(size * SR)
    window = np.sin(np.linspace(0, np.pi, length)) ** 2
    for i in range(count):
        start = rng.integers(0, len(source) - length)
        piece = source[start:start + length]
        if rng.random() < 0.5:
            piece = piece[:, ::-1]
        at = (int(i / count * n) + np.arange(length)) % n
        y[at] += piece * window[:, None]
    return y / y.std()


def flat_rustle():
    x = band(cut(read(NIGHT), *RUSTLE), 2200, 12000, 8)
    k = np.ones(int(0.8 * SR))
    level = np.sqrt(np.convolve((x ** 2).mean(1), k / len(k), "same"))
    return x / level[:, None]


def wind_leaves():
    rng = np.random.default_rng(11)
    seconds = 48.0
    n = int(seconds * SR)
    gust = 0.65 * drift(rng, seconds, 6.0) + 0.35 * drift(rng, seconds, 2.4)
    noise = pink(rng, n)
    low = band(noise, 90, 420) * (0.35 + 0.65 * gust[:, None])
    # Порыв не только громче, но и светлее
    air = band(noise, 350, 1500) * (gust[:, None] ** 2)
    side = 0.75 + 0.25 * np.stack([drift(rng, seconds, 7.0), drift(rng, seconds, 7.0)], 1)
    late = np.roll(gust, int(0.5 * SR)) # листва откликается чуть позже
    leaves = grains(rng, flat_rustle(), seconds, 0.6) * (0.12 + 0.88 * late[:, None] ** 2.2)
    bed("wind_leaves", low * side + 0.9 * air * side[:, ::-1] + 0.16 * leaves)


def forest_birds():
    x = band(cut(read(FOREST), 20.0, 88.0), 1300, 9000, 6)
    # Близкие птицы приглушены: их голоса звучат отдельно, а петля остаётся дальним хором
    k = np.ones(int(0.12 * SR))
    level = np.sqrt(np.convolve((x ** 2).mean(1), k / len(k), "same")) + 1e-6
    gain = np.minimum(1.0, (10 ** (-46 / 20) / level) ** 0.75)
    x = x * gain[:, None]
    bed("forest_birds", loop(x, 64.0, 3.0))


def crickets():
    rng = np.random.default_rng(5)
    seconds = 32.0
    n = int(seconds * SR)
    y = np.zeros((n, 2))
    t = np.arange(int(0.022 * SR)) / SR
    for k in range(7):
        freq = rng.uniform(3900, 4900)
        rate = round(rng.uniform(1.3, 2.3) * seconds) / seconds # целое число трелей в петле
        pulses, step = rng.integers(3, 6), rng.uniform(0.032, 0.042)
        near = rng.uniform(0.15, 0.55) if k else 0.7
        pan = rng.uniform(0.1, 0.9)
        shape = np.sin(np.pi * t / t[-1]) ** 1.5
        active = drift(rng, seconds, 5.0) # поёт не всё время
        for c in range(round(rate * seconds)):
            start = c / rate + rng.uniform(-0.02, 0.02)
            loud = np.clip((active[int(start * SR) % n] - 0.3) * 3, 0, 1) * near
            if loud <= 0:
                continue
            for p in range(pulses):
                tone = np.sin(2 * np.pi * (freq * t - 2500 * t ** 2)) * shape * loud * (0.55 + 0.45 * p / pulses)
                at = (int((start + p * step) * SR) + np.arange(len(t))) % n
                np.add.at(y[:, 0], at, tone * np.cos(pan * np.pi / 2))
                np.add.at(y[:, 1], at, tone * np.sin(pan * np.pi / 2))
    # Дальний хор: узкая полоса с мелкой дрожью
    far = band(pink(rng, n), 2500, 3300, 12)
    tremble = 0.6 + 0.4 * np.sin(2 * np.pi * round(21 * seconds) / seconds * np.arange(n) / SR)
    far *= (tremble * (0.5 + 0.5 * drift(rng, seconds, 6.0)))[:, None]
    wet = sum(np.roll(y[:, ::-1], int(d * SR), axis=0) * g for d, g in ((0.031, 0.25), (0.067, 0.18), (0.113, 0.12)))
    bed("crickets", band(y + wet, 1500, 7000) + 0.05 * far / far.std())


def water_lap():
    rng = np.random.default_rng(3)
    seconds = 40.0
    n = int(seconds * SR)
    brook = read(BROOK)
    calm = band(grains(rng, brook, seconds, 1.6), 150, 2200)
    y = calm / calm.std() * (0.10 + 0.08 * drift(rng, seconds, 5.0))[:, None]
    bright = band(brook, 350, 5000)
    bright /= bright.std()
    at = 0.0
    while at < seconds: # волна шлёпает о камень и откатывается
        y_wave = lap(rng, bright, rng.uniform(0.9, 1.7)) * rng.uniform(0.25, 0.7)
        index = (int(at * SR) + np.arange(len(y_wave))) % n
        pan = rng.uniform(0.2, 0.8)
        np.add.at(y[:, 0], index, y_wave * np.cos(pan * np.pi / 2))
        np.add.at(y[:, 1], index, y_wave * np.sin(pan * np.pi / 2))
        at += rng.uniform(0.7, 2.2)
    bed("water_lap", y)


def bubble(rng, freq, seconds=0.06):
    t = np.arange(int(seconds * SR)) / SR
    return np.sin(2 * np.pi * freq * (t + 5 * t ** 2)) * np.exp(-t * 55) * np.minimum(t / 0.002, 1)


def lap(rng, source, seconds):
    n = int(seconds * SR)
    start = rng.integers(0, len(source) - n)
    k = np.arange(n) / n
    y = source[start:start + n].mean(1) * np.minimum(k / 0.18, 1) ** 1.5 * np.maximum(1 - k, 0) ** 2.2
    for _ in range(rng.integers(2, 6)):
        b = bubble(rng, rng.uniform(380, 1100))
        at = int(rng.uniform(0.1, 0.65) * n)
        m = min(len(b), n - at)
        y[at:at + m] += b[:m] * rng.uniform(0.3, 1.1)
    return y


def laps():
    rng = np.random.default_rng(21)
    source = band(read(BROOK), 300, 5000)
    source /= source.std()
    for i in range(5):
        spot(f"lap_{i + 1}", lap(rng, source, rng.uniform(1.0, 1.8)))


def room(x, seconds, gain, rng):
    tail = int(seconds * SR)
    ir = rng.standard_normal(tail) * np.exp(-np.arange(tail) / tail * 6)
    ir = band(ir, 400, 4000)
    size = len(x) + tail
    wet = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir / np.sqrt((ir ** 2).sum()), size), size)
    return np.pad(x, (0, tail)) + wet * gain


def drips():
    rng = np.random.default_rng(8)
    for i in range(5):
        x = np.zeros(int(0.35 * SR))
        f = rng.uniform(750, 1500)
        for at, k, g in ((0.0, 1.0, 1.0), (rng.uniform(0.07, 0.14), 1.35, 0.35)):
            t = np.arange(int(0.12 * SR)) / SR
            tone = np.sin(2 * np.pi * f * k * (t + 3.5 * t ** 2)) * np.exp(-t * 38) * np.minimum(t / 0.0015, 1)
            start = int(at * SR)
            x[start:start + len(t)] += tone * g
        spot(f"drip_{i + 1}", room(x, 0.7, 0.3, rng), fade_in=0.001)


# Кваканье: частые щелчки связок, пропущенные через два резонанса горла
def frogs():
    rng = np.random.default_rng(14)
    for i in range(4):
        base = rng.uniform(520, 760)
        calls = []
        for _ in range(rng.integers(2, 5)):
            seconds = rng.uniform(0.2, 0.32)
            n = int(seconds * SR)
            k = np.arange(n) / n
            phase = np.cumsum(62 + 26 * np.sin(k * np.pi)) / SR
            clicks = np.zeros(n)
            clicks[1:] = np.diff(np.floor(phase)) * rng.uniform(0.8, 1.0, n - 1)
            t = np.arange(int(0.05 * SR)) / SR
            throat = np.sin(2 * np.pi * base * t) * np.exp(-t * 95) + 0.55 * np.sin(2 * np.pi * base * 2.35 * t) * np.exp(-t * 130)
            y = np.convolve(clicks, throat)[:n] * np.sin(np.pi * k ** 0.7) ** 0.8
            calls += [y, np.zeros(int(rng.uniform(0.12, 0.24) * SR))]
        spot(f"frog_{i + 1}", room(np.concatenate(calls), 0.5, 0.25, rng), fade_in=0.005)


def birds():
    x = band(read(FOREST).mean(1), 1700, 9500, 8)
    for i, part in enumerate(BIRDS):
        spot(f"bird_{i + 1}", cut(x, *part), fade_in=0.08, fade_out=0.25)


def owls():
    x = band(read(NIGHT).mean(1), 420, 2400, 8)
    for i, part in enumerate(OWLS):
        spot(f"owl_{i + 1}", cut(x, *part), fade_in=0.06, fade_out=0.2)


MAKERS = [wind_leaves, forest_birds, crickets, water_lap, birds, owls, laps, drips, frogs]

if __name__ == "__main__":
    wanted = sys.argv[1:]
    for maker in MAKERS:
        if not wanted or maker.__name__ in wanted:
            maker()
