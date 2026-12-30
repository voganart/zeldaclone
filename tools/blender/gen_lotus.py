"""Загадка острова лотоса, уровень 2 (концепты docs/design/sketches/level_02/level_02_places.png и level_02_props.png).
  blender.exe -b --factory-startup --python tools/blender/gen_lotus.py
-> assets/models/environment/sunken_gardens/lotus/lotus.glb. Пол на y = 0, зеркало смотрит в +z, ручка торчит в -z."""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_memory_props as g  # noqa: E402
from gen_memory_props import Part, V, cell, flip  # noqa: E402

g.OUT = os.path.join(g.ROOT, "assets", "models", "environment", "sunken_gardens", "lotus")
STONE, STONE_DARK, STONE_LIGHT, GOLD, GOLD_DARK, TEAL, TEAL_DARK = (2, 3), (0, 4), (6, 4), (4, 8), (3, 8), (3, 9), (2, 9)
PINK, ROSE, CORAL, BLUSH, PALE, BLUE, LEAF, LEAF_DARK = (7, 11), (3, 7), (4, 7), (5, 7), (6, 7), (5, 11), (4, 9), (3, 9)
TAU = math.tau
EYE = 1.35                                                      # высота луча


def polar(a, r, y):
    """Угол 0 смотрит на +z"""
    return V((r * math.sin(a), y, r * math.cos(a)))


def save(part, name, low, high):
    part.build(name, cell, lambda c, v: flip(0.5 + v.x * 0.05, 0.55 * (1 - min(max((v.y - low) / (high - low), 0), 1))))


def lathe(p, prof, colors, seg=28, at=(0, 0, 0)):
    """Профиль снизу вверх; цвет — на каждый пояс"""
    c = V(at)
    for i in range(len(prof) - 1):
        (r0, y0), (r1, y1) = prof[i], prof[i + 1]
        p.add([c + polar(TAU * k / seg, r, y) for r, y in ((r0, y0), (r1, y1)) for k in range(seg)],
              [(k, (k + 1) % seg, seg + (k + 1) % seg, seg + k) for k in range(seg)], colors[i % len(colors)])
    for (r, y), c2 in ((prof[0], colors[0]), (prof[-1], colors[(len(prof) - 2) % len(colors)])):
        p.add([c + polar(TAU * k / seg, r, y) for k in range(seg)], [tuple(range(seg))], c2)


def sheet(p, f, rows, color, thick, cols=4):
    """Лепесток f(t, s): t вдоль, s поперёк от -1 до 1; наружная сторона +z, у кончика сходится"""
    n = cols + 1
    front = [f(i / rows, 2 * j / cols - 1) for i in range(rows + 1) for j in range(n)]
    vs = []
    for i in range(rows + 1):                                   # толщина по нормали, к краю тоньше
        for j in range(n):
            q = i * n + j
            du = front[min(i + 1, rows) * n + j] - front[max(i - 1, 0) * n + j]
            m = min(i, rows - 1) * n
            dv = front[m + n - 1] - front[m]
            vs.append(front[q] - dv.cross(du).normalized() * thick * (1 - 0.6 * abs(2 * j / cols - 1)))
    base = len(front)
    fs = [(i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j) for i in range(rows) for j in range(cols)]
    fs += [tuple(base + q for q in reversed(t)) for t in fs]
    rim = [j for j in range(n)] + [i * n + cols for i in range(1, rows + 1)] + [rows * n + j for j in range(cols - 1, -1, -1)] + [i * n for i in range(rows - 1, 0, -1)]
    fs += [(rim[k], rim[(k + 1) % len(rim)], base + rim[(k + 1) % len(rim)], base + rim[k]) for k in range(len(rim))]
    p.add(front + vs, fs, color)


