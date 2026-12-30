"""Голова Тико и сумка на поясе. Форма головы, ушей и волос — авторская, из старой модели, только глаже;
по ней разложены глаза, брови, рот и нос. Эмоции — ключи формы (blend shapes).
Лицо смотрит в -Y (в Godot +Z), низ на z=0. Файлы героя только читаются.
  blender -b --python tools/blender/gen_hero_face.py -- <вариант 1..3> <выход.glb>
Вся сетка строится функцией от параметров лица: топология одна, ключ = та же сетка с другими параметрами.
Новая эмоция — строка в EMOTIONS."""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gogo_common import CHAR_DIR  # noqa: E402

V = Vector
HERO = os.path.join(CHAR_DIR, "..", "..", "..", "docs", "design", "hero_variants", "character_old_head.glb")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
STYLE = int(ARGS[0]) if ARGS else 1
OUT = ARGS[1] if len(ARGS) > 1 else os.path.join(CHAR_DIR, "hero_head.glb")

# Клетки палитры MasterTexture_v2 (столбец, строка)
SKIN, HAIR, BROW, WHITE, DARK, IRIS, MOUTH, TONGUE = (3, 1), (1, 8), (5, 0), (7, 9.5), (2, 0), (5, 0), (0, 6), (4, 6)
BLUSH = (6, 7)
LEATHER, STRAP, GOLD = (1, 1), (6, 2), (5, 8)

# ------------------------------------------------------------------ варианты глаз
# w, h — полуразмер глаза; iw, ih — зрачка (0 — без него); lash — толщина века; fill — цвет глаза
LOOKS = {
    1: dict(w=0.041, h=0.068, iw=0.0, ih=0.0, lash=0.0, closed=0.012, fill=DARK, glint=0.013),
    2: dict(w=0.060, h=0.068, iw=0.042, ih=0.053, lash=0.0075, closed=0.011, fill=WHITE, glint=0.014),
    3: dict(w=0.056, h=0.072, iw=0.049, ih=0.064, lash=0.0070, closed=0.012, fill=WHITE, glint=0.017),
}
L = LOOKS[STYLE]

# ------------------------------------------------------------------ эмоции
# top/bottom — веки: 1 открыто, 0 середина глаза; tilt — наклон века (+ сердито); arc — глаз закрыт дугой (+ вверх, - вниз)
# brow — подъём брови, inner — внутренний край, outer — внешний; corner — уголки рта, gape — открыт, wide — ширина
BASE = dict(top=1.0, bottom=1.0, tilt=0.0, arc=0.0, shut=0.0, size=1.0, pupil=1.0, look=(0.0, 0.0),
            brow=0.0, inner=0.0, outer=0.0, corner=0.016, gape=0.0, wide=0.058, skew=0.0, mouth=0.0, teeth=0.0, round=0.0, cheek=0.0)
EMOTIONS = {   # Имена ключей использует entities/player/components/hero_face.gd
    "smile": dict(bottom=0.55, brow=0.012, corner=0.036, wide=0.078, cheek=0.8),
    "scared": dict(size=1.10, pupil=0.90, brow=0.024, inner=0.012, outer=-0.012, corner=-0.004, gape=0.034, wide=0.030, round=1.0),
    "annoyed": dict(top=0.72, tilt=0.17, brow=-0.018, inner=-0.026, outer=0.012, corner=-0.018, wide=0.044, skew=0.006),
    "joy": dict(shut=1.0, arc=1.0, brow=0.020, corner=0.020, gape=0.052, wide=0.074, mouth=0.012, teeth=1.0, cheek=1.0),
    "sad": dict(top=0.74, tilt=-0.20, look=(0.0, -0.012), brow=0.002, inner=0.026, outer=-0.018, corner=-0.018, wide=0.042),
    "blink": dict(shut=1.0, arc=-0.25),
    "wonder": dict(size=1.07, brow=0.030, corner=0.004, gape=0.022, wide=0.026, round=1.0),
}


