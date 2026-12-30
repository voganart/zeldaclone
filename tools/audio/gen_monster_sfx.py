"""Голоса и удары чудовищ: Жакамча (мокрый, пузырчатый), Гоголаец (виноватое кряхтение), Древний Страж (камень).
Синтез плюс записи из assets/audio. Нужен ffmpeg.

  python tools/audio/gen_monster_sfx.py [jakamcha] [gogolaets] [guardian]
"""
import sys

import numpy as np

from gen_hands_sfx import COMBAT, band, load, loud, put
from gen_music_sfx import AUDIO, SR, fade_out, resample, trim, write

OUT = AUDIO / "sfx" / "monsters"


def clock(seconds):
    return np.arange(int(seconds * SR)) / SR


def noise(rng, seconds, low, high, slope=2.0):
    x = band(rng.standard_normal(int(seconds * SR)), low, high, slope)
    return x / abs(x).max()


def curve(t, *points):
    """Плавная линия через точки (секунда, значение)."""
    return np.interp(t, [p[0] for p in points], [p[1] for p in points])


def chirp(seconds, f0, f1, decay):
    """Пузырь: короткий тон, который едет вверх (или вниз)."""
    t = clock(seconds)
    f = f0 + (f1 - f0) * (t / seconds) ** 0.6
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * decay) * np.minimum(t / 0.004, 1)


def bubbles(rng, seconds, count, low, high, start=0.0):
    y = np.zeros(int(seconds * SR))
    for _ in range(count):
        f = rng.uniform(low, high)
        size = rng.uniform(0.03, 0.07)
        put(y, chirp(size, f, f * rng.uniform(1.4, 1.9), 2.2 / size), rng.uniform(start, seconds - 0.08), rng.uniform(0.4, 1.0))
    return y


def squelch(rng, seconds, low, high, grains):
    """Чавканье: влажный шум, рваный на мелкие шлепки."""
    t = clock(seconds)
    tear = np.zeros(len(t))
    for at in rng.uniform(0, seconds * 0.8, grains):
        tear += np.where(t >= at, np.exp(-(t - at) * 70) * np.minimum((t - at) / 0.003, 1), 0) * rng.uniform(0.4, 1.0)
    y = noise(rng, seconds, low, high) * tear
    return y / abs(y).max()


def vowel(rng, pitch, formants, tilt=1.1, rough=0.0, breath=0.0):
    """Гласная: гармоники голоса сквозь форманты, которые могут ехать. formants: (частота, ширина, громкость)."""
    n = len(pitch)
    wobble = band(rng.standard_normal(n), 3, 45, 1.0)
    pitch = pitch * (1 + rough * wobble / abs(wobble).max())
    phase = np.cumsum(pitch) / SR
    y = np.zeros(n)
    for k in range(1, 40):
        f = pitch * k
        if f.min() > 7000:
            break
        gain = sum(g / (1 + ((f - center) / width) ** 2) for center, width, g in formants)
        y += np.sin(2 * np.pi * k * phase) * gain / k ** tilt
    y /= abs(y).max()
    if breath:
        center = float(np.mean(formants[1][0]))
        air = band(rng.standard_normal(n), center * 0.6, center * 1.9)
        y += air / abs(air).max() * breath
    return y


def envelope(t, attack, release):
    return np.clip(t / attack, 0, 1) * np.clip((t[-1] - t) / release, 0, 1) ** 1.4


def save(monster, name, y, level, tail=0.05, low=45, ceiling=0.8):
    y = band(y - y.mean(), low, 9000, 2.0)
    y[:44] *= np.linspace(0, 1, 44)
    write(OUT / monster / f"{name}.wav", loud(fade_out(y, tail), level, ceiling), "-c:a", "pcm_s16le")


def punch(kind, i):
    return load(f"sfx/combat/{kind}_0{i}.wav")


