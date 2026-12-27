"""Ассеты удара о землю: карта трещин (SDF) и low-poly меши камня и пыльного клуба.

Запуск: python tools/gen_ground_slam.py
Карта: R - знаковое расстояние до края трещины (0.5 = край, < 0.5 = внутри),
G - путь от центра вдоль трещины (порядок роста), B - шум для рваных краёв.
Охват карты - EXTENT радиусов удара от центра.
"""
import math
import os
import random

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "vfx", "VfxGroundSlam")
SIZE = 1024
EXTENT = 1.2
SDF_RANGE = 0.1
GROW_MAX = 1.4


def crack(rng, segs, x, y, ang, length, width, path, depth):
    """Рваная ломаная с сужением к концу; на изломах отходят ветки."""
    done, side, main = 0.0, rng.choice((-1, 1)), []
    while done < length:
        step = min(rng.uniform(0.06, 0.13) * (0.75 if depth else 1.0), length - done + 0.01)
        a = ang + side * rng.uniform(0.12, 0.62)
        side = -side if rng.random() < 0.8 else side
        nx, ny = x + math.cos(a) * step, y + math.sin(a) * step
        w0 = width * (1.0 - done / length) ** 0.75
        w1 = width * max(0.0, 1.0 - (done + step) / length) ** 0.75
        # Излом чуть шире середины - край не выглядит нарисованным по линейке
        segs.append((x, y, nx, ny, w0, w1 * rng.uniform(0.75, 1.15), path + done, path + done + step))
        main.append(segs[-1])
        done += step
        x, y = nx, ny
        if depth < 2 and 0.12 < done < length * 0.85 and rng.random() < (0.5 if depth == 0 else 0.2):
            turn = side * rng.uniform(0.55, 1.05)
            crack(rng, segs, x, y, ang + turn, (length - done) * rng.uniform(0.4, 0.75),
                  w1 * 0.7, path + done, depth + 1)
    return main


def value_noise(rng, cells):
    grid = rng.random((cells, cells))
    c = np.arange(SIZE) / SIZE * cells
    i = c.astype(int)
    f = c - i
    f = f * f * (3 - 2 * f)
    j = (i + 1) % cells
    fx, fy = f[None, :], f[:, None]
    top = grid[np.ix_(i, i)] * (1 - fx) + grid[np.ix_(i, j)] * fx
    low = grid[np.ix_(j, i)] * (1 - fx) + grid[np.ix_(j, j)] * fx
    return top * (1 - fy) + low * fy