# ------------------------------------------------------------------ авторская голова
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=HERO, bone_heuristic="BLENDER")


class Part:
    """Кусок старой модели: треугольники по сваренным точкам и нормаль в каждом углу (так видны острые рёбра)."""
    def __init__(self, points, tris, normals):
        self.points, self.tris, self.normals = points, tris, normals

    def refine(self, round_by):
        """Делит каждый треугольник на 4. Новые точки выгибаются по нормалям, старые остаются на месте."""
        sides = {}
        for t, n in zip(self.tris, self.normals):
            for k in range(3):
                a, b, na, nb = t[k], t[(k + 1) % 3], n[k], n[(k + 1) % 3]
                pa, pb = self.points[a], self.points[b]
                m = (pa + pb) / 2
                bent = ((m - na * (m - pa).dot(na)) + (m - nb * (m - pb).dot(nb))) / 2
                sides.setdefault((min(a, b), max(a, b)), []).append(m.lerp(bent, round_by))
        points = [p.copy() for p in self.points]
        mids = {}
        for key, found in sides.items():
            mids[key] = len(points)
            points.append(sum(found, V()) / len(found))
        tris, normals = [], []
        for t, n in zip(self.tris, self.normals):
            m = [mids[(min(t[k], t[(k + 1) % 3]), max(t[k], t[(k + 1) % 3]))] for k in range(3)]
            nm = [(n[k] + n[(k + 1) % 3]).normalized() for k in range(3)]
            for q, qn in (((t[0], m[0], m[2]), (n[0], nm[0], nm[2])), ((m[0], t[1], m[1]), (nm[0], n[1], nm[1])),
                          ((m[2], m[1], t[2]), (nm[2], nm[1], n[2])), (tuple(m), tuple(nm))):
                tris.append(q)
                normals.append(qn)
        return Part(points, tris, normals)

    def sharp(self):
        """Рёбра, у которых нормали по сторонам расходятся."""
        seen, out = {}, set()
        for t, n in zip(self.tris, self.normals):
            for k in range(3):
                a, b = (t[k], n[k]), (t[(k + 1) % 3], n[(k + 1) % 3])
                a, b = sorted((a, b), key=lambda q: q[0])
                other = seen.setdefault((a[0], b[0]), (a[1], b[1]))
                if min(other[0].dot(a[1]), other[1].dot(b[1])) < 0.97:
                    out.add((a[0], b[0]))
        return out


def old_parts():
    me = next(o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("Character_mesh")).data
    ids, points, uv = {}, [], me.uv_layers[0].data
    tris, normals, cells = [], [], []
    for p in me.polygons:
        t = []
        for v in p.vertices:
            co = me.vertices[v].co
            key = tuple(round(c, 4) for c in co)
            if key not in ids:
                ids[key] = len(points)
                points.append(co.copy())
            t.append(ids[key])
        tris.append(tuple(t))
        normals.append(tuple(me.corner_normals[li].vector.copy() for li in p.loop_indices))
        u = uv[p.loop_indices[0]].uv
        cells.append((int(u.x * 1024 / 51.7), int((1 - u.y) * 1024 / 51.8)))
    root = list(range(len(points)))

    def find(x):
        while root[x] != x:
            x = root[x]
        return x
    for t in tris:
        root[find(t[1])] = find(t[0])
        root[find(t[2])] = find(t[0])
    groups = {}
    for i, t in enumerate(tris):
        groups.setdefault(find(t[0]), []).append(i)
    for g in groups.values():
        used = sorted({v for i in g for v in tris[i]})
        if min(points[v].z for v in used) > 1.1:
            new = {v: k for k, v in enumerate(used)}
            yield cells[g[0]], Part([points[v] for v in used], [tuple(new[v] for v in tris[i]) for i in g], [normals[i] for i in g])


