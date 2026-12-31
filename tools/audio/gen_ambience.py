"""Фон локаций: петли-подложки и отдельные звуки природы. Нужны numpy и ffmpeg.

  python tools/audio/gen_ambience.py [имя ...]

Птицы, сова, шелест листвы и вода вырезаны из записей в assets/audio, ветер, сверчки,
капли и лягушки синтезированы. Петли собираются по кругу, поэтому стыка в них нет.
Уровни 3–10: вой ветра, скрипы, молот и щелчки — из записей, остальное синтез.
Послушать все уровни подряд — tools/audio/ambience_preview.py.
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
HOWL = "mixkit-wind-howl-exterior-1276.mp3"
HAMMER = "Iron - Thick - HIT - Hammer.wav"

BED_LUFS = -26.0 # все петли одной громкости, поэтому в таблице уровня цифры сравнимы
SPOT_PEAK = 0.5

# Удачные отрезки записей, секунды
BIRDS = [(3.35, 6.1), (11.3, 13.85), (16.1, 18.9), (22.2, 24.9), (33.3, 35.75), (38.3, 41.45), (56.1, 57.45), (61.9, 65.25)]
OWLS = [(0.0, 1.2), (4.9, 6.65), (16.1, 18.0), (19.75, 21.4), (44.45, 45.85)]
RUSTLE = (21.0, 31.0)


def read(name):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(AUDIO / name), "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).astype(np.float64)


def write(name, x, quality=4):
    OUT.mkdir(parents=True, exist_ok=True)
    channels = 1 if x.ndim == 1 else 2
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(channels), "-i", "-", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", str(quality), str(OUT / f"{name}.ogg")], input=x.astype(np.float32).tobytes(), check=True)
    print("%-14s %6.2f s  peak %.2f  rms %.1f" % (name, len(x) / SR, abs(x).max(), 20 * np.log10(x.std())))


def lufs(x):
    log = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-af", "ebur128", "-f", "null", "-"], input=x.astype(np.float32).tobytes(), capture_output=True, check=True).stderr.decode()
    return float(log[log.rindex("I:") + 2:].split()[0])


def bed(name, x, quality=4):
    x = x * 10 ** ((BED_LUFS - lufs(x)) / 20)
    write(name, np.clip(x, -0.95, 0.95), quality)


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


# --- Уровни 3–10 и бонусы ---


# Звук в петлю: хвост за концом попадает в её начало
def put(y, at, x, pan=0.5, gain=1.0):
    index = (int(at * SR) + np.arange(len(x))) % len(y)
    np.add.at(y[:, 0], index, x * gain * np.cos(pan * np.pi / 2))
    np.add.at(y[:, 1], index, x * gain * np.sin(pan * np.pi / 2))


# Эхо большого зала для петли, замкнутое по кругу
def hall(rng, y, seconds, gain, lo=200, hi=3500):
    n = len(y)
    m = int(seconds * SR)
    ir = np.zeros((n, 2))
    ir[:m] = rng.standard_normal((m, 2)) * np.exp(-np.arange(m) / m * 6)[:, None]
    ir = band(ir, lo, hi)
    ir /= np.sqrt((ir ** 2).sum(0))
    return y + gain * np.fft.irfft(np.fft.rfft(y, axis=0) * np.fft.rfft(ir, axis=0), n, axis=0)


# Фаза тона, который плавает на depth Гц и сходится на стыке петли
def tone_phase(rng, seconds, freq, depth, period):
    n = int(seconds * SR)
    wobble = drift(rng, seconds, period)
    wobble -= wobble.mean()
    return 2 * np.pi * (round(freq * seconds) / seconds * np.arange(n) / SR + np.cumsum(wobble) * 2 * depth / SR)


# Свист ветра в щелях: узкие полосы шума, каждая дышит сама по себе
def whistle(rng, noise, seconds, notes, period, power=2.5):
    y = np.zeros_like(noise)
    for freq in notes:
        x = band(noise, freq * 0.97, freq * 1.03, 40)
        pan = rng.uniform(0.25, 0.75)
        y += x / x.std() * (drift(rng, seconds, period) ** power)[:, None] * [np.cos(pan * np.pi / 2), np.sin(pan * np.pi / 2)]
    return y


def resample(x, speed):
    return np.interp(np.arange(0, len(x) - 1, speed), np.arange(len(x)), x)


def trim(x, level=0.02):
    loud = np.nonzero(abs(x) > level * abs(x).max())[0]
    return x[loud[0]:loud[-1] + 1]


def wind_high():
    bed("wind_high", loop(band(cut(read(HOWL), 0.6, 30.6), 110, 5000), 27.0, 3.0))


def hive_hum():
    rng = np.random.default_rng(31)
    seconds = 36.0
    y = np.zeros((int(seconds * SR), 2))
    for _ in range(14):
        phase = tone_phase(rng, seconds, rng.uniform(150, 235), 9, 0.5)
        x = sum(np.sin(phase * h + h) / h ** 0.8 for h in range(1, 7)) * drift(rng, seconds, 3.0) ** 2
        put(y, 0, x, rng.uniform(0.1, 0.9))
    bed("hive_hum", hall(rng, band(y, 140, 1100), 1.2, 0.5))


def lava():
    rng = np.random.default_rng(41)
    seconds = 40.0
    n = int(seconds * SR)
    noise = pink(rng, n)
    rumble = band(noise, 45, 170)
    y = rumble / rumble.std() * (0.6 + 0.4 * drift(rng, seconds, 5.0))[:, None]
    boil = band(noise, 160, 520)
    y += 0.35 * boil / boil.std() * (drift(rng, seconds, 1.1) ** 2)[:, None]
    at = 0.0
    while at < seconds: # густые пузыри вдали
        put(y, at, blop(rng, rng.uniform(75, 190), rng.uniform(0.12, 0.25)), rng.uniform(0.1, 0.9), rng.uniform(0.4, 1.6))
        at += rng.uniform(0.08, 0.6)
    crackle = np.zeros((n, 2))
    for at in rng.uniform(0, seconds, 260):
        t = np.arange(int(0.012 * SR)) / SR
        put(crackle, at, rng.standard_normal(len(t)) * np.exp(-t * 500), rng.random(), rng.uniform(0.1, 1.0) ** 2)
    bed("lava", y + 0.9 * band(crackle, 900, 6000))


# Пузырь в густой лаве: низкий тон, который подскакивает и лопается
def blop(rng, freq, seconds):
    n = int(seconds * SR)
    k = np.arange(n) / n
    phase = 2 * np.pi * np.cumsum(freq * (1 + 1.4 * k ** 3)) / SR
    return (np.sin(phase) + 0.3 * np.sin(2 * phase)) * np.sin(np.pi * k ** 1.6) ** 1.3


def blizzard():
    rng = np.random.default_rng(51)
    seconds = 48.0
    noise = pink(rng, int(seconds * SR))
    gust = (0.7 * drift(rng, seconds, 6.5) + 0.3 * drift(rng, seconds, 1.7))[:, None]
    y = band(noise, 100, 450) * (0.3 + 0.7 * gust) + 1.3 * band(noise, 400, 1800) * gust ** 2
    snow = band(noise, 2500, 9000)
    y += 0.16 * snow / snow.std() * np.roll(gust, int(0.3 * SR), axis=0) ** 2.5
    y += 0.16 * whistle(rng, noise, seconds, (430, 545, 690, 870), 4.0) * (0.3 + gust)
    bed("blizzard", y)


def wind_hollow():
    rng = np.random.default_rng(81)
    seconds = 48.0
    noise = pink(rng, int(seconds * SR))
    y = band(noise, 90, 380) * (0.45 + 0.55 * drift(rng, seconds, 8.0))[:, None]
    y += 0.4 * band(noise, 380, 1300) * (drift(rng, seconds, 6.0) ** 2)[:, None]
    y += 0.22 * whistle(rng, noise, seconds, (196, 294, 392, 466), 7.0)
    bed("wind_hollow", hall(rng, y, 2.0, 0.5))


def cave():
    rng = np.random.default_rng(71)
    seconds = 44.0
    n = int(seconds * SR)
    air = band(pink(rng, n), 70, 330)
    air = air / air.std() * (0.7 + 0.3 * drift(rng, seconds, 7.0))[:, None]
    drops = np.zeros((n, 2))
    for at in rng.uniform(0, seconds, 34):
        put(drops, at, bubble(rng, rng.uniform(700, 1900), 0.09), rng.random(), rng.uniform(0.2, 1.0) ** 1.5)
    bed("cave", 0.2 * air + 0.9 * hall(rng, drops, 3.5, 1.6, 300, 3000))


def clockwork():
    rng = np.random.default_rng(91)
    seconds = 36.0
    n = int(seconds * SR)
    click = trim(read("metalClick.ogg").mean(1))[:int(0.12 * SR)]
    latch = trim(read("metalLatch.ogg").mean(1))[:int(0.2 * SR)]
    click, latch = click / abs(click).max(), latch / abs(latch).max()
    y = np.zeros((n, 2))
    # Трое часов идут вразнобой: темп свой у каждых, но в петле целое число ударов
    for count, source, speed, pan, gain in ((38, click, 0.8, 0.3, 0.8), (54, click, 1.25, 0.75, 0.45), (21, latch, 0.6, 0.55, 0.7)):
        for i in range(count):
            swing = 0.06 * (i % 2)
            put(y, (i + swing) * seconds / count, resample(source, speed * (1 + 0.08 * (i % 2))), pan, gain * rng.uniform(0.8, 1.0))
    # Большая шестерня: зубья трутся с медленным нажимом
    teeth = round(11 * seconds)
    press = drift(rng, seconds, 3.0) ** 2
    for i in range(teeth):
        at = i / teeth * seconds
        put(y, at, resample(latch, 0.42)[:int(0.09 * SR)], 0.4, 0.22 * press[int(at * SR)])
    motor = band(pink(rng, n), 60, 260)
    hum = sum(np.sin(tone_phase(rng, seconds, f, 0.4, 4.0)) * g for f, g in ((98, 1.0), (147, 0.5), (196, 0.35)))
    y = hall(rng, band(y, 180, 7000), 1.6, 0.6)
    bed("clockwork", y / y.std() * 0.1 + 0.05 * motor / motor.std() + 0.03 * hum[:, None])


def heart_hum():
    rng = np.random.default_rng(101)
    seconds = 40.0
    n = int(seconds * SR)
    y = np.zeros((n, 2))
    for freq, gain in ((55, 1.0), (82.5, 0.7), (110, 0.8), (110.6, 0.6), (165, 0.4), (220, 0.22), (330, 0.08)):
        put(y, 0, np.sin(tone_phase(rng, seconds, freq, 0.25, 5.0)) * (0.4 + 0.6 * drift(rng, seconds, 6.0)), rng.uniform(0.3, 0.7), gain)
    t = np.arange(int(0.5 * SR)) / SR
    for i in range(10): # медленный двойной удар Сердца
        for late, gain in ((0.0, 2.2), (0.42, 1.4)):
            beat = np.sin(2 * np.pi * (58 * t + 3.0 * (1 - np.exp(-t * 18)))) * np.exp(-t * 9) * np.minimum(t / 0.02, 1)
            put(y, i * seconds / 10 + late, beat, 0.5, gain)
    bed("heart_hum", hall(rng, y, 2.5, 0.4, 60, 900), 9) # на чистом низком тоне слышен даже шорох сжатия у стыка


# Дальний хор без слов: стоячее созвучие, голоса всплывают и тонут. Мелодии нет
def voices():
    rng = np.random.default_rng(103)
    seconds = 48.0
    n = int(seconds * SR)
    y = np.zeros((n, 2))
    for freq in (165, 220, 247, 330, 392, 440):
        for _ in range(3):
            phase = tone_phase(rng, seconds, freq * rng.uniform(0.994, 1.006), 2.2, 0.35)
            x = sum(np.sin(phase * h + 1.7 * h) / h for h in range(1, 13) if freq * h < 4000)
            x = band(x, 330, 720, 6) + 0.35 * band(x, 900, 1250, 8) + 0.06 * band(x, 2300, 2900, 8)
            put(y, 0, x * np.clip(drift(rng, seconds, 6.0) * 1.7 - 0.7, 0, 1) ** 1.3, rng.uniform(0.15, 0.85), (220 / freq) ** 0.6)
    breath = band(pink(rng, n), 500, 1400)
    y += 0.05 * y.std() * breath / breath.std()
    bed("voices", 0.35 * y + hall(rng, y, 4.5, 1.2, 200, 2200) - y)


def meadow():
    rng = np.random.default_rng(121)
    seconds = 32.0
    n = int(seconds * SR)
    y = np.zeros((n, 2))
    source = band(rng.standard_normal((n, 1)), 4500, 8500, 8)[:, 0]
    for _ in range(9): # кузнечики стрекочут короткими очередями
        rate, pan, near = rng.uniform(13, 19), rng.uniform(0.05, 0.95), rng.uniform(0.2, 1.0)
        at = rng.uniform(0, 3)
        while at < seconds:
            m = int(rng.uniform(0.5, 1.6) * SR)
            k = np.arange(m)
            saw = 1 - (k * rate / SR) % 1
            start = rng.integers(0, n - m)
            put(y, at, source[start:start + m] * saw ** 2 * np.sin(np.pi * k / m) ** 0.6, pan, near)
            at += m / SR + rng.uniform(0.6, 4.0)
    grass = band(pink(rng, n), 500, 3000) * (0.3 + 0.7 * drift(rng, seconds, 5.0))[:, None]
    bed("meadow", y / y.std() + 0.6 * grass / grass.std())


def creaks():
    rng = np.random.default_rng(32)
    for i, (name, speed) in enumerate((("creak1", 0.42), ("creak2", 0.5), ("creak3", 0.3), ("creak2", 0.36))):
        x = resample(read(f"{name}.ogg").mean(1), speed)
        spot(f"creak_{i + 1}", room(band(x, 90, 3500), 0.9, 0.35, rng))


def lava_pops():
    rng = np.random.default_rng(42)
    for i in range(4):
        x = np.zeros(int(0.9 * SR))
        at = 0
        for _ in range(rng.integers(1, 4)):
            b = blop(rng, rng.uniform(95, 210), rng.uniform(0.13, 0.26))
            x[at:at + len(b)] += b * rng.uniform(0.6, 1.0)
            t = np.arange(int(0.09 * SR)) / SR # брызги, когда плёнка рвётся
            end = at + len(b) - int(0.02 * SR)
            splat = band(rng.standard_normal(len(t)), 300, 2400) * np.exp(-t * 45)
            x[end:end + len(t)] += 0.5 * splat / abs(splat).max()
            at += int(rng.uniform(0.14, 0.24) * SR)
        spot(f"lava_pop_{i + 1}", room(x, 0.6, 0.3, rng), fade_in=0.005)


# Молот вдали: верх съеден расстоянием, остаётся звон и эхо цеха
def anvils():
    rng = np.random.default_rng(43)
    x = read(HAMMER).mean(1)
    hits = [cut(x, a, a + 1.4) for a in (1.80, 3.59, 5.35, 7.02, 8.69)]
    for i, order in enumerate(((0, 1), (2, 3, 4), (1, 4))):
        y = np.zeros(int((len(order) * 0.95 + 0.6) * SR))
        for k, hit in enumerate(order):
            at = int(k * 0.95 * SR)
            y[at:at + len(hits[hit])] += hits[hit][:len(y) - at] * (0.75 + 0.25 * (k % 2 == 0))
        spot(f"anvil_{i + 1}", room(band(y, 180, 2300), 2.6, 0.9, rng), fade_in=0.002, fade_out=0.6)


def ice_cracks():
    rng = np.random.default_rng(52)
    for i in range(4):
        x = np.zeros(int(0.9 * SR))
        at = 0.0
        for k in range(rng.integers(5, 11)): # трещина бежит: щелчки со стеклянным писком
            t = np.arange(int(0.06 * SR)) / SR
            f = rng.uniform(1100, 3200)
            snap = rng.standard_normal(len(t)) * np.exp(-t * 260) + 0.7 * np.sin(2 * np.pi * (f * t - f * 2.2 * t ** 2)) * np.exp(-t * 75)
            start = int(at * SR)
            x[start:start + len(t)] += snap * rng.uniform(0.3, 1.0)
            at = min(at + rng.exponential(0.06), 0.8)
        t = np.arange(int(0.35 * SR)) / SR
        x[:len(t)] += 1.2 * np.sin(2 * np.pi * (170 * t - 90 * t ** 2)) * np.exp(-t * 14)
        spot(f"ice_crack_{i + 1}", room(band(x, 100, 6000), 1.8, 0.6, rng), fade_in=0.001, fade_out=0.4)


# Стеклянный звон: негармонические обертоны бруска
def glassy(freq, seconds, decay):
    t = np.arange(int(seconds * SR)) / SR
    y = sum(g * np.sin(2 * np.pi * freq * k * t) * np.exp(-t * decay * k ** 0.7) for k, g in ((1, 1.0), (1.004, 0.6), (2.76, 0.35), (5.4, 0.12)))
    return y * np.minimum(t / 0.004, 1)


def crystals():
    rng = np.random.default_rng(72)
    for i in range(5):
        x = np.zeros(int(2.2 * SR))
        for k in range(rng.integers(1, 4)):
            y = glassy(rng.choice([880, 988, 1175, 1319, 1568, 1760]), 1.6, 3.2)
            at = int(k * rng.uniform(0.12, 0.2) * SR)
            x[at:at + len(y)] += y * 0.7 ** k
        spot(f"crystal_{i + 1}", room(x, 3.0, 0.7, rng), fade_in=0.002, fade_out=0.8)


def puffs():
    rng = np.random.default_rng(62)
    for i in range(4):
        n = int(rng.uniform(0.45, 0.7) * SR)
        k = np.arange(n) / n
        noise = rng.standard_normal(n)
        soft = band(noise, 160, 900) * np.minimum(k / 0.06, 1) * (1 - k) ** 3
        dust = band(noise, 1500, 5000) * np.minimum(k / 0.2, 1) * (1 - k) ** 2
        body = np.sin(2 * np.pi * np.cumsum(170 - 80 * k) / SR) * np.exp(-k * 11) * np.minimum(k / 0.03, 1)
        spot(f"puff_{i + 1}", soft / abs(soft).max() + 0.25 * dust / abs(dust).max() + 0.5 * body, fade_in=0.01)


def cave_drips():
    rng = np.random.default_rng(73)
    for i in range(5):
        x = read(f"ambience/drip_{i + 1}.ogg").mean(1)
        y = np.pad(x, (0, int(1.1 * SR)))
        for k in range(1, 4): # отдельные отражения от дальних стен
            at = int(k * 0.29 * SR)
            far = band(x, 300, 3000 / k)
            y[at:at + len(x)] += far * 0.5 ** k
        spot(f"cave_drip_{i + 1}", room(y, 3.0, 0.7, rng), fade_in=0.001, fade_out=0.8)


def bells():
    rng = np.random.default_rng(82)
    t = np.arange(int(3.5 * SR)) / SR
    for i, freq in enumerate((523, 466, 392)):
        x = sum(g * np.sin(2 * np.pi * freq * k * t + k) * np.exp(-t * d) for k, g, d in
            ((0.5, 0.35, 0.9), (1, 0.8, 1.2), (1.19, 0.45, 1.7), (1.5, 0.2, 2.2), (2.0, 0.5, 2.0), (2.74, 0.18, 3.5), (4.1, 0.08, 6.0)))
        x *= np.minimum(t / 0.006, 1)
        y = x + 0.45 * np.pad(x, (int(1.3 * SR), 0))[:len(x)] # язык качнулся ещё раз
        spot(f"bell_{i + 1}", room(band(y, 150, 2600), 2.5, 0.9, rng), fade_in=0.004, fade_out=1.5)


# Качели: вперёд повыше, назад пониже
def swings():
    rng = np.random.default_rng(83)
    source = read("creak1.ogg").mean(1), read("creak3.ogg").mean(1)
    for i in range(3):
        y = np.zeros(int(4.2 * SR))
        for k in range(4 - i % 2):
            x = resample(source[(i + k) % 2], (0.95 if k % 2 == 0 else 0.72) * rng.uniform(0.96, 1.04))
            at = int((k * 0.95 + 0.05) * SR)
            x = x[:len(y) - at]
            y[at:at + len(x)] += x / abs(x).max() * 0.82 ** k
        spot(f"swing_{i + 1}", room(band(y, 350, 4500), 1.5, 0.4, rng))


def steams():
    rng = np.random.default_rng(92)
    for i in range(4):
        n = int(rng.uniform(0.7, 1.8) * SR)
        k = np.arange(n) / n
        x = band(rng.standard_normal(n), 1400, 8000, 3) * np.minimum(k / 0.04, 1) * (1 - k) ** 1.5
        spot(f"steam_{i + 1}", room(x, 0.8, 0.3, rng), fade_in=0.01)


def gears():
    rng = np.random.default_rng(93)
    latch = trim(read("metalLatch.ogg").mean(1))
    pots = [trim(read(f"metalPot{k}.ogg").mean(1)) for k in (1, 2, 3)]
    for i in range(4):
        y = np.zeros(int(2.4 * SR))
        at = 0.0
        for k in range(rng.integers(5, 10)): # храповик замедляется и заедает
            x = resample(latch, rng.uniform(0.5, 0.6))
            start = int(at * SR)
            y[start:start + len(x)] += x / abs(x).max() * 0.6
            at += 0.07 * 1.13 ** k
        x = resample(pots[i % 3], 0.45)[:len(y) - int(at * SR)]
        start = int(at * SR)
        y[start:start + len(x)] += x / abs(x).max()
        spot(f"gear_{i + 1}", room(band(y, 120, 4500), 1.6, 0.5, rng), fade_in=0.002, fade_out=0.5)


def bees():
    rng = np.random.default_rng(122)
    for i in range(3):
        seconds = rng.uniform(1.8, 2.8)
        phase = tone_phase(rng, seconds, rng.uniform(165, 215), 12, 0.3)
        k = np.arange(len(phase)) / len(phase)
        x = sum(np.sin(phase * h + h) / h ** 0.7 for h in range(1, 9)) * np.sin(np.pi * k) ** 2
        spot(f"bee_{i + 1}", band(x, 150, 2200))


MAKERS = [wind_leaves, forest_birds, crickets, water_lap, birds, owls, laps, drips, frogs,
    wind_high, hive_hum, lava, blizzard, wind_hollow, cave, clockwork, heart_hum, voices, meadow,
    creaks, lava_pops, anvils, ice_cracks, crystals, puffs, cave_drips, bells, swings, steams, gears, bees]

if __name__ == "__main__":
    wanted = sys.argv[1:]
    for maker in MAKERS:
        if not wanted or maker.__name__ in wanted:
            maker()
