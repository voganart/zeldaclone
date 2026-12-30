# Уровень 1 «Руины Зари»: форма, высоты и связи островов. Чистый Python, без bpy.
# Этим файлом пользуются tools/blender/gen_ruins.py (меши) и tools/ruins/build_scene.py (сцена).
# Координаты Godot: x вправо, y вверх, z к зрителю. Все точки — мировые, метры.
#   python tools/ruins/layout.py карта.png   — чертёж сверху и список разрывов между островами
import math

# Замер бота (от края до края): прыжок 5,4 м, двойной 8,9 м, двойной с рывком ~13 м.
# Высота прыжка 1,58 м, двойного 4,5 м.
GAP_SPLIT = 7.0    # трещина острова 4: одинарным не взять, двойным с запасом
GAP_DASH = 10.4    # только с рывком


# ---------------------------------------------------------------- шум и геометрия
def hash1(n):
    v = math.sin(n * 127.1 + 311.7) * 43758.5453
    return v - math.floor(v)


def hash2(x, z):
    v = math.sin(x * 127.1 + z * 311.7) * 43758.5453
    return v - math.floor(v)


def noise2(x, z):
    ix, iz = math.floor(x), math.floor(z)
    fx, fz = x - ix, z - iz
    fx, fz = fx * fx * (3 - 2 * fx), fz * fz * (3 - 2 * fz)
    a = hash2(ix, iz) * (1 - fx) + hash2(ix + 1, iz) * fx
    b = hash2(ix, iz + 1) * (1 - fx) + hash2(ix + 1, iz + 1) * fx
    return a * (1 - fz) + b * fz


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def circle(cx, cz, r, n=14, wob=0.0, seed=0.0):
    out = []
    for i in range(n):
        a = i / n * math.tau
        q = r * (1 + wob * (hash1(i * 3.7 + seed) - 0.5) * 2)
        out.append((cx + math.cos(a) * q, cz + math.sin(a) * q))
    return out


def catmull(points, step=1.1):
    out, n = [], len(points)
    for i in range(n):
        p0, p1, p2, p3 = points[i - 1], points[i], points[(i + 1) % n], points[(i + 2) % n]
        k = max(1, round(math.dist(p1, p2) / step))
        for j in range(k):
            t = j / k
            out.append(tuple(0.5 * (2 * p1[a] + (p2[a] - p0[a]) * t + (2 * p0[a] - 5 * p1[a] + 4 * p2[a] - p3[a]) * t * t
                                    + (3 * p1[a] - p0[a] - 3 * p2[a] + p3[a]) * t ** 3) for a in (0, 1)))
    return out


def area(poly):
    return 0.5 * sum(poly[i - 1][0] * poly[i][1] - poly[i][0] * poly[i - 1][1] for i in range(len(poly)))


def normals(poly):
    # наружу
    s = 1.0 if area(poly) > 0 else -1.0
    out = []
    for i in range(len(poly)):
        a, b = poly[i - 1], poly[(i + 1) % len(poly)]
        dx, dz = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(dx, dz) or 1.0
        out.append((dz / ln * s, -dx / ln * s))
    return out


def offset(poly, d):
    return [(p[0] + n[0] * d, p[1] + n[1] * d) for p, n in zip(poly, normals(poly))]


def seg_near(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    ln = dx * dx + dz * dz
    t = 0.0 if ln == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / ln))
    return (a[0] + dx * t, a[1] + dz * t)


def line_near(p, line):
    if len(line) == 1:
        return line[0]
    return min((seg_near(p, line[i], line[i + 1]) for i in range(len(line) - 1)), key=lambda q: math.dist(p, q))


def line_dist(p, line):
    return math.dist(p, line_near(p, line))


def sdf(p, poly):
    inside, best, n = False, 1e9, len(poly)
    x, z = p
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        q = seg_near(p, a, b)
        best = min(best, (q[0] - x) ** 2 + (q[1] - z) ** 2)
        if (a[1] > z) != (b[1] > z) and x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]:
            inside = not inside
    best = math.sqrt(best)
    return -best if inside else best


