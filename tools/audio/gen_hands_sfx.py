"""Кулаки, Вабо, сундук, кнопки меню, голос Хранителя и появление Вабиты: звуки собраны из записей в assets/audio, без генерации. Нужен ffmpeg.

  python tools/audio/gen_hands_sfx.py [fists] [vabo] [chest] [buttons] [voice] [memory]

Кулаки — глухая ткань и шлепок; прежние звонкие взмахи лежат в combat/sword_whoosh_* — это заготовка для меча.
"""
import sys
from pathlib import Path

import numpy as np

from gen_music_sfx import AUDIO, SR, fade_out, limit, read, resample, trim, write

COMBAT = AUDIO / "sfx" / "combat"
SOURCE = Path(__file__).parent / "src" # прежние, звонкие удары


def load(name):
    x = read(AUDIO / name).mean(1)
    return x / abs(x).max()


def band(x, low, high, slope=2.0):
    """Мягкий фильтр: ниже low и выше high звук плавно уходит."""
    n = len(x) + SR // 4
    f = np.maximum(np.fft.rfftfreq(n, 1 / SR), 1.0)
    gain = 1 / np.sqrt((1 + (low / f) ** (2 * slope)) * (1 + (f / high) ** (2 * slope)))
    return np.fft.irfft(np.fft.rfft(x, n) * gain, n)[: len(x)]


def put(y, part, at, gain):
    start = int(at * SR)
    part = part[: len(y) - start]
    y[start: start + len(part)] += part * gain


def loud(y, rms_db, ceiling=0.85):
    active = y[abs(y) > 0.02 * abs(y).max()]
    y = limit(y * 10 ** (rms_db / 20) / np.sqrt((active ** 2).mean()), ceiling)
    return y


def fists():
    for kind in ("punch_whoosh", "punch_whoosh_heavy"):
        for i in range(1, 5):
            sword = COMBAT / f"{kind.replace('punch', 'sword')}_0{i}.wav"
            sharp = resample(read(SOURCE / f"{kind}_0{i}.wav").mean(1), 3)
            sharp += (sharp - band(sharp, 1, 2500)) * 2.5 # свист лезвия
            write(sword, sharp / abs(sharp).max() * 0.5, "-c:a", "pcm_s16le")
    cloths = [load(f"cloth{i}.ogg") for i in (1, 2, 3)] + [load("dropLeather.ogg")]
    for heavy, name, seconds, high in ((False, "punch_whoosh", 0.20, 480), (True, "punch_whoosh_heavy", 0.32, 380)):
        for i in range(4):
            rng = np.random.default_rng(10 * i + heavy)
            n = int(seconds * SR)
            t = np.arange(n) / SR
            peak = seconds * (0.30 + 0.03 * i)
            swell = np.exp(-((t - peak) / (seconds * 0.20)) ** 2)
            air = band(rng.standard_normal(n), 130, high) * swell
            y = air / abs(air).max() * 0.8
            cloth = resample(cloths[i], -2 - i % 2 - 2 * heavy)
            top = int(np.argmax(abs(band(cloth, 60, 600))))
            cloth = cloth[max(0, top - int(peak * SR)):][:n]
            put(y, band(cloth, 90, 900) * np.minimum(1, swell[: len(cloth)] * 1.5), 0, 0.9)
            y = fade_out(y, seconds * 0.35) * np.minimum(1, t / 0.012)
            write(COMBAT / f"{name}_0{i + 1}.wav", loud(y, -19.5 + 2 * heavy, 0.6), "-c:a", "pcm_s16le")
    body = trim(load("mixkit-body-punch-quick-hit-2153.wav"))
    for name, count, seconds, high, deep in (("punch_hit", 5, 0.20, 1700, 0.7), ("punch_hit_heavy", 4, 0.38, 1300, 1.0)):
        for i in range(1, count + 1):
            path = COMBAT / f"{name}_0{i}.wav"
            old = read(SOURCE / path.name).mean(1)
            y = np.zeros(int(seconds * SR))
            put(y, band(old / abs(old).max(), 60, high, 1.1), 0, 0.8)
            put(y, band(resample(body, (-3, 0, 2, -1, 1)[i - 1] - 2 * (deep == 1.0)), 50, high, 1.1), 0, deep)
            write(path, loud(fade_out(y, seconds * 0.4), -12.5, 0.85), "-c:a", "pcm_s16le")


