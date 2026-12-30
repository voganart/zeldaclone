"""Предметы уровня 3 «Гнездо Ветров» (концепт docs/design/sketches/level_03/level_03_route.png).
  blender.exe -b --factory-startup --python tools/blender/gen_windhive.py
-> assets/models/environment/windhive/windhive.glb. Пол площадок — на y = 0. Борт низкий спереди (+z) и сзади (-z): там прыгают."""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_memory_props as g  # noqa: E402
from gen_memory_props import Part, V, cell, flip  # noqa: E402
from gen_windtree import shade, soften  # noqa: E402

soften(Part)

g.OUT = os.path.join(g.ROOT, "assets", "models", "environment", "windhive")
WOOD, WOOD_LIGHT, WOOD_DARK, STONE, SOOT, ROPE, BONE, STRAW = (7, 2), (3, 3), (1, 1), (1, 3), (2, 4), (7, 2), (5, 2), (2, 1)
TAU = math.tau


def polar(a, r, y):
    """Угол 0 смотрит на +z"""
    return V((r * math.sin(a), y, r * math.cos(a)))


def side(a):
    """0 у прохода, 1 на боках"""
    s = min(max((abs(math.sin(a)) - 0.42) / 0.33, 0.0), 1.0)
    return s * s * (3 - 2 * s)


def save(part, name, low, high):
    ob = part.build(name, cell, lambda c, v: flip(0.5 + v.x * 0.05, 0.55 * (1 - min(max((v.y - low) / (high - low), 0), 1))))
    shade(ob)


def charm(p, top, length, kind):
    """Оберег на верёвке"""
    end = V((top.x, top.y - length, top.z))
    p.tube([top, end], 0.03, ROPE, 5)
    if kind == 0:
        p.tube([end + V((0, 0.02, 0)), end + V((0, -0.5, 0))], 0.07, BONE, 6)
        for y in (0.0, -0.5):
            for x in (-0.08, 0.08):
                p.ball(end + V((x, y, 0)), (0.11, 0.10, 0.10), BONE, 7, 5)
    else:
        p.ball(end + V((0, -0.22, 0)), (0.17, 0.27, 0.17), BONE, 8, 6, warp=lambda q: V((q.x * (1.15 + q.y * 1.6), q.y, q.z * (1.15 + q.y * 1.6))))
        p.ball(end + V((0, 0.03, 0)), (0.06, 0.06, 0.06), WOOD_DARK, 6, 4)