# ---------------------------------------------------------------- Жакамча
def jakamcha():
    who = "jakamcha"
    drops = load("GOREFlsh_Flesh Drops on Floor 03_JSE_GMP.wav")
    loudest = np.argsort([-abs(drops[int(s * SR): int((s + 0.25) * SR)]).max() for s in np.arange(0, 28, 0.25)])

    def wet(i, seconds):
        x = trim(drops[int(loudest[i] * 0.25 * SR):], 0.2)[: int(seconds * SR)]
        return fade_out(x / abs(x).max(), seconds * 0.6)

    def gargle(rng, t, pitch, mouth, rate, depth):
        """Голос через полный рот воды."""
        gate = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(rate * (1 + 0.25 * np.sin(2 * np.pi * 3.1 * t))) / SR)
        voice = vowel(rng, pitch, ((mouth, 160, 1.0), (mouth * 2.4, 260, 0.8), (3100, 500, 0.25)), 0.7, 0.03, 0.12)
        return voice * (1 - depth + depth * gate ** 1.5)

    for i in range(4): # «бульк» прыжка
        rng = np.random.default_rng(100 + i)
        y = np.zeros(int(0.24 * SR))
        put(y, chirp(0.12, 330 + 45 * i, 980 + 90 * i, 20), 0.0, 1.0)
        put(y, chirp(0.06, 800 + 70 * i, 1500, 45), 0.09, 0.4)
        put(y, squelch(rng, 0.12, 900, 4200, 4), 0.0, 0.35)
        save(who, f"hop_0{i + 1}", y, -17)

    for i in range(3): # разевает пасть: бульканье ползёт вверх
        rng = np.random.default_rng(110 + i)
        t = clock(0.62)
        pitch = curve(t, (0, 210 + 15 * i), (0.35, 300 + 20 * i), (0.62, 520 + 30 * i))
        mouth = curve(t, (0, 480), (0.62, 1050))
        y = gargle(rng, t, pitch, mouth, curve(t, (0, 13), (0.62, 27)), 0.85) * envelope(t, 0.03, 0.06) * curve(t, (0, 0.55), (0.5, 1))
        y += bubbles(rng, 0.62, 9, 600, 1500) * 0.4
        save(who, f"windup_0{i + 1}", y, -16)

    for i in range(3): # пасть захлопнулась впустую: щелчок и мокрый хлопок
        rng = np.random.default_rng(120 + i)
        y = np.zeros(int(0.22 * SR))
        put(y, noise(rng, 0.03, 1400, 5200) * np.exp(-clock(0.03) * 150), 0.0, 0.9)
        put(y, chirp(0.09, 900 + 80 * i, 260, 38), 0.0, 1.0)
        put(y, squelch(rng, 0.16, 800, 3800, 5), 0.02, 0.45)
        save(who, f"snap_0{i + 1}", y, -14.5)

    for i in range(3): # укус достал: тело, хруст и причмокивание. Щелчок пасти звучит в тот же миг, поэтому низ
        rng = np.random.default_rng(130 + i)
        y = np.zeros(int(0.40 * SR))
        put(y, chirp(0.16, 240, 95, 18), 0.0, 1.0)
        put(y, band(punch("punch_hit", i + 1), 60, 1200), 0.0, 0.6)
        put(y, squelch(rng, 0.18, 600, 3000, 7), 0.02, 0.7)
        put(y, chirp(0.07, 420, 1000 + 80 * i, 28), 0.21, 0.5)
        put(y, wet(i, 0.16), 0.2, 0.4)
        save(who, f"bite_0{i + 1}", y, -13.5)

    for i in range(4): # сдавленный писк
        rng = np.random.default_rng(140 + i)
        t = clock(0.27)
        top = 620 + 60 * i
        pitch = curve(t, (0, top * 0.75), (0.04, top), (0.27, top * 0.5))
        y = gargle(rng, t, pitch, curve(t, (0, 1300), (0.27, 650)), 31.0 * np.ones(len(t)), 0.55) * envelope(t, 0.008, 0.12)
        put(y, squelch(rng, 0.2, 900, 4200, 6), 0.0, 0.5)
        put(y, chirp(0.07, 500, 1150, 30), 0.17, 0.45)
        save(who, f"hurt_0{i + 1}", y, -16)

    for i in range(4): # мокрый шлепок
        rng = np.random.default_rng(150 + i)
        y = np.zeros(int(0.26 * SR))
        put(y, punch("punch_hit", i + 1), 0.0, 0.6)
        put(y, noise(rng, 0.12, 900, 4800) * np.exp(-clock(0.12) * 48), 0.0, 0.9)
        put(y, wet(3 + i, 0.2), 0.01, 0.5)
        put(y, chirp(0.08, 380 + 40 * i, 850, 30), 0.07, 0.45)
        save(who, f"hit_0{i + 1}", y, -13.5)

    for i in range(3):
        rng = np.random.default_rng(160 + i)
        y = np.zeros(int(0.42 * SR))
        put(y, punch("punch_hit_heavy", i + 1), 0.0, 0.8)
        put(y, noise(rng, 0.2, 700, 4200) * np.exp(-clock(0.2) * 28), 0.0, 0.9)
        put(y, squelch(rng, 0.3, 700, 3600, 10), 0.04, 0.6)
        put(y, wet(7 + i, 0.3), 0.02, 0.5)
        save(who, f"hit_heavy_0{i + 1}", y, -13.5, 0.12)

    for i in range(3): # надулся — лопнул — капли
        rng = np.random.default_rng(170 + i)
        y = np.zeros(int(0.85 * SR))
        t = clock(0.24)
        put(y, gargle(rng, t, curve(t, (0, 330), (0.24, 900 + 80 * i)), curve(t, (0, 600), (0.24, 1700)), 24.0 * np.ones(len(t)), 0.5) * envelope(t, 0.01, 0.015), 0.0, 0.55)
        put(y, noise(rng, 0.10, 700, 6000) * np.exp(-clock(0.10) * 60), 0.25, 1.0)
        put(y, chirp(0.13, 300, 1500, 26), 0.25, 1.0)
        put(y, squelch(rng, 0.3, 600, 3600, 10), 0.27, 0.6)
        put(y, bubbles(rng, 0.55, 8, 450, 1300) * np.linspace(1, 0.3, int(0.55 * SR)), 0.3, 0.4)
        save(who, f"death_0{i + 1}", y, -14.5, 0.2)

    for i in range(3): # дразнится: «бл-бл-бл» языком
        rng = np.random.default_rng(180 + i)
        t = clock(0.5)
        pitch = 300 + 25 * i + 50 * np.sin(2 * np.pi * (2.2 + 0.4 * i) * t)
        tongue = np.abs(np.sin(np.pi * (10.5 + i) * t)) ** 0.6
        y = gargle(rng, t, pitch, 750 + 350 * tongue, 34.0 * np.ones(len(t)), 0.35) * tongue * envelope(t, 0.02, 0.12)
        y += bubbles(rng, 0.5, 5, 700, 1500) * 0.3
        save(who, f"taunt_0{i + 1}", y, -17)