OLD = list(old_parts())
SKULL_PART = max((p for c, p in OLD if c == SKIN), key=lambda p: len(p.tris))
EARS = [p for c, p in OLD if c == SKIN and p is not SKULL_PART]
HAIR_PARTS = sorted((p for c, p in OLD if c == HAIR), key=lambda p: -len(p.tris))
ROUND = 0.55                                    # насколько выгибать новые грани: 0 — как было, 1 — совсем кругло
HEAD_MESH = SKULL_PART.refine(ROUND).refine(ROUND)
_fine = HEAD_MESH.refine(ROUND)
SKULL = BVHTree.FromPolygons(_fine.points, _fine.tris)


def on_face(x, z, lift=0.0):
    hit = SKULL.ray_cast(V((x, -2, z)), V((0, 1, 0)))
    return hit[0] + V((0, -lift - 0.001, 0))


class Mesh:
    def __init__(self):
        self.vs, self.ws, self.fs, self.cells = [], [], [], []
        self.normals = []                       # нормали углов авторских кусков
        self.sharp, self.kept = set(), 0        # острые рёбра и число граней авторских кусков: их не выворачивать

    def part(self, part, cell):
        base = len(self.vs)
        self.sharp |= {(base + a, base + b) for a, b in part.sharp()}
        self.add(part.points, part.tris, cell)
        self.normals += [n for t in part.normals for n in t]
        self.kept = len(self.fs)

    def add(self, verts, faces, cell, bone="head.x"):
        base = len(self.vs)
        self.vs += [V(v) for v in verts]
        self.ws += [bone] * len(verts)
        for f in faces:
            self.fs.append([base + i for i in f])
            self.cells.append(cell)

    def loft(self, rings, cell, caps=(True, True), closed=True, bone="head.x"):
        n, fs = len(rings[0]), []
        for r in range(len(rings) - 1):
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                fs.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
        if caps[0]:
            fs.append(tuple(reversed(range(n))))
        if caps[1]:
            fs.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
        self.add([p for r in rings for p in r], fs, cell, bone)

    def tube(self, pts, radii, cell, seg=5, flat=1.0):
        rings = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            w = V((0, -1, 0))
            w = (w - d * d.dot(w)).normalized()
            u = d.cross(w)
            rings.append([p + (u * math.cos(math.tau * k / seg) + w * math.sin(math.tau * k / seg) * flat) * radii[i] for k in range(seg)])
        self.loft(rings, cell)

    def fan(self, pts, cell, lift):
        """Плоская накладка: контур против часовой, если смотреть спереди."""
        n, c = len(pts), sum(pts, V()) / len(pts)
        c = on_face(c.x, c.z, lift)
        mid = [on_face((p.x + c.x) / 2, (p.z + c.z) / 2, lift) for p in pts]      # второе кольцо: накладка гнётся по щеке
        fs = [(0, 1 + i, 1 + (i + 1) % n) for i in range(n)]
        fs += [(1 + i, 1 + n + i, 1 + n + (i + 1) % n, 1 + (i + 1) % n) for i in range(n)]
        self.add([c] + mid + pts, fs, cell)


