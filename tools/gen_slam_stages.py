"""Значки ступеней удара о землю, рывка и удара мечом с воздуха для Лавки памяти: чернила дневника.

Запуск: python tools/gen_slam_stages.py -> assets/ui/shop/slam_stage_1..3.png, dash_stage_1..3.png, plunge_stage_1..3.png
"""
import math
import os
import random

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "ui", "shop")
SIZE, K = 256, 4
INK, AMBER, RED, STONE = (28, 32, 64, 255), (242, 166, 48, 255), (226, 72, 47, 255), (120, 116, 128, 255)
CENTER, SQUASH = (128, 164), 0.5


def spot(angle, r):
    return (CENTER[0] + math.cos(angle) * r) * K, (CENTER[1] + math.sin(angle) * r * SQUASH) * K


def stroke(draw, points, w0, w1, color):
    """Мазок с утончением: цепочка кругов вдоль ломаной."""
    steps = 40
    total = (len(points) - 1) * steps
    for n in range(total + 1):
        i, t = min(n // steps, len(points) - 2), (n - min(n // steps, len(points) - 2) * steps) / steps
        x = points[i][0] + (points[i + 1][0] - points[i][0]) * t
        y = points[i][1] + (points[i + 1][1] - points[i][1]) * t
        r = (w0 + (w1 - w0) * n / total) * K / 2
        draw.ellipse((x - r, y - r, x + r, y + r), fill=color)


def ring(draw, rng, r, width, color):
    wobble = rng.uniform(0, 6)
    pts = [spot(k / 90 * math.tau, r + 1.6 * math.sin(k / 90 * math.tau * 3 + wobble)) for k in range(91)]
    draw.line(pts, fill=color, width=int(width * K), joint="curve")


def cracks(draw, rng, count, length, width, core):
    arms = []
    for i in range(count):
        a = (i + rng.uniform(-0.15, 0.15)) / count * math.tau + 0.3
        side = rng.choice((-1, 1)) * 0.22
        reach = length * rng.uniform(0.82, 1.08)
        arms.append([spot(a, 0), spot(a + side, reach * 0.4), spot(a - side * 0.5, reach * 0.7), spot(a + side * 0.3, reach)])
    for arm in arms:
        stroke(draw, arm, width, 2.5, INK)
    if core:
        for arm in arms:
            stroke(draw, arm, width * 0.5, 0.5, core)


def stone(draw, rng, x, y, r):
    pts = [((x + math.cos(k / 6 * math.tau) * r * rng.uniform(0.8, 1.1)) * K,
            (y + math.sin(k / 6 * math.tau) * r * rng.uniform(0.8, 1.1)) * K) for k in range(6)]
    draw.polygon(pts, fill=STONE)
    draw.line(pts + pts[:2], fill=INK, width=int(4 * K), joint="curve")


def slab(draw, x, y, h, lean):
    pts = [(x - h * 0.3, y), (x - h * 0.22 + lean, y - h * 0.8), (x + h * 0.08 + lean, y - h), (x + h * 0.32, y)]
    pts = [(px * K, py * K) for px, py in pts]
    draw.polygon(pts, fill=STONE)
    draw.line(pts + pts[:2], fill=INK, width=int(4.5 * K), joint="curve")


for stage in (1, 2, 3):
    rng = random.Random(stage + 4)
    img = Image.new("RGBA", (SIZE * K, SIZE * K), INK[:3] + (0,))
    d = ImageDraw.Draw(img)
    if stage == 1:
        cracks(d, rng, 5, 52, 11, None)
        for x, y, r in ((88, 122, 7), (170, 116, 8)):
            stone(d, rng, x, y, r)
    elif stage == 2:
        ring(d, rng, 98, 8, AMBER)
        cracks(d, rng, 7, 82, 17, AMBER)
        slab(d, 62, 138, 32, -8)
        slab(d, 194, 138, 36, 8)
        for x, y, r in ((92, 88, 8), (166, 78, 9), (130, 100, 7)):
            stone(d, rng, x, y, r)
    else:
        ring(d, rng, 118, 11, RED)
        ring(d, rng, 90, 6, AMBER)
        for x, y, h, lean in ((34, 146, 52, -16), (74, 122, 58, -10), (128, 112, 64, 2), (182, 122, 58, 10), (222, 146, 52, 16)):
            slab(d, x, y, h, lean)
        cracks(d, rng, 9, 104, 24, RED)
        for x, y, r in ((58, 44, 9), (102, 24, 10), (158, 30, 9), (204, 50, 10)):
            stone(d, rng, x, y, r)
    img.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, "slam_stage_%d.png" % stage))

