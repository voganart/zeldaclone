"""Звуки встреч с воспоминанием о Вабите: смех, клубок, три ноты колыбельной, огонёк, тесто, рушится дом.
Ноты берутся из Вабо и из кэша колыбельной (gen_music_sfx.py lullaby), остальное — синтез. Нужен ffmpeg.

  python tools/audio/gen_memory_sfx.py [laugh] [yarn] [three] [light] [dough] [house]
"""
import sys

import numpy as np

from gen_hands_sfx import band, load, loud, put
from gen_music_sfx import AUDIO, BOX, PIANO, SR, fade_out, generate, resample, trim, write

OUT = AUDIO / "sfx" / "vabita"


def save(name, y, level, tail=0.4):
    write(OUT / f"{name}.wav", loud(fade_out(y, tail), level), "-c:a", "pcm_s16le")


def hall(y, wet=1.0, spread=1.0):
    dry = y.copy()
    for delay, gain in ((0.07, 0.34), (0.13, 0.27), (0.21, 0.2), (0.34, 0.14), (0.47, 0.08)):
        put(y, dry, delay * spread, gain * wet)
    return y


def noise(seconds, seed, low, high):
    x = band(np.random.default_rng(seed).standard_normal(int(seconds * SR)), low, high)
    return x / abs(x).max()


def notes():
    return [load(f"sfx/vabo/vabo_0{i}.wav") for i in range(1, 9)]


def laugh():
    """Старушечье «хе-хе-хе»: придыхание, короткая гласная через форманты, высота скачет вниз. Поверх — отзвук Вабо."""
    bells = notes()
    for name, steps in (("vabita_laugh_01", [(0.0, 330, 0.8), (0.17, 372, 1.0), (0.33, 345, 0.95), (0.49, 318, 0.8), (0.66, 285, 0.6), (0.85, 262, 0.4)]),
                        ("vabita_laugh_02", [(0.0, 300, 0.8), (0.18, 350, 1.0), (0.35, 325, 0.8), (0.55, 280, 0.5)])):
        y = np.zeros(int(2.4 * SR))
        for k, (at, pitch, gain) in enumerate(steps):
            n = int(0.15 * SR)
            t = np.arange(n) / SR
            f0 = pitch * (1.06 - 0.9 * t) * (1 + 0.018 * np.sin(2 * np.pi * 31 * t))
            phase = np.cumsum(f0) / SR
            source = sum(np.sin(2 * np.pi * h * phase) / h ** 1.25 for h in range(1, 18)) + 0.25 * noise(0.15, 40 + k, 700, 5000)
            spectrum, f = np.fft.rfft(source, 2 * n), np.fft.rfftfreq(2 * n, 1 / SR)
            shape = sum(g / (1 + ((f - c) / w) ** 2) for c, w, g in ((560, 110, 1.0), (1750, 190, 0.55), (2700, 280, 0.2)))
            vowel = np.fft.irfft(spectrum * shape, 2 * n)[:n]
            vowel *= np.clip(t / 0.018, 0, 1) * np.clip((0.15 - t) / 0.085, 0, 1) ** 1.3
            breath = noise(0.06, 60 + k, 900, 4200) * np.hanning(int(0.06 * SR))
            put(y, breath, at, 0.22 * gain)
            put(y, vowel / abs(vowel).max(), at + 0.035, gain)
        put(y, resample(bells[4], -12), 0.1, 0.16)
        save(name, hall(band(y, 180, 5200), 1.2), -19.0, 0.8)


def yarn():
    """Клубок катится: мягкий шорох с оборотами, по дороге роняет ноты."""
    y = np.zeros(int(2.2 * SR))
    t = np.arange(int(1.7 * SR)) / SR
    turns = np.cumsum(9 - 3.5 * t / 1.7) / SR
    y[: len(t)] += noise(1.7, 5, 260, 1500) * (0.45 + 0.55 * np.sin(np.pi * turns) ** 2) * np.sin(np.pi * np.clip(t / 1.7, 0, 1)) ** 0.7 * 0.5
    for k, (at, i) in enumerate(((0.1, 2), (0.42, 4), (0.74, 5), (1.08, 7))):
        put(y, resample(notes()[i - 1], -5), at, 0.34 - 0.04 * k)
    save("yarn_roll", hall(y, 0.8), -21.0, 0.6)


