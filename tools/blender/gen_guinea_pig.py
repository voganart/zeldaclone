# Морская свинка: чистит плотные сетки из tools/blender/guinea_pig_raw, упрощает и красит точками палитры, как героя.
#   blender -b --factory-startup -P tools/blender/gen_guinea_pig.py -- --force
# ВНИМАНИЕ: собирает GuineaPig.blend заново и стирает анимации, которые автор правил в нём руками.
# Правки из .blend в игру выгружает export_guinea_pig.py (кнопка — tools/guinea_pig_update.bat).
# Пишет assets/models/characters/guinea_pig/guinea_pig.glb (скелет, четыре вида шерсти, анимации), coat_<окраска>.png
# и tools/blender/GuineaPig.blend. Скелет и анимации — guinea_pig_rig.py.
# Сетка режется по границам пятен, каждая грань стянута в одну точку UV. Клетка палитры = участок тела,
# поэтому окраска — это только картинка coat_*.png: перекрасил клетку — сменился цвет участка.
# Новая окраска — новая запись в COATS. Меры при длине тела 1: q — от крупа (0) к носу (1), x — вбок, z — вверх,
# A — угол вокруг туловища от верха, градусы. UV2 "gradient" — градиент сверху вниз, как у чудищ Улья.
import math
import os
import struct
import sys
import zlib

import bpy
import numpy as np
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import guinea_pig_rig as rig  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RAW = os.path.join(ROOT, "tools", "blender", "guinea_pig_raw")
OUT = os.path.join(ROOT, "assets", "models", "characters", "guinea_pig")
SIZE = 0.98                                                     # длина в метрах; высота выходит около 0,56
GRID, CELL = 8, 16                                              # палитра 8 x 8 клеток
T = np.interp

# eye: (q, z, размер); nose: z носа; mouth: z рта; tail — убрать хвостик; tris — сколько граней до разреза;
# nape — плавный загривок: от макушки (q, z) до спины (q, z);
# up — насколько голова выше гладкой; fur — лохматая, грани виднее
SHAPES = {
    "smooth": dict(nape=((.75, .562), (.36, .449)), tris=1350, eye=(.857, .447, .040), nose=.345, mouth=.262, tail=(.06, .165, .29, .10), mirror=True),
    "tuft": dict(nape=((.75, .562), (.36, .449)), tris=1700, eye=(.857, .447, .040), nose=.345, mouth=.262, tail=(.06, .165, .29, .10), mirror=False),
    "long": dict(tris=2600, eye=(.852, .492, .042), nose=.382, mouth=.290, ear_x=[.215, .200, .185, .115], ear_z=[.44, .48, .53, .60], ear_q=(.66, .80), up=.03, feet=.185, ear_low=.475, tail=None, mirror=False, fur=True),
    "curl": dict(nape=((.75, .630), (.34, .538)), tris=3000, eye=(.868, .496, .042), nose=.388, mouth=.302, ear_x=[.200, .180, .150, .110], ear_z=[.46, .50, .55, .60], ear_q=(.69, .83), up=.04, paw=.078, chin=.262, ear_low=.45, tail=None, mirror=False, fur=True),
}


def zig(x, step, amp):
    """Крупные зубцы края"""
    return amp * (np.abs((x / step) % 2 - 1) * 2 - 1)