# ---------------------------------------------------------------- Гоголаец
def gogolaets():
    who = "gogolaets"
    leather = load("dropLeather.ogg")

    def syllable(rng, seconds, pitch, first, second, attack=0.012, release=0.09, burst=0.0, rough=0.05):
        """Слог крупной глиняной головы: низкие форманты, гнусавый призвук, мягкая «г» в начале."""
        t = clock(seconds)
        y = vowel(rng, curve(t, *pitch), ((curve(t, *first), 85, 1.0), (curve(t, *second), 120, 0.75), (2250, 260, 0.14), (260, 70, 0.35)), 0.95, rough, 0.05)
        y *= envelope(t, attack, release)
        if burst: # «г»
            put(y, noise(rng, 0.03, 500, 1700) * np.exp(-clock(0.03) * 130), 0.0, burst)
        return y

    for i in range(3): # замах: «м-м-гнн?» — тужится, голос лезет вверх
        rng = np.random.default_rng(200 + i)
        d = 0.46 + 0.03 * i
        base = 118 + 8 * i
        y = syllable(rng, d, ((0, base), (d * 0.6, base * 1.18), (d, base * 1.6)), ((0, 290), (d, 430)), ((0, 900), (d, 1250)), 0.05, 0.05, 0, 0.09)
        y *= curve(clock(d), (0, 0.5), (d * 0.8, 1), (d, 1))
        save(who, f"windup_0{i + 1}", y, -16.5)

    # Удар: «гоп!» вместе со взмахом. Игра включает его за 0,2 с до попадания — туда и приходится выдох
    for i, (first, second) in enumerate((((480, 420), (880, 780)), ((640, 500), (1080, 900)), ((520, 330), (900, 720)), ((600, 560), (1250, 1000)))):
        rng = np.random.default_rng(210 + i)
        y = np.zeros(int(0.42 * SR))
        put(y, punch("punch_whoosh_heavy", i + 1), 0.0, 0.55)
        base = 190 + 14 * i
        put(y, syllable(rng, 0.2, ((0, base * 0.85), (0.04, base), (0.2, base * 0.62)), ((0, first[0]), (0.2, first[1])), ((0, second[0]), (0.2, second[1])), 0.01, 0.10, 0.5), 0.11, 1.0)
        save(who, f"swing_0{i + 1}", y, -15.5)

    for i in range(3): # кулак достал: плотный шлепок по телу
        y = np.zeros(int(0.32 * SR))
        t = clock(0.25)
        put(y, punch("punch_hit_heavy", i + 1), 0.0, 0.9)
        put(y, np.sin(2 * np.pi * (92 * t + 2.2 * (1 - np.exp(-t * 35)))) * np.exp(-t * 17), 0.0, 0.8)
        put(y, band(resample(load("mixkit-body-punch-quick-hit-2153.wav")[int(0.035 * SR):], -2 + i), 200, 2600), 0.0, 0.5)
        save(who, f"punch_0{i + 1}", y, -13.5, 0.1)

    # Больно: «ой», «ык», «эу», «ух»
    for i, (d, pitch, first, second) in enumerate((
        (0.26, ((0, 215), (0.06, 255), (0.26, 170)), ((0, 520), (0.12, 460), (0.26, 300)), ((0, 850), (0.12, 1000), (0.26, 1900))),
        (0.15, ((0, 250), (0.05, 270), (0.15, 205)), ((0, 330), (0.15, 380)), ((0, 1500), (0.15, 1250))),
        (0.25, ((0, 225), (0.05, 240), (0.25, 140)), ((0, 540), (0.25, 340)), ((0, 1500), (0.25, 780))),
        (0.20, ((0, 205), (0.04, 230), (0.20, 135)), ((0, 370), (0.20, 420)), ((0, 780), (0.20, 900))),
    )):
        rng = np.random.default_rng(220 + i)
        y = np.concatenate([syllable(rng, d, pitch, first, second, 0.008, d * 0.45, 0.3 if i == 1 else 0.0, 0.06), np.zeros(int(0.05 * SR))])
        put(y, noise(rng, 0.09, 500, 1800) * np.hanning(int(0.09 * SR)), d - 0.05, 0.12) # выдох
        save(who, f"hurt_0{i + 1}", y, -16)

    for i in range(4): # глухо по глине и ткани
        y = np.zeros(int(0.26 * SR))
        t = clock(0.22)
        put(y, punch("punch_hit", i + 1), 0.0, 0.7)
        put(y, np.sin(2 * np.pi * ((112 + 8 * i) * t + 1.6 * (1 - np.exp(-t * 45)))) * np.exp(-t * 24), 0.0, 0.9)
        put(y, np.sin(2 * np.pi * (285 + 22 * i) * t) * np.exp(-t * 60), 0.0, 0.35) # пустая голова
        put(y, band(trim(resample(leather, -3 + i), 0.2), 80, 800), 0.0, 0.35)
        save(who, f"hit_0{i + 1}", y, -13.5, 0.08)

    for i in range(3):
        y = np.zeros(int(0.42 * SR))
        t = clock(0.38)
        put(y, punch("punch_hit_heavy", i + 2), 0.0, 0.9)
        put(y, np.sin(2 * np.pi * ((78 + 6 * i) * t + 2.4 * (1 - np.exp(-t * 30)))) * np.exp(-t * 12), 0.0, 0.9)
        put(y, band(trim(resample(leather, -6 + i), 0.2), 70, 700), 0.02, 0.5)
        save(who, f"hit_heavy_0{i + 1}", y, -13.5, 0.15)

    for i in range(3): # «о-о-ой…» сползает вниз, тело шлёпается, пыль
        rng = np.random.default_rng(230 + i)
        d = 0.52 + 0.05 * i
        top = 235 + 18 * i
        y = np.zeros(int(0.95 * SR))
        voice = syllable(rng, d, ((0, top * 0.9), (0.07, top), (d, top * 0.38)), ((0, 560), (d * 0.6, 430), (d, 300)), ((0, 900), (d * 0.6, 820), (d, 1500 - 350 * i)), 0.012, 0.16, 0.3, 0.08)
        put(y, voice * (1 - 0.3 * np.sin(2 * np.pi * 8 * clock(d)) ** 2), 0.0, 0.9)
        put(y, band(load(f"sfx/combat/enemy_death_0{i + 1}.wav"), 70, 1800), 0.05, 0.4)
        t = clock(0.3)
        put(y, np.sin(2 * np.pi * (70 * t + 2 * (1 - np.exp(-t * 30)))) * np.exp(-t * 14), d - 0.02, 0.9)
        put(y, band(resample(leather, -4), 80, 900), d - 0.05, 0.6)
        save(who, f"death_0{i + 1}", y, -15, 0.2)

    # Пугает: два-три неловких слога «гы-гы», «ну-у», «э-ге»
    for i, notes in enumerate(((150, 178), (165, 150, 190), (185, 140))):
        rng = np.random.default_rng(240 + i)
        y = np.zeros(int(0.62 * SR))
        for k, note in enumerate(notes):
            d = 0.13 if len(notes) == 3 else 0.17
            f1, f2 = ((330, 1250), (420, 850), (520, 1400))[(i + k) % 3]
            put(y, syllable(rng, d, ((0, note), (0.04, note * 1.08), (d, note * 0.88)), ((0, f1), (d, f1 * 0.9)), ((0, f2), (d, f2 * 0.9)), 0.01, 0.06, 0.45), k * (d + 0.03), 1.0 if k == 0 else 0.85)
        save(who, f"taunt_0{i + 1}", y, -17.5)