def small_petal(p, center, yaw, lean, length, width, color, curl=0.12, r0=0.05):
    """Лепесток цветка: lean — наклон от вертикали наружу"""
    def f(t, s):
        w = width * (0.35 + 0.65 * math.sin(math.pi * min(t / 0.55, 1) / 2)) if t < 0.55 else width * max(1 - ((t - 0.55) / 0.45) ** 1.6, 0.03)
        y, z = t * length, curl * (math.sin(math.pi * t) - 0.9 * s * s * w / width)
        zz, yy = r0 + y * math.sin(lean) + z * math.cos(lean), y * math.cos(lean) - z * math.sin(lean)
        x = s * w
        return V(center) + V((x * math.cos(yaw) + zz * math.sin(yaw), yy, -x * math.sin(yaw) + zz * math.cos(yaw)))
    sheet(p, f, 5, color, 0.03, 2)


def wheel_base():
    p = Part()
    lathe(p, [(1.92, -0.25), (1.88, -0.06), (1.68, 0.05), (1.50, 0.05), (1.48, 0.015), (1.34, 0.015), (1.32, 0.05), (0.62, 0.05)],
          [STONE_DARK, STONE_LIGHT, STONE, GOLD_DARK, GOLD, GOLD_DARK, STONE], 30)
    save(p, "WheelBase", -0.6, 0.1)


def wheel_turn():
    p = Part()
    lathe(p, [(0.56, 0.02), (0.56, 0.34), (0.48, 0.42), (0.30, 0.44)], [STONE, STONE_LIGHT, STONE], 14)
    lathe(p, [(0.59, 0.14), (0.61, 0.16), (0.61, 0.24), (0.59, 0.26)], [GOLD], 14)
    p.tube([(0, 0.40, 0), (0, 0.62, 0), (0, 0.80, 0), (0, 0.98, 0)], [0.24, 0.13, 0.12, 0.20], TEAL, 8)
    p.box((0, 0.66, -0.86), (0.15, 0.15, 1.50), TEAL, bevel=0.03, edge=LEAF)              # ручка: в неё упирается герой
    for z in (-0.50, -1.10):
        p.box((0, 0.66, z), (0.21, 0.21, 0.09), GOLD, bevel=0.02)
    p.ball((0, 0.66, -1.66), (0.19, 0.19, 0.19), GOLD, 10, 7)
    p.tube([(0, 0.62, -1.41), (0, 0.24, -1.41)], 0.055, TEAL_DARK, 6)                     # каток в желобе
    p.tube([(-0.06, 0.17, -1.41), (0.06, 0.17, -1.41)], 0.155, GOLD_DARK, 12)
    c = (0, 0.94, 0)
    for i in range(9):                                          # нижний ряд лежит, верхний стоит, спереди ниже — не закрывать зеркало
        a = TAU * i / 9
        small_petal(p, c, a, math.radians(72), 0.74, 0.21, PINK)
    for i in range(8):
        a = TAU * (i + 0.5) / 8
        front = max(math.cos(a), 0)
        small_petal(p, c, a, math.radians(30 + 38 * front), 0.86 - 0.32 * front, 0.21, PINK if i % 2 else CORAL)
    p.tube([(0, 0.95, 0), (0, EYE - 0.30, 0)], 0.07, GOLD_DARK, 6)
    p.tube([(0, EYE, -0.05), (0, EYE, 0.03)], 0.36, GOLD_DARK, 20)
    p.tube([(0.37 * math.sin(TAU * k / 20), EYE + 0.37 * math.cos(TAU * k / 20), 0.0) for k in range(20)], 0.065, GOLD, 6, closed=True)
    save(p, "WheelTurn", -0.3, 1.7)
    q = Part()                                                  # само зеркало: светится, когда на него падает луч
    q.ball((0, EYE, 0.03), (0.33, 0.33, 0.045), GOLD, 20, 6)
    save(q, "MirrorDisc", 0, 2)