def vabo():
    """Ступени лада заглавной темы: Вабо подряд складываются в мелодию, а не в кашу."""
    from gen_music_sfx import BOX, generate
    box = trim(generate("sfx", BOX, 3.0, 3, tag="box").mean(1))
    box /= abs(box).max()
    n = int(0.42 * SR)
    t = np.arange(n) / SR
    for i, note in enumerate((69, 72, 74, 76, 79, 81, 84, 86)): # ля минор, пентатоника
        freq = 440 * 2 ** ((note - 69) / 12)
        tone = np.sin(2 * np.pi * freq * t) + 0.18 * np.sin(2 * np.pi * 2 * freq * t) * np.exp(-t * 14)
        y = tone * np.exp(-t * 9) * 0.6
        chime = resample(box, note - 84)[:n]
        put(y, band(chime, 200, 2600) * np.exp(-t[: len(chime)] * 8), 0, 0.5)
        y *= np.minimum(1, t / 0.010) # без щелчка в начале
        y = fade_out(y, 0.15)
        write(AUDIO / "sfx" / "vabo" / f"vabo_0{i + 1}.wav", y / abs(y).max() * 0.42, "-c:a", "pcm_s16le")


def chest():
    leather, leather2, rub = load("handleSmallLeather.ogg"), load("handleSmallLeather2.ogg"), load("cloth4.ogg")
    click, belt, latch = load("metalClick.ogg"), load("clothBelt2.ogg"), load("metalLatch.ogg")
    wood = trim(load("doorOpen_1.ogg"))
    # Возня с замком: кожа перчаток, шорох, щелчки. Длина — петля на 1,5 с, пока держится полоса
    y = np.zeros(int(1.5 * SR))
    for part, at, gain, shift, high in (
        (leather, 0.00, 0.55, -1, 2600), (click, 0.10, 0.28, -5, 3200), (rub, 0.30, 0.5, 0, 2200),
        (leather2, 0.48, 0.5, -2, 3000), (belt, 0.55, 0.20, -6, 3000), (leather, 0.80, 0.6, -3, 2400),
        (click, 0.88, 0.30, -7, 3200), (rub, 1.05, 0.45, -3, 2200),
    ):
        put(y, band(resample(part, shift), 120, high), at, gain)
    write(AUDIO / "sfx" / "chest" / "chest_rummage.wav", loud(fade_out(y, 0.12), -21, 0.55), "-c:a", "pcm_s16le")

    # Открытие по анимации: щелчок замка — крышка пошла на 0,2 с — откинулась на 0,33 с
    y = np.zeros(int(1.3 * SR))
    put(y, band(resample(latch, -7), 150, 2600), 0.0, 0.55)
    put(y, band(resample(load("creak3.ogg"), -5), 150, 1800), 0.12, 0.42)
    put(y, band(resample(wood, -2), 80, 2400), 0.16, 0.6)
    t = np.arange(int(0.25 * SR)) / SR
    put(y, np.sin(2 * np.pi * (72 * t + 3 * (1 - np.exp(-t * 30)))) * np.exp(-t * 17), 0.34, 0.75)
    put(y, band(load("dropLeather.ogg"), 60, 900), 0.33, 0.45)
    write(AUDIO / "sfx" / "chest" / "chest_open.wav", loud(fade_out(y, 0.4), -17, 0.8), "-c:a", "pcm_s16le")


def buttons():
    """Нажатия кнопок: сухой щелчок и ноты Вабо. Вниз — назад, вверх — вперёд, перебор — начало игры."""
    tap = read(SOURCE / "ui_tap.wav").mean(1)[: int(0.05 * SR)]
    tap = fade_out(tap / abs(tap).max(), 0.03)
    snap = band(np.random.default_rng(4).standard_normal(int(0.02 * SR)), 2500, 7000) * np.exp(-np.arange(int(0.02 * SR)) / SR * 260)
    snap /= abs(snap).max()
    notes = [load(f"sfx/vabo/vabo_0{i}.wav") for i in range(1, 9)]
    for name, seconds, level, chord in (
        ("ui_click", 0.5, -15.0, [(4, 0.0, 0.7), (6, 0.055, 1.0)]),
        ("ui_back", 0.5, -16.0, [(6, 0.0, 0.7), (3, 0.055, 1.0)]),
        ("ui_start", 1.6, -15.0, [(1, 0.0, 0.8), (3, 0.08, 0.8), (4, 0.16, 0.9), (6, 0.24, 1.0), (8, 0.36, 0.8)]),
    ):
        y = np.zeros(int(seconds * SR))
        put(y, tap, 0.0, 0.8)
        put(y, snap, 0.0, 0.5)
        for note, at, gain in chord:
            put(y, notes[note - 1], at, gain)
        write(AUDIO / "sfx" / "ui" / f"{name}.wav", loud(fade_out(y, 0.25), level), "-c:a", "pcm_s16le")


