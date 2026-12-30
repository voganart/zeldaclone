"""Значки трёх ступеней удара о землю для Лавки памяти: чернила дневника, круг на земле в перспективе.

Запуск: python tools/gen_slam_stages.py -> assets/ui/shop/slam_stage_1..3.png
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
