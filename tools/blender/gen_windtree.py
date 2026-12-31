"""Дерево уровня 3 «Гнездо Ветров» (концепт docs/design/sketches/level_03/level_03_tree_A.png).
  blender.exe -b --factory-startup --python tools/blender/gen_windtree.py
  то же с ключом  -- --islet  -> windhive_islet.glb, островок с уроком парения
-> assets/models/environment/windhive/windtree.glb. Ось ствола — x = z = 0, земля — y = 0, путь идёт по стороне +z.
У каждой ветви начало координат — верх её спила или место под площадкой: ветвь двигается вместе с тем, что держит."""
import math
import os
import random
import sys

# Ветви: имя -> (x, y, z, радиус спила). Радиус 0 — ветвь под площадкой: y — пол площадки, спила нет
BRANCHES = {
    "P1": (-12.9, 6.0, 10.9, 0), "P2": (12.5, 17.5, 11.25, 0), "P3": (-15.5, 29.0, 8.2, 0), "P4": (15.5, 40.5, 8.3, 0), "P5": (-10.2, 52.0, 14.6, 0),
    "S1": (4.4, 8.4, 23.6, 0), "S2": (-0.55, 30.2, 14.2, 0), "S3": (30.3, 40.5, 2.0, 0),
    "Step1": (1.2, 7.2, 13.1, 2.2), "Step2": (-0.6, 18.8, 16.2, 2.2), "Step3": (-9.4, 19.9, 21.2, 2.2),
    "Whistle3": (-20.0, 19.1, 20.6, 2.3), "Step4": (8.3, 31.4, 19.2, 2.2), "Step5": (17.6, 32.6, 21.5, 2.2),
    "Whistle4": (28.5, 32.0, 15.2, 2.3), "Step6": (4.4, 41.7, 17.5, 2.2), "Whistle5": (0.0, 41.3, 27.3, 2.3),
    "Whistle6": (-12.5, 41.0, 29.0, 2.3), "Secret": (-28.8, 30.2, 0.6, 2.3),
}
ARENA_Y = 63.0                                                  # пол арены: ствол кончается прямо под ней
EXIT_Y = 52.0                                                   # выход из шахты к пятой площадке
SHELF_Y = 27.0                                                  # полка с сундуком внутри шахты

# Голые ветви с листвой на концах, без столкновений: сзади и сбоку от пути. Угол (0 — +z), высота у ствола, вылет, подъём
BOUGHS = [(150, 12.2, 18.0, 5), (-152, 17.7, 19.2, 6), (118, 21.8, 18.0, 6), (178, 27.2, 20.4, 6), (-125, 35.4, 20.4, 6), (140, 36.7, 21.6, 6), (-172, 42.2, 20.4, 7), (105, 46.2, 20.4, 7),
          (52, 46.9, 19.8, 7), (-108, 44.9, 21.6, 7), (150, 49.0, 19.2, 6), (-145, 50.3, 19.2, 5), (22, 49.0, 17.4, 6), (98, 21.8, 22.8, 6), (-95, 10.9, 20.4, 5), (-100, 39.4, 22.8, 6),
          (125, 6.8, 20.4, 4), (72, 48.3, 21.0, 6), (165, 14, 18, 6), (-140, 41, 20, 6), (128, 44, 20, 6), (-118, 20, 19, 6), (110, 29, 20, 6), (-165, 52, 19, 5)]


SOFT = 0.02                                                     # сдвиг в клетке палитры: метка круглых частей, на цвет не влияет


def soft(color):
    return (color[0] + SOFT, color[1])


def soften(part_class):
    """Круглое (tube, ball) сглаживается, доски и плиты остаются с гранями"""
    tube, ball = part_class.tube, part_class.ball
    part_class.tube = lambda self, pts, radii, color, *a, **k: tube(self, pts, radii, soft(color), *a, **k)
    part_class.ball = lambda self, center, radii, color, *a, **k: ball(self, center, radii, soft(color), *a, **k)


def shade(ob, sharp=65):
    me = ob.data
    uv = me.uv_layers["UVMap"].data
    for f in me.polygons:
        f.use_smooth = abs((uv[f.loop_start].uv.x * 1024 - 26) / 51.75 % 1 - SOFT) < SOFT / 2
    me.set_sharp_from_angle(angle=math.radians(sharp))


def bough_ends(bough):
    """Концы трёх веточек: здесь висят гроздья листвы"""
    angle, y, reach, rise = bough
    a = math.radians(angle)
    return [(r * math.sin(a + t), y + rise + h, r * math.cos(a + t)) for t, r, h in ((0.0, reach, 0.9), (0.30, reach * 0.88, -0.7), (-0.27, reach * 0.80, 0.4))]


