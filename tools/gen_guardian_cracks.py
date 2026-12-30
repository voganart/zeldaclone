"""Карта расколотых плит для волны Стража, бесшовная: R — расстояние до трещины, G — номер плиты, B — шум.
Запуск: python tools/gen_guardian_cracks.py -> vfx/guardian_wave/guardian_plates.png"""
import os

import numpy as np
from PIL import Image

N, CELLS, METERS, EDGE = 512, 5, 5.0, 0.35  # METERS — размер плитки в мире, EDGE — метров в полном диапазоне R
OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "vfx", "guardian_wave", "guardian_plates.png"))
rng = np.random.default_rng(23)


def noise(cells):
    """Бесшовный шум значений со сглаживанием."""
    g = rng.random((cells, cells))
    t = np.arange(N) / N * cells
    i = t.astype(int)
    f = t - i
    f = f * f * (3 - 2 * f)
    a, b = i % cells, (i + 1) % cells
    x0 = g[np.ix_(a, a)] * (1 - f) + g[np.ix_(a, b)] * f
    x1 = g[np.ix_(b, a)] * (1 - f) + g[np.ix_(b, b)] * f
    return x0 * (1 - f[:, None]) + x1 * f[:, None]


def fbm(c):
    return sum(noise(c * 2 ** o) / 2 ** o for o in range(4)) / 1.875


v, u = np.mgrid[0:N, 0:N] / N * CELLS
u = u + (fbm(6) - 0.5) * 0.55
v = v + (fbm(6) - 0.5) * 0.55
pts, ids = [], []
for y in range(CELLS):
    for x in range(CELLS):
        p, k = (x + 0.5 + rng.uniform(-0.42, 0.42), y + 0.5 + rng.uniform(-0.42, 0.42)), rng.random()
        for oy in (-CELLS, 0, CELLS):
            for ox in (-CELLS, 0, CELLS):
                pts.append((p[0] + ox, p[1] + oy))
                ids.append(k)
pts, ids = np.array(pts), np.array(ids)
d = np.stack([(u - a) ** 2 + (v - b) ** 2 for a, b in pts])
near = np.argsort(d, 0)[:4]
p0 = pts[near[0]]
edge = np.full((N, N), 9.0)
for k in range(1, 4):  # расстояние до серединного перпендикуляра с соседом
    p1 = pts[near[k]]
    n = p1 - p0
    m = (p0 + p1) / 2
    w = ((m[..., 0] - u) * n[..., 0] + (m[..., 1] - v) * n[..., 1]) / np.hypot(n[..., 0], n[..., 1])
    edge = np.minimum(edge, w)
edge *= METERS / CELLS
im = np.stack([np.clip(edge / EDGE, 0, 1), ids[near[0]], np.clip((fbm(8) - 0.5) * 1.7 + 0.5, 0, 1)], -1)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
Image.fromarray((im * 255).round().astype(np.uint8)).save(OUT)
print("ok", OUT)
