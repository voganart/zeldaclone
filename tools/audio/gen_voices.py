"""Голоса остальных чудовищ и свинок: синтез плюс записи проекта, без генерации. Нужны numpy и ffmpeg.

  python tools/audio/gen_voices.py [имя …]     звуки, по умолчанию все
  python tools/audio/gen_voices.py preview     общий файл docs/design/audio/voices_preview.mp3 и метки времени

Каждого узнаём по материалу: горшок, слизь, лоза, грязь, дерево, жужжание, резина, листья, печь, пружина, эхо, стекло, гриб.
Громкость выровнена по jakamcha и gogolaets (с поправкой на слух, K-фильтр).
"""
import sys

import numpy as np

from gen_hands_sfx import band, load, put
from gen_monster_sfx import OUT, chirp, clock, curve, envelope, noise, punch, squelch, vowel
from gen_music_sfx import ROOT, SR, fade_out, limit, read, resample, write

LEVEL = {"windup": -16.5, "taunt": -17.5, "hurt": -16, "death": -15, "strike": -16, "hit": -14.5}
WOOD = ((1, 1.0, 38), (2.76, 0.5, 60), (5.4, 0.25, 90))
CLAY = ((1, 1.0, 26), (1.72, 0.6, 34), (2.9, 0.4, 45), (4.3, 0.2, 60))
METAL = ((1, 0.8, 7), (1.41, 0.7, 9), (2.09, 0.8, 11), (2.56, 0.5, 13), (3.39, 0.5, 18), (4.63, 0.4, 25))
GLASS = ((1, 1.0, 3.0), (2.32, 0.55, 4.5), (4.25, 0.3, 7), (6.63, 0.12, 12))


# ---------------------------------------------------------------- инструменты
def unit(x):
    return x / max(abs(x).max(), 1e-9)


def heard(x):
    """Громкость на слух: K-фильтр и только звучащая часть."""
    f = np.maximum(np.fft.rfftfreq(len(x), 1 / SR), 1.0)
    gain = 10 ** (4 / 20 / (1 + (1500 / f) ** 4)) / np.sqrt(1 + (50 / f) ** 4)
    y = np.fft.irfft(np.fft.rfft(x) * gain, len(x))
    n = int(0.01 * SR)
    power = np.add.reduceat(y ** 2, np.arange(0, len(y), n)) / n
    return 10 * np.log10(power[power > power.max() * 0.01].mean())


def save(who, name, y, kind, low=45, high=9000):
    y = unit(band(y - y.mean(), low, high))
    loud = np.flatnonzero(abs(y) > 0.012)
    y = y[max(0, loud[0] - 60): loud[-1] + 200].copy()
    y[:60] *= np.linspace(0, 1, 60)
    y = fade_out(y, min(0.06, len(y) / SR * 0.3))
    for _ in range(4): # ограничитель съедает громкость, поэтому в несколько подходов
        y = limit(y * 10 ** ((LEVEL[kind] - heard(y)) / 20), 0.8)
    write(OUT / who / f"{name}.wav", y, "-c:a", "pcm_s16le")


def body(f, modes, seconds, decay=1.0):
    """Удар по телу из материала: набор затухающих тонов."""
    t = clock(seconds)
    return unit(sum(g * np.sin(2 * np.pi * f * r * t) * np.exp(-t * d * decay) for r, g, d in modes) * np.minimum(t / 0.0008, 1))


def through(x, ir, dry=0.4, tail=0.1):
    """Звук изнутри предмета: свёртка с его отзвуком."""
    n = len(x) + int(tail * SR)
    wet = np.fft.irfft(np.fft.rfft(x, n + len(ir)) * np.fft.rfft(ir, n + len(ir)))[:n]
    y = unit(wet) * (1 - dry)
    y[: len(x)] += unit(x) * dry
    return y


def line(t, points):
    """Точки (доля длины, значение) или одно число."""
    if np.isscalar(points):
        return np.full(len(t), float(points))
    return curve(t / t[-1], *points)


def talk(rng, d, pitch, f1, f2, tilt=1.0, rough=0.04, breath=0.05, attack=0.015, release=0.08, width=110, top=(2700, 300, 0.15)):
    t = clock(d)
    return vowel(rng, line(t, pitch), ((line(t, f1), width, 1.0), (line(t, f2), width * 1.4, 0.7), top), tilt, rough, breath) * envelope(t, attack, release)


def gate(t, rate, depth, power=1.0):
    return 1 - depth + depth * (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(line(t, rate)) / SR)) ** power


def mix(seconds, *parts):
    """parts: (звук, секунда, громкость)."""
    y = np.zeros(int(seconds * SR))
    for part, at, gain in parts:
        put(y, part, at, gain)
    return y


def ticks(seconds, rate, make):
    """Ряд щелчков; rate — сколько в секунду, едет. make(номер, доля пути)."""
    y = np.zeros(int((seconds + 0.25) * SR))
    t = clock(seconds)
    beat = np.floor(np.cumsum(line(t, rate)) / SR)
    for i, at in enumerate(np.flatnonzero(np.diff(beat, prepend=-1) > 0)):
        put(y, make(i, at / len(t)), at / SR, 1.0)
    return y


def boing(d, f, wobble, depth, decay):
    """Пружина: металлический тон, который качается и успокаивается."""
    t = clock(d)
    shake = np.exp(-t * decay * 0.6)
    phase = 2 * np.pi * np.cumsum(f * (1 + depth * shake * np.sin(2 * np.pi * wobble * t))) / SR
    return unit(np.sin(phase) + 0.5 * np.sin(2.76 * phase) + 0.25 * np.sin(5.4 * phase)) * np.exp(-t * decay)