class Skin:
    """Точки сетки в мерах свинки. Каждый участок — поле: больше нуля внутри"""

    def __init__(s, pos, nor, sh):
        s.sh = sh
        s.x, s.q, s.z = pos[:, 0], -pos[:, 1], pos[:, 2]
        s.W, s.h = np.abs(s.x), s.z - sh.get("up", 0)
        s.nq, s.nz, s.no = -nor[:, 1], nor[:, 2], nor[:, 0] * np.sign(s.x)
        s.A = np.degrees(np.arctan2(s.x, s.z - .24))
        s.ear = np.minimum.reduce([s.W - T(s.z, sh.get("ear_z", [.40, .44, .50, .56]), sh.get("ear_x", [.168, .150, .118, .075])),
                                   s.q - sh.get("ear_q", (.64, .82))[0], s.z - sh.get("ear_low", .40)])

    def head(s):
        cheek = s.q - T(s.h, [.14, .18, .22, .30, .36, .42, .56], [.99, .85, .755, .705, .70, .69, .655])
        return np.maximum(np.minimum(cheek, s.z - s.sh.get("chin", 0)), s.ear)

    def inner(s):
        return np.minimum(s.ear, (s.nq * .75 - s.nz * .45 + s.no * .1 - .25) * .05)

    def foot(s):
        low = s.sh.get("paw", .050) - s.z
        f = np.minimum.reduce([low, s.W - T(s.q, [.40, .60], [.095, .05]), np.maximum(.38 - s.q, s.q - .60)])
        if "feet" in s.sh:                                      # пряди до земли — не лапы
            f = np.minimum.reduce([f, s.sh["feet"] - s.W, np.maximum(s.q - .69, np.minimum(s.q - .13, .36 - s.q))])
        return f

    def band(s, q0, q1, amp=0.0, slope=0.0):
        k = slope * np.abs(s.A) / 120 + zig(np.abs(s.A), 24, amp)
        return s.q - q0 + k, q1 + k * .8 - s.q                  # два края режутся отдельно: грань бывает шире полосы

    def blaze(s, top, w=.05):
        """Проточина: клином от макушки к носу"""
        wide = T(s.q, [top, top + .06, .88, .95, 1.0], [-.004, .020, w * .8, w * 1.25, w * 1.8])
        if "up" in s.sh:                                        # под чёлку уходит клином
            wide = wide * np.clip((.545 - s.h) / .07, 0, 1) - .002
        low = T(s.h, [.18, .30, .36], [w * 2.2, w * 1.7, 0])
        return np.minimum(s.head(), np.maximum(wide, np.where(s.q > .86, low, -1)) - s.W)

    def chest(s, w=.075):
        return np.minimum.reduce([w - s.W, s.q - .68, (s.nq - .1) * .1])

    def face(s):
        return np.minimum.reduce([s.head(), .52 - s.h, s.q - T(s.h, [.2, .36, .46, .56], [.86, .80, .80, .86])])

    def crest(s):
        return np.minimum(.088 - s.W, s.z - T(s.q, [.62, .70, .80, .86, .90], [.548, .565, .566, .545, .497]))


BLACK, WHITE, CREAM = (36, 40, 48), (250, 246, 238), (250, 228, 186)
# окраска: форма, основной, пятна [(поле, цвет)], ухо внутри, лапки, нос, черта рта
COATS = {
    "belt": ("smooth", (204, 152, 72), [(lambda s: (s.q - .50, -s.head()), BLACK), (lambda s: s.band(.36, .505), WHITE), (lambda s: np.minimum(s.chest(), -s.head()), WHITE)],
             (150, 92, 70), (110, 62, 46), (226, 150, 132), (74, 40, 30)),
    "choco": ("smooth", (138, 82, 60), [(lambda s: s.band(.34, .50, .014, .05), CREAM), (lambda s: np.minimum(s.chest(.10), -s.head()), CREAM), (lambda s: s.blaze(.72), CREAM)],
              (188, 120, 100), (84, 62, 52), (232, 152, 140), (96, 52, 40)),
    "rose": ("smooth", (232, 196, 176), [], (206, 126, 112), (206, 142, 124), (222, 138, 128), (140, 78, 68)),
    "silver": ("long", (190, 199, 210), [(lambda s: s.blaze(.76, .045), (238, 240, 242))], (176, 140, 146), (150, 130, 134), (222, 160, 160), (84, 78, 92)),
    "gold": ("tuft", (218, 170, 84), [(lambda s: s.crest(), (188, 126, 50))], (160, 98, 66), (120, 78, 62), (224, 150, 128), (94, 54, 34)),
    "curly": ("curl", (184, 106, 60), [(lambda s: s.face(), (232, 188, 124)), (lambda s: s.blaze(.76), (253, 238, 214))], (150, 78, 60), (236, 188, 128), (232, 150, 138), (110, 58, 42)),
}


def fit(v, sel, ring):
    """Гладко затянуть кусок поверхности: q = квадратичная от x и z по кольцу вокруг"""
    def m(p):
        x, z = p[:, 0], p[:, 2]
        return np.stack([np.ones_like(x), x, z, x * x, x * z, z * z, z ** 3], 1)
    c = np.linalg.lstsq(m(v[ring]), v[ring, 1], rcond=None)[0]
    v[sel, 1] = m(v[sel]) @ c


def make(name, v, f):
    me = bpy.data.meshes.new(name)
    me.from_pydata(v.tolist(), [], f.tolist())
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    return ob