# ---------------------------------------------------------------- острова
# Трещина острова 4: одна линия, оба края — её сдвиг, поэтому половины совпадают
CRACK = [(87.7, -52.6), (87.3, -49.0), (87.9, -45.5), (87.2, -42.0), (87.9, -38.5), (87.3, -35.0), (87.7, -31.6)]
_near = [(x - GAP_SPLIT / 2, z) for x, z in CRACK]
_far = [(x + GAP_SPLIT / 2, z) for x, z in CRACK]


def crescent(cx, cz, r, a0, a1, w0, w1, n=9):
    outer, inner = [], []
    for i in range(n):
        t = i / (n - 1)
        a = math.radians(a0 + (a1 - a0) * t)
        w = (w0 + w1 * math.sin(math.pi * t) ** 0.8) * 0.5
        outer.append((cx + math.cos(a) * (r + w), cz + math.sin(a) * (r + w)))
        inner.append((cx + math.cos(a) * (r - w), cz + math.sin(a) * (r - w)))
    return outer + inner[::-1]


# cut — подъёмы и провалы с крутым краем: (многоугольник, высота, ширина склона).
# mounds — мягкие кочки (x, z, радиус, высота). spine — ось, к которой сходится каменный низ.
# paths — протоптанные тропы. depth — глубина низа.
ISLANDS = {
    "Island1_Bowl": dict(
        poly=circle(0, 0, 12.0, 14, 0.05, 1.0), y=0.0, spine=[(0, 0)], depth=15,
        rim=dict(center=(0, 0), r0=7.6, r1=10.2, h=1.25, gates=[(0.0, 0.42), (2.88, 0.30)]),
        mounds=[], cuts=[], paths=[[(-4, 0), (2, 0.6), (8, -0.3), (12.5, 0)]]),
    "Island1b_LookBack": dict(
        poly=circle(-17.8, 4.7, 2.9, 9, 0.12, 5.0), y=-0.6, spine=[(-17.8, 4.7)], depth=6,
        mounds=[], cuts=[], paths=[]),
    "Island2_Yard": dict(
        poly=[(15.4, -4.2), (20, -7.6), (25, -9.0), (27.2, -13.5), (26.4, -20), (29, -26.3), (36, -28), (42.6, -26),
              (45, -18), (44.2, -9), (45, 0), (42.6, 7.2), (34, 9.2), (25, 8.6), (17.8, 6.4)],
        y=-1.2, spine=[(21, 0), (35, 0), (35.5, -19)], depth=16, mounds=[(28, -23, 3.5, 0.35), (43, -4, 3.0, 0.3)], cuts=[],
        paths=[[(15, 0), (22, 0.3), (31, 0), (34, -6), (34.5, -14), (36, -22), (36.5, -28.5)], [(33, 0), (40, 3.5)]]),
    "Island3_Labyrinth": dict(
        poly=[(21.8, -36.2), (25, -32.6), (32, -31.4), (40, -31.2), (50, -32), (60, -31.4), (67, -33), (71.6, -37.8), (71.2, -43),
              (67.4, -47.6), (58, -49), (46, -48.4), (34, -49.2), (25.4, -48), (21.4, -42.5)],
        y=-0.2, spine=[(29, -40), (64, -40)], depth=17, mounds=[], cuts=[],
        paths=[[(38, -31), (38, -36), (40, -40), (46, -40), (46, -36), (54, -36), (54, -44), (62, -44), (62, -40), (72, -40)],
               [(39, -40), (28, -40)]]),
    "Island4_SplitNear": dict(
        poly=[(75.2, -38.0), (74.8, -43), (76.4, -48.6), (80, -52)] + _near[0:] + [(79.6, -33.4)],
        y=0.2, spine=[(80, -47), (80.5, -37)], depth=14, crack=True, mounds=[(77.5, -48.5, 3.0, 0.5)], cuts=[],
        paths=[[(73, -40), (79, -42), (85, -42)]]),
    "Island4_SplitFar": dict(
        poly=_far + [(98, -28.6), (104, -28.4), (108, -33), (108.6, -41), (105, -48.4), (98.6, -53)],
        y=2.0, spine=[(98, -47), (99.5, -35)], depth=16, crack=True, mounds=[(104.5, -47.5, 3.0, 0.4)],
        cuts=[([(80, -37.2), (93, -38.6), (99, -40.2), (104, -38.4), (116, -37.6), (116, -20), (80, -20)], 2.7, 0.5)],
        paths=[[(90, -42.5), (96, -44), (101, -42)], [(100, -36), (102.5, -28)]]),
    "Island4b_Islet": dict(
        poly=circle(95.0, -62.6, 3.1, 9, 0.12, 3.0), y=3.0, spine=[(95.0, -62.6)], depth=7, mounds=[], cuts=[], paths=[]),
    "Island5_Guards": dict(
        poly=[(103, -21.4), (109.4, -19.4), (113, -12), (110.6, -5.4), (104.6, -2.6), (101.6, 0.2), (103.2, 6), (100.6, 12.6),
              (94, 15.6), (87.6, 13.4), (84.6, 7), (86.2, 0.6), (91.4, -2.8), (94.6, -5.8), (93.2, -12), (96.4, -18.8)],
        y=3.4, spine=[(103, -13), (98, -3), (94, 6)], depth=16, mounds=[], cuts=[],
        paths=[[(102.5, -22), (103, -13), (98.5, -3.5), (94, 4), (89, 5), (84, 5.5)]]),
    "Island6_Terrace": dict(
        poly=[(48.8, -13.5), (53, -17.6), (60, -17.2), (66, -15), (73, -13.2), (78.8, -9.4), (80.9, -3), (80.4, 4),
              (76.6, 9.6), (70, 11.6), (64, 12.6), (58, 14.2), (51.4, 12.4), (48.4, 6), (48.0, -4)],
        y=4.6, spine=[(56, -4), (72, -1)], depth=18, mounds=[(71, 7.5, 3.0, 0.5)],
        cuts=[([(63.6, -26), (62.4, -9), (64.4, -4.5), (63.0, 1), (64.2, 6), (63, 24), (38, 24), (38, -26)], 3.4, 0.5)],
        paths=[[(81, 3), (73, 1), (66, -1)], [(61.5, -2), (57, 0), (56.5, 8), (57.5, 14.5)]]),
    "Island7_Cliff": dict(
        poly=crescent(53, 37.8, 19, -78, 25, 4.6, 7.4), y=7.0,
        spine=[(59, 20), (66, 24.5), (71, 32), (71.5, 40), (70, 44.5)], depth=9, mounds=[], cuts=[],
        paths=[[(57.5, 17), (64, 21), (69.5, 27.5), (72, 36), (70, 45.5)]]),
    "Island7b_StepA": dict(poly=None, y=5.8, r=2.5),
    "Island7c_Secret": dict(poly=None, y=5.6, r=3.0),
    "Island7d_StepB": dict(poly=None, y=4.2, r=2.4),
    # Ступени от двора обратно на террасу: берутся только двойным прыжком
    "Shortcut_Step1": dict(poly=circle(48.4, -22.4, 1.75, 8, 0.1, 8.0), y=1.7, spine=[(48.4, -22.4)], depth=4.5, mounds=[], cuts=[], paths=[]),
    "Shortcut_Step2": dict(poly=circle(53.6, -23.4, 1.7, 8, 0.1, 9.0), y=4.8, spine=[(53.6, -23.4)], depth=4.5, mounds=[], cuts=[], paths=[]),
    "Island8_Arena": dict(
        poly=[(30, 50.2), (38, 52), (43.8, 58), (45.6, 66), (44, 74), (38, 79.8), (30, 81.6), (22.6, 80), (17.6, 77.2), (11, 78.0),
              (3, 80.4), (-4, 81.4), (-12, 79.8), (-17, 76.4), (-20.4, 72.6), (-22, 67.8), (-20.6, 63.0), (-17, 59.4), (-12, 56.6),
              (-4, 54.8), (4, 56.2), (11, 57.8), (17.4, 56), (22.6, 52)],
        y=2.0, spine=[(32, 66), (10, 67.5), (-14, 68)], depth=19, mounds=[],
        cuts=[([(2.9, 66), (2.5, 71), (0, 74.2), (-4, 75.2), (-8, 74.0), (-10, 70.6), (-12.6, 70.2), (-13.4, 73), (-15.5, 84), (-34, 84),
                (-34, 52), (-15.5, 52), (-13.4, 63), (-12.6, 65.8), (-10, 65.4), (-8, 62.2), (-4, 60.9), (0, 61.8), (2.4, 63.6)], -3.7, 0.5),
              (circle(-4.2, 72.6, 1.45, 8), -1.0, 0.35)],
        paths=[[(45, 71), (38, 68.6), (30, 66), (12, 67), (6, 67.5)], [(-3, 68), (-12, 68), (-22, 67.8)]]),
    "Island9_Gate": dict(poly=None, y=-0.7, r=8.6),
}
SEEDS = {name: i + 1.0 for i, name in enumerate(ISLANDS)}