def bank(who, **sounds):
    """windup=(сколько, функция(i, rng)) …"""
    for k, (kind, (count, make)) in enumerate(sounds.items()):
        for i in range(count):
            rng = np.random.default_rng(sum(map(ord, who)) * 100 + k * 10 + i)
            save(who, f"{kind}_0{i + 1}", make(i, rng), next(level for level in LEVEL if level in kind))


# ---------------------------------------------------------------- сад
def armored_gogolaec():
    """Гоголаец в горшках: его же голос, но изнутри горшка, и черепки бренчат."""
    def pot(name, i, lead=0.0):
        voice = read(OUT / "gogolaets" / f"{name}_0{i + 1}.wav").mean(1)[int(lead * SR):]
        return through(voice, body(236 + 14 * i, CLAY, 0.25, 0.8) + 0.7 * body(655, CLAY, 0.25), 0.22, 0.18)

    def clink(rng, count, start, end, length):
        y = np.zeros(int(length * SR))
        for _ in range(count):
            put(y, body(rng.uniform(900, 2100), CLAY, 0.12, 1.6), rng.uniform(start, end), rng.uniform(0.3, 1.0))
        return y

    bank("armored_gogolaec",
        windup=(3, lambda i, r: mix(0.75, (pot("windup", i), 0, 1.0), (clink(r, 5, 0.05, 0.45, 0.7), 0, 0.3))),
        hurt=(3, lambda i, r: mix(0.5, (pot("hurt", i), 0, 1.0), (clink(r, 3, 0.0, 0.12, 0.4), 0, 0.4))),
        death=(2, lambda i, r: mix(1.3, (pot("death", i), 0, 1.0), (clink(r, 12, 0.35, 0.95, 1.2), 0, 0.5))),
        strike=(3, lambda i, r: mix(0.6, (pot("swing", i, 0.10), 0, 1.0), (clink(r, 3, 0.02, 0.1, 0.4), 0, 0.3))),
        taunt=(2, lambda i, r: mix(0.9, (pot("taunt", i), 0, 1.0), (body(420, CLAY, 0.2), 0.0, 0.5), (body(500, CLAY, 0.2), 0.2, 0.5))))


def blobs(rng, seconds, count, low, high):
    y = np.zeros(int(seconds * SR))
    for at in np.sort(rng.uniform(0, seconds - 0.16, count)):
        f = rng.uniform(low, high)
        put(y, chirp(rng.uniform(0.08, 0.15), f, f * 2.1, 16), at, rng.uniform(0.5, 1.0))
    return y


def bubulaec():
    """Большая вежливая слизь: низкое «бу-лу-у» с крупными пузырями."""
    def glub(rng, d, pitch, f1, rate, **more):
        return talk(rng, d, pitch, f1, 720, 1.5, 0.02, 0.0, width=80, top=(1500, 200, 0.05), **more) * gate(clock(d), rate, 0.8)

    bank("bubulaec",
        windup=(3, lambda i, r: mix(0.75, (glub(r, 0.7, ((0, 92 + 8 * i), (1, 175 + 12 * i)), ((0, 260), (1, 520)), ((0, 5), (1, 11)), attack=0.05), 0, 1.0), (blobs(r, 0.7, 6, 130, 300), 0, 0.6))),
        hurt=(3, lambda i, r: mix(0.42, (glub(r, 0.28, ((0, 190 + 15 * i), (0.2, 215 + 15 * i), (1, 105)), ((0, 560), (1, 280)), 13), 0, 1.0), (chirp(0.14, 170, 430 + 40 * i, 14), 0.18, 0.9))),
        death=(2, lambda i, r: mix(1.15, (glub(r, 0.75, ((0, 175 + 15 * i), (1, 62)), ((0, 520), (1, 230)), ((0, 10), (1, 4)), release=0.3), 0, 0.9), (squelch(r, 0.5, 200, 1400, 12), 0.45, 0.6), (blobs(r, 0.7, 7, 110, 260), 0.4, 0.8))),
        taunt=(2, lambda i, r: mix(0.75, (glub(r, 0.2, ((0, 120), (1, 150)), 420, 6), 0, 1.0), (glub(r, 0.32, ((0, 160 + 20 * i), (1, 112)), ((0, 480), (1, 280)), 8), 0.26, 1.0), (blobs(r, 0.6, 3, 160, 330), 0.05, 0.5))))


def bubulek():
    """Маленький пузырик: чистый высокий «бип-блюп»."""
    def drop(f0, f1, d=0.12):
        t = clock(d)
        f = curve(t, (0, f0), (d, f1))
        return np.sin(2 * np.pi * np.cumsum(f) / SR) * envelope(t, 0.006, d * 0.7)

    bank("bubulek",
        windup=(3, lambda i, r: mix(0.42, *((drop(420 + 90 * k + 30 * i, 640 + 130 * k + 30 * i, 0.09), 0.09 * k, 0.6 + 0.13 * k) for k in range(4)))),
        hurt=(3, lambda i, r: mix(0.26, (drop(1050 + 110 * i, 520, 0.13), 0, 1.0), (drop(620, 1250, 0.07), 0.13, 0.6))),
        death=(2, lambda i, r: mix(0.6, (drop(560, 1500 + 150 * i, 0.2), 0, 0.8), (noise(r, 0.05, 1200, 5000) * np.exp(-clock(0.05) * 90), 0.2, 0.9), (drop(900, 1500, 0.06), 0.28, 0.5), (drop(700, 1150, 0.06), 0.38, 0.35))),
        strike=(2, lambda i, r: mix(0.2, (drop(380, 1150 + 150 * i, 0.12), 0, 1.0), (squelch(r, 0.1, 1200, 4500, 3), 0, 0.3))),
        taunt=(2, lambda i, r: mix(0.42, (drop(760, 900, 0.09), 0, 1.0), (drop(900 + 120 * i, 700, 0.09), 0.12, 0.9), (drop(760, 1150, 0.12), 0.24, 1.0))))