def eye(m, s, e):
    cx, cz = s * 0.122, 1.432
    w, h = L["w"] * e["size"], L["h"] * e["size"]
    shut = e["shut"]

    def lid(t):
        """Линия верхнего века: t от внутреннего угла (-1) к внешнему (1)."""
        line = cz + h * (2 * e["top"] - 1 + 1.6 * e["tilt"] * t)
        edge = cz + h * math.sqrt(max(1 - t * t, 0))
        arc = cz + (0.030 * e["arc"] - 0.004) * (1 - t * t) * 1.2 - 0.006
        z = min(edge, line) if e["top"] < 1 or e["tilt"] else edge
        return z * (1 - shut) + arc * shut

    def patch(px, pz, rw, rh, cell, lift, n=14):
        pts = []
        for i in range(n):
            a = math.tau * (i + 0.5) / n
            x, z = px + rw * math.sin(a), pz + rh * math.cos(a)
            t = max(-1.0, min(1.0, s * (x - cx) / w))
            z = min(max(z, cz - h * e["bottom"] * math.sqrt(max(1 - t * t, 0.0))), lid(t))
            if shut:
                z += (lid(t) - z) * shut
            pts.append(on_face(x, z, lift - 0.030 * shut))
        m.fan(pts, cell, lift - 0.030 * shut)

    patch(cx, cz, w, h, L["fill"], 0.002)
    lx, lz = e["look"][0], e["look"][1]
    if L["iw"]:
        patch(cx - s * 0.004 + lx, cz + lz - 0.002, L["iw"] * e["pupil"], L["ih"] * e["pupil"], IRIS, 0.0045)
        patch(cx - s * 0.004 + lx, cz + lz - 0.002, L["iw"] * 0.60 * e["pupil"], L["ih"] * 0.60 * e["pupil"], DARK, 0.0065, 10)
    k = 0.30 if L["iw"] else 0.36
    patch(cx + lx + 0.012, cz + lz + (L["ih"] or h) * k, L["glint"], L["glint"] * 1.15, WHITE, 0.0085, 7)
    r = L["lash"] + (L["closed"] - L["lash"]) * shut
    ts = [-1.0, -0.66, -0.30, 0.10, 0.48, 0.80, 1.04]
    m.tube([on_face(cx + s * t * w, lid(max(-0.98, min(0.98, t))) + (0.004 if t > 1 else 0), 0.005 if r > 0.001 else -0.02) for t in ts],
           [max(r * q, 0.0004) for q in (0.45, 0.8, 1, 1, 1, 0.9, 0.35)], DARK)


def blush(m, s, e):
    k = e["cheek"]
    lift = 0.003 if k else -0.02            # без румянца кружок спрятан под кожей
    pts = [on_face(s * 0.178 + 0.040 * (0.3 + 0.7 * k) * math.sin(math.tau * i / 10), 1.312 + 0.022 * (0.3 + 0.7 * k) * math.cos(math.tau * i / 10), lift) for i in range(10)]
    m.fan(pts, BLUSH, lift)


def brow(m, s, e):
    base = [(-0.070, -0.004, 0.0170), (-0.034, 0.006, 0.0235), (0.014, 0.011, 0.0235), (0.056, 0.004, 0.0185), (0.086, -0.013, 0.0085)]
    pts = []
    for x, z, _ in base:
        t = (x + 0.066) / 0.150
        pts.append(on_face(s * (0.126 + x), 1.532 + z + e["brow"] + e["inner"] * max(1 - t, 0.0) ** 1.3 + e["outer"] * t, 0.006))
    m.tube(pts, [r for *_, r in base], BROW, seg=6, flat=0.75)


def mouth(m, e):
    n = 11
    mz, wide = 1.236 + e["mouth"], e["wide"]
    upper, lower = [], []
    for i in range(n):
        t = i / (n - 1) * 2 - 1
        dome = math.sqrt(max(1 - t * t, 0.0))
        mid = mz + e["corner"] * (t * t - 0.45) + e["skew"] * t
        up, down = 0.0050 + e["gape"] * (0.62 * e["round"]) * 1.0, 0.0050 + e["gape"] * (1 - 0.38 * e["round"])
        taper = 0.35 + 0.65 * dome if e["gape"] == 0 else dome
        upper.append((t * wide, mid + up * taper))
        lower.append((t * wide, mid - down * taper))
    strip = lambda a, b, lift: [[on_face(xb + (xa - xb) * t, zb + (za - zb) * t, lift) for (xa, za), (xb, zb) in zip(a, b)] for t in (0, 0.33, 0.67, 1)]
    m.loft(strip(upper, lower, 0.002), MOUTH, (False, False), False)
    show = e["teeth"]
    cut = [(x, zu + (max(zl, zu - 0.017) - zu) * 0.95) for (x, zu), (_, zl) in zip(upper, lower)]
    m.loft(strip(upper[1:-1], cut[1:-1], 0.0045 * show - 0.02 * (1 - show)), WHITE, (False, False), False)
    tz = [(x * 0.60, zl) for x, zl in lower]
    half = lambda x: math.sqrt(max(1 - (x / (wide * 0.60)) ** 2, 0.0))
    floor = [(x, mz + e["corner"] * ((x / wide) ** 2 - 0.45) - down * math.sqrt(max(1 - (x / wide) ** 2, 0.0)) + 0.002) for x, _ in tz]
    top = [(x, z + 0.40 * e["gape"] * half(x)) for x, z in floor]
    m.loft(strip(top, floor, 0.0065 * show - 0.02 * (1 - show)), TONGUE, (False, False), False)