def _place():
    # Мелкие острова за обрывом ставятся от краёв соседей, чтобы разрывы были точными
    cliff = outline("Island7_Cliff")
    tip = max(cliff, key=lambda p: p[1] - 0.25 * p[0])
    d = _unit(-0.40, 0.92)
    a = (tip[0] + d[0] * (GAP_DASH + 2.5), tip[1] + d[1] * (GAP_DASH + 2.5))
    ISLANDS["Island7b_StepA"].update(poly=circle(*a, 2.5, 9, 0.06, 2.0), spine=[a], depth=6, mounds=[], cuts=[], paths=[])
    e = _unit(0.86, 0.5)
    b = (a[0] + e[0] * (GAP_DASH + 5.5), a[1] + e[1] * (GAP_DASH + 5.5))
    ISLANDS["Island7c_Secret"].update(poly=circle(*b, 3.0, 9, 0.1, 4.0), spine=[b], depth=7, mounds=[], cuts=[], paths=[])
    # B стоит так, чтобы до арены (центр 30, 66, радиус 15,6) был ровно один рывок
    c = _unit(0.955, 0.297)
    s = (30 + c[0] * (15.6 + GAP_DASH + 2.4), 66 + c[1] * (15.6 + GAP_DASH + 2.4))
    ISLANDS["Island7d_StepB"].update(poly=circle(*s, 2.4, 9, 0.06, 7.0), spine=[s], depth=6, mounds=[], cuts=[], paths=[])
    # Врата: 7 камней CollapseRun по 4,6 м и край острова
    west = (-22.0, 67.8)
    g = _unit(-0.97, -0.25)
    c = (west[0] + g[0] * 42.8, west[1] + g[1] * 42.8)
    ISLANDS["Island9_Gate"].update(poly=circle(*c, 8.6, 12, 0.05, 6.0), spine=[c], depth=11, mounds=[], cuts=[],
                                   paths=[[(c[0] - g[0] * 9, c[1] - g[1] * 9), c, (c[0] + g[0] * 5, c[1] + g[1] * 5)]])
    return dict(tip=tip, step_a=a, step_b=s, secret=b, run_dir=g, run_start=west, gate=c)