def creak(rng, d, rate, tone):
    """Скрип стебля: рывки трения сквозь деревянные резонансы."""
    ring = body(tone, ((1, 1, 90), (2.1, 0.8, 110), (3.7, 0.5, 140)), 0.05)
    return unit(ticks(d, rate, lambda i, k: ring * rng.uniform(0.5, 1.0)))


def rustle(rng, d, rate):
    t = clock(d)
    return unit(noise(rng, d, 2600, 8000) * gate(t, rate, 0.9, 3) * (0.6 + 0.4 * np.sin(2 * np.pi * 3.3 * t)))


def vyukolaec():
    """Лоза на колонне: скрипит, гнусавит в стебель, плюётся «тьфу»."""
    def reed(rng, d, pitch, f1=1500, **more):
        return talk(rng, d, pitch, f1, 3100, 0.15, 0.02, 0.0, width=130, **more)

    def spit(rng, i):
        return mix(0.3, (noise(rng, 0.05, 1800, 7000) * np.exp(-clock(0.05) * 70), 0, 1.0), (chirp(0.10, 900 + 90 * i, 300, 24), 0.012, 0.9), (noise(rng, 0.16, 700, 2600) * np.exp(-clock(0.16) * 25), 0.03, 0.5))

    bank("vyukolaec",
        windup=(3, lambda i, r: mix(0.75, (creak(r, 0.55, ((0, 16), (1, 75 + 8 * i)), 1050 + 90 * i), 0, 0.9), (reed(r, 0.5, ((0, 215), (1, 390 + 25 * i)), ((0, 1100), (1, 1700)), attack=0.15), 0.05, 0.55))),
        hurt=(3, lambda i, r: mix(0.42, (reed(r, 0.2, ((0, 430 + 40 * i), (0.25, 500 + 40 * i), (1, 330)), 1150), 0, 0.8), (creak(r, 0.16, 95, 1300), 0.02, 0.8), (rustle(r, 0.2, 24), 0.08, 0.35))),
        death=(2, lambda i, r: mix(1.2, (reed(r, 0.6, ((0, 440 + 30 * i), (1, 150)), ((0, 1700), (1, 900)), release=0.25), 0, 0.7), (creak(r, 0.7, ((0, 80), (1, 9)), 900), 0.1, 0.9), (rustle(r, 0.6, 17), 0.5, 0.5))),
        strike=(3, lambda i, r: spit(r, i)),
        taunt=(2, lambda i, r: mix(0.8, (rustle(r, 0.5, 15 + 3 * i), 0, 0.6), *((reed(r, 0.09, 360 + 45 * ((k + i) % 2), 1500), 0.05 + 0.14 * k, 0.8) for k in range(3)))))


def shmyakalaec():
    """Комок грязи: булькающая отрыжка и чавканье, самый низкий в саду."""
    def burp(rng, d, pitch, f1, **more):
        t = clock(d)
        return talk(rng, d, pitch, f1, 1080, 0.75, 0.22, 0.12, width=130, **more) * gate(t, 27, 0.65, 2)

    bank("shmyakalaec",
        windup=(3, lambda i, r: mix(0.72, (squelch(r, 0.4, 180, 1500, 8), 0, 0.7), (burp(r, 0.5, ((0, 66 + 5 * i), (1, 108 + 6 * i)), ((0, 330), (1, 640)), attack=0.08), 0.12, 1.0))),
        hurt=(3, lambda i, r: mix(0.4, (burp(r, 0.24, ((0, 125 + 8 * i), (1, 78)), ((0, 720), (1, 420))), 0, 1.0), (squelch(r, 0.26, 250, 2200, 7), 0.02, 0.7))),
        death=(2, lambda i, r: mix(1.2, (burp(r, 0.7, ((0, 118 + 8 * i), (1, 48)), ((0, 700), (1, 300)), release=0.3), 0, 1.0), (squelch(r, 0.55, 150, 1300, 14), 0.5, 0.9), (chirp(0.16, 90, 190, 12), 0.9, 0.7))),
        strike=(3, lambda i, r: mix(0.4, (burp(r, 0.14, 112 + 9 * i, 560), 0, 0.8), (squelch(r, 0.2, 300, 2600, 5), 0.0, 0.9), (chirp(0.12, 420, 130, 20), 0.01, 0.8))),
        taunt=(2, lambda i, r: mix(0.8, *((mix(0.2, (burp(r, 0.13, 84 + 10 * ((k + i) % 2), 480), 0, 1.0), (squelch(r, 0.12, 300, 1800, 3), 0.05, 0.6)), 0.19 * k, 1.0) for k in range(3)))))