if __name__ == "__main__":
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import gen_memory_props as g  # noqa: E402
    from gen_memory_props import Part, V, cell, flip  # noqa: E402

    soften(Part)
    g.OUT = os.path.join(g.ROOT, "assets", "models", "environment", "windhive")
    BARK, BARK_SHADE, BARK_DARK, CUT, CUT_RING = (7, 4), (6, 4), (3, 4), (1, 0), (3, 3)
    GRASS, GRASS_DARK, ROCK, ROCK_DARK = (7, 1), (0, 1), (7, 2), (1, 1)
    RED, TEAL, GOLD, CLOUD = [(3, 6), (4, 6), (2, 6)], [(3, 5), (2, 5), (4, 5)], (4, 8), (7, 3)
    TAU = math.tau

    def polar(a, r, y):
        """Угол 0 смотрит на +z"""
        return V((r * math.sin(a), y, r * math.cos(a)))

    def save(p, name, low, high, origin=(0, 0, 0), sharp=65):
        ob = p.build(name, cell, lambda c, v: flip(0.5 + v.x * 0.01, (0.30 if c[1] == 4 else 0.0) + (0.35 if c[1] == 4 else 0.55) * (1 - min(max((v.y - low) / (high - low), 0), 1))), origin)
        shade(ob, sharp)

    def leaf(p, root, out, size, color, droop=0.55, width=0.36):
        """Лист: два крыла, сложенные вдоль жилки"""
        out = V(out).normalized()
        across = out.cross(V((0, 1, 0))).normalized()
        up = across.cross(out).normalized()
        tip = root + out * size + V((0, -droop * size * 0.5, 0))
        m1, m2 = root + out * size * 0.33 + up * 0.04 * size, root + out * size * 0.68 - V((0, droop * size * 0.18, 0))
        w = across * width * size
        rim = [m1 + w * 0.85 + up * 0.10 * size, m2 + w * 0.70 + up * 0.07 * size, m1 - w * 0.85 + up * 0.10 * size, m2 - w * 0.70 + up * 0.07 * size]
        low = V((0, -0.035 * size, 0))                          # тонкое замкнутое тело: видно с обеих сторон
        top = [root, m1, m2, tip] + rim
        p.add(top + [v + low for v in top], [(0, 4, 1), (1, 4, 5, 2), (2, 5, 3), (0, 1, 6), (1, 2, 7, 6), (2, 3, 7),
                                             (8, 9, 12), (9, 10, 13, 12), (10, 11, 13), (8, 14, 9), (9, 14, 15, 10), (10, 15, 11),
                                             (0, 8, 12, 4), (4, 12, 13, 5), (5, 13, 11, 3), (0, 6, 14, 8), (6, 7, 15, 14), (7, 3, 11, 15)], color)

    def plump(p, root, out, size, color, droop=0.35, width=0.30):
        """Пухлый гладкий лист со скруглённым кончиком"""
        out = V(out).normalized()
        across = out.cross(V((0, 1, 0))).normalized()
        up = across.cross(out).normalized()
        prof, seg, vs = ((0.0, 0.16), (0.14, 0.62), (0.36, 1.0), (0.62, 0.92), (0.84, 0.52), (0.97, 0.16)), 8, []
        for t, w in prof:
            c = root + out * size * t - V((0, droop * size * t * t, 0))
            for k in range(seg):
                a = TAU * k / seg
                vs.append(c + across * math.cos(a) * w * width * size + up * (math.sin(a) * w * 0.10 * size + abs(math.cos(a)) * w * 0.07 * size))
        n = len(prof)
        p.add(vs, [(i * seg + k, i * seg + (k + 1) % seg, (i + 1) * seg + (k + 1) % seg, (i + 1) * seg + k) for i in range(n - 1) for k in range(seg)] +
              [tuple(range(seg)), tuple(range((n - 1) * seg, n * seg))], soft(color))

    def foliage(name, colors, core, seed):
        """Гроздь листвы: шапка из крупных листьев, начало координат — конец веточки"""
        p, rnd = Part(), random.Random(seed)
        p.ball((0, -0.1, 0), (1.25, 0.95, 1.25), core, 10, 7)
        for n, r, y, tilt, size in ((9, 0.75, -0.45, -0.75, 1.75), (8, 0.70, 0.05, -0.15, 1.75), (6, 0.50, 0.50, 0.35, 1.5), (3, 0.15, 0.75, 1.1, 1.15)):
            turn = rnd.uniform(0, TAU)
            for k in range(n):
                a = turn + TAU * (k + rnd.uniform(-0.22, 0.22)) / n
                plump(p, polar(a, r, y), polar(a, 1.0, tilt + rnd.uniform(-0.15, 0.15)), size * rnd.uniform(0.85, 1.15), rnd.choice(colors))
        save(p, name, -2.2, 1.6, sharp=80)

    def boughs():
        p, rnd = Part(), random.Random(23)
        for b in BOUGHS:
            angle, y, reach, rise = b
            a, ends = math.radians(angle), [V(e) for e in bough_ends(b)]
            bend = rnd.choice((-1, 1)) * 0.12
            fork = polar(a + bend * 0.4, reach * 0.58, y + rise * 0.55)
            line = [polar(a, 3.6, y - 1.2), polar(a + bend, reach * 0.36, y + rise * 0.12), fork]
            p.tube([line[0], (line[0] + line[1]) / 2 - V((0, 0.35, 0)), line[1], (line[1] + fork) / 2 - V((0, 0.2, 0)), fork, fork + (ends[0] - fork) * 0.5 + V((0, 0.25, 0)), ends[0]],
                   [1.25, 0.95, 0.78, 0.66, 0.55, 0.36, 0.2], BARK, 9)
            for i, e in enumerate(ends[1:]):
                start = line[1].lerp(fork, 0.55 + 0.4 * i)
                p.tube([start, start.lerp(e, 0.5) + V((0, 0.5, 0)), e], [0.42, 0.28, 0.16], BARK, 7)
            for e, w in zip(ends, (1, -1, 1)):                  # голые рожки торчат из листвы
                d = V((e.x, 0, e.z)).normalized()
                p.tube([e, e + d * 1.6 + V((0, 1.3, 0)), e + d * 2.5 + V((d.z * w * 0.6, 3.1, -d.x * w * 0.6))], [0.17, 0.12, 0.03], BARK_SHADE, 6)
        save(p, "Boughs", 0, ARENA_Y - 2)

    # ------------------------------------------------------------------ ствол с шахтой внутри
    COLS, INNER = 20, 3.4
    ROWS = [-1.5, 0.0, 1.4, 3.3, 6.5, 13, 20, 27, 34, 40, 46, EXIT_Y, EXIT_Y + 3.4, EXIT_Y + 6.5, ARENA_Y - 0.5]
    DOOR, EXIT = (-1, 0), (-3, -2)                              # грани проёмов: вход к +z, выход к пятой площадке (−36°)

    def outer(y):
        flare = 2.6 * max(1 - (y + 1.5) / 8.0, 0) ** 2 + 0.9 * max((y - ARENA_Y + 7) / 6.5, 0) ** 2
        return 5.75 - 0.012 * y + flare

    def hole(row, col):
        c = (col + COLS // 2) % COLS - COLS // 2
        return (c in DOOR and row in (1, 2)) or (c in EXIT and row == 11)

    def trunk():
        p, rnd = Part(), random.Random(12)
        ridge = [rnd.uniform(-0.28, 0.28) for _ in range(COLS)]
        grid = []
        for y in ROWS:
            line = []
            for k in range(COLS):
                a = TAU * k / COLS
                r = outer(y) + ridge[k] * (1.6 if y < 4 else 1.0) + rnd.uniform(-0.07, 0.07)
                line.append(polar(a, r, y))
            grid.append(line)
        n = len(ROWS)
        vs = [v for line in grid for v in line] + [polar(TAU * k / COLS, INNER, y) for y in ROWS for k in range(COLS)]

        def o(i, k):
            return i * COLS + k % COLS

        def q(i, k):
            return n * COLS + i * COLS + k % COLS
        by = {}
        for i in range(n - 1):
            for k in range(COLS):
                if hole(i, k):
                    for (ia, ka), (ib, kb), gone in (((i, k), (i + 1, k), hole(i, k - 1)), ((i, k + 1), (i + 1, k + 1), hole(i, k + 1)),
                                                     ((i, k), (i, k + 1), hole(i - 1, k)), ((i + 1, k), (i + 1, k + 1), hole(i + 1, k))):
                        if not gone:
                            by.setdefault(CUT_RING, []).append((o(ia, ka), o(ib, kb), q(ib, kb), q(ia, ka)))
                    continue
                shade_ = ridge[k] + ridge[(k + 1) % COLS]
                by.setdefault(soft(BARK if shade_ > -0.16 else BARK_SHADE), []).append((o(i, k), o(i, k + 1), o(i + 1, k + 1), o(i + 1, k)))
                by.setdefault(CUT_RING if (k + i) % 5 else CUT, []).append((q(i, k), q(i + 1, k), q(i + 1, k + 1), q(i, k + 1)))
        for k in range(COLS):
            for i, turn in ((0, 1), (n - 1, 0)):
                by.setdefault(BARK_SHADE, []).append((o(i, k), o(i, k + 1), q(i, k + 1), q(i, k)))
        for color, faces in by.items():
            p.add(vs, faces, color)
        p.add([polar(TAU * k / COLS, INNER + 0.3, y) for y in (0.02, -0.4) for k in range(COLS)],
              [tuple(range(COLS)), tuple(range(COLS, 2 * COLS))] + [(k, (k + 1) % COLS, COLS + (k + 1) % COLS, COLS + k) for k in range(COLS)], CUT_RING)
        rim = [(2.9, -1.75), (2.9, -2.5), (1.6, -3.5), (-1.6, -3.5), (-2.9, -2.5), (-2.9, -1.75)]                      # полка с сундуком у задней стены
        p.solid([V((x, y, z)) for y in (SHELF_Y, SHELF_Y - 0.4) for x, z in rim], [tuple(range(6)), tuple(range(11, 5, -1))] + [(j, 6 + j, 6 + (j + 1) % 6, (j + 1) % 6) for j in range(6)], CUT, 0.05, CUT)
        for i in range(38):                                     # чёрточки на белой коре
            a, y = rnd.uniform(0, TAU), rnd.uniform(4.5, ARENA_Y - 7)
            if EXIT_Y - 1 < y and -1.2 < (a + math.pi) % TAU - math.pi < 0:
                continue
            r = outer(y) - 0.02
            w = rnd.uniform(0.09, 0.2)
            p.tube([polar(a - w, r - 0.12, y), polar(a, r + 0.10, y + 0.06), polar(a + w, r - 0.12, y)], [0.03, rnd.uniform(0.09, 0.16), 0.03], BARK_DARK, 5)
        for i in range(8):                                      # корни
            a = TAU * (i + 0.5) / 8 + rnd.uniform(-0.12, 0.12)
            if abs((a + math.pi) % TAU - math.pi) < 0.5:
                continue
            long = rnd.uniform(9.5, 12.0)
            p.tube([polar(a, 5.0, 2.6), polar(a + 0.04, 7.0, 0.9), polar(a + 0.12, long * 0.85, 0.25), polar(a + 0.2, long, -0.4)], [1.3, 1.0, 0.6, 0.2], BARK if i % 2 else BARK_SHADE, 7)
        for i in range(9):                                      # развилка, на которой лежит арена
            a = TAU * (i + 0.3) / 9
            p.tube([polar(a, 3.9, ARENA_Y - 8.2 + (i % 3) * 0.7), polar(a, 6.0, ARENA_Y - 5.6), polar(a, 9.4, ARENA_Y - 2.6)], [1.15, 0.9, 0.55], BARK if i % 2 else BARK_SHADE, 7)
        save(p, "Trunk", -4, ARENA_Y - 6)

    # ------------------------------------------------------------------ ветви
    def branch(name, x, y, z, cut, seed):
        p, rnd = Part(), random.Random(seed)
        target = V((x, y, z))
        flat = V((x, 0, z))
        reach, d = flat.length, flat.normalized()
        side = V((d.z, 0, -d.x)) * rnd.choice((-1, 1))
        turn = math.atan2(d.x, d.z)
        if abs(turn) < 0.5:                                     # вход в шахту не загораживать: ветвь растёт сбоку от него
            turn = 0.75 if turn >= 0 and y < 20 else turn
        root = polar(turn, 3.9, 0)
        if cut:
            drop = min(1.8 + reach * 0.13, 4.5)
            pts = [root + V((0, max(y - drop, 3.6), 0)), d * (reach * 0.45 + 1.5) + side * reach * 0.05 + V((0, y - drop * 0.95, 0)), d * (reach - 2.0) + side * 0.3 + V((0, y - 2.0, 0)), target + V((0, -1.45, 0))]
            rad = [1.35, 0.95, 0.8, 0.7]          # ветвь кончается внутри чаши, наружу не торчит
            if name in ("Step6", "Whistle5", "Whistle6"):       # проходят над S2 и мостиком: тонкие и высоко, чтобы не толкать камеру
                pts = [root + V((0, y - 1.4, 0)), d * (reach * 0.45 + 1.5) + V((0, y - 1.05, 0)), d * (reach - 2.0) + V((0, y - 1.0, 0)), target + V((0, -1.05, 0))]
                rad = [0.95, 0.62, 0.55, 0.5]
        else:
            big = name[0] == "P"
            deep = 2.35 if big else 1.3                         # низ чаши площадки
            end = target - d * (1.0 if big else 0.4) + V((0, -deep + 0.35, 0))
            drop = min(2.4 + reach * 0.12, 4.5) + deep
            pts = [root + V((0, max(y - drop, 2.0 if abs(turn) > 0.9 else 3.6), 0)), d * (3.9 + (reach - 3.9) * 0.5) + side * 0.5 + V((0, y - drop * 0.86, 0)), end]
            rad = [1.7, 1.25, 0.9] if big else [1.3, 0.85, 0.7]
        fine, radii = [], []                                    # сгладить ломаную
        for i in range(len(pts) - 1):
            a, b, c, e = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
            steps = 3
            for k in range(steps):
                t = k / steps
                fine.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - e) * t * t + (3 * b - a - 3 * c + e) * t ** 3))
                radii.append((rad[i] + (rad[i + 1] - rad[i]) * t) * rnd.uniform(0.94, 1.06))
        fine.append(pts[-1])
        radii.append(rad[-1])
        p.tube(fine, radii, BARK, 9)
        if cut:                                                 # спил: ровный круг, на него приземляются
            m = 14
            low = 1.7 if name in ("Step6", "Whistle5", "Whistle6") else 2.35
            cup = [(cut * 0.96, 0.4), (cut * 0.93, 0.62), (cut * 0.8, low * 0.52), (cut * 0.55, low * 0.8), (cut * 0.22, low)]   # чаша под спилом, строго вертикальная
            p.add([target + polar(TAU * k / m, r0, -h) for r0, h in cup for k in range(m)],
                  [(i * m + k, i * m + (k + 1) % m, (i + 1) * m + (k + 1) % m, (i + 1) * m + k) for i in range(len(cup) - 1) for k in range(m)] + [tuple(range(4 * m, 5 * m))], BARK)
            for r0, h0, h1, c in ((cut, -0.45, 0.0, BARK_SHADE), (cut * 0.88, -0.1, 0.025, CUT), (cut * 0.42, -0.1, 0.04, CUT_RING)):
                p.add([target + polar(TAU * k / m, r0, h) for h in (h1, h0) for k in range(m)],
                      [tuple(range(m)), tuple(range(m, 2 * m))] + [(k, (k + 1) % m, m + (k + 1) % m, m + k) for k in range(m)], c)
        for i in (0.25, 0.42, 0.58):                            # берёзовые чёрточки
            k = int(len(fine) * i)
            w, rr = side * rnd.uniform(0.2, 0.35), radii[k]
            p.tube([fine[k] - w + side * rr * 0.92, fine[k] + side * rr * 0.96 + V((0, 0.3 * rr, 0)), fine[k] + side * rr * 0.80 + V((0, 0.62 * rr, 0))], [0.02, 0.09, 0.02], BARK_DARK, 5)
        save(p, "Branch_" + name, y - 6, y, target)

    # ------------------------------------------------------------------ крона, остров, облака, трон
    def island():
        p, rnd = Part(), random.Random(9)
        c, m = V((2.0, 0, 9.0)), 30
        wob = [rnd.uniform(-0.9, 0.9) for _ in range(m)]
        rings = [(22.5, 0.0), (23.0, -0.7), (21.0, -1.6), (18.0, -5.0), (10.0, -10.0), (3.5, -15.0)]
        vs = [c + polar(TAU * k / m, r + wob[k] * (1 if i < 2 else 1.3) + (rnd.uniform(-0.8, 0.8) if i > 2 else 0), y + (rnd.uniform(-0.5, 0.5) if i > 2 else 0)) for i, (r, y) in enumerate(rings) for k in range(m)]
        n = len(rings)
        for i in range(n - 1):
            p.add(vs, [(i * m + k, i * m + (k + 1) % m, (i + 1) * m + (k + 1) % m, (i + 1) * m + k) for k in range(m)], (GRASS, GRASS_DARK, ROCK, ROCK_DARK, ROCK_DARK)[i])
        p.add(vs, [tuple(range(m))], GRASS)
        p.add(vs, [tuple(range((n - 1) * m, n * m))], ROCK_DARK)
        save(p, "Island", -14, 0)

    def islet():
        """Островок с уроком парения. Язык обрыва — к +z, до z = 8.8"""
        p, rnd = Part(), random.Random(31)
        m = 28

        def reach(k):
            a = (TAU * k / m + math.pi) % TAU - math.pi
            return 6.0 + 2.8 * math.exp(-(a / 0.34) ** 2) + (0 if abs(a) < 0.5 else 0.45 * math.sin(k * 2.3))
        rings = [(1.0, 0.0), (1.03, -0.5), (0.93, -1.1), (0.72, -3.2), (0.42, -6.2), (0.12, -9.0)]
        vs = [polar(TAU * k / m, reach(k) * s + (rnd.uniform(-0.3, 0.3) if i > 2 else 0), y + (rnd.uniform(-0.3, 0.3) if i > 2 else 0)) for i, (s, y) in enumerate(rings) for k in range(m)]
        n = len(rings)
        for i in range(n - 1):
            p.add(vs, [(i * m + k, i * m + (k + 1) % m, (i + 1) * m + (k + 1) % m, (i + 1) * m + k) for k in range(m)], (GRASS, GRASS_DARK, ROCK, ROCK_DARK, ROCK_DARK)[i])
        p.add(vs, [tuple(range(m))], GRASS)
        p.add(vs, [tuple(range((n - 1) * m, n * m))], ROCK_DARK)
        # берёзка, которую ветер клонит к обрыву
        p.tube([V((-4.2, -0.3, -2.0)), V((-4.3, 1.4, -1.9)), V((-4.0, 2.9, -1.3)), V((-3.5, 4.1, -0.3))], [0.42, 0.30, 0.24, 0.12], BARK, 8)
        p.tube([V((-4.1, 2.5, -1.5)), V((-4.7, 3.3, -1.0)), V((-4.9, 3.9, -0.4))], [0.17, 0.12, 0.07], BARK, 6)
        for x, z, r in ((4.4, -1.6, 0.75), (3.9, -2.6, 0.45), (-2.2, 4.6, 0.4)):
            p.ball(V((x, r * 0.35, z)), (r, r * 0.75, r * 0.9), ROCK, 7, 5, rot=(0, rnd.uniform(0, 360), 0))
        save(p, "GlideIslet", -9, 0)

    def clouds():
        p, rnd = Part(), random.Random(21)
        for i in range(34):
            a, r = TAU * i / 34 * 3.0 + rnd.uniform(-0.2, 0.2), 34 + 2.3 * i + rnd.uniform(-3, 3)
            at, s = polar(a, r, -13 - 0.10 * r + rnd.uniform(-2.5, 2.5)), rnd.uniform(6.5, 10.5) * (0.8 + r / 110)
            p.ball(at, (s * 1.35, s * 0.72, s * 1.2), CLOUD, 10, 7, rot=(0, rnd.uniform(0, 360), 0))
            p.ball(at + V((s, -s * 0.12, s * 0.3)), (s * 0.8, s * 0.5, s * 0.8), CLOUD, 9, 6, rot=(0, rnd.uniform(0, 360), 0))
        save(p, "CloudSea", -45, 0)

    def feather(p, root, tip, width, color, quill=CUT_RING):
        axis = tip - root
        across = axis.normalized().cross(V((0, 0, 1))).normalized()
        prof = [(0.12, 0.10), (0.30, 0.72), (0.55, 1.0), (0.78, 0.80), (0.92, 0.42)]
        back = V((0, 0, -0.10))
        for s in (-1, 1):
            edge = [root + axis * t + across * s * w * width + V((0, 0, 0.16 * w * width)) for t, w in prof]
            spine = [root + axis * t for t, _ in prof]
            vs = spine + [tip] + edge
            k = len(prof)
            faces = [(i, i + 1, k + 2 + i, k + 1 + i) for i in range(k - 1)] + [(k - 1, k, 2 * k)]
            p.add(vs + [v + back for v in vs], faces + [tuple(j + len(vs) for j in reversed(f)) for f in faces] +
                  [(k + 1 + i, k + 2 + i, k + 2 + i + len(vs), k + 1 + i + len(vs)) for i in range(k - 1)] + [(2 * k, k, k + len(vs), 2 * k + len(vs))], color)
        p.tube([root, root + axis * 0.9], [0.09, 0.03], quill, 5)

    def throne():
        p = Part()                                              # веер огромных перьев и плетёное сиденье, лицом к +z
        for row, (n, size, z, spread) in enumerate(((13, 7.6, -0.5, 1.35), (10, 5.6, 0.0, 1.2))):
            for i in range(n):
                a = spread * (2 * i / (n - 1) - 1)
                long = size * (1.0 - 0.22 * abs(a) / spread)
                feather(p, V((1.1 * math.sin(a), 0.7, z)), V((long * math.sin(a), 0.7 + long * math.cos(a), z - 0.5)), 0.62, (RED if (i + row) % 2 else TEAL)[i % 3])
        for i, (r, y) in enumerate(((2.3, 0.2), (2.2, 0.5), (2.0, 0.78))):
            p.tube([polar(TAU * k / 20, r + 0.08 * math.sin(5 * TAU * k / 20 + i * 2), y) + V((0, 0, 0.6)) for k in range(20)], 0.22, ((7, 2), (3, 3), (1, 1))[i], 6, closed=True)
        p.add([polar(TAU * k / 16, 2.0, y) + V((0, 0, 0.6)) for y in (0.82, 0.1) for k in range(16)], [tuple(range(16)), tuple(range(16, 32))] + [(k, (k + 1) % 16, 16 + (k + 1) % 16, 16 + k) for k in range(16)], (3, 3))
        save(p, "Throne", 0, 8)
        s = Part()                                              # спираль в середине пола
        for color, shift in ((CUT_RING, 0.0), ((2, 1), math.pi)):
            n, vs = 44, []
            for i in range(n + 1):
                t = i / n
                a, r, w = shift + t * TAU * 1.6, 0.5 + 3.0 * t, 0.30 * (1 - 0.6 * t * t)
                vs += [polar(a, r - w, 0.05), polar(a, r + w, 0.05), polar(a, r + w, 0.0), polar(a, r - w, 0.0)]
            s.add(vs, [(4 * i + j, 4 * i + (j + 1) % 4, 4 * i + 4 + (j + 1) % 4, 4 * i + 4 + j) for i in range(n) for j in (0, 1, 3)] + [(0, 1, 2, 3), tuple(4 * n + j for j in range(4))], color)
        save(s, "ArenaSpiral", -1, 0)

    def door():
        """Вход в шахту сросся: две плиты коры, между ними щель. Начало координат — ось ствола"""
        p, rnd = Part(), random.Random(6)
        half = TAU / COLS
        for s in (-1, 1):
            slit = [0.05, 0.13, 0.08, 0.16, 0.07, 0.03]
            ys = [-0.1, 0.7, 1.4, 2.1, 2.8, 3.4]
            vs = []
            for y, w in zip(ys, slit):
                r = outer(y) - 0.45
                vs += [V((s * w, y, r)), polar(s * (half + 0.02), r - 0.05, y), polar(s * (half + 0.02), r - 0.75, y), V((s * w, y, r - 0.7))]
            n = len(ys)
            p.solid(vs, [(0, 1, 2, 3), tuple(4 * (n - 1) + j for j in range(4))] + [(4 * i + j, 4 * i + (j + 1) % 4, 4 * i + 4 + (j + 1) % 4, 4 * i + 4 + j) for i in range(n - 1) for j in range(4)], BARK_SHADE)
        save(p, "ShaftDoor", -2, 4)
        q = Part()
        q.add([V((x, y, 5.5)) for x, y in ((-0.35, 0), (0.35, 0), (0.35, 3.3), (-0.35, 3.3))], [(0, 1, 2, 3)], GOLD)
        save(q, "ShaftGlow", 0, 3)

    # ------------------------------------------------------------------ третья фаза: ветвь-крюк, шишка, крепление
    def cone_limb():
        """Ветвь одной зоны арены. Ось арены — x = z = 0, пол — y = 0, наружу — +z"""
        p, rnd = Part(), random.Random(17)
        line = [(6.0, -5.0, 1.25), (11.5, -4.6, 1.2), (17.0, -3.2, 1.1), (21.2, 0.6, 1.0), (22.6, 5.5, 0.92), (22.2, 10.5, 0.82), (19.6, 14.8, 0.72), (15.2, 17.2, 0.62), (10.8, 17.6, 0.52), (7.4, 16.9, 0.36)]
        p.tube([V((0.35 * math.sin(i * 1.7), y, z)) for i, (z, y, _) in enumerate(line)], [r * rnd.uniform(0.95, 1.05) for _, _, r in line], BARK, 9)
        p.tube([V((0, 6.0, 22.4)), V((0.1, 6.6, 20.4)), V((0, 7.9, 18.0))], [0.7, 0.6, 0.6], BARK_SHADE, 8)
        save(p, "ConeLimb", -5, 18)

    def cone():
        """Огромная шишка, верх — в начале координат"""
        p, H, R = Part(), 3.7, 1.55

        def rad(t):
            return R * math.sin(math.pi * (0.10 + 0.86 * t ** 0.8)) ** 0.75
        n = 12
        p.add([polar(TAU * k / n, rad(t) * 0.86, -0.25 - (H - 0.3) * t) for t in (0, 0.2, 0.4, 0.6, 0.8, 1.0) for k in range(n)],
              [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(5) for k in range(n)] + [tuple(range(n)), tuple(range(5 * n, 6 * n))], (3, 0))
        for row in range(7):                                    # чешуи внахлёст, кончики наружу
            t, m = 0.04 + row * 0.135, 9 if 0 < row < 5 else 7
            for k in range(m):
                a, r = TAU * (k + 0.5 * (row % 2)) / m, rad(t)
                y, w = -0.25 - (H - 0.3) * t, TAU / m * 0.56
                r2 = rad(min(t + 0.17, 1.0)) + 0.24
                top = [polar(a - w * 0.7, r * 0.84, y), polar(a + w * 0.7, r * 0.84, y), polar(a + w, r2 * 0.95, y - 0.52), polar(a, r2 + 0.10, y - 0.80), polar(a - w, r2 * 0.95, y - 0.52)]
                low = [v - polar(a, 0.20, 0.0) + V((0, -0.05, 0)) for v in top]
                p.solid(top + low, [(0, 1, 2, 3, 4), (9, 8, 7, 6, 5)] + [(j, 5 + j, 5 + (j + 1) % 5, (j + 1) % 5) for j in range(5)], ((1, 1), (7, 2), (0, 0))[(row + k) % 3], 0.05, (3, 3))
        p.tube([(0, 0.12, 0), (0, -0.45, 0)], [0.30, 0.5], (1, 1), 8)
        p.tube([polar(TAU * k / 10, 0.33, 0.02) for k in range(10)], 0.11, ROCK, 6, closed=True)
        for k in range(7):
            a = TAU * k / 7
            leaf(p, V((0, 0.05, 0)), polar(a, 1.0, 0.45), 1.05, (0, 1) if k % 2 else (7, 0), 0.2, 0.13)
        save(p, "Cone", -3.7, 0)

    def latch():
        """Крепление верёвки: кол с намоткой, бьют кулаком"""
        p = Part()
        p.tube([(0, -0.3, 0), (0, 0.7, 0), (0.03, 1.55, 0)], [0.30, 0.24, 0.20], (1, 1), 8)
        p.tube([(-0.55, 1.18, 0), (0.55, 1.26, 0)], [0.12, 0.10], (3, 3), 7)
        for i in range(5):
            p.tube([polar(TAU * k / 12, 0.33 + 0.02 * (i % 2), 0.52 + 0.13 * i) for k in range(12)], 0.085, (2, 1), 6, closed=True)
        p.tube([(0.03, 1.50, 0), (0.03, 1.62, 0)], [0.27, 0.22], (3, 6), 8)
        save(p, "ConeLatch", 0, 1.7)

    g.reset_scene()
    if "--islet" in sys.argv:                                   # только островок, само дерево не трогаем
        islet()
        g.export("windhive_islet")
        sys.exit()
    trunk()
    cone_limb()
    cone()
    latch()
    for number, (key, (bx, by_, bz, bc)) in enumerate(BRANCHES.items()):
        branch(key, bx, by_, bz, bc, number + 30)
    boughs()
    foliage("FoliageRed", [(3, 6), (3, 6), (4, 6), (3, 2)], (2, 6), 3)
    foliage("FoliageOrange", [(0, 3), (0, 3), (3, 2), (5, 6)], (2, 2), 5)
    foliage("FoliageGold", [(5, 3), (4, 8), (4, 8), (0, 3)], (3, 8), 8)
    one = Part()                                                # опавший лист
    plump(one, V((0, 0.03, -0.25)), V((0, 0.05, 1)), 0.5, (4, 6), 0.1, 0.34)
    save(one, "FallenLeaf", -1, 0.4, sharp=80)
    island()
    clouds()
    throne()
    door()
    f = Part()                                                  # пёрышко для потока ветра
    feather(f, V((0, -0.24, 0)), V((0.03, 0.24, 0.04)), 0.09, (7, 3), (7, 2))
    save(f, "Feather", -1, 0.3)
    g.export("windtree")