def _unit(x, z):
    ln = math.hypot(x, z)
    return (x / ln, z / ln)


_cache = {}


def origin(name):
    """Точка острова в сцене: середина контура, высота верха. Меш и узлы острова считаются от неё"""
    pts = ISLANDS[name]["poly"]
    xs, zs = [p[0] for p in pts], [p[1] for p in pts]
    return (round((min(xs) + max(xs)) / 2), ISLANDS[name]["y"], round((min(zs) + max(zs)) / 2))


def outline(name):
    if name in _cache:
        return _cache[name]
    d = ISLANDS[name]
    pts = catmull(d["poly"])
    seed = SEEDS[name]
    out = []
    for (x, z), (nx, nz) in zip(pts, normals(pts)):
        # У трещины шум зависит только от z: края остаются парными
        amp = 0.0 if d.get("crack") and any(abs(x - c) < 2.2 for c in (84.1, 90.9)) else 0.45
        q = (noise2(x * 0.45 + seed * 9, z * 0.45) - 0.5) * 2 * amp
        out.append((x + nx * q, z + nz * q))
    _cache[name] = out
    return out


def cut_loops(name):
    return [(catmull(poly, 1.0), dh, w) for poly, dh, w in ISLANDS[name].get("cuts", [])]


_cuts = {}