def flower():
    """Хмурый бутон: ворчливый зевок огромного цветка, листья шуршат. hit — шлепок по листьям, он же у Вьюколайца."""
    def yawn(rng, d, pitch, f1, f2, **more):
        return talk(rng, d, pitch, f1, f2, 0.95, 0.05, 0.42, width=120, **more)

    bank("flower",
        windup=(2, lambda i, r: mix(1.0, (yawn(r, 0.85, ((0, 100), (0.8, 165 + 14 * i), (1, 150)), ((0, 300), (1, 720)), ((0, 800), (1, 1150)), attack=0.25), 0, 1.0), (rustle(r, 0.9, ((0, 7), (1, 26))), 0, 0.45), (creak(r, 0.8, ((0, 9), (1, 30)), 330), 0, 0.35))),
        hurt=(3, lambda i, r: mix(0.65, (yawn(r, 0.42, ((0, 235 + 20 * i), (0.15, 270 + 20 * i), (1, 130)), ((0, 780), (1, 420)), ((0, 1500), (1, 900)), release=0.15), 0, 1.0), (rustle(r, 0.4, 28), 0.03, 0.6))),
        death=(2, lambda i, r: mix(1.9, (yawn(r, 1.4, ((0, 210), (1, 68 + 6 * i)), ((0, 700), (1, 280)), ((0, 1250), (1, 700)), release=0.6), 0, 1.0), (rustle(r, 1.3, ((0, 24), (1, 5))), 0.4, 0.5))),
        taunt=(3, lambda i, r: mix(1.35, (yawn(r, 1.2, ((0, 92), (0.3, 150 + 14 * i), (0.7, 138), (1, 84)), ((0, 340), (0.35, 760), (1, 380)), ((0, 780), (0.35, 1200), (1, 850)), attack=0.12, release=0.4), 0, 1.0), (rustle(r, 1.2, 19), 0, 0.5))),
        hit=(3, lambda i, r: mix(0.3, (punch("punch_hit", i + 1), 0, 0.5), (noise(r, 0.13, 1600, 6500) * np.exp(-clock(0.13) * 40), 0, 0.8), (rustle(r, 0.2, 35), 0.03, 0.4))),
        hit_heavy=(2, lambda i, r: mix(0.5, (punch("punch_hit_heavy", i + 1), 0, 0.8), (noise(r, 0.2, 1100, 6000) * np.exp(-clock(0.2) * 24), 0, 0.8), (creak(r, 0.2, 70, 480), 0.02, 0.6), (rustle(r, 0.35, 26), 0.06, 0.5))))


# ---------------------------------------------------------------- Гнездо Ветров
def acorn():
    """Жёлудь: стучит собой, как деревянная коробочка, и мычит под шляпкой."""
    def knock(f, decay=1.0):
        return body(f, WOOD, 0.16, decay)

    def hum(rng, d, pitch):
        return band(talk(rng, d, pitch, 300, 820, 1.2, 0.02, 0.0, width=80), 80, 1100)

    bank("acorn",
        windup=(3, lambda i, r: mix(0.8, (ticks(0.5, ((0, 9), (1, 27)), lambda n, k: knock(430 + 40 * i + 330 * k) * (0.5 + 0.5 * k)), 0, 1.0), (hum(r, 0.5, ((0, 170), (1, 290 + 15 * i))), 0, 0.45))),
        hurt=(3, lambda i, r: mix(0.36, (knock(760 + 90 * i), 0, 1.0), (hum(r, 0.18, ((0, 330 + 25 * i), (1, 210))), 0.03, 0.9), (knock(520), 0.13, 0.4))),
        death=(2, lambda i, r: mix(1.3, (hum(r, 0.4, ((0, 330), (1, 120))), 0, 0.8), (ticks(0.9, ((0, 15), (1, 4)), lambda n, k: knock((780 + 60 * i) * r.uniform(0.8, 1.1) * (1 - 0.45 * k)) * (1 - 0.6 * k)), 0.1, 1.0))),
        strike=(3, lambda i, r: mix(0.3, (knock(350 + 30 * i, 0.7), 0, 1.0), (hum(r, 0.13, 260 + 25 * i), 0.0, 0.7), (knock(700), 0.06, 0.35))),
        taunt=(2, lambda i, r: mix(0.6, (knock(620), 0, 1.0), (knock(620), 0.12, 0.8), (knock(880 - 420 * i), 0.24, 1.0), (hum(r, 0.16, 240), 0.28, 0.5))),
        hit=(3, lambda i, r: mix(0.25, (punch("punch_hit", i + 1), 0, 0.5), (knock(470 + 55 * i, 0.8), 0, 1.0))),
        hit_heavy=(3, lambda i, r: mix(0.45, (punch("punch_hit_heavy", i + 1), 0, 0.7), (knock(290 + 25 * i, 0.5), 0, 1.0), (creak(r, 0.12, 85, 900), 0.03, 0.4), (knock(610), 0.12, 0.3))))


def buzz(rng, d, pitch, mouth=900, wing=42, depth=0.45, vibrato=0.0, **more):
    """Насекомое поёт в гребёнку: плоский зубчатый звук и дрожь крыла."""
    t = clock(d)
    pitch = line(t, pitch) * (1 + vibrato * np.sin(2 * np.pi * 6 * t))
    voice = vowel(rng, pitch, ((line(t, mouth), 220, 0.8), (2300, 420, 0.9), (4100, 700, 0.55)), 0.12, 0.015, 0.0)
    return voice * gate(t, wing, depth) * envelope(t, more.get("attack", 0.02), more.get("release", 0.06))