def crystal():
    p = Part()
    lathe(p, [(0.86, -0.08), (0.88, 0.10), (0.74, 0.28), (0.34, 0.30)], [STONE, STONE_LIGHT, STONE], 12)
    for i in range(6):
        a = TAU * (i + 0.5) / 6
        small_petal(p, (0, 0.26, 0), a, math.radians(58), 0.62, 0.19, LEAF if i % 2 else LEAF_DARK, 0.12, 0.16)
        p.ball(polar(a, 0.72, 0.55), (0.05, 0.05, 0.05), GOLD, 6, 5)
    save(p, "CrystalBase", -0.5, 0.8)
    q = Part()
    n, prof = 6, [(0.20, 0.26), (0.32, 0.55), (0.34, 1.75)]
    q.add([polar(TAU * k / n, r, y) for r, y in prof for k in range(n)] + [V((0, 2.40, 0))],
          [(a * n + k, a * n + (k + 1) % n, (a + 1) * n + (k + 1) % n, (a + 1) * n + k) for a in range(2) for k in range(n)]
          + [(2 * n + k, 2 * n + (k + 1) % n, 3 * n) for k in range(n)] + [tuple(range(n))], BLUE)
    save(q, "CrystalGem", 0.2, 2.4)
    s = Part()                                                  # каменные створки: свет пускают только с открытой стороны
    for a, h in ((-35, 1.72), (-95, 1.86), (-155, 1.72)):
        c = polar(math.radians(a), 1.06, h / 2 - 0.05)
        s.box(c, (0.96, h + 0.1, 0.24), STONE, rot=(0, a, 0), bevel=0.07, edge=STONE_LIGHT)
        c = polar(math.radians(a), 1.06, h - 0.22)
        s.box(c, (1.00, 0.12, 0.29), GOLD, rot=(0, a, 0), bevel=0.02)
    save(s, "CrystalScreen", -0.5, 1.9)


def sun():
    p = Part()
    lathe(p, [(0.62, -0.06), (0.62, 0.14), (0.52, 0.22), (0.34, 0.24)], [STONE, STONE_LIGHT, STONE], 12)
    lathe(p, [(0.27, 0.22), (0.21, 0.62), (0.30, 0.86), (0.30, 0.94)], [STONE, STONE_LIGHT, GOLD], 8)
    p.tube([(0.40 * math.sin(TAU * k / 20), EYE + 0.40 * math.cos(TAU * k / 20), 0.0) for k in range(20)], 0.07, GOLD, 6, closed=True)
    for k in range(8):                                          # лучики солнца
        a = TAU * k / 8
        d = V((math.sin(a), math.cos(a), 0))
        if d.y > -0.9:
            p.tube([V((0, EYE, 0)) + d * 0.44, V((0, EYE, 0)) + d * 0.64], [0.075, 0.012], GOLD_DARK, 5)
    save(p, "SunLens", -0.4, 1.8)
    q = Part()
    q.ball((0, EYE, 0), (0.33, 0.33, 0.13), GOLD, 16, 8)
    save(q, "SunGlass", 0, 2)


def bud():
    """Лепестки большого бутона: петля в начале координат, ось цветка в -HINGE по z"""
    hinge = 1.18

    def big(name, height, half, belly, tip_r, color, color_in, flare=0.0):
        def r(t):
            k = math.sin(math.pi * min(t / 0.62, 1) * 0.5 + (math.pi / 2 * max(t - 0.62, 0) / 0.38))
            up = hinge + belly * k if t < 0.31 else None
            return up if up is not None else hinge + belly - (hinge + belly - tip_r) * ((t - 0.31) / 0.69) ** 2.0 - belly * (1 - math.sin(math.pi * 0.25)) * max(0, 1 - (t - 0.31) / 0.25)

        def f(t, s):
            w = half * (0.62 + 0.38 * math.sin(math.pi / 2 * min(t / 0.4, 1))) * (1 if t < 0.45 else max(1 - ((t - 0.45) / 0.55) ** 2.4, 0.02))
            a, rr = s * w, r(t) + 0.10 * (1 - abs(s)) + flare * max(t - 0.6, 0) ** 2 / 0.16
            return V((rr * math.sin(a), t * height, rr * math.cos(a) - hinge))
        p = Part()
        sheet(p, f, 9, color, 0.06)
        # изнанка светлее: последняя половина граней листа
        quads = 9 * 4
        p.colors[quads:quads * 2] = [color_in] * quads
        save(p, name, -0.3, height)
    big("BudPetalOuter", 1.70, math.radians(29), 0.40, 1.35, PALE, BLUSH, 0.38)
    big("BudPetalInner", 3.20, math.radians(40), 0.30, 0.10, PINK, PALE)


g.reset_scene()
wheel_base()
wheel_turn()
crystal()
sun()
bud()
g.export("lotus")