def smooth(v, e, times, k=.5):
    n = np.bincount(e.ravel(), minlength=len(v))[:, None]
    for _ in range(times):
        s = np.stack([np.bincount(e[:, 0], v[e[:, 1], i], len(v)) + np.bincount(e[:, 1], v[e[:, 0], i], len(v)) for i in range(3)], 1)
        v = v + (s / np.maximum(n, 1) - v) * k
    return v


def normals(v, f):
    n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    s = np.stack([sum(np.bincount(f[:, j], n[:, i], len(v)) for j in range(3)) for i in range(3)], 1)
    return s / np.maximum(np.linalg.norm(s, axis=1, keepdims=True), 1e-12)


def cut(v, n, f, field, lock, snap=.28):
    """Разрезать треугольники по линии field = 0. Вершину рядом с линией подвинуть на неё, чтобы не плодить иголок.
    lock — вершины прежних разрезов: их не трогать"""
    d = field(v, n)
    e = np.unique(np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1), axis=0)
    e = e[d[e[:, 0]] * d[e[:, 1]] < 0]
    best = {}
    for a, b in e:
        for i, j in ((a, b), (b, a)):
            k = d[i] / (d[i] - d[j])
            if k < snap and i not in lock and (i not in best or k < best[i][0]):
                best[i] = (k, j)
    v, n, d = v.copy(), n.copy(), d.copy()
    old = v.copy()
    face = lambda p: np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
    was = face(old)
    for i, (k, j) in best.items():
        v[i] = old[i] + (old[j] - old[i]) * k
    for _ in range(4):                                          # сдвиг вывернул грань — вернуть вершину
        now = face(v)
        bad = (now * was).sum(1) < .5 * np.linalg.norm(now, axis=1) * np.linalg.norm(was, axis=1)
        for i in set(f[bad].ravel()) & set(best):
            v[i] = old[i]
            del best[i]
    for i in best:
        lock.add(i)
        d[i] = 0
    v, n, d, new, out, src = list(v), list(n), list(d), {}, [], []

    def mid(a, b):
        key = (min(a, b), max(a, b))
        if key not in new:
            k = d[a] / (d[a] - d[b])
            new[key] = len(v)
            lock.add(len(v))
            v.append(v[a] + (v[b] - v[a]) * k)
            m = n[a] + (n[b] - n[a]) * k
            n.append(m / max(np.linalg.norm(m), 1e-9))
            d.append(0.0)
        return new[key]

    for w, t in enumerate(f):
        s = [np.sign(d[i]) for i in t]
        if 1 not in s or -1 not in s:
            out.append(tuple(t))
            src.append(w)
        elif 0 in s:
            k = s.index(0)
            a, b, c = t[k], t[(k + 1) % 3], t[(k + 2) % 3]
            m = mid(b, c)
            out += [(a, b, m), (a, m, c)]
            src += [w, w]
        else:
            k = next(i for i in range(3) if s[i] != s[(i + 1) % 3] and s[i] != s[(i + 2) % 3])
            a, b, c = t[k], t[(k + 1) % 3], t[(k + 2) % 3]
            p, r = mid(a, b), mid(a, c)
            out += [(a, p, r), (p, b, c), (p, c, r)]
            src += [w, w, w]
    out = np.array(out)
    return np.array(v), np.array(n), out, np.array(src), np.array(d)[out].sum(1) > 0


def lift_nape(v, name, sh):
    """Поднять ложбину за головой до плавной линии от макушки к спине, как у длинношёрстной"""
    (q1, z1), (q0, z0) = sh["nape"]
    src = v
    if name == "tuft":                                          # хохолок спины не показывает — мерить по гладкой
        src = np.load(os.path.join(RAW, "smooth.npz"))["v"] / 30000
    at = np.linspace(q0 - .06, q1 + .06, 36)
    mid = src[np.abs(src[:, 0]) < .03]
    top = np.array([mid[np.abs(-mid[:, 1] - a) < .012, 2].max() for a in at])
    k = np.clip((at - q0) / (q1 - q0), 0, 1)
    up = np.maximum(z0 + (z1 - z0) * (k * k * (3 - 2 * k)) - top, 0) * ((at > q0) & (at < q1))
    for _ in range(4):
        up = np.convolve(np.pad(up, 1), [.25, .5, .25], "valid")
    q = -v[:, 1]
    w = np.clip((v[:, 2] - T(q, at, top) + .30) / .27, 0, 1)      # бока тянутся следом, лапы на месте
    v = v.copy()
    v[:, 2] += T(q, at, up, 0, 0) * w * w * (3 - 2 * w)
    print("NAPE", name, "up %.3f" % up.max())
    return v