def flat_height(name, x, z):
    # Высота без шума: по ней ставятся стены и предметы на уступах
    d = ISLANDS[name]
    y = d["y"]
    if name not in _cuts:
        _cuts[name] = cut_loops(name)
    for loop, dh, w in _cuts[name]:
        y += dh * smooth(0.5 - sdf((x, z), loop) / (w * 0.9))
    return y


def height(name, x, z):
    d = ISLANDS[name]
    y = flat_height(name, x, z)
    for mx, mz, mr, mh in d.get("mounds", []):
        y += mh * smooth(1.0 - math.hypot(x - mx, z - mz) / mr)
    rim = d.get("rim")
    if rim:
        dx, dz = x - rim["center"][0], z - rim["center"][1]
        k = smooth((math.hypot(dx, dz) - rim["r0"]) / (rim["r1"] - rim["r0"]))
        a = math.atan2(dz, dx)
        for ga, gw in rim["gates"]:
            da = abs((a - ga + math.pi) % math.tau - math.pi)
            k *= smooth((da - gw) / 0.3)
        y += rim["h"] * k
    y += (noise2(x * 0.28 + 40, z * 0.28) - 0.5) * 0.12
    s = -sdf((x, z), outline(name))
    if s < 0.9:
        y -= 0.32 * (1.0 - max(s, 0.0) / 0.9) ** 2
    return y


def path_mask(name, x, z):
    best = 0.0
    for line in ISLANDS[name].get("paths", []):
        d = line_dist((x, z), line) + (noise2(x * 0.7, z * 0.7) - 0.5) * 1.1
        best = max(best, 1.0 - smooth((d - 0.55) / 1.25))
    return best


def gap(a, b):
    pa, pb = outline(a), outline(b)
    return min(min(sdf(p, pb) for p in pa), min(sdf(p, pa) for p in pb))


POINTS = _place()


def draw(path, extra=None, scale=8, box=(-78, -70, 122, 90)):
    from PIL import Image, ImageDraw
    x0, z0, x1, z1 = box
    im = Image.new("RGB", (int((x1 - x0) * scale), int((z1 - z0) * scale)), (120, 175, 220))
    dr = ImageDraw.Draw(im)
    T = lambda p: ((p[0] - x0) * scale, (p[1] - z0) * scale)
    for name in ISLANDS:
        o = outline(name)
        dr.polygon([T(p) for p in o], fill=(120, 165, 85), outline=(60, 80, 50))
        for loop, dh, _ in cut_loops(name):
            inside = [p if sdf(p, o) < 0 else None for p in loop]
            for i, p in enumerate(inside):
                if p and inside[i - 1]:
                    dr.line([T(inside[i - 1]), T(p)], fill=(90, 60, 40), width=4)
        for line in ISLANDS[name].get("paths", []):
            dr.line([T(p) for p in line], fill=(200, 180, 120), width=5)
        c = ISLANDS[name]["spine"][0]
        dr.text(T(c), "%s y%.1f" % (name.split("_")[0][6:] + " " + name.split("_")[1], ISLANDS[name]["y"]), fill=(20, 20, 20))
    for gx in range(-70, 121, 10):
        dr.line([T((gx, z0)), T((gx, z1))], fill=(110, 160, 205))
        dr.text(T((gx, z0 + 1)), str(gx), fill=(0, 0, 80))
    for gz in range(-60, 90, 10):
        dr.line([T((x0, gz)), T((x1, gz))], fill=(110, 160, 205))
        dr.text(T((x0 + 1, gz)), str(gz), fill=(0, 0, 80))
    if extra:
        extra(dr, T)
    im.save(path)


if __name__ == "__main__":
    import sys
    if len(sys.argv) > 1:
        draw(sys.argv[1])
    names = list(ISLANDS)
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            q = gap(a, b)
            if q < 16:
                print("%-20s %-20s %.2f" % (a, b, q))
    print(POINTS)