# ------------------------------------------------------------------ волосы
# Пряди поверх авторской причёски: корень, изгиб, кончик, полуширина, толщина. Корень утоплен в волосы.
STRANDS = [
    ((-0.05, 0.13, 1.775), (-0.045, 0.330, 1.885), (-0.105, 0.430, 1.800), 0.092, 0.058),   # вихор на затылке
    ((-0.13, 0.16, 1.735), (-0.195, 0.305, 1.790), (-0.262, 0.360, 1.700), 0.072, 0.048),
    ((0.122, -0.345, 1.700), (0.122, -0.385, 1.660), (0.124, -0.412, 1.560), 0.052, 0.028),  # кончики чёлки
    ((0.060, -0.345, 1.720), (0.058, -0.378, 1.685), (0.048, -0.410, 1.612), 0.042, 0.024),
    ((-0.092, -0.335, 1.700), (-0.098, -0.374, 1.650), (-0.108, -0.402, 1.548), 0.054, 0.028),
    ((-0.10, 0.15, 1.400), (-0.112, 0.226, 1.325), (-0.128, 0.215, 1.255), 0.080, 0.044),    # у шеи
    ((0.01, 0.16, 1.380), (0.006, 0.250, 1.295), (0.015, 0.236, 1.228), 0.086, 0.044),
    ((0.12, 0.15, 1.400), (0.126, 0.226, 1.325), (0.140, 0.215, 1.255), 0.080, 0.044),
]


def hair(m):
    m.part(HAIR_PARTS[0].refine(0.5), HAIR)
    m.kept = len(m.fs)
    for root, bend, tip, width, thick in STRANDS:
        a, b, c = V(root), V(bend), V(tip)
        rings = []
        for t, k in ((0, 0.8), (0.2, 1.0), (0.4, 0.98), (0.6, 0.84), (0.78, 0.62), (0.92, 0.36), (1, 0.12)):
            p = a.lerp(b, t).lerp(b.lerp(c, t), t)
            d = (b.lerp(c, t) - a.lerp(b, t)).normalized()
            out = p - V((0, 0, 1.5))
            side = d.cross(out).normalized()
            up = side.cross(d)
            rings.append([p + side * math.cos(q) * width * k + up * math.sin(q) * thick * k for q in (math.tau * i / 8 for i in range(8))])
        m.loft(rings, HAIR)


# Нос по кольцам сверху вниз: высота, полуширина, вынос вперёд. Спинка плавная, кончик круглый, снизу полочка под тень.
NOSE = [(1.402, 0.012, 0.002), (1.386, 0.019, 0.010), (1.370, 0.026, 0.020), (1.355, 0.032, 0.031), (1.342, 0.037, 0.040),
        (1.329, 0.040, 0.045), (1.316, 0.040, 0.045), (1.304, 0.037, 0.039), (1.295, 0.030, 0.028), (1.290, 0.019, 0.012)]


def nose(m):
    n, rings = 11, []
    for z, w, out in NOSE:
        ring = []
        for i in range(n):
            a = math.pi * i / (n - 1) - math.pi / 2          # полукруг от щеки до щеки
            ring.append(on_face(w * math.sin(a), z, out * max(math.cos(a), 0.0) ** 0.6 - 0.006 * (1 - math.cos(a))))
        rings.append(ring)
    m.loft(rings, SKIN, caps=(True, True), closed=False)