# Ступени рывка в воздухе: крыло-стрела и хвост ветра. На третьей два рывка подряд
BLUE, PALE = (62, 130, 200, 255), (150, 200, 236, 255)


def arrow(draw, x, y, h, color):
    pts = [(x, y), (x - h * 0.75, y - h * 0.62), (x - h * 0.42, y), (x - h * 0.75, y + h * 0.62)]
    pts = [(px * K, py * K) for px, py in pts]
    draw.polygon(pts, fill=color)
    draw.line(pts + pts[:2], fill=INK, width=int(6 * K), joint="curve")


def wind(draw, x0, x1, y, width, color):
    pts = [((x0 + (x1 - x0) * t / 8) * K, (y + math.sin(t / 8 * math.pi) * -7) * K) for t in range(9)]
    stroke(draw, pts, 1.5, width, color)


for stage in (1, 2, 3):
    img = Image.new("RGBA", (SIZE * K, SIZE * K), INK[:3] + (0,))
    d = ImageDraw.Draw(img)
    if stage == 1:
        wind(d, 62, 128, 132, 11, BLUE)
        arrow(d, 192, 128, 70, PALE)
    elif stage == 2:
        wind(d, 22, 134, 98, 9, PALE)
        wind(d, 8, 140, 132, 15, BLUE)
        wind(d, 22, 134, 164, 9, PALE)
        arrow(d, 228, 128, 96, BLUE)
    else:
        wind(d, 14, 70, 172, 13, BLUE)
        wind(d, 24, 72, 200, 8, PALE)
        arrow(d, 136, 168, 80, PALE)
        wind(d, 92, 150, 58, 9, PALE)
        wind(d, 78, 156, 88, 15, BLUE)
        arrow(d, 246, 84, 100, RED)
    img.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, "dash_stage_%d.png" % stage))


# Меч остриём вниз: у ступени I искра, у II росчерк насквозь, у III расколотый щит
STEEL, TEAL, BROWN = (226, 232, 240, 255), (52, 200, 184, 255), (150, 96, 60, 255)


def shape(draw, pts, fill, width=4.5):
    pts = [(x * K, y * K) for x, y in pts]
    draw.polygon(pts, fill=fill)
    draw.line(pts + pts[:2], fill=INK, width=int(width * K), joint="curve")


def sword(draw, x, tip, h):
    w = h * 0.075
    shape(draw, [(x - w, tip - h * 0.66), (x + w, tip - h * 0.66), (x + w, tip - h * 0.12), (x, tip), (x - w, tip - h * 0.12)], STEEL)
    shape(draw, [(x - w * 0.6, tip - h * 0.92), (x + w * 0.6, tip - h * 0.92), (x + w * 0.6, tip - h * 0.7), (x - w * 0.6, tip - h * 0.7)], BROWN)
    shape(draw, [(x - w * 2.9, tip - h * 0.72), (x + w * 2.9, tip - h * 0.72), (x + w * 2.6, tip - h * 0.64), (x - w * 2.6, tip - h * 0.64)], STEEL)
    shape(draw, [(x, tip - h * 1.03), (x + w, tip - h * 0.96), (x, tip - h * 0.89), (x - w, tip - h * 0.96)], TEAL, 3.5)


def star(draw, x, y, r, count, fill):
    pts = []
    for k in range(count * 2):
        a, q = k / (count * 2) * math.tau - math.pi / 2, r if k % 2 == 0 else r * 0.42
        pts.append((x + math.cos(a) * q, y + math.sin(a) * q * 0.62))
    shape(draw, pts, fill)


for stage in (1, 2, 3):
    img = Image.new("RGBA", (SIZE * K, SIZE * K), INK[:3] + (0,))
    d = ImageDraw.Draw(img)
    if stage == 1:
        star(d, 128, 190, 40, 7, STEEL)
        sword(d, 128, 192, 112)
    elif stage == 2:
        for x in (92, 164):
            stroke(d, [(x, 40), (x, 128)], 2, 9, TEAL)
        star(d, 128, 200, 66, 8, TEAL)
        sword(d, 128, 206, 150)
    else:
        for x, top in ((66, 60), (190, 60), (92, 26), (164, 26)):
            stroke(d, [(x, top), (x, 126)], 2, 10, AMBER)
        star(d, 128, 206, 112, 11, AMBER)
        for side in (-1, 1):  # половинки щита
            shape(d, [(128 + side * u, v) for u, v in ((20, 132), (84, 124), (82, 176), (52, 222), (26, 238), (34, 200), (16, 172))], RED, 5)
        sword(d, 128, 226, 186)
    img.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, "plunge_stage_%d.png" % stage))