def crack_map(seed=28):
    rng = random.Random(seed)
    segs = []
    count = 9
    arms = []
    for i in range(count):
        ang = (i + rng.uniform(-0.27, 0.27)) / count * math.tau
        length = rng.uniform(0.72, 1.08)
        arms.append(crack(rng, segs, math.cos(ang) * 0.04, math.sin(ang) * 0.04, ang,
                          length, 0.085 * length, 0.04, 0))
    # Перемычки между соседними лучами: вокруг центра откалываются плиты
    for radius, chance, width in ((0.2, 1.0, 0.02), (0.43, 0.7, 0.014)):
        for i in range(count):
            if rng.random() > chance:
                continue
            ends = []
            for arm in (arms[i], arms[(i + 1) % count]):
                r = radius * rng.uniform(0.85, 1.2)
                s = min(arm, key=lambda q: abs(math.hypot(q[2], q[3]) - r))
                ends.append((s[2], s[3]))
            (ax, ay), (bx, by) = ends
            mx, my = (ax + bx) / 2, (ay + by) / 2
            k = rng.uniform(0.92, 1.25)
            pts = [(ax, ay), (mx * k, my * k), (bx, by)]
            for (px, py), (qx, qy) in zip(pts, pts[1:]):
                segs.append((px, py, qx, qy, width, width * 0.8,
                             math.hypot(px, py) + 0.05, math.hypot(qx, qy) + 0.05))

    # Воронка под кулаком: рваный пролом, от которого расходятся лучи
    rim = [(math.cos(k / 7 * math.tau) * rng.uniform(0.045, 0.075),
            math.sin(k / 7 * math.tau) * rng.uniform(0.045, 0.075)) for k in range(7)]
    for (px, py), (qx, qy) in zip(rim, rim[1:] + rim[:1]):
        segs.append((px, py, qx, qy, 0.11, 0.11, 0.0, 0.0))

    axis = (np.arange(SIZE) + 0.5) / SIZE * 2 * EXTENT - EXTENT
    X, Y = np.meshgrid(axis.astype(np.float32), axis.astype(np.float32))
    best = np.full((SIZE, SIZE), 9.0, np.float32)
    grow = np.zeros((SIZE, SIZE), np.float32)
    for ax, ay, bx, by, w0, w1, g0, g1 in segs:
        dx, dy = bx - ax, by - ay
        t = np.clip(((X - ax) * dx + (Y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
        d = np.hypot(X - ax - dx * t, Y - ay - dy * t) - (w0 + (w1 - w0) * t) * 0.5
        near = d < best
        best = np.where(near, d, best)
        grow = np.where(near, g0 + (g1 - g0) * t, grow)
    nrng = np.random.default_rng(seed)
    noise = value_noise(nrng, 24) * 0.55 + value_noise(nrng, 64) * 0.3 + value_noise(nrng, 128) * 0.15
    noise = np.clip((noise - 0.5) * 1.7 + 0.5, 0, 1)
    rgb = np.stack([np.clip(0.5 + best / (2 * SDF_RANGE), 0, 1), np.clip(grow / GROW_MAX, 0, 1), noise], -1)
    Image.fromarray((rgb * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "slam_cracks.png"))
    print("cracks", len(segs))


def write_obj(name, verts, faces, smooth):
    v = np.array(verts, float)
    lines = ["o " + name]
    lines += ["v %.4f %.4f %.4f" % tuple(p) for p in v]
    fn = [np.cross(v[b] - v[a], v[c] - v[a]) for a, b, c in faces]
    if smooth:
        vn = np.zeros_like(v)
        for f, n in zip(faces, fn):
            for i in f:
                vn[i] += n
        lines += ["vn %.4f %.4f %.4f" % tuple(n / np.linalg.norm(n)) for n in vn]
        lines += ["f " + " ".join("%d//%d" % (i + 1, i + 1) for i in f) for f in faces]
    else:
        lines += ["vn %.4f %.4f %.4f" % tuple(n / np.linalg.norm(n)) for n in fn]
        lines += ["f " + " ".join("%d//%d" % (i + 1, k + 1) for i in f) for k, f in enumerate(faces)]
    with open(os.path.join(OUT, name + ".obj"), "w", newline="\n") as fh:
        fh.write("\n".join(lines) + "\n")


def hull(points):
    """Выпуклая оболочка перебором граней - точек мало."""
    p = np.array(points, float)
    faces = []
    n = len(p)
    for a in range(n):
        for b in range(a + 1, n):
            for c in range(b + 1, n):
                nrm = np.cross(p[b] - p[a], p[c] - p[a])
                side = (p - p[a]) @ nrm
                if side.max() < 1e-7:
                    faces.append((a, b, c))
                elif side.min() > -1e-7:
                    faces.append((a, c, b))
    return faces


def rock(name, seed, top, bottom, height, sides):
    """Скошенная многоугольная глыба: верх уже низа, грани неровные."""
    rng = random.Random(seed)
    pts = []
    for y, size, turn in ((-0.5, bottom, 0.0), (0.18, [(b + t) * 0.55 for b, t in zip(bottom, top)], 0.3), (0.5, top, 0.15)):
        for i in range(sides):
            a = (i + turn + rng.uniform(-0.22, 0.22)) / sides * math.tau
            r = rng.uniform(0.85, 1.1)
            pts.append((math.cos(a) * size[0] * r, (y + rng.uniform(-0.07, 0.07)) * height, math.sin(a) * size[1] * r))
    pts = [np.array(q) for q in pts]
    faces = hull(pts)
    used = sorted({i for f in faces for i in f})
    remap = {i: k for k, i in enumerate(used)}
    write_obj(name, [pts[i] for i in used], [tuple(remap[i] for i in f) for f in faces], False)
    print(name, len(faces))


def puff():
    """Клуб: объединение шаров, снятое лучами из центра икосферы."""
    g = (1 + 5 ** 0.5) / 2
    v = [np.array(q, float) for q in ((-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g),
                                      (0, -1, -g), (0, 1, -g), (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1))]
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6),
         (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10),
         (8, 6, 7), (9, 8, 1)]
    v = [q / np.linalg.norm(q) for q in v]
    for _ in range(3):
        cache, nf = {}, []

        def mid(a, b):
            key = (min(a, b), max(a, b))
            if key not in cache:
                m = v[a] + v[b]
                v.append(m / np.linalg.norm(m))
                cache[key] = len(v) - 1
            return cache[key]

        for a, b, c in f:
            ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
            nf += [(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]
        f = nf
    balls = [((0, 0.05, 0), 0.62), ((0.5, -0.02, 0.12), 0.44), ((-0.42, 0.0, 0.3), 0.42), ((-0.2, -0.02, -0.5), 0.42),
             ((0.12, 0.42, 0.1), 0.42), ((0.3, 0.1, -0.42), 0.36)]
    out = []
    for d in v:
        far = 0.0
        for c, r in balls:
            c = np.array(c)
            b = d @ c
            disc = b * b - c @ c + r * r
            if disc > 0:
                far = max(far, b + math.sqrt(disc))
        q = d * far
        q[1] *= 0.85
        out.append(q)
    write_obj("slam_puff", out, f, True)
    print("puff", len(f))


if __name__ == "__main__":
    crack_map()
    rock("slam_slab", 5, (0.27, 0.08), (0.4, 0.15), 0.85, 5)
    rock("slam_chunk", 9, (0.26, 0.2), (0.32, 0.3), 0.6, 5)
    puff()
