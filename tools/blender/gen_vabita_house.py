# Дом Вабиты на террасе уровня 1: стены с дверями и заколоченными окнами, крыша отдельно (тает, когда герой внутри), ограда двора.
# Запуск: blender.exe -b --factory-startup -P tools/blender/gen_vabita_house.py, потом импорт Godot.
# Пишет houses/vabita_house.glb. Сцена levels/components/VabitaHouse/VabitaHouse.tscn собрана руками и не переписывается.
# Кирпичики и стиль — из gen_houses.py. Центр дома (0, 0, 0), вход +X, тесто +Z. Размеры в метрах уровня.
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "gen_houses.py"), encoding="utf-8") as src:
    exec(compile(src.read().rsplit("\nmain()", 1)[0].replace("houses_kit", "vabita_house")
                 .replace('PROPS_ALL = dict(PROPS, Prop_SupperTable=(supper_table, 0.9, PROPS["Prop_Table"][2], 60, True))', "PROPS_ALL = {}"), "gen_houses.py", "exec"))

MATERIALS = {"GardenPalette": ("RuinProps", "res://assets/models/environment/ruins/materials/Mat_ruins_props.tres"),
             "GardenStone": MATERIALS["GardenStone"], "GardenGlow": MATERIALS["GardenGlow"]}
C.update(lime_wash=(0.83, 0.79, 0.68), wash_dark=(0.74, 0.71, 0.61), wash_damp=(0.56, 0.6, 0.45), roof_a=(0.42, 0.29, 0.21), roof_b=(0.5, 0.37, 0.27), roof_c=(0.56, 0.47, 0.37), roof_d=(0.35, 0.25, 0.2),
         moss_a=(0.34, 0.47, 0.17), moss_b=(0.44, 0.56, 0.2), moss_c=(0.26, 0.38, 0.17), leaf_dry=(0.72, 0.44, 0.16), leaf_red=(0.66, 0.27, 0.14), leaf_gold=(0.8, 0.62, 0.22))
HX, HZ, TOP = 6.2, 8.0, 4.35
RIDGE, EAVE, OUT_X, OUT_Z = 7.35, 4.1, 7.0, 8.75
ROOF = ("roof_a", "roof_b", "roof_b", "roof_c", "roof_d")
MOSS = ("moss_a", "moss_b", "moss_a", "moss_c")
rnd = random.Random(2612)


def wob(a, b, c):
    """Плавный шум -1..1"""
    return (math.sin(a * 1.7 + c * 3.1) * math.cos(b * 1.3 - c) + math.sin(a * 0.7 - b * 2.1 + c * 1.7)) * 0.5