def zhuzhulaec():
    """Жужулаец: вежливое «жжю?» в гребёнку. minion_* — мелочь, выше и короче."""
    def chitin(i, f, decay):
        return body(f, ((1, 1, 55), (1.9, 0.8, 70), (3.3, 0.6, 95)), 0.12, decay)

    def set_of(high, short, seed=""):
        return {
            f"windup{seed}": (3, lambda i, r: buzz(r, 0.55 * short, ((0, (190 + 12 * i) * high), (0.6, 260 * high), (1, (430 + 25 * i) * high)), ((0, 600), (1, 1300)), ((0, 26), (1, 55)))),
            f"hurt{seed}": (3, lambda i, r: buzz(r, 0.24 * short, ((0, 380 * high), (0.2, (470 + 40 * i) * high), (1, 240 * high)), ((0, 1300), (1, 700)), 60, 0.6)),
            f"death{seed}": (2, lambda i, r: buzz(r, 0.85 * short, ((0, (450 + 30 * i) * high), (0.35, 330 * high), (1, 95 * high)), ((0, 1200), (1, 500)), ((0, 50), (1, 9)), 0.9, release=0.2)),
            f"strike{seed}": (3, lambda i, r: buzz(r, 0.32 * short, ((0, (330 + 25 * i) * high), (0.3, (560 + 30 * i) * high), (1, 300 * high)), 1300, 70, 0.3)),
        }

    bank("zhuzhulaec", **set_of(1.0, 1.0),
        taunt=(2, lambda i, r: mix(0.65, (buzz(r, 0.17, ((0, 300), (1, 330)), 900), 0, 1.0), (buzz(r, 0.3, ((0, 400 - 50 * i), (1, 290 + 90 * i)), ((0, 1200), (1, 700))), 0.22, 1.0))),
        hit=(3, lambda i, r: mix(0.25, (punch("punch_hit", i + 1), 0, 0.6), (chitin(i, 850 + 110 * i, 1), 0, 0.9))),
        hit_heavy=(3, lambda i, r: mix(0.45, (punch("punch_hit_heavy", i + 1), 0, 0.9), (chitin(i, 560 + 60 * i, 0.7), 0, 0.9), (chitin(i, 1100, 1), 0.06, 0.5))))
    bank("zhuzhulaec_minion", **{k: (2, v[1]) for k, v in set_of(1.75, 0.65).items() if k != "hurt"})


def queen():
    """Королева: то же жужжание, но грудное, с оперной дрожью и вторым голосом."""
    def sing(rng, d, pitch, mouth, **more):
        low = buzz(rng, d, pitch, mouth, 24, 0.25, 0.035, **more)
        pitch = [(at, f * 1.5) for at, f in pitch]
        return unit(low + 0.55 * buzz(rng, d, pitch, mouth, 31, 0.3, 0.03, **more) + 0.8 * talk(rng, d, [(at, f / 1.5) for at, f in pitch], mouth, 1300, 0.9, 0.01, 0.0, **more))

    bank("queen",
        windup=(3, lambda i, r: sing(r, 0.7, ((0, 125 + 8 * i), (0.7, 180 + 10 * i), (1, 235 + 12 * i)), ((0, 420), (1, 850)), attack=0.08)),
        hurt=(3, lambda i, r: sing(r, 0.45, ((0, 260 + 20 * i), (0.2, 320 + 20 * i), (1, 170)), ((0, 950), (1, 520)), release=0.15)),
        death=(2, lambda i, r: sing(r, 1.6, ((0, 300 + 20 * i), (0.3, 340), (0.5, 230), (1, 82)), ((0, 950), (1, 380)), release=0.6)),
        taunt=(3, lambda i, r: mix(1.4, (sing(r, 0.3, ((0, 170), (1, 180 + 10 * i)), 620), 0, 0.85), (sing(r, 0.95, ((0, 255), (0.15, 268 + 12 * i), (0.8, 262), (1, 200)), ((0, 600), (0.3, 980), (1, 700)), release=0.3), 0.34, 1.0))))


def blower():
    """Надувала: резиновая уточка. Вдох и выдох у неё уже есть (enemies/blower_*)."""
    def duck(rng, d, pitch, **more):
        t = clock(d)
        return talk(rng, d, pitch, ((0, 1100), (1, 1500)), 2900, 0.25, 0.03, 0.05, width=200, top=(4300, 500, 0.3), **more) * gate(t, 64, 0.35)

    bank("blower",
        hurt=(3, lambda i, r: mix(0.36, (duck(r, 0.13, ((0, 520 + 50 * i), (0.3, 760 + 50 * i), (1, 600))), 0, 1.0), (duck(r, 0.11, ((0, 640), (1, 430))), 0.16, 0.6))),
        death=(2, lambda i, r: mix(0.95, (noise(r, 0.06, 500, 5000) * np.exp(-clock(0.06) * 70), 0, 1.0), (duck(r, 0.7, ((0, 820 + 60 * i), (0.4, 600), (1, 210)), release=0.2) * gate(clock(0.7), ((0, 26), (1, 9)), 0.8), 0.06, 0.8))),
        taunt=(2, lambda i, r: mix(0.5, (duck(r, 0.12, ((0, 500), (1, 560))), 0, 1.0), (duck(r, 0.18, ((0, 560 + 80 * i), (1, 470))), 0.17, 1.0))),
        hit=(3, lambda i, r: mix(0.25, (punch("punch_hit", i + 1), 0, 0.7), (chirp(0.16, 170 + 20 * i, 95, 20), 0, 1.0), (duck(r, 0.05, 900), 0.02, 0.2))))