# Слоги Хранителя: согласная, гласная (форманты, Гц) и длина
SYLLABLES = {
    "pu": ("p", (320, 750), 0.13), "po": ("p", (480, 880), 0.13), "tu": ("t", (330, 850), 0.12), "bo": ("b", (460, 860), 0.14),
    "mu": ("m", (310, 780), 0.15), "du": ("t", (350, 900), 0.12), "pa": ("p", (650, 1100), 0.12), "hm": ("m", (260, 1000), 0.24),
}


def voice():
    """«Пу-пу-пу» из-под маски: гул связок сквозь две форманты и мягкий взрыв согласной. Высоту ведёт игра."""
    rng = np.random.default_rng(11)
    for name, (consonant, formants, length) in SYLLABLES.items():
        n = int((length + 0.05) * SR)
        t = np.arange(n) / SR
        pitch = 132 * (1 + 0.10 * np.exp(-t * 28) - 0.10 * t / length) * (1 + 0.012 * np.sin(2 * np.pi * 27 * t)) # хрипотца
        phase = np.cumsum(pitch) / SR
        source = sum(np.sin(2 * np.pi * k * phase) / k ** 1.15 for k in range(1, 28))
        spectrum, f = np.fft.rfft(source, 2 * n), np.fft.rfftfreq(2 * n, 1 / SR)
        shape = sum(gain / (1 + ((f - center) / width) ** 2) for center, width, gain in
                    ((formants[0], 90, 1.0), (formants[1], 120, 0.7), (2300, 260, 0.16)))
        vowel = np.fft.irfft(spectrum * shape, 2 * n)[:n]
        attack = 0.035 if consonant == "m" else 0.012
        vowel *= np.clip(t / attack, 0, 1) * np.clip((length + 0.05 - t) / 0.07, 0, 1) ** 1.5
        y = vowel / abs(vowel).max()
        if consonant in "pt":
            low, high = (250, 1400) if consonant == "p" else (1200, 4200)
            burst = band(rng.standard_normal(int(0.03 * SR)), low, high) * np.exp(-np.arange(int(0.03 * SR)) / SR * 150)
            put(y, burst / abs(burst).max(), 0.0, 0.45)
        path = AUDIO / "sfx" / "keeper" / f"keeper_{name}.wav"
        path.parent.mkdir(exist_ok=True)
        write(path, loud(fade_out(band(y, 110, 3800), 0.02), -17.0), "-c:a", "pcm_s16le")


def memory():
    """Воспоминание проступает — ноты Вабо задом наперёд; тает — те же ноты уходят вверх и гаснут."""
    notes = [load(f"sfx/vabo/vabo_0{i}.wav") for i in range(1, 9)]
    air = band(np.random.default_rng(8).standard_normal(int(2.6 * SR)), 1800, 5200)
    air /= abs(air).max()
    t = np.arange(len(air)) / SR
    for name, chord, swell in (
        ("memory_appear", [(1, 0.35), (4, 0.6), (6, 0.85), (7, 1.1)], np.exp(-((t - 1.35) / 0.42) ** 2)),
        ("memory_vanish", [(8, 0.1), (6, 0.38), (4, 0.7), (1, 1.1)], np.exp(-((t - 0.5) / 0.6) ** 2)),
    ):
        y = air * swell * 0.16
        for note, at in chord:
            tone = resample(notes[note - 1], -12)
            put(y, tone[::-1] if name == "memory_appear" else tone, at, 0.8)
        put(y, notes[chord[-1][0] - 1], 1.75, 0.5)
        for delay, gain in ((0.11, 0.4), (0.23, 0.28), (0.37, 0.18)): # небольшой зал
            put(y, y.copy(), delay, gain)
        path = AUDIO / "sfx" / "vabita" / f"{name}.wav"
        path.parent.mkdir(exist_ok=True)
        write(path, loud(fade_out(y, 0.7), -19.0), "-c:a", "pcm_s16le")


if __name__ == "__main__":
    jobs = {"fists": fists, "vabo": vabo, "chest": chest, "buttons": buttons, "voice": voice, "memory": memory}
    for job in sys.argv[1:] or jobs:
        jobs[job]()
