"""Находки: вещи людей и Вабиты, которые попадают в дневник (common/data/finds.gd).
  blender.exe -b --factory-startup --python tools/blender/gen_finds.py
-> assets/models/environment/finds/<id>.glb. Крупнее настоящих, иначе с высоты камеры их не видно. Центр в нуле."""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_memory_props as g  # noqa: E402
from gen_memory_props import Part, V, cell, flip  # noqa: E402

g.OUT = os.path.join(g.ROOT, "assets", "models", "environment", "finds")
WOOD, WOOD_LIGHT, WOOD_DARK, BRASS, BRASS_LIGHT, PAPER, INK = (1, 1), (7, 2), (4, 1), (3, 3), (5, 3), (5, 2), (1, 4)
RED, RED_DARK, RED_LIGHT, FLOUR = (3, 6), (2, 6), (4, 6), (7, 4)


def save(name, part, tilt=0.0):
    turn = g.Euler((0, 0, math.radians(tilt))).to_matrix()
    part.vs = [turn @ v for v in part.vs]
    part.build(name, cell, lambda c, v: flip(0.5 + v.x * 0.3, 0.35 + 0.4 * (0.4 - v.y)))
    g.export(name)
    g.reset_scene()


def ring(c, r, n=14):
    return [(c[0] + r * math.sin(math.tau * k / n), c[1] + r * math.cos(math.tau * k / n), c[2]) for k in range(n)]


g.reset_scene()
p = Part()                                                      # ключ от двери
p.tube(ring((0, 0.27, 0), 0.13), 0.035, BRASS, 6, closed=True)
p.tube([(0, 0.15, 0), (0, 0.10, 0), (0, -0.40, 0)], [0.05, 0.036, 0.036], BRASS, 7)
p.box((0, 0.10, 0), (0.12, 0.05, 0.12), BRASS_LIGHT, bevel=0.012)
for y, w in ((-0.22, 0.13), (-0.34, 0.17)):
    p.box((w / 2 + 0.02, y, 0), (w, 0.075, 0.05), BRASS_LIGHT, bevel=0.01)
p.tube([(0.02, 0.41, 0), (0.10, 0.36, 0.05), (0.13, 0.22, 0.04), (0.11, 0.12, 0.06)], 0.016, RED, 5)
save("find_key", p, 18)

p = Part()                                                      # погнутая ложка
p.ball((0, 0.27, 0), (0.14, 0.18, 0.055), WOOD_LIGHT, 12, 8)
p.ball((0, 0.28, 0.035), (0.10, 0.135, 0.035), WOOD_DARK, 12, 6)
p.tube([(0, 0.12, 0), (0, -0.05, 0), (0.03, -0.16, 0), (0.14, -0.24, 0), (0.26, -0.25, 0)], [0.034, 0.030, 0.034, 0.034, 0.042], WOOD_LIGHT, 7)
save("find_spoon", p, 14)

p = Part()                                                      # список дел
for i in range(6):                                              # лист волной: полоса за полосой
    y0, y1 = 0.36 - i * 0.12, 0.24 - i * 0.12
    z0, z1 = (0.03 * math.sin(k * 1.3) + (0.07 if k == 6 else 0) for k in (i, i + 1))
    p.solid([(-0.24, y0, z0), (0.24, y0, z0), (0.24, y1, z1), (-0.24, y1, z1)] + [(x, y, z - 0.02) for x, y, z in ((-0.24, y0, z0), (0.24, y0, z0), (0.24, y1, z1), (-0.24, y1, z1))],
            [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], PAPER)
for i in range(5):
    y, z = 0.26 - i * 0.125, 0.03 * math.sin((0.36 - (0.26 - i * 0.125)) / 0.12 * 1.3)
    p.box((-0.155, y, z + 0.012), (0.055, 0.055, 0.02), INK if i < 3 else RED, bevel=0)
    p.box((0.045 - 0.02 * (i % 2), y, z + 0.012), (0.24 - 0.05 * (i % 3), 0.022, 0.02), INK, bevel=0)
save("find_todo", p, -8)

p = Part()                                                      # шпилька Вабиты
p.tube([(0, 0.27, 0), (0.012, 0.0, 0), (0, -0.30, 0), (0, -0.42, 0)], [0.036, 0.032, 0.022, 0.006], WOOD_LIGHT, 7)
p.ball((0, 0.33, 0), (0.085, 0.085, 0.085), RED, 10, 7)
p.tube(ring((0, 0, 0), 0.040, 8), 0.012, BRASS_LIGHT, 5, closed=True)
p.vs[-40:] = [V((v.x, v.z + 0.24, v.y)) for v in p.vs[-40:]]
save("find_hairpin", p, 38)

p = Part()                                                      # скалка
p.tube([(0, 0.27, 0), (0, 0.25, 0), (0, -0.25, 0), (0, -0.27, 0)], [0.075, 0.095, 0.095, 0.075], WOOD_LIGHT, 12)
for s in (-1, 1):
    p.tube([(0, s * 0.26, 0), (0, s * 0.31, 0), (0, s * 0.38, 0), (0, s * 0.45, 0), (0, s * 0.47, 0)], [0.026, 0.028, 0.045, 0.040, 0.018], WOOD, 8)
for y, w in ((0.10, 0.07), (-0.06, 0.12)):                      # мука
    p.tube([(0, y, 0), (0, y - w, 0)], [0.0975, 0.0975], FLOUR, 12)
save("find_rolling_pin", p, 50)

p = Part()                                                      # клубок
p.ball((0, 0, 0), (0.24, 0.24, 0.24), RED, 14, 10)
for k in range(12):                                             # мотки в трёх направлениях
    tilt = g.Euler((math.radians(25 + 70 * (k // 4)), math.radians(50 * (k // 4)), math.radians(-20 * (k // 4)))).to_matrix()
    y = -0.12 + 0.08 * (k % 4)
    r = math.sqrt(0.245 ** 2 - y * y)
    p.tube([tilt @ V((r * math.cos(math.tau * i / 16), y, r * math.sin(math.tau * i / 16))) for i in range(16)], 0.018, (RED_LIGHT, RED_DARK, RED)[k // 4], 5, closed=True)
p.tube([(0.16, -0.17, 0.08), (0.27, -0.24, 0.10), (0.36, -0.20, 0.04), (0.44, -0.26, 0.0)], 0.018, RED_LIGHT, 5)
save("find_yarn", p)