def pouch(m):
    """Сумка на левом боку, висит на ремне."""
    c, out = V((0.232, -0.112, 0.600)), V((0.80, -0.60, 0)).normalized()
    side = V((0, 0, 1)).cross(out)

    def box(w, h0, h1, d0, d1, bevel, cell):
        ring = lambda h, d, k: [c + side * x + V((0, 0, h)) + out * y for x, y in ((-w * k, d0), (w * k, d0), (w * k + 0, d - bevel), (w * k - bevel, d), (-w * k + bevel, d), (-w * k, d - bevel))]
        m.loft([ring(h0, d1 * 0.82, 0.86), ring(h0 + 0.02, d1, 1.0), ring(h1 - 0.012, d1, 1.0), ring(h1, d1 * 0.86, 0.94)], cell, bone="root.x")
    box(0.072, -0.075, 0.062, -0.010, 0.072, 0.014, LEATHER)
    box(0.079, 0.004, 0.072, -0.012, 0.084, 0.016, STRAP)
    m.loft([[c + side * x + V((0, 0, z)) + out * y for x, z in ((-0.013, -0.016), (0.013, -0.016), (0.013, 0.016), (-0.013, 0.016))] for y in (0.080, 0.094)], GOLD, bone="root.x")


def build(e):
    e = {**BASE, **e}
    m = Mesh()
    m.part(HEAD_MESH, SKIN)
    for p in EARS:
        m.part(p.refine(ROUND), SKIN)
    hair(m)
    for s in (-1, 1):
        eye(m, s, e)
        brow(m, s, e)
        blush(m, s, e)
    mouth(m, e)
    nose(m)
    pouch(m)
    return m


def main():
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for o in list(bpy.data.objects):
        if o != rig:
            bpy.data.objects.remove(o)
    rig.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    for b in rig.pose.bones:
        b.matrix_basis.identity()
        b.custom_shape = None
    rig.name = "root"

    m = build({})
    me = bpy.data.meshes.new("Hero_head")
    me.from_pydata(m.vs, [], m.fs)
    uv, shade = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="shade")
    for p in me.polygons:
        p.use_smooth = True
        c, r = m.cells[p.index]
        for li in p.loop_indices:
            uv.data[li].uv = ((c + 0.5) * 51.7 / 1024, 1 - (r + 0.5) * 51.8 / 1024)
            shade.data[li].uv = (0.5, 0.03 + 0.503 * me.vertices[me.loops[li].vertex_index].co.z)
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    bm.verts.ensure_lookup_table()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[m.kept:])
    for a, b in m.sharp:
        bm.edges.get((bm.verts[a], bm.verts[b])).smooth = False
    front = V((0, -1, 0))
    for f in bm.faces:                       # накладки на лице открыты: внутрь смотреть не должны
        if all(len(e.link_faces) == 1 or e.is_manifold for e in f.edges) and m.cells[f.index] in (WHITE, DARK, IRIS, MOUTH, TONGUE, BLUSH) and f.normal.dot(front) < -0.2:
            f.normal_flip()
    bm.to_mesh(me)
    bm.free()
    normals = [n.vector.copy() for n in me.corner_normals]
    normals[:len(m.normals)] = m.normals     # свет на голове ложится как на старой модели
    me.normals_split_custom_set(normals)
    ob = bpy.data.objects.new("Hero_head", me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(bpy.data.materials.new("Hero"))
    for i, b in enumerate(m.ws):
        (ob.vertex_groups.get(b) or ob.vertex_groups.new(name=b)).add([i], 1.0, "REPLACE")
    ob.shape_key_add(name="Basis")
    for name, e in EMOTIONS.items():
        k = ob.shape_key_add(name=name)
        for i, v in enumerate(build(e).vs):
            k.data[i].co = v
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig
    print("MESH tris", sum(len(p.vertices) - 2 for p in me.polygons), "verts", len(me.vertices))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_texcoords=True, export_normals=True, export_skins=True,
                              export_def_bones=False, export_animations=False, export_rest_position_armature=True, export_morph=True, export_morph_normal=False)


main()