def platform(name, R, spikes, seed):
    rnd = random.Random(seed)
    p = Part()
    inner, step = R - 0.12, 0.62                                # пол: доски, обрезанные по кругу
    n = int(2 * inner / step) + 1
    for i in range(n):
        z0, z1 = -inner + i * step, min(-inner + (i + 1) * step - 0.03, inner)
        if z1 - z0 < 0.12:
            continue
        w0, w1 = (math.sqrt(max(inner ** 2 - z * z, 0.04)) for z in (z0, z1))
        cut = rnd.uniform(-0.45, 0.45) * R
        for s, x0a, x0b, x1a, x1b in ((0, -w0, -w1, cut - 0.02, cut - 0.02), (1, cut + 0.02, cut + 0.02, w0, w1)):
            if min(x1a - x0a, x1b - x0b) < 0.2:
                continue
            c, dy = WOOD_LIGHT if rnd.random() < 0.88 else WOOD, rnd.uniform(-0.025, 0.0)
            top = [(x0a, dy, z0), (x1a, dy, z0), (x1b, dy, z1), (x0b, dy, z1)]
            p.solid(top + [(x, -0.18, z) for x, _, z in top], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], c, 0.03, WOOD_LIGHT)
    deep = 0.30 * R                                             # днище-чаша: тёмная основа и венки поверх
    m, prof = 24, [(R - 0.05, -0.12), (R * 0.93, -0.35 * deep), (R * 0.68, -0.75 * deep), (R * 0.32, -deep)]
    p.add([polar(TAU * k / m, r, y) for r, y in prof for k in range(m)],
          [(a * m + k, a * m + (k + 1) % m, (a + 1) * m + (k + 1) % m, (a + 1) * m + k) for a in range(3) for k in range(m)] + [tuple(range(m)), tuple(range(3 * m, 4 * m))], WOOD_DARK)

    def wreath(r, y, thick, color, waves, phase, amp, rim):
        k = max(28, int(r * 9))
        pts = []
        for i in range(k):
            a = TAU * i / k
            up = y if not rim else 0.02 + (y - 0.02) * (0.12 + 0.88 * side(a))
            pts.append(polar(a, r + amp * math.sin(waves * a + phase), up + amp * 0.8 * math.cos(waves * a + phase) * (side(a) if rim else 1)))
        p.tube(pts, thick, color, 6, closed=True)
    waves = max(5, round(R * 1.3))
    for i, (r, y, t) in enumerate(((R + 0.04, -0.28, 0.17), (R, -0.55, 0.16), (R * 0.90, -0.48 * deep - 0.15, 0.16), (R * 0.77, -0.70 * deep, 0.15), (R * 0.60, -0.88 * deep, 0.14), (R * 0.40, -1.02 * deep, 0.13))):
        wreath(r, y, t, (WOOD, WOOD_DARK, WOOD, WOOD_LIGHT)[i % 4], waves, i * 1.9, 0.15, False)
    for i, (y, t) in enumerate(((0.10, 0.19), (0.34, 0.17), (0.56, 0.16), (0.78, 0.15))):
        wreath(R + 0.05 + 0.03 * i, y, t, (WOOD, WOOD_LIGHT, WOOD_DARK, WOOD)[i], waves, i * TAU / 4 + 0.4, 0.20, True)
    for i in range(spikes):                                     # острые прутья: на боках длинные, у прохода короткие и наружу
        a = TAU * (i + 0.5 + rnd.uniform(-0.25, 0.25)) / spikes
        k = side(a)
        if k < 0.3:                                             # проход чистый: сюда приземляются
            continue
        long, lean = (0.55 + 1.25 * k) * rnd.uniform(0.85, 1.15), 0.95 - 0.45 * k
        root, twist = polar(a, R - 0.10, -0.38), rnd.uniform(-0.12, 0.12)
        tip = polar(a + twist, R + 0.1 + long * lean, -0.25 + long * k + (0.1 if k < 0.3 else 0.35))
        mid = root.lerp(tip, 0.55) + polar(a, 0.10, 0)
        p.tube([root, mid, tip], [0.11, 0.085, 0.015], STRAW if i % 3 else WOOD_LIGHT, 6)
    for i in range(5 if R > 5 else 3):                          # обереги под краем
        a = TAU * (i + 0.35) / (5 if R > 5 else 3)
        charm(p, polar(a, R * 0.96, -0.5), rnd.uniform(0.7, 1.4), i % 2)
    save(p, name, -deep, 1.6)


def vent():
    """Каменная свистулька: между спиральными рёбрами видно тёмное нутро"""
    p = Part()

    def lathe(prof, color, seg=28):
        p.solid([polar(TAU * k / seg, r, y) for r, y in prof for k in range(seg)],
                [(a * seg + k, a * seg + (k + 1) % seg, (a + 1) % len(prof) * seg + (k + 1) % seg, (a + 1) % len(prof) * seg + k) for a in range(len(prof)) for k in range(seg)], color)
    lathe([(1.62, 0.0), (1.62, 0.16), (1.52, 0.27), (1.16, 0.27), (1.12, 0.20), (1.12, 0.0)], STONE)
    seg = 28
    p.solid([polar(TAU * k / seg, 1.14, y) for y in (0.10, 0.02) for k in range(seg)], [tuple(range(seg)), tuple(range(seg, 2 * seg))] + [(k, (k + 1) % seg, seg + (k + 1) % seg, seg + k) for k in range(seg)], SOOT)
    p.tube([(0, 0.05, 0), (0, 0.24, 0), (0, 0.29, 0)], [0.36, 0.36, 0.28], STONE, 14)
    for i in range(9):
        vs, n = [], 6
        for k in range(n + 1):
            t = k / n
            a, r, w = TAU * i / 9 + 1.05 * t, 0.30 + 0.88 * t, 0.075 + 0.075 * t
            d = V((math.cos(a), 0, -math.sin(a)))
            c = polar(a, r, 0)
            vs += [c - d * w + V((0, 0.10, 0)), c + d * w + V((0, 0.10, 0)), c + d * w + V((0, 0.25, 0)), c - d * w + V((0, 0.25, 0))]
        fs = [(0, 1, 2, 3), tuple(4 * n + j for j in (3, 2, 1, 0))]
        fs += [(4 * k + j, 4 * k + (j + 1) % 4, 4 * k + 4 + (j + 1) % 4, 4 * k + 4 + j) for k in range(n) for j in range(4)]
        p.solid(vs, fs, STONE)
    save(p, "StoneWhistle", -0.4, 0.3)