# ---------------------------------------------------------------- боссы и заводные
def titan():
    """Титан — чугунная печь: пламя гудит в трубе, заслонка лязгает. ember_* — угольки: треск и «пых»."""
    iron = load("Iron - Thick - HIT - Hammer.wav")

    def furnace(rng, d, pitch, rate, **more):
        t = clock(d)
        flame = noise(rng, d, 70, 900, 1.2) * gate(t, rate, 0.7)
        stove = unit(through(flame, body(74, METAL, 0.5), 0.35, 0.0))
        voice = talk(rng, d, pitch, 330, 640, 0.8, 0.08, 0.2, **more)
        return unit((stove * 0.9 + voice * 0.8) * envelope(t, more.get("attack", 0.05), more.get("release", 0.2)))

    def door(shift, d=0.5):
        return fade_out(band(resample(iron, shift), 90, 3000)[: int(d * SR)], d * 0.6)

    def crackle(rng, d, count):
        y = np.zeros(int(d * SR))
        for at in rng.uniform(0, d - 0.03, count):
            put(y, noise(rng, 0.012, 1500, 7500) * np.exp(-clock(0.012) * 350), at, rng.uniform(0.3, 1.0))
        return y

    def puff(rng, d, f0, f1):
        t = clock(d)
        return unit(noise(rng, d, 1200, 6000) * envelope(t, 0.01, d * 0.7) * 0.5 + chirp(d, f0, f1, 9))

    bank("titan",
        windup=(3, lambda i, r: mix(1.1, (furnace(r, 0.95, ((0, 48), (1, 84 + 6 * i)), ((0, 7), (1, 19)), attack=0.2), 0, 1.0), (door(-9 - i, 0.4), 0, 0.45), (crackle(r, 0.9, 14), 0, 0.3))),
        hurt=(3, lambda i, r: mix(1.0, (door(-6 - i, 0.8), 0, 1.0), (furnace(r, 0.7, ((0, 125 + 8 * i), (1, 60)), 16, release=0.35), 0.02, 0.9))),
        death=(2, lambda i, r: mix(2.4, (furnace(r, 2.1, ((0, 98 + 6 * i), (1, 36)), ((0, 13), (1, 3)), release=1.2), 0, 1.0), (noise(r, 1.5, 2500, 8000) * envelope(clock(1.5), 0.2, 1.0), 0.6, 0.22), (door(-11, 0.7), 1.4, 0.5))),
        taunt=(3, lambda i, r: mix(1.7, (furnace(r, 1.5, ((0, 58), (0.3, 104 + 8 * i), (0.7, 96), (1, 52)), ((0, 9), (0.4, 22), (1, 8)), attack=0.1, release=0.6), 0, 1.0), (door(-8, 0.5), 0.05, 0.5), (crackle(r, 1.4, 26), 0.1, 0.35))),
        ember_windup=(2, lambda i, r: mix(0.5, (puff(r, 0.42, 300, 900 + 120 * i), 0, 1.0), (crackle(r, 0.4, 12), 0, 0.6))),
        ember_hurt=(2, lambda i, r: mix(0.3, (puff(r, 0.16, 900 + 100 * i, 420), 0, 1.0), (crackle(r, 0.22, 8), 0.02, 0.7))),
        ember_death=(2, lambda i, r: mix(0.7, (puff(r, 0.14, 700, 1300 + 100 * i), 0, 0.8), (noise(r, 0.5, 3000, 9000) * np.exp(-clock(0.5) * 8), 0.1, 0.6), (crackle(r, 0.5, 9), 0.12, 0.5))))


def golem():
    """Заводной голем: трещотка, пружина и жестяной звон. Большой — golem_big, на семь полутонов ниже."""
    box = load("Toolbox - DROP.wav")

    def tick(f):
        return body(f, METAL, 0.05, 6)

    def tin(f, d=0.4, decay=1.6):
        return body(f, METAL, d, decay)

    sounds = dict(
        windup=(3, lambda i, r: mix(0.75, (ticks(0.5, ((0, 13), (1, 42)), lambda n, k: tick(1500 + 90 * i + 700 * k + 220 * (n % 2))), 0, 1.0), (boing(0.25, 330 + 40 * i, 17, 0.2, 12), 0.45, 0.6))),
        hurt=(3, lambda i, r: mix(0.6, (tin(610 + 80 * i, 0.5, 1.3), 0, 1.0), (boing(0.35, 300 + 30 * i, 21, 0.25, 9), 0.03, 0.7))),
        death=(2, lambda i, r: mix(1.7, (boing(0.9, 420 - 60 * i, 11, 0.45, 4), 0, 1.0), (ticks(1.1, ((0, 34), (1, 4)), lambda n, k: tick(1900 - 1000 * k) * (1 - 0.5 * k)), 0.2, 0.9), (tin(260), 1.35, 0.5))),
        strike=(3, lambda i, r: mix(0.6, (band(box[: int(0.4 * SR)], 120, 5000), 0, 0.5), (tin(300 + 35 * i, 0.5, 1.4), 0, 1.0), (punch("punch_hit_heavy", i + 1), 0, 0.7))),
        hit=(3, lambda i, r: mix(0.3, (tin(820 + 110 * i, 0.25, 3.5), 0, 1.0), (punch("punch_hit", i + 1), 0, 0.4))))
    bank("golem", **sounds)
    bank("golem_big", **{k: (n, lambda i, r, make=make: resample(make(i, r), -7)) for k, (n, make) in sounds.items()})