def wall(k, u0, u1, at, side=False, holes=(), h=TOP, th=0.36, seed=0.0):
    """Оштукатуренная стена, чуть неровная, как руками мазали. holes: (u от, u до, y от, y до)"""
    def lines(a, b, cuts, step):
        marks = sorted({a, b, *[c for c in cuts if a < c < b]})
        out = [a]
        for p, q in zip(marks, marks[1:]):
            n = max(1, round((q - p) / step))
            out += [p + (q - p) * i / n for i in range(1, n + 1)]
        return out
    us = lines(u0, u1, [c for o in holes for c in o[:2]], 0.95)
    ys = lines(0.1, h, [c for o in holes for c in o[2:]], 0.85)
    fixed = {c for o in holes for c in o}
    cache = {}

    def v(i, j, f):
        if (i, j, f) not in cache:
            u, y = us[i], ys[j]
            w = at + f * (th / 2 + 0.05 * wob(u, y, seed + f * 2.0) + (0.05 if y < 0.6 else 0.0))
            if 0 < i < len(us) - 1 and u not in fixed:
                u += 0.12 * wob(y * 2, u, seed + 5)
            if 0 < j < len(ys) - 1 and y not in fixed:
                y += 0.1 * wob(u, y, seed + 9)
            cache[i, j, f] = k.v(w, y, u) if side else k.v(u, y, w)
        return cache[i, j, f]

    def solid(i, j):
        if not (0 <= i < len(us) - 1 and 0 <= j < len(ys) - 1):
            return False
        u, y = (us[i] + us[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2
        return not any(o[0] < u < o[1] and o[2] < y < o[3] for o in holes)
    for i in range(len(us) - 1):
        for j in range(len(ys) - 1):
            if not solid(i, j):
                continue
            for f in (-1, 1):
                corners = [v(i, j, f), v(i + 1, j, f), v(i + 1, j + 1, f), v(i, j + 1, f)]
                before = len(k.bm.faces)
                k.face(corners, "lime_wash")
                k.bm.faces.ensure_lookup_table()
                for l in k.bm.faces[before].loops:  # грязь и сырость переходят плавно, без квадратов
                    tint(k, l, side, seed)
            for di, dj, a, b in ((-1, 0, (i, j), (i, j + 1)), (1, 0, (i + 1, j), (i + 1, j + 1)), (0, -1, (i, j), (i + 1, j)), (0, 1, (i, j + 1), (i + 1, j + 1))):
                if not solid(i + di, j + dj):
                    k.face([v(*a, -1), v(*b, -1), v(*b, 1), v(*a, 1)], "wash_dark")


def tint(k, l, side, seed):
    u, y = (-l.vert.co.y if side else l.vert.co.x), l.vert.co.z
    dirt = min(1.0, max(0.0, 0.35 + 0.65 * wob(u * 0.9, y * 1.1, seed + 3)))
    damp = min(0.75, max(0.0, 1.0 - y / 1.15 + 0.35 * wob(u * 1.3, 0.4, seed)))
    shade = 0.8 + 0.2 * min(1.0, y / 2.2)
    rgb = [a + (b - a) * dirt for a, b in zip(C["lime_wash"], C["wash_dark"])]
    l[k.col] = (*((a + (b - a) * damp) * shade for a, b in zip(rgb, C["wash_damp"])), 1.0)


def bricks(k, u, y, at, side=False, rows=3, th=0.48):
    """Отвалилась штукатурка: пятно кладки, кирпич со сдвигом, края рваные"""
    for r in range(rows):
        n = max(1, rows - abs(r - rows // 2) - (rnd.random() < 0.4))
        x = u - n * 0.27 + (0.24 if r % 2 else 0.0)
        for _ in range(n):
            w = rnd.uniform(0.42, 0.62)
            stones(k, [(x + w / 2, y + r * 0.29, w - 0.03)], rnd, at, side, th + rnd.uniform(-0.03, 0.05), 0.27)
            x += w


def foot(k, u0, u1, at, side=False, skip=()):
    """Цоколь из старых блоков"""
    n = max(1, round((u1 - u0) / 0.95))
    w = (u1 - u0) / n
    for i in range(n):
        u = u0 + w * (i + 0.5)
        if any(a < u < b for a, b in skip):
            continue
        h = rnd.uniform(0.7, 0.95)
        c, s = (at + rnd.uniform(-0.05, 0.05), h / 2 - 0.35, u), (0.72 + rnd.uniform(-0.05, 0.08), h, w - 0.03)
        k.box(c if side else (c[2], c[1], c[0]), s if side else (s[2], s[1], s[0]), "husk", S, 0.08, (rnd.uniform(-2, 2), rnd.uniform(-3, 3), rnd.uniform(-2, 2)))


def plank(k, a, b, side, up, w, t, color, bend=0.03, cut=0.06, parts=3):
    """Доска от руки: ширина гуляет, чуть выгнута, концы косо обломаны"""
    a, b, side, up = Vector(a), Vector(b), Vector(side).normalized(), Vector(up).normalized()
    along = (b - a).normalized()
    rings = []
    lift, slide = rnd.uniform(-bend, bend), rnd.uniform(-bend, bend)
    for i in range(parts + 1):
        q = i / parts
        c = a.lerp(b, q) + up * (lift * math.sin(q * math.pi) + rnd.uniform(-0.008, 0.008)) + side * (slide * math.sin(q * math.pi * 1.4))
        hw = w / 2 * rnd.uniform(0.9, 1.05)
        ends = (rnd.uniform(-cut, cut), rnd.uniform(-cut, cut)) if i in (0, parts) else (0, 0)
        l, r = c - side * hw + along * ends[0], c + side * hw + along * ends[1]
        rings.append([k.v(*(l - up * t / 2)), k.v(*(r - up * t / 2)), k.v(*(r + up * t / 2)), k.v(*(l + up * t / 2))])
    for p, q in zip(rings, rings[1:]):
        for i in range(4):
            k.face([p[i], q[i], q[(i + 1) % 4], p[(i + 1) % 4]], color)
    k.face(rings[0], "beam")
    k.face(rings[-1], "beam")


def moss(k, c, side, along, up, r, h, color):
    """Подушка мха: неровный бугорок на любой поверхности"""
    c, side, along, up = Vector(c), Vector(side), Vector(along), Vector(up)
    n = 9
    a0 = rnd.uniform(0, TAU)
    rad = [r * rnd.uniform(0.55, 1.35) for _ in range(n)]
    ring = lambda q, y: [k.v(*(c + (side * math.cos(a0 + i / n * TAU) * 0.8 + along * math.sin(a0 + i / n * TAU) * 1.25) * rad[i] * q + up * (y * rnd.uniform(0.8, 1.2)))) for i in range(n)]
    lo, mid = ring(1.0, -0.02), ring(0.72, h * 0.75)
    top = k.v(*(c + up * h))
    for i in range(n):
        j = (i + 1) % n
        k.face([lo[i], lo[j], mid[j], mid[i]], color)
        k.face([mid[i], mid[j], top], color)


def fringe(k, c, side_x, width, long, color=None):
    """Мох свисает прядями. side_x — прядь смотрит вдоль X (карниз), иначе вдоль Z (фронтон)"""
    x, y, z = c
    n = max(2, round(width / 0.13))
    for i in range(n):
        u = -width / 2 + width * (i + 0.5) / n
        l = long * rnd.uniform(0.35, 1.0) * (1 - abs(u) / width)
        w = rnd.uniform(0.05, 0.1)
        d = rnd.uniform(-0.05, 0.05)
        poly = [(u - w, 0.05), (u + w, 0.05), (u + w * 0.8, -l * 0.55), (u + rnd.uniform(-0.03, 0.03), -l), (u - w * 0.7, -l * 0.5)]
        if side_x:
            slab(k, [(z + p, y + q) for p, q in poly], x + d - 0.025, x + d + 0.025, color or rnd.choice(MOSS), side=True)
        else:
            slab(k, [(x + p, y + q) for p, q in poly], z + d - 0.025, z + d + 0.025, color or rnd.choice(MOSS))


def ridge(z):
    return RIDGE - 0.32 * (1 - (z / OUT_Z) ** 2) + 0.05 * math.sin(z * 1.9)


def roof_at(s, r, z):
    """Точка ската: s — сторона, r — 0 у конька, 1 у карниза"""
    y0 = ridge(z)
    return Vector((s * r * OUT_X, y0 + (EAVE + 0.07 * math.sin(z * 1.3 + s) - y0) * r - 0.12 * math.sin(r * math.pi), z))


def boarded(k, u, y, w, h, at, side, out):
    """Рама и доски крест-накрест снаружи"""
    window(k, u, y, w, h, at, side=side, depth=0.5)
    for i in range(4):
        q = y - h / 2 + 0.18 + i * h / 3.6
        a = (0.16, -0.24, 0.1, -0.07)[i] * rnd.uniform(0.7, 1.2)
        l = w / 2 + rnd.uniform(0.25, 0.42)
        w0 = at + out * (0.29 + 0.05 * (i % 2))
        p0, p1 = ((w0, q - a, u - l), (w0, q + a, u + l)) if side else ((u - l, q - a, w0), (u + l, q + a, w0))
        plank(k, p0, p1, (0, 1, 0), (1, 0, 0) if side else (0, 0, 1), rnd.uniform(0.24, 0.32), 0.07, rnd.choice(("grey_wood", "grey_wood_dark", "plank_old")), 0.02, 0.09, 2)
        for e in (-0.82, 0.82):
            c = [u + e * l, q + e * a]
            k.box((w0 + out * 0.05, c[1], c[0]) if side else (c[0], c[1], w0 + out * 0.05), (0.05, 0.05, 0.05), "iron_dark")


def doorway(k, u0, u1, h, at, side, depth=0.56):
    for u in (u0, u1):
        k.box((at, h / 2 + 0.05, u) if side else (u, h / 2 + 0.05, at), (depth, h + 0.1, 0.28) if side else (0.28, h + 0.1, depth), "beam", bevel=0.04, rot=(rnd.uniform(-0.8, 0.8), 0, rnd.uniform(-0.8, 0.8)))
    c, l = (u0 + u1) / 2, u1 - u0 + 0.9
    k.box((at, h + 0.1, c) if side else (c, h + 0.1, at), (depth + 0.08, 0.32, l) if side else (l, 0.32, depth + 0.08), "beam", bevel=0.05, rot=(1.0, 0, 0) if side else (0, 0, -1.0))


def bed(k):
    for x in (-0.62, 0.62):
        for z, h in ((-1.05, 1.15), (1.05, 0.7)):
            k.box((x, h / 2, z), (0.14, h, 0.14), "beam", bevel=0.03)
    for z, h in ((-1.05, 0.8), (1.05, 0.45)):
        k.box((0, h, z), (1.2, 0.3, 0.08), "beam_light", bevel=0.02)
    k.box((0, 0.36, 0), (1.26, 0.16, 2.1), "beam_light", bevel=0.02)
    k.box((0, 0.52, 0), (1.14, 0.22, 1.96), "linen", bevel=0.07)
    k.box((0, 0.68, -0.72), (0.8, 0.18, 0.42), "paper", bevel=0.08, rot=(6, 4, 0))
    k.box((0.02, 0.62, 0.3), (1.24, 0.16, 1.3), "red_dark", bevel=0.06, rot=(0, 1.5, 0))
    k.box((-0.3, 0.71, 0.55), (0.34, 0.02, 0.34), "mustard", rot=(0, 14, 0))
    k.box((0.34, 0.71, 0.1), (0.3, 0.02, 0.3), "leaf_teal", rot=(0, -9, 0))


def house_vabitawalls(k):
    k.shade = grad(0.0, 3.2, 0.68, 1.0)
    # пол
    fx, fz = HX - 0.15, HZ - 0.15
    k.box((0, -0.02, 0), (fx * 2, 0.32, fz * 2), "soil")
    n = 34
    w = fz * 2 / n
    for i in range(n):
        x = -fx
        while x < fx - 0.05:
            ln = min(rnd.uniform(1.6, 3.4), fx - x)
            if fx - x - ln < 0.6:
                ln = fx - x
            if rnd.random() > 0.05:
                z, y = -fz + w * (i + 0.5), F - 0.04 + rnd.uniform(-0.014, 0.012)
                plank(k, (x + 0.02, y, z), (x + ln - 0.02, y, z), (0, 0, 1), (0, 1, 0), w - 0.02, 0.08, rnd.choice(("plank_old", "beam_light", "plank_old", "roof_c")), 0.012, 0.03, 1)
            x += ln
    # цоколь и стены; проёмы: вход (восток), тесто (юг)
    south, east, west = [(-1.6, 1.2, 0, 3.25), (-4.6, -3.2, 1.35, 2.75), (3.0, 4.4, 1.35, 2.75)], [(0.7, 3.3, 0, 3.25), (-5.2, -3.8, 1.35, 2.75)], [(-6.0, -4.6, 1.35, 2.75), (4.6, 6.0, 1.35, 2.75)]
    foot(k, -HX - 0.35, HX + 0.35, HZ, skip=((-1.6, 1.2),))
    foot(k, -HX - 0.35, HX + 0.35, -HZ)
    foot(k, -HZ + 0.35, HZ - 0.35, HX, True, ((0.7, 3.3),))
    foot(k, -HZ + 0.35, HZ - 0.35, -HX, True)
    wall(k, -HX, HX, HZ, False, south, seed=1)
    wall(k, -HX, HX, -HZ, False, [], seed=2)
    wall(k, -HZ, HZ, HX, True, east, seed=3)
    wall(k, -HZ, HZ, -HX, True, west, seed=4)
    # внутренние стены
    wall(k, -HZ, HZ, 2.2, True, [(0.6, 3.4, 0, 3.2)], th=0.3, seed=6)
    wall(k, 2.3, HX, -1.0, False, [(3.1, 4.9, 0, 2.9)], th=0.28, seed=7)
    wall(k, -HX, 2.1, -3.0, False, [(-0.7, 1.1, 0, 2.9)], th=0.28, seed=8)
    # балки: углы, обвязка, двери
    for x in (-HX, HX):
        for z in (-HZ, HZ):
            k.box((x, TOP / 2 + 0.1, z), (0.54, TOP, 0.54), "beam", bevel=0.05, rot=(rnd.uniform(-1, 1), 0, rnd.uniform(-1, 1)))
    for a, b in (((-HX, HZ), (HX, HZ)), ((-HX, -HZ), (HX, -HZ)), ((HX, -HZ), (HX, HZ)), ((-HX, -HZ), (-HX, HZ)), ((2.2, -HZ), (2.2, HZ)), ((2.2, -1), (HX, -1)), ((-HX, -3), (2.2, -3))):
        plank(k, (a[0], TOP + 0.04, a[1]), (b[0], TOP + 0.04, b[1]), (0, 1, 0), (b[1] - a[1], 0, b[0] - a[0]), 0.26, 0.5, "beam", 0.03, 0.02, 5)
    for u in (-2.9, 6.0):
        k.box((HX + 0.14, 2.2, u), (0.46, 4.2, 0.24), "beam", bevel=0.04)
    for u in (0.0, 3.0):
        k.box((-HX - 0.14, 2.2, u), (0.46, 4.2, 0.24), "beam", bevel=0.04)
    doorway(k, -1.6, 1.2, 3.25, HZ, False, 0.62)
    doorway(k, 0.7, 3.3, 3.25, HX, True, 0.62)
    doorway(k, 0.6, 3.4, 3.2, 2.2, True, 0.46)
    doorway(k, 3.1, 4.9, 2.9, -1.0, False, 0.44)
    doorway(k, -0.7, 1.1, 2.9, -3.0, False, 0.44)
    # сорванная дверь прислонена к сеням, вторая ещё висит
    k.at_local(lambda: door_leaf(k, 1.25, 2.9, "red", "red_dark"), HX - 0.35, F, 3.5, -92, 0, 0)
    for u, y, wd, hg, at, side, out in ((-3.9, 2.05, 1.4, 1.4, HZ, False, 1), (3.7, 2.05, 1.4, 1.4, HZ, False, 1), (-4.5, 2.05, 1.4, 1.4, HX, True, 1), (-5.3, 2.05, 1.4, 1.4, -HX, True, -1), (5.3, 2.05, 1.4, 1.4, -HX, True, -1)):
        boarded(k, u, y, wd, hg, at, side, out)
    # кладка изредка проступает
    for u, y, r in ((-5.4, 1.1, 3), (-2.6, 2.7, 2), (2.0, 0.9, 3), (5.2, 3.1, 3), (5.4, 0.9, 2)):
        bricks(k, u, y, HZ, False, r)
    for u, y, r in ((-6.9, 2.9, 3), (-2.0, 1.0, 3), (4.5, 2.6, 3), (7.2, 1.1, 2), (-0.3, 3.4, 2)):
        bricks(k, u, y, HX, True, r)
    for u, y, r in ((-7.0, 1.2, 3), (-2.6, 2.8, 3), (1.6, 0.9, 2), (4.0, 3.2, 2), (7.0, 2.4, 3)):
        bricks(k, u, y, -HX, True, r)
    for u, y, r in ((-4.0, 1.4, 3), (0.5, 2.9, 3), (4.6, 1.0, 3)):
        bricks(k, u, y, -HZ, False, r)
    for u, y in ((-5.5, 2.6), (5.2, 1.4), (-1.6, 1.0)):
        bricks(k, u, y, 2.2, True, 2, 0.4)
    bricks(k, -3.8, 1.8, -3.0, False, 3, 0.38)
    # мох у земли и на балках
    for i in range(44):
        s, q = rnd.choice(((0, 1), (0, -1), (1, 0), (-1, 0))), rnd.uniform(-1, 1)
        x, z = (q * HX, s[1] * (HZ + 0.3)) if s[1] else (s[0] * (HX + 0.3), q * HZ)
        if (s[1] == 1 and -1.8 < x < 1.4) or (s[0] == 1 and 0.4 < z < 3.6):
            continue
        moss(k, (x, rnd.uniform(0.1, 0.42), z), (1, 0, 0), (0, 0, 1), (0, 1, 0), rnd.uniform(0.18, 0.36), 0.12, rnd.choice(MOSS))
    k.at_local(lambda: bed(k), -4.9, F, -5.6, 0)
    # пучки трав над столом
    for i in range(5):
        x, z = -5.0 + i * 0.75, -2.72
        k.box((x, 2.75, z), (0.015, 0.4, 0.015), "straw")
        fringe(k, (x, 2.6, z), False, 0.3, 0.55, rnd.choice(("dry", "moss_c", "straw")))


def house_vabitaroof(k):
    k.shade = grad(3.2, 6.5, 0.78, 1.0)
    # фронтоны тают вместе с крышей: иначе загораживают камеру
    for z in (-HZ, HZ):
        slab(k, [(-HX - 0.1, TOP - 0.03)] + [(s * r * OUT_X, roof_at(s, r, z).y - 0.12) for s, r in ((-1, 0.88), (-1, 0.6), (-1, 0.3), (1, 0), (1, 0.3), (1, 0.6), (1, 0.88))] + [(HX + 0.1, TOP - 0.03)], z - 0.17, z + 0.17, "lime_wash")
        q = 1 if z > 0 else -1
        for s in (-1, 1):
            k.sweep([(s * 0.2, 6.7, z + q * 0.14), (s * 2.4, 4.45, z + q * 0.14)], 0.2, 0.2, "beam", side=(0, 0, 1))
        k.box((0, 5.5, z), (0.24, 2.4, 0.5), "beam", bevel=0.04)
        for u, y in ((-3.4, 4.75), (-2.9, 4.75), (2.9, 4.95), (0.9, 6.0), (1.25, 5.72)):
            k.box((u, y, z), (0.46, 0.26, 0.46), "stone_light" if u < 0 else "stone", bevel=0.05, rot=(0, 0, rnd.uniform(-3, 3)))
    for i in range(11):
        z = -OUT_Z + 0.35 + i * (OUT_Z * 2 - 0.7) / 10
        for s in (-1, 1):
            k.sweep([tuple(roof_at(s, r, z) - Vector((0, 0.17, 0))) for r in (0.0, 0.35, 0.7, 0.99)], 0.16, 0.2, "beam_light", side=(0, 0, 1))
    for z in (-5.4, -1.6, 2.2, 5.8):
        plank(k, (-HX, TOP + 0.18, z), (HX, TOP + 0.18, z), (0, 0, 1), (0, 1, 0), 0.26, 0.26, "beam", 0.05, 0.02, 4)
    for s in (-1, 1):
        for tier, (r0, r1, lift) in enumerate(((0.46, 1.03, 0.0), (0.0, 0.53, 0.08))):
            z = -OUT_Z
            while z < OUT_Z - 0.1:
                w = min(rnd.uniform(0.34, 0.58), OUT_Z - z)
                q = rnd.random()
                a, b = r0 + rnd.uniform(-0.01, 0.02), r1 + rnd.uniform(-0.05, 0.03)
                c = z + w / 2
                z += w
                if q < 0.035:
                    continue
                if q < 0.1:
                    b = r0 + (r1 - r0) * rnd.uniform(0.45, 0.75)
                slip = rnd.uniform(-0.2, 0.2) if q > 0.95 else rnd.uniform(-0.025, 0.025)
                pa, pb = roof_at(s, a, c), roof_at(s, b, c + slip)
                up = Vector((0, 0, 1)).cross(pb - pa).normalized()
                up = up if up.y > 0 else -up
                off = up * (lift + rnd.uniform(0.0, 0.035))
                plank(k, pa + off, pb + off, (0, 0, 1), up, w - rnd.uniform(0.0, 0.035), 0.075, rnd.choice(ROOF), 0.045, 0.1)
    # заплаты и конёк
    for s, r, z, ln, wd, yaw in ((1, 0.35, 3.4, 1.5, 0.42, 0.3), (1, 0.7, -4.0, 1.3, 0.4, -0.25), (-1, 0.4, -1.2, 1.6, 0.45, 0.2), (-1, 0.72, 5.0, 1.2, 0.4, -0.4)):
        c = roof_at(s, r, z)
        d = (roof_at(s, r + 0.05, z) - c).normalized()
        up = Vector((0, 0, 1)).cross(d)
        up = (up if up.y > 0 else -up).normalized()
        v = Vector((0, 0, 1)) * ln / 2 + d * yaw
        plank(k, c - v + up * 0.17, c + v + up * 0.17, d, up, wd, 0.07, "grey_wood", 0.02, 0.09)
    for i in range(7):
        a, b = -OUT_Z - 0.1 + i * 2.52, -OUT_Z - 0.1 + (i + 1) * 2.52 + 0.12
        for s in (-1, 1):
            plank(k, (s * 0.17, ridge(a) + 0.16 + 0.03 * (i % 2), a), (s * 0.17, ridge(b) + 0.16 + 0.03 * (i % 2), b), (s * 0.9, -0.42, 0), (s * 0.42, 0.9, 0), 0.42, 0.08, rnd.choice(("roof_a", "roof_d", "roof_c")), 0.02, 0.06, 2)
    # мох пятнами: пятно из разных подушек, чаще к карнизу и на северном торце
    for i in range(34):
        s, r0, z0 = rnd.choice((-1, 1)), rnd.random() ** 0.6 * 0.92 + 0.05, rnd.uniform(-OUT_Z + 0.5, OUT_Z - 0.5)
        for _ in range(rnd.randint(4, 9)):
            r, z = min(1.0, max(0.03, r0 + rnd.gauss(0, 0.05))), max(-OUT_Z + 0.2, min(OUT_Z - 0.2, z0 + rnd.gauss(0, 0.4)))
            c = roof_at(s, r, z)
            d = (roof_at(s, r + 0.02, z) - c).normalized()
            up = Vector((0, 0, 1)).cross(d)
            up = (up if up.y > 0 else -up).normalized()
            moss(k, c + up * (0.1 if r > 0.5 else 0.16), (0, 0, 1), d, up, rnd.uniform(0.16, 0.5), rnd.uniform(0.035, 0.08), rnd.choice(MOSS))
    for i in range(26):  # пряди с карниза и фронтонов
        s, z = rnd.choice((-1, 1)), rnd.uniform(-OUT_Z + 0.4, OUT_Z - 0.4)
        p = roof_at(s, 1.02, z)
        fringe(k, tuple(p), True, rnd.uniform(0.4, 1.1), rnd.uniform(0.4, 1.0))
    for i in range(12):
        s, r = rnd.choice((-1, 1)), rnd.uniform(0.15, 0.95)
        q = rnd.choice((-1, 1))
        p = roof_at(s, r, q * OUT_Z)
        fringe(k, tuple(p), False, rnd.uniform(0.35, 0.8), rnd.uniform(0.3, 0.8))
    for i in range(170):  # палые листья, гуще у заплат и в провисах
        s, r, z = rnd.choice((-1, 1)), rnd.uniform(0.04, 1.0), rnd.gauss(0, 4.2)
        if abs(z) > OUT_Z - 0.2:
            continue
        c = roof_at(s, r, z)
        d = (roof_at(s, r + 0.02, z) - c).normalized()
        up = Vector((0, 0, 1)).cross(d)
        up = (up if up.y > 0 else -up).normalized()
        a, l = rnd.uniform(0, TAU), rnd.uniform(0.1, 0.19)
        e = (Vector((0, 0, 1)) * math.cos(a) + d * math.sin(a)) * l
        f = up.cross(e) * 0.55
        c += up * (0.16 if r > 0.5 else 0.22)
        k.face([tuple(c - e), tuple(c + f * 0.9 + up * 0.03), tuple(c + e + up * rnd.uniform(0.0, 0.07)), tuple(c - f * 0.9 + up * 0.03)], rnd.choice(("leaf_dry", "leaf_gold", "leaf_red", "moss_b")))


def house_vabitayard(k):
    """Сухая кладка двора: от дома вдоль уступа и от дома до западного обрыва. Координаты — от центра дома"""
    k.shade = grad(-0.2, 2.8, 0.66, 1.0)
    for line, h in (([(6.5, 7.9), (7.35, 8.3), (7.15, 11.5), (7.0, 15.0), (6.7, 17.6), (5.8, 19.0), (4.9, 19.7)], 2.5), ([(-6.5, 8.0), (-7.6, 8.05), (-8.7, 7.9)], 2.5)):
        for a, b in zip(line, line[1:]):
            ln = H(b[0] - a[0], b[1] - a[1])
            yaw = -math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
            y, row = -0.25, 0
            while y < h:
                ch = rnd.uniform(0.36, 0.5)
                x = -0.2 if row % 2 else 0.0
                while x < ln:
                    w = rnd.uniform(0.55, 1.15)
                    q = (x + w / 2) / ln
                    x += w
                    if y > h - 0.55 and rnd.random() < 0.35:
                        continue
                    c = (a[0] + (b[0] - a[0]) * q, y + ch / 2, a[1] + (b[1] - a[1]) * q)
                    k.box(c, (w - 0.03, ch - 0.02, 0.62 + rnd.uniform(-0.08, 0.12) - y * 0.05), "husk", S, 0.08, (rnd.uniform(-2, 2), yaw + rnd.uniform(-4, 4), rnd.uniform(-2.5, 2.5)))
                    if y > h - 1.0 and rnd.random() < 0.3:
                        moss(k, (c[0], y + ch, c[2]), (1, 0, 0), (0, 0, 1), (0, 1, 0), rnd.uniform(0.2, 0.36), 0.12, rnd.choice(MOSS))
                y += ch
                row += 1


HOUSES = {"House_VabitaWalls": (house_vabitawalls, None), "House_VabitaRoof": (house_vabitaroof, None), "House_VabitaYard": (house_vabitayard, None)}
SETS = {}
write_piece = write_showcase = lambda *a, **q: None  # сцена своя
main()