def house():
    """Домик-гнездо: соломенные жгуты кольцами, круглый вход"""
    p, R, H, dh = Part(), 1.75, 3.0, 1.75

    def rad(y):
        t = min(max(y / H, 0), 1)
        return R * (0.90 + 0.42 * t) * math.sqrt(max(1 - t ** 2.0, 0.0))

    def door(y):
        return 0.50 * (max(1 - (y / dh) ** 3, 0.0)) ** 0.5 if y < dh else 0.0
    rows = 15
    for i in range(rows):
        y = 0.12 + (H - 0.22) * i / (rows - 1)
        r, d = max(rad(y), 0.10), door(y)
        k = max(8, int(r * 14))
        col = (STRAW, STRAW, WOOD_LIGHT, STRAW, STRAW)[i % 5]
        if d > 0.02:
            pts = [polar(d + (TAU - 2 * d) * j / k, r, y + 0.045 * math.sin(j * 1.1 + i * 2)) for j in range(k + 1)]
            p.tube(pts, 0.135, col, 6)
        else:
            p.tube([polar(TAU * j / k, r, y + 0.045 * math.sin(j * 1.1 + i * 2)) for j in range(k)], 0.135, col, 6, closed=True)
    m, n = 28, 14                                               # нутро: закрывает щели между жгутами
    vs = []
    for i in range(n + 1):
        y = 0.02 + (H - 0.08) * i / n
        d = door(y) - 0.02 if door(y) > 0.02 else 0.0
        vs += [polar(d + (TAU - 2 * d) * j / m, max(rad(y) - 0.07, 0.02), y) for j in range(m + 1)]
    p.add(vs, [(i * (m + 1) + j, i * (m + 1) + j + 1, (i + 1) * (m + 1) + j + 1, (i + 1) * (m + 1) + j) for i in range(n) for j in range(m)], WOOD_DARK)
    arch = []
    for j in range(13):
        t = math.pi * j / 12
        y = 0.02 + dh * 0.99 * math.sin(t) ** 0.75
        arch.append(polar(-math.cos(t) * 0.53, rad(y) + 0.06, y))
    p.tube(arch, 0.13, WOOD, 7)
    p.tube([polar(TAU * j / 26, rad(0) + 0.08, 0.10) for j in range(26)], 0.17, WOOD, 6, closed=True)
    p.tube([(0, H - 0.15, 0), (0.05, H + 0.12, 0), (0.16, H + 0.32, 0.03)], [0.17, 0.12, 0.05], WOOD, 6)
    rnd = random.Random(3)
    for j in range(9):                                          # выбившиеся соломины
        a, y = rnd.uniform(0.8, TAU - 0.8), rnd.uniform(0.6, 2.3)
        s = polar(a, rad(y) + 0.05, y)
        p.tube([s, s + polar(a + rnd.uniform(-0.6, 0.6), 0.38, rnd.uniform(0.05, 0.25))], [0.035, 0.008], STRAW, 5)
    save(p, "NestHouse", -0.5, 3.2)
    q = Part()                                                  # свет в глубине входа
    q.add([polar(0.62 * (2 * j / 10 - 1), 1.05, y) for y in (0.05, 1.8) for j in range(11)], [(j, j + 1, 12 + j, 11 + j) for j in range(10)], STRAW)
    save(q, "NestHouseGlow", 0, 2)


def bridge():
    """Плетёный мостик: 4 м по z, пол на y = 0"""
    p, rnd = Part(), random.Random(8)
    for x in (-0.62, 0.62):
        p.tube([(x, -0.20 + 0.04 * math.sin(i * 2 + x), -2.05 + i * 0.41) for i in range(11)], 0.12, WOOD_DARK, 6)
    for i in range(10):
        p.box((rnd.uniform(-0.04, 0.04), -0.07 + rnd.uniform(-0.015, 0.0), -1.80 + 0.40 * i), (1.75 + rnd.uniform(-0.1, 0.1), 0.12, 0.36), rnd.choice((WOOD, WOOD_LIGHT, WOOD_LIGHT)), rot=(0, rnd.uniform(-2, 2), 0), bevel=0.03, edge=WOOD_LIGHT)
    for s in (-1, 1):
        for k in range(2):
            p.tube([(s * (0.93 + 0.06 * math.sin(i * 1.3 + k * 3.14)), 0.04 + 0.07 * math.cos(i * 1.3 + k * 3.14), -2.05 + i * 0.342) for i in range(13)], 0.085, (WOOD, WOOD_LIGHT)[k], 6)
    save(p, "NestBridge", -1.0, 0.3)


g.reset_scene()
platform("NestPlatformL", 6.5, 20, 1)
platform("NestPlatformS", 3.6, 14, 2)
platform("NestArena", 13.0, 34, 5)                          # арена Королевы, сцена WindArena.tscn
vent()
house()
bridge()
g.export("windhive")