# ---------------------------------------------------------------- Древний Страж
def guardian():
    who = "guardian"
    rocks = [trim(load(f"Bluezone_BC0297_stone_impact_{n}.wav"), 0.15) for n in ("015", "041", "hammer_015", "steel_bar_01_010")]
    MODES = (1.0, 1.58, 2.24, 3.37, 4.71) # отношения не кратные: гудит камень, а не горло

    def hum(rng, seconds, base, glide):
        """Гул полого камня с медленными биениями."""
        t = clock(seconds)
        y = np.zeros(len(t))
        bend = curve(t, *glide)
        for k, ratio in enumerate(MODES):
            for detune in (1.0, 1.0 + rng.uniform(0.006, 0.014)):
                y += np.sin(2 * np.pi * (np.cumsum(base * ratio * detune * bend) / SR + rng.random())) / (1 + 0.75 * k)
        y += band(rng.standard_normal(len(t)), 70, 420) * 0.9 # каменный песок в гуле, чтобы не орган
        return y / abs(y).max()

    def grind(rng, seconds, rate, low, high):
        """Плита ползёт по плите: редкие неровные срывы, а не рычание."""
        t = clock(seconds)
        y = np.zeros(len(t))
        at = 0.0
        while at < seconds - 0.06:
            size = rng.uniform(0.03, 0.09)
            f = rng.uniform(low, high)
            put(y, noise(rng, size, f * 0.7, f * 2.2) * np.exp(-clock(size) * 3.5 / size) * np.minimum(clock(size) / 0.004, 1), at, rng.uniform(0.3, 1.0))
            at += rng.uniform(0.5, 1.5) / np.interp(at, t, rate)
        return y / abs(y).max()

    def knock(f, decay, seconds=0.3):
        t = clock(seconds)
        return sum(np.sin(2 * np.pi * f * r * t) * np.exp(-t * decay * (0.7 + 0.5 * r)) / (1 + k) for k, r in enumerate(MODES[:4])) / 1.9

    def rock(i, shift, low, high, seconds):
        return fade_out(band(resample(rocks[i % 4], shift), low, high)[: int(seconds * SR)], seconds * 0.5)

    for i in range(3): # тяжёлый замах: плиты трогаются с места, гул поднимается
        rng = np.random.default_rng(300 + i)
        d = 0.85
        t = clock(d)
        y = hum(rng, d, 88 + 6 * i, ((0, 0.85), (d, 1.22))) * envelope(t, 0.12, 0.12) * curve(t, (0, 0.4), (0.7, 1), (d, 1))
        y += grind(rng, d, curve(t, (0, 14), (d, 34)), 220, 700) * curve(t, (0, 0.5), (0.7, 1), (d, 0.3)) * 0.75
        save(who, f"heave_0{i + 1}", y, -16, 0.12)

    for i in range(4): # кулаком по камню: стук и крошка
        rng = np.random.default_rng(310 + i)
        y = np.zeros(int(0.32 * SR))
        put(y, punch("punch_hit", i + 1), 0.0, 0.45)
        put(y, rock(i, -5 - i % 2, 150, 3200, 0.28), 0.0, 0.9)
        put(y, knock(175 + 18 * i, 26), 0.0, 0.7)
        for _ in range(4):
            put(y, noise(rng, 0.02, 1500, 4200) * np.exp(-clock(0.02) * 200), rng.uniform(0.05, 0.22), rng.uniform(0.08, 0.2))
        save(who, f"hit_0{i + 1}", y, -13.5, 0.1)

    for i in range(3): # раскол
        rng = np.random.default_rng(320 + i)
        y = np.zeros(int(0.6 * SR))
        put(y, punch("punch_hit_heavy", i + 1), 0.0, 0.7)
        put(y, rock(i + 1, -8, 90, 2600, 0.5), 0.0, 1.0)
        put(y, knock(112 + 10 * i, 13, 0.5), 0.0, 0.9)
        for _ in range(9):
            f = rng.uniform(600, 1900)
            put(y, noise(rng, 0.04, f, f * 2) * np.exp(-clock(0.04) * 110), 0.08 + 0.42 * rng.random() ** 1.5, rng.uniform(0.1, 0.3))
        save(who, f"hit_heavy_0{i + 1}", y, -13.5, 0.2)

    for i in range(3): # каменный кулак достал игрока
        y = np.zeros(int(0.45 * SR))
        put(y, punch("punch_hit_heavy", i + 1), 0.0, 1.0)
        put(y, knock(84 + 7 * i, 14, 0.4), 0.0, 1.0)
        put(y, rock(i + 2, -10, 80, 1500, 0.35), 0.0, 0.6)
        save(who, f"strike_0{i + 1}", y, -13, 0.15)

    for i in range(3): # треснул и осел: удар, гул падает, крошка
        rng = np.random.default_rng(330 + i)
        d = 1.25
        t = clock(d)
        y = hum(rng, d, 112 + 8 * i, ((0, 1.15), (0.3, 1.0), (d, 0.62))) * envelope(t, 0.02, 0.6)
        put(y, rock(i, -9, 90, 2400, 0.6), 0.0, 1.0)
        put(y, grind(rng, 1.1, curve(clock(1.1), (0, 30), (1.1, 10)), 240, 800) * np.linspace(1, 0.2, len(clock(1.1))), 0.08, 0.5)
        save(who, f"hurt_0{i + 1}", y, -15, 0.3)

    for i in range(3): # вместо рёва: гудит вся гора, плиты расходятся и встают на место
        rng = np.random.default_rng(340 + i)
        d = 1.9
        t = clock(d)
        y = hum(rng, d, 98 + 5 * i, ((0, 0.8), (0.35, 1.12), (1.2, 1.05), (d, 0.75))) * envelope(t, 0.10, 0.8)
        y += grind(rng, d, curve(t, (0, 18), (0.4, 38), (d, 9)), 200, 760) * envelope(t, 0.05, 0.9) * 0.8
        put(y, rock(i, -11, 70, 1800, 0.8), 0.0, 0.7)
        for at in (0.42, 0.95, 1.4):
            put(y, knock(rng.uniform(80, 130), 12, 0.4), at, 0.45)
        save(who, f"roar_0{i + 1}", y, -13.5, 0.5)

    for i in range(2): # гаснет: гул сползает вниз, камни осыпаются
        rng = np.random.default_rng(350 + i)
        d = 2.3
        t = clock(d)
        y = hum(rng, d, 118 + 8 * i, ((0, 1.05), (0.5, 0.95), (d, 0.42))) * envelope(t, 0.04, 1.6)
        put(y, rock(i + 1, -9, 80, 2000, 0.8), 0.0, 0.9)
        put(y, grind(rng, 1.6, curve(clock(1.6), (0, 34), (1.6, 8)), 220, 800) * np.linspace(1, 0.15, len(clock(1.6))), 0.05, 0.5)
        for _ in range(16):
            put(y, knock(rng.uniform(130, 420), 34, 0.15), 0.35 + 1.6 * rng.random() ** 1.3, rng.uniform(0.08, 0.28))
        save(who, f"death_0{i + 1}", y, -14, 0.6)


if __name__ == "__main__":
    jobs = {"jakamcha": jakamcha, "gogolaets": gogolaets, "guardian": guardian}
    for job in sys.argv[1:] or jobs:
        jobs[job]()