def hollow(rng, x, d=0.7):
    """Пустой зал: длинный тусклый отзвук."""
    t = clock(d)
    return through(x, noise(rng, d, 250, 2600) * np.exp(-t * 7), 0.35, d * 0.8)


def echo_shade():
    """Отголосок: «у-у», пущенное задом наперёд, — звук вырастает и обрывается. Тень Тико (shadow_tiko) — ниже и вдвоём."""
    def wail(rng, d, pitch, high, f1):
        a = talk(rng, d, [(at, f * high) for at, f in pitch], f1, 1050, 2.0, 0.01, 0.22, width=90, attack=0.02, release=d * 0.5)
        if high < 1: # второй голос октавой ниже
            a = a + 0.8 * talk(rng, d, [(at, f * high * 0.503) for at, f in pitch], f1, 900, 1.2, 0.03, 0.1, width=90, release=d * 0.5)
        return hollow(rng, a)

    def sounds(high):
        return dict(
            windup=(3, lambda i, r: wail(r, 0.4, ((0, 560 + 40 * i), (1, 330)), high, 430)[::-1][int(0.25 * SR):]),
            hurt=(3, lambda i, r: wail(r, 0.24, ((0, 640 + 60 * i), (1, 400)), high, ((0, 800), (1, 420)))),
            death=(2, lambda i, r: mix(1.6, (wail(r, 0.5, ((0, 700), (1, 380)), high, 450)[::-1], 0, 0.7), (wail(r, 0.7, ((0, 380), (1, 800 + 80 * i)), high, ((0, 420), (1, 800))), 0.5, 1.0))),
            strike=(3, lambda i, r: mix(0.5, (unit(noise(r, 0.12, 500, 3500) * np.linspace(0, 1, int(0.12 * SR)) ** 2), 0, 0.8), (wail(r, 0.14, ((0, 480 + 50 * i), (1, 250)), high, 600), 0.1, 1.0))))
    bank("echo_shade", **sounds(1.0))
    bank("shadow_tiko", **sounds(0.62))


def void_echo():
    """Эхо Пустоты: огромная стеклянная чаша. Поёт по краю, звенит от удара."""
    def bowl(rng, d, f, glide=((0, 1), (1, 1)), attack=0.3, release=0.5):
        t = clock(d)
        bend = line(t, glide)
        y = sum(g * np.sin(2 * np.pi * np.cumsum(f * ratio * split * bend) / SR + rng.uniform(0, 6)) for ratio, g, _ in GLASS for split in (1, 1.006))
        return unit(y) * envelope(t, attack, release)

    bank("void_echo",
        windup=(3, lambda i, r: bowl(r, 1.0, 270 + 25 * i, ((0, 0.8), (1, 1.25)), 0.5, 0.08)),
        hurt=(3, lambda i, r: mix(0.8, (body(620 + 80 * i, GLASS, 0.8, 2), 0, 1.0), (body(930 + 80 * i, GLASS, 0.5, 3), 0.03, 0.5))),
        death=(2, lambda i, r: mix(3.0, *((bowl(r, 2.8 - 0.35 * k, f, attack=0.15, release=1.6), 0.35 * k, 1.0) for k, f in enumerate((220, 277, 330, 440 + 110 * i))))),
        strike=(3, lambda i, r: mix(1.1, (load("Bluezone_BC0297_stone_impact_041.wav")[: int(0.9 * SR)], 0, 0.8), (body(175 + 20 * i, GLASS, 1.0, 1.4), 0, 1.0))),
        taunt=(2, lambda i, r: mix(1.8, (bowl(r, 1.6, 165 + 20 * i, ((0, 1.2), (0.4, 1), (1, 0.7)), 0.1, 0.8), 0, 1.0), (bowl(r, 1.6, 247 + 20 * i, ((0, 0.9), (1, 1.06)), 0.3, 0.8), 0, 0.7))))


def old_mushroom():
    """Старый Гриб: сонный дед, говорит в подушку. windup — вдох перед чихом, strike — чих, hurt — «м-м?», taunt — «а-га!»."""
    def gramps(rng, d, pitch, f1, f2=880, **more):
        return band(talk(rng, d, pitch, f1, f2, 1.0, 0.05, 0.3, **more) * gate(clock(d), 7, 0.18), 60, 1900)

    def sniff(rng, d):
        return noise(rng, d, 500, 2200) * curve(clock(d), (0, 0), (d * 0.85, 1), (d, 0))

    bank("old_mushroom",
        windup=(2, lambda i, r: mix(0.75, *((mix(0.25, (gramps(r, 0.15, ((0, 120 + 25 * k), (1, 160 + 30 * k + 8 * i)), 680), 0, 1.0), (sniff(r, 0.18), 0, 0.7)), 0.2 * k, 0.7 + 0.15 * k) for k in range(3)))),
        hurt=(3, lambda i, r: gramps(r, 0.38, ((0, 98 + 8 * i), (0.5, 104 + 8 * i), (1, 165 + 12 * i)), ((0, 260), (1, 330)), attack=0.04)),
        death=(1, lambda i, r: mix(2.1, (gramps(r, 1.9, ((0, 105), (0.25, 172), (1, 66)), ((0, 350), (0.3, 760), (1, 300)), attack=0.3, release=0.9), 0, 1.0), (noise(r, 0.9, 400, 1800) * envelope(clock(0.9), 0.3, 0.5), 1.1, 0.25))),
        strike=(2, lambda i, r: mix(1.2, (noise(r, 0.35, 900, 7000) * np.exp(-clock(0.35) * 13), 0, 1.0), (gramps(r, 0.28, ((0, 260 + 20 * i), (1, 120)), ((0, 420), (1, 600)), attack=0.004), 0.01, 1.0), (noise(r, 0.8, 200, 1100) * np.exp(-clock(0.8) * 5), 0.05, 0.6), (gramps(r, 0.35, ((0, 125), (1, 82)), 420), 0.6, 0.35))),
        taunt=(2, lambda i, r: mix(0.75, (gramps(r, 0.14, 118, 660), 0, 0.8), (gramps(r, 0.4, ((0, 185 + 15 * i), (1, 122)), ((0, 640), (1, 780)), 1180), 0.2, 1.0))))