def three():
    """Первые три ноты колыбельной — и ничего."""
    piano, box = (trim(generate("sfx", p, 3.0, 1 + s, tag=name).mean(1)) for p, s, name in ((PIANO, 1, "piano"), (BOX, 2, "box")))
    y = np.zeros(int(3.6 * SR))
    for at, note in ((0.0, 72), (1.05, 69), (1.4, 72)):
        put(y, fade_out(resample(box / abs(box).max(), note + 12 - 84), 0.3), at, 0.6)
        put(y, fade_out(resample(piano / abs(piano).max(), note - 72), 0.3), at, 0.3)
    save("lullaby_three", hall(y, 1.0), -20.0, 1.2)


def light():
    """Огонёк: взмах воздуха и россыпь нот вверх."""
    y = np.zeros(int(3.4 * SR))
    t = np.arange(int(2.6 * SR)) / SR
    y[: len(t)] += noise(2.6, 9, 900, 4200) * np.exp(-((t - 1.0) / 0.5) ** 2) * 0.13
    for at, i, semitones, gain in ((0.0, 5, -12, 0.6), (0.45, 1, 0, 0.35), (0.6, 3, 0, 0.35), (0.75, 5, 0, 0.35), (0.92, 6, 0, 0.32), (1.12, 8, 0, 0.3), (2.3, 8, -12, 0.3)):
        put(y, resample(notes()[i - 1], semitones), at, gain)
    save("light_fly", hall(y, 0.9), -21.0, 0.9)


def dough():
    """Ладони в тесто: глухой мягкий шлепок. Третий, от сердца, ниже и гуще."""
    for name, low, seconds in (("dough_press", 120, 0.3), ("dough_heart", 78, 0.55)):
        n = int(seconds * SR)
        t = np.arange(n) / SR
        body = np.sin(2 * np.pi * np.cumsum(low * (1 + 0.8 * np.exp(-t * 40))) / SR) * np.exp(-t * (18 if seconds < 0.4 else 9))
        slap = noise(seconds, 21, 250, 1300) * np.exp(-t * 34)
        y = np.zeros(int((seconds + 0.5) * SR))
        put(y, body + 0.6 * slap, 0.0, 0.9)
        if name == "dough_heart":
            put(y, resample(notes()[4], -12), 0.03, 0.3)
        save(name, hall(y, 0.5), -20.0, 0.3)


def house():
    """Дом рушится где-то в памяти: гул снизу, глухие удары и треск балок, верх срезан."""
    rng = np.random.default_rng(17)
    y = np.zeros(int(7.0 * SR))
    t = np.arange(int(6.0 * SR)) / SR
    swell = np.interp(t, [0, 0.8, 2.6, 4.2, 6.0], [0, 0.5, 1.0, 0.8, 0.0])
    y[: len(t)] += noise(6.0, 3, 28, 130) * swell * (0.8 + 0.2 * np.sin(2 * np.pi * 5.3 * t)) * 0.8
    for at in np.sort(rng.uniform(0.7, 5.2, 13)):
        d = 0.8
        x = np.arange(int(d * SR)) / SR
        f = rng.uniform(42, 70)
        thud = np.sin(2 * np.pi * np.cumsum(f * (1 + 1.4 * np.exp(-x * 30))) / SR) * np.exp(-x * 7)
        put(y, thud + 0.4 * noise(d, int(at * 1000), 90, 700) * np.exp(-x * 11), at, rng.uniform(0.4, 0.95))
        for k in range(3):
            snap = noise(0.05, int(at * 997) + k, 500, 2200) * np.exp(-np.arange(int(0.05 * SR)) / SR * 90)
            put(y, snap, max(0.0, at - 0.22 + 0.07 * k), rng.uniform(0.12, 0.3))
    save("house_fall", hall(band(y, 30, 1500), 1.1, 1.5), -19.0, 1.4)


if __name__ == "__main__":
    jobs = {"laugh": laugh, "yarn": yarn, "three": three, "light": light, "dough": dough, "house": house}
    for job in sys.argv[1:] or jobs:
        jobs[job]()