def build(name, sh):
    d = np.load(os.path.join(RAW, name + ".npz"))
    v, f = d["v"].astype("f8") / 30000, d["f"]
    if sh["mirror"]:                                            # левая половина по правой
        ob = make("t", v, f)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.bisect(plane_co=(0, 0, 0), plane_no=(1, 0, 0), clear_inner=True)
        bpy.ops.object.mode_set(mode="OBJECT")
        m = ob.modifiers.new("m", "MIRROR")
        m.merge_threshold = .002
        bpy.ops.object.modifier_apply(modifier="m")
        r = ob.modifiers.new("r", "REMESH")                     # шов по середине — заново ровной сеткой
        r.mode = "VOXEL"
        r.voxel_size = .0042
        bpy.ops.object.modifier_apply(modifier="r")
        t = ob.modifiers.new("t", "TRIANGULATE")
        bpy.ops.object.modifier_apply(modifier="t")
        v = np.array([p.co for p in ob.data.vertices])
        f = np.array([p.vertices[:] for p in ob.data.polygons])
        bpy.data.objects.remove(ob)
    e = np.unique(np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1), axis=0)
    v = smooth(v, e, 3)
    q, x, z = -v[:, 1], np.abs(v[:, 0]), v[:, 2]
    if sh["tail"]:                                              # хвостика у свинок нет
        w, z0, z1, qm = sh["tail"]
        sel = (x < w) & (z > z0) & (z < z1) & (q < qm)
        ring = (x < w + .05) & (z > z0 - .05) & (z < z1 + .05) & (q < qm + .05) & ~sel
        fit(v, sel, ring)
    zm = sh["mouth"]                                            # рот рисуем, вырезанный — затянуть
    front = normals(v, f)[:, 1] < -.15
    sel = (x < .085) & (z > zm - .045) & (z < zm + .022) & (q > .86)
    fit(v, sel, (x < .12) & (z > zm - .06) & (z < zm + .05) & (q > .86) & ~sel & front)
    keep = v.copy()
    region = (x < .12) & (z > zm - .07) & (z < zm + .06) & (q > .84) | (x < .06) & (np.abs(z - sh["nose"]) < .05) & (q > .9) | ((x < .15) & (z > .09) & (z < .37) & (q < .2) if sh["tail"] else False)
    s = smooth(v, e, 40)
    v = np.where(region[:, None], s, keep)
    if "nape" in sh:
        v = lift_nape(v, name, sh)
        if name == "curl":                                      # ступенька за чёлкой глубокая — вторым проходом
            v = lift_nape(v, name, sh)
    nor = normals(v, f)
    nor_hi = nor
    ob = make(name, v, f)
    m = ob.modifiers.new("d", "DECIMATE")
    m.ratio = sh["tris"] / len(f)
    m.use_collapse_triangulate = True
    m.use_symmetry = sh["mirror"]
    bpy.ops.object.modifier_apply(modifier="d")
    me = ob.data
    tree = BVHTree.FromPolygons(v.tolist(), f.tolist())
    lv, lf, ln = np.array([p.co for p in me.vertices]), np.array([p.vertices[:] for p in me.polygons]), []
    ear = Skin(lv, np.zeros_like(lv), sh).ear > -.01
    for p in me.vertices:                                       # свет гладкий, как у плотной сетки
        own = p.normal
        n = V(nor_hi[f[tree.find_nearest(p.co)[2]]].mean(0)).normalized()
        n = n if n.dot(own) > .5 and not ear[p.index] else own
        ln.append(n.lerp(own, .6).normalized() if sh.get("fur") else n.copy())
    ln = np.array(ln)
    bpy.data.objects.remove(ob)

    zones = [("inner", lambda s: s.inner()), ("foot", lambda s: s.foot())]
    for coat, spec in COATS.items():
        if spec[0] == name:
            zones += [("%s.%d" % (coat, i), fn) for i, (fn, _) in enumerate(spec[2])]
    lock, inside = set(), np.zeros((len(lf), 0), bool)           # в каких участках лежит грань
    for _, fn in zones:
        first = fn(Skin(lv, ln, sh))
        both = np.ones(len(lf), bool)
        for i in range(len(first) if isinstance(first, tuple) else 1):
            part = lambda a, b: fn(Skin(a, b, sh))[i] if isinstance(first, tuple) else fn(Skin(a, b, sh))
            lv, ln, lf, src, on = cut(lv, ln, lf, part, lock)
            inside, both = inside[src], both[src] & on
        inside = np.column_stack([inside, both])
    kind = [frozenset(zones[i][0] for i in np.flatnonzero(row)) for row in inside]
    lv, ln, lf = [tuple(a) for a in lv], [tuple(a) for a in ln], [tuple(a) for a in lf]
    tags = [None] * len(lv)                                     # какой кости целиком отдать глаз, нос, рот

    def disc(cen, n, up, rx, ry, dome, rows, cols, zone, bone, turn=0.0):
        n = n.normalized()
        t1 = up.cross(n).normalized()
        t2 = n.cross(t1)
        t1, t2 = t1 * math.cos(turn) + t2 * math.sin(turn), t2 * math.cos(turn) - t1 * math.sin(turn)
        base = len(lv)
        for r in range(rows + 1):
            a = math.pi * .60 * r / rows if dome else math.pi / 2 * r / rows
            for k in range(cols if r else 1):
                b = 2 * math.pi * k / cols
                flat = t1 * math.cos(b) * rx + t2 * math.sin(b) * ry
                lv.append(tuple(cen + n * math.cos(a) * dome + flat * math.sin(a)))
                tags.append(bone)
                ln.append(tuple((n * math.cos(a) + flat.normalized() * math.sin(a)).normalized()) if dome else tuple(n))
        at = lambda r, k: base if r == 0 else base + 1 + (r - 1) * cols + k % cols
        for r in range(rows):
            for k in range(cols):
                tri = [(at(r, k), at(r + 1, k), at(r + 1, k + 1))]
                if r:
                    tri.append((at(r, k), at(r + 1, k + 1), at(r, k + 1)))
                lf.extend(tri)
                kind.extend([frozenset([zone])] * len(tri))

    low = BVHTree.FromPolygons(lv, lf)
    Z = V((0, 0, 1))
    eq, ez, er = sh["eye"]
    for side in (-1, 1):
        hit = tree.ray_cast(V((side * .5, -eq, ez)), V((-side, 0, 0)))[0]
        n = V((side * .86, -.45, .22)).normalized()
        c = hit - n * er * .45
        eye = "eye.L" if side > 0 else "eye.R"
        disc(c, n, Z, er, er, er * .72, 3, 10, "eye", eye)
        t1 = Z.cross(n).normalized()
        g = (n * .80 + n.cross(t1) * .50 + t1 * .28).normalized()
        disc(c + V(g) * er * .80 + n * er * .02, g, Z, er * .27, er * .27, er * .12, 1, 6, "glint", eye)
    # ноздри и рот — тонкие накладки по поверхности
    ahead = lambda x, z: low.ray_cast(V((x, -2, z)), V((0, 1, 0)))
    nz, zm = sh["nose"], sh["mouth"]
    p, n = ahead(0, nz)[:2]
    n = V((0, n.y, n.z)).normalized()
    disc(p - n * .006, n, Z, .040, .029, .015, 2, 10, "nose", "nose")
    low = BVHTree.FromPolygons(lv, lf)
    for side in (-1, 1):
        p, n = ahead(side * .020, nz - .002)[:2]
        disc(p + n * .0022, n, Z, .0075, .0115, 0, 1, 6, "line", "nose", side * -.45)
    for path in ([(0, nz - .030), (0, (nz + zm) / 2 - .012), (0, zm - .003)],
                 [(.046 * s, zm + .010 - .016 * math.sin(math.pi * min(abs(s) * .72 + .06, 1))) for s in (-1, -.8, -.55, -.28, 0, .28, .55, .8, 1)]):
        pts = [ahead(*p) for p in path]
        base = len(lv)
        for i, (p, n, *_ ) in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)][0] - pts[max(i - 1, 0)][0]).normalized()
            w = d.cross(n).normalized() * (.0036 if 0 < i < len(pts) - 1 else .0026)
            for s in (1, -1):
                lv.append(tuple(p + n * .0036 + w * s))
                tags.append("head")
                ln.append(tuple(n))
        for i in range(len(pts) - 1):
            a = base + i * 2
            lf.extend([(a, a + 1, a + 3), (a, a + 3, a + 2)])
            kind.extend([frozenset(["line"])] * 2)
        q0 = V(lv[lf[-1][1]]) - V(lv[lf[-1][0]])
        if q0.cross(V(lv[lf[-1][2]]) - V(lv[lf[-1][0]])).dot(pts[-1][1]) < 0:   # лицом наружу
            k = (len(pts) - 1) * 2
            lf[-k:] = [t[::-1] for t in lf[-k:]]

    me = bpy.data.meshes.new(name.capitalize())
    me.from_pydata(lv, [], lf)
    ob = bpy.data.objects.new(name.capitalize(), me)
    bpy.context.collection.objects.link(ob)
    order = sorted(set(kind), key=lambda k: (len(k), sorted(k)))
    assert len(order) <= GRID * GRID, len(order)
    cell = {k: i for i, k in enumerate(order)}
    uv, gr = me.uv_layers.new(name="UVMap").data, me.uv_layers.new(name="gradient").data
    top = max(p[2] for p in lv)
    for p in me.polygons:
        i = cell[kind[p.index]]
        for l in p.loop_indices:
            uv[l].uv = ((i % GRID + .5) / GRID, 1 - (i // GRID + .5) / GRID)
            gr[l].uv = (.5, .26 + .70 * min(max(lv[me.loops[l].vertex_index][2] / top, 0), 1))
    me.shade_smooth()
    me.normals_split_custom_set_from_vertices(ln)
    names, w = rig.weights(Skin(np.array(lv), np.array(ln), sh), tags, np.array(lf))
    return ob, order, names, w


def paint(name, coat, order):
    _, base, spots, ear, foot, nose, line = coat
    fixed = {"eye": (26, 23, 28), "glint": (255, 255, 255), "line": line, "nose": nose, "foot": foot, "inner": ear}
    im = np.full((GRID * CELL, GRID * CELL, 3), 128, "u1")
    for i, k in enumerate(order):
        c = np.array(base, float)
        for j, (_, color) in enumerate(spots):
            if "%s.%d" % (name, j) in k:
                c = np.array(color, float)
        for z in ("inner", "foot", "nose", "line", "eye", "glint"):
            if z in k:
                c = np.array(fixed[z], float)
        y, x = i // GRID * CELL, i % GRID * CELL
        im[y:y + CELL, x:x + CELL] = c.round()
    raw = b"".join(b"\0" + row.tobytes() for row in im)
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    with open(os.path.join(OUT, "coat_%s.png" % name), "wb") as out:
        out.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", *im.shape[1::-1], 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


BLEND = os.path.join(ROOT, "tools", "blender", "GuineaPig.blend")
if os.path.exists(BLEND) and "--force" not in sys.argv:
    sys.exit("GuineaPig.blend уже есть, в нём могут быть ручные правки анимаций. Собрать заново: -- --force")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.fps = rig.FPS
PLACE = Matrix.Scale(SIZE, 4) @ Matrix.Translation((0, .5, 0))
done = []
for name, sh in SHAPES.items():
    ob, order, names, w = build(name, sh)
    for coat, spec in COATS.items():
        if spec[0] == name:
            paint(coat, spec, order)
    ns = [V(n.vector) for n in ob.data.corner_normals]
    ob.data.transform(PLACE)
    ob.data.normals_split_custom_set(ns)
    ob.data.materials.append(bpy.data.materials.new("pig_" + name))
    done.append((ob, names, w))
    print("PIG", name, "tris", len(ob.data.polygons), "cells", len(order))
arm = rig.armature(PLACE)
for ob, names, w in done:
    rig.bind(ob, arm, names, w)
rig.clips(arm, SIZE, PLACE)
for ob, *_ in done:                                             # в файле видно одну гладкую, окраски надеты
    im = bpy.data.images.load(os.path.join(OUT, "coat_%s.png" % {"smooth": "belt", "tuft": "gold", "long": "silver", "curl": "curly"}[ob.name.lower()]))
    m = ob.data.materials[0]
    m.use_nodes = True
    node = m.node_tree.nodes.new("ShaderNodeTexImage")
    node.image, node.interpolation = im, "Closest"
    m.node_tree.links.new(node.outputs[0], m.node_tree.nodes["Principled BSDF"].inputs[0])
    m.node_tree.nodes.active = node
    ob.hide_set(ob.name.lower() != "smooth")
arm.show_in_front = True
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type == "VIEW_3D":
            area.spaces[0].shading.color_type = "TEXTURE"
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=BLEND, relative_remap=True)
rig.export(os.path.join(OUT, "guinea_pig.glb"))
print("PIG RIG", len(arm.data.bones), "bones", [a.name for a in bpy.data.actions])