def guinea_pig():
    """Свинки: свист «уить!», довольное «друр-р» и хруст сена."""
    def wheek(rng, i, d=0.34):
        t = clock(d)
        pitch = curve(t / d, (0, 620 + 40 * i), (0.35, 900 + 60 * i), (0.85, 2300 + 180 * i), (1, 2050))
        phase = 2 * np.pi * np.cumsum(pitch) / SR
        y = sum(np.sin(k * phase) / k ** 1.5 for k in range(1, 5))
        return unit(y + 0.08 * band(rng.standard_normal(len(t)), 1500, 6000)) * envelope(t, 0.03, 0.05) * curve(t / d, (0, 0.45), (0.5, 0.8), (1, 1))

    def crunch(rng, count):
        return mix(0.17 * count + 0.1, *((unit(sum(np.roll(noise(rng, 0.09, 1400, 6500) * np.exp(-clock(0.09) * 90), int(r * SR)) for r in (0, 0.018, 0.035))), 0.17 * k + rng.uniform(0, 0.02), rng.uniform(0.7, 1.0)) for k in range(count)))

    bank("guinea_pig",
        hurt_wheek=(3, lambda i, r: mix(0.75, (wheek(r, i), 0, 1.0), *(((wheek(r, i + 1, 0.26), 0.4, 0.9),) if i else ()))),
        taunt_purr=(2, lambda i, r: talk(r, 0.6, ((0, 250), (0.5, 290 + 30 * i), (1, 240)), 520, 1250, 1.1, 0.02, 0.06) * gate(clock(0.6), 19, 0.9)),
        taunt_munch=(3, lambda i, r: crunch(r, 3 + i % 2)))


# ---------------------------------------------------------------- прослушивание
NAMES = (("jakamcha", "Жакамча (было)"), ("gogolaets", "Гоголаец (было)"), ("armored_gogolaec", "Гоголаец в горшках"), ("bubulaec", "Бубулаец"), ("bubulek", "Бубулёк"),
    ("shmyakalaec", "Шмякалаец"), ("vyukolaec", "Вьюколаец"), ("flower", "Хмурый бутон"), ("zhuzhulaec", "Жужулаец"), ("zhuzhulaec_minion", "Мелочь жужулайцев"),
    ("queen", "Королева жужулайцев"), ("acorn", "Жёлудь"), ("blower", "Надувала"), ("titan", "Титан и угольки"), ("old_mushroom", "Старый Гриб"),
    ("echo_shade", "Отголосок"), ("shadow_tiko", "Тень Тико"), ("golem", "Заводной голем"), ("golem_big", "Большой голем"), ("void_echo", "Эхо Пустоты"), ("guinea_pig", "Свинки"))


def preview():
    folder = ROOT / "docs" / "design" / "audio"
    parts, marks, at = [], ["Голоса чудовищ: voices_preview.mp3. У каждого по порядку замах, удар, боль, насмешка, смерть (что есть).", ""], 0.0
    for who, title in NAMES:
        files = sorted((OUT / who).glob("*.wav"))
        order = [f for kind in ("windup", "swing", "strike", "snap", "hurt", "taunt", "ember_windup", "ember_hurt", "ember_death", "death") for f in files if f.stem[:-3] == kind or f.stem.startswith(kind + "_") and f.stem[:-3] in ("hurt_wheek", "taunt_purr", "taunt_munch")]
        marks.append(f"{int(at // 60)}:{at % 60:04.1f}  {title}")
        for f in [f for f in order if f.stem[-1] in "12"]:
            x = np.concatenate([read(f).mean(1), np.zeros(int(0.15 * SR))])
            parts.append(x)
            at += len(x) / SR
        parts.append(np.zeros(int(0.85 * SR)))
        at += 0.85
    write(folder / "voices_preview.mp3", np.concatenate(parts), "-b:a", "160k")
    (folder / "voices_preview.txt").write_text("\n".join(marks) + "\n", encoding="utf-8")


if __name__ == "__main__":
    jobs = {f.__name__: f for f in (armored_gogolaec, bubulaec, bubulek, vyukolaec, shmyakalaec, flower, acorn, zhuzhulaec, queen, blower,
        titan, golem, echo_shade, void_echo, old_mushroom, guinea_pig, preview)}
    for job in sys.argv[1:] or jobs:
        jobs[job]()
