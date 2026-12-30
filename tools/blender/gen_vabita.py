"""Бабушка Вабита: призрак-воспоминание. Скелет взят у Тико целиком (кости и позы покоя те же),
поэтому ей подходят его анимации. Кисти и сапожки — из его меша, остальное построено здесь.
Лицо смотрит в -Y (в Godot +Z), низ на z=0. Файлы героя только читаются.
  blender -b --python tools/blender/gen_vabita.py
-> assets/models/characters/vabita/vabita.glb
UV для vabita.gdshader: UV.x — номер части (Part), UV.y — 0 у растворённого низа, 1 у целого тела;
UV2.x — своя тень в складках, UV2.y — высота в позе покоя."""
import json
import math
import os
import struct
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gogo_common import CHAR_DIR, ellipsoid, smooth  # noqa: E402

HERO = os.path.join(CHAR_DIR, "character.glb")
OUT = os.path.join(CHAR_DIR, "vabita", "vabita.glb")
# Порядок совпадает с цветами в vabita.gdshader
SKIN, BLUSH, HAIR, SHAWL, TRIM, DRESS, APRON, LINE, STONE, GOLD = range(10)
PARTS = 16
V = Vector


def lerp(a, b, t):
    return a + (b - a) * t


def table(rows, z):
    """Строки (z, a, b, ...) по возрастанию z -> плавные значения на высоте z."""
    if z <= rows[0][0]:
        return rows[0][1:]
    for p, q in zip(rows, rows[1:]):
        if z <= q[0]:
            t = (z - p[0]) / (q[0] - p[0])
            return [lerp(a, b, t) for a, b in zip(p[1:], q[1:])]
    return rows[-1][1:]


# ------------------------------------------------------------------ веса
def w_head(_):
    return {"head.x": 1.0}


def w_torso(p):
    a, b = smooth((p.z - 0.62) / 0.14), smooth((p.z - 0.76) / 0.14)
    return {"root.x": 1 - a, "spine_01.x": a - a * b, "spine_02.x": a * b}


def w_skirt(p):
    """Юбка идёт за обоими бёдрами и немного за голенями; посередине веса плавно делятся, чтобы не рвалась."""
    a = 0.88 * smooth((0.62 - p.z) / 0.30)
    side = smooth((p.x + 0.15) / 0.30)
    knee = 0.40 * smooth((0.34 - p.z) / 0.26)
    w = {"root.x": 1 - a}
    for s, k in (("l", side), ("r", 1 - side)):
        w["thigh_stretch." + s] = a * k * (1 - knee)
        w["leg_stretch." + s] = a * k * knee
    return w


def w_shawl(p):
    s = "l" if p.x > 0 else "r"
    arm = 0.85 * smooth((abs(p.x) - 0.14) / 0.18)
    low = 0.6 * smooth((0.86 - p.z) / 0.25)
    return {"arm_stretch." + s: arm, "spine_02.x": (1 - arm) * (1 - low), "spine_01.x": (1 - arm) * low}


class Mesh:
    def __init__(self):
        self.vs, self.ws, self.fs, self.info = [], [], [], []

    def add(self, verts, faces, part, wfn, shade=None, fade=None):
        """part — номер или список по граням; shade(i, v), fade(i, v) — по вершинам."""
        base = len(self.vs)
        for i, v in enumerate(verts):
            v = V(v)
            self.vs.append((v, shade(i, v) if shade else 1.0, fade(i, v) if fade else 1.0))
            self.ws.append(wfn[i] if isinstance(wfn, list) else wfn(v))
        for k, f in enumerate(faces):
            self.fs.append([base + i for i in f])
            self.info.append(part[k] if isinstance(part, list) else part)

    def loft(self, rings, part, wfn, caps=(True, True), closed=True, **kw):
        """part(ряд, столбец) или номер."""
        n, fs, ps = len(rings[0]), [], []
        pick = part if callable(part) else (lambda r, c: part)
        for r in range(len(rings) - 1):
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                fs.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
                ps.append(pick(r, i))
        if caps[0]:
            fs.append(tuple(reversed(range(n)))); ps.append(pick(0, 0))
        if caps[1]:
            fs.append(tuple(range((len(rings) - 1) * n, len(rings) * n))); ps.append(pick(len(rings) - 2, 0))
        self.add([p for r in rings for p in r], fs, ps, wfn, **kw)

    def tube(self, pts, radii, part, wfn, seg=6, flat=1.0, face=None, **kw):
        """Труба по точкам. flat сплющивает её вдоль направления face."""
        pts = [V(p) for p in pts]
        rings = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            w = V(face) if face else (V((0, -1, 0)) if abs(d.y) < 0.8 else V((0, 0, 1)))
            w = (w - d * d.dot(w)).normalized()
            u = d.cross(w)
            rings.append([p + (u * math.cos(math.tau * k / seg) + w * math.sin(math.tau * k / seg) * flat) * radii[i] for k in range(seg)])
        self.loft(rings, part, wfn, **kw)

    def ball(self, center, radii, part, wfn, seg=10, rings=6, rot=(0, 0, 0), warp=None, **kw):
        vs, fs = ellipsoid(center, radii, seg, rings, rot)
        if warp:
            vs = [warp(V(center), v) for v in vs]
        self.add(vs, fs, part, wfn, **kw)


M = Mesh()

# ------------------------------------------------------------------ голова
#        z     полуширина  перед   зад
HEAD = [(1.085, 0.070, -0.170, 0.030), (1.100, 0.135, -0.235, 0.075), (1.135, 0.195, -0.285, 0.120), (1.190, 0.245, -0.315, 0.165),
        (1.250, 0.278, -0.328, 0.205), (1.310, 0.286, -0.328, 0.240), (1.375, 0.276, -0.320, 0.265), (1.445, 0.262, -0.315, 0.275),
        (1.520, 0.252, -0.302, 0.270), (1.590, 0.232, -0.270, 0.245), (1.650, 0.190, -0.215, 0.195), (1.695, 0.125, -0.140, 0.125), (1.715, 0.050, -0.055, 0.050)]


def oval(w, front, back, z, n, power=2.0, start=0.0):
    """Кольцо против часовой: 0 — нос (-Y), четверть — левый бок (+X)."""
    pts = []
    for i in range(n):
        a = math.tau * (i + start) / n
        s, c = math.sin(a), -math.cos(a)
        k = (abs(s) ** power + abs(c) ** power) ** (-1 / power)
        pts.append(V((w * s * k, (-front if c < 0 else back) * c * k, z)))
    return pts


head_rings = [oval(w, f, b, z, 20, 2.25) for z, w, f, b in HEAD]
M.loft(head_rings, SKIN, w_head)
_bm = bmesh.new()
_hv = [[_bm.verts.new(p) for p in r] for r in head_rings]
for ra, rb in zip(_hv, _hv[1:]):
    for i in range(20):
        _bm.faces.new((ra[i], ra[(i + 1) % 20], rb[(i + 1) % 20], rb[i]))
_bm.faces.new(_hv[-1]), _bm.faces.new(_hv[0])
_bm.normal_update()
SKULL = BVHTree.FromBMesh(_bm)


def on_face(x, z, lift=0.0):
    """Точка на лице перед (x, z)."""
    hit = SKULL.ray_cast(V((x, -2, z)), V((0, 1, 0)))[0]
    return hit + V((0, -lift, 0))


def skull(d, center=V((0, -0.02, 1.42))):
    return center, (SKULL.ray_cast(center, d)[0] - center).length


for s in (-1, 1):
    # щёки-яблочки
    M.ball((s * 0.166, -0.244, 1.252), (0.096, 0.062, 0.076), BLUSH, w_head, 12, 7, (0, 0, s * 28))
    # глаза — счастливые дуги, наружу от них две морщинки
    ex, ez = s * 0.122, 1.385
    arc = [(-1.0, 0.0), (-0.72, 0.030), (-0.28, 0.050), (0.28, 0.050), (0.72, 0.030), (1.0, 0.0)]
    M.tube([on_face(ex + t * 0.066, ez + h, 0.004) for t, h in arc], [0.008, 0.0145, 0.018, 0.018, 0.0145, 0.008], LINE, w_head)
    for dz, dx in ((0.018, 0.034), (-0.014, 0.030)):
        a, b = on_face(ex + s * 0.082, ez + 0.012 + dz * 0.5, 0.0), on_face(ex + s * (0.082 + dx), ez + 0.012 + dz * 1.5, 0.0)
        M.tube([a, (a + b) / 2, b], [0.003, 0.006, 0.002], LINE, w_head, seg=4)
    # пушистые брови домиком
    brow = [(-0.075, 0.012, 0.014), (-0.035, 0.028, 0.027), (0.02, 0.024, 0.030), (0.065, 0.004, 0.023), (0.098, -0.022, 0.009)]
    M.tube([on_face(s * (0.125 + dx), 1.493 + dz, 0.010) for dx, dz, _ in brow], [r for *_, r in brow], HAIR, w_head, seg=6, flat=0.8)
    # уши
    M.ball((s * 0.288, 0.005, 1.345), (0.030, 0.062, 0.088), SKIN, w_head, 8, 6, (12, 0, s * 18))
    M.ball((s * 0.312, -0.010, 1.238), (0.017, 0.017, 0.021), GOLD, w_head, 6, 4)

# улыбка
smile = [(-1.0, 0.046), (-0.68, 0.010), (-0.25, -0.010), (0.25, -0.010), (0.68, 0.010), (1.0, 0.046)]
M.tube([on_face(t * 0.122, 1.172 + h, 0.004) for t, h in smile], [0.007, 0.0130, 0.0155, 0.0155, 0.0130, 0.007], LINE, w_head)


def potato(c, v):
    """Нос-картошка: книзу тяжелее, крылья по бокам, пара неровных бугров, кверху уходит в переносицу."""
    d = v - c
    n = V((d.x / 0.105, d.y / 0.100, d.z / 0.086))
    k = 1.0
    for q, amp, wide in ((V((0.86, -0.15, -0.35)), 0.17, 0.26), (V((-0.86, -0.20, -0.25)), 0.20, 0.26),
                         (V((0.35, -0.75, 0.55)), 0.15, 0.20), (V((-0.50, -0.80, -0.10)), 0.06, 0.12), (V((0.15, -0.55, -0.80)), 0.09, 0.25)):
        k += amp * math.exp(-(n - q).length_squared / wide)
    up = max(n.z, 0)
    return c + V((d.x * k * (1 - 0.18 * up), d.y * k + 0.040 * up, d.z * k * (1 + 0.16 * up)))


M.ball((0, -0.378, 1.300), (0.108, 0.104, 0.090), BLUSH, w_head, 16, 11, warp=potato)

# ------------------------------------------------------------------ волосы: от пучка гладко к линии роста
AXIS = V((0, 0.42, 0.91)).normalized()
SIDE, FRONT = V((1, 0, 0)), V((1, 0, 0)).cross(AXIS)
if FRONT.y > 0:
    FRONT = -FRONT
LINE_EL = [(0, 44), (22, 38), (48, 25), (72, 5), (90, -6), (112, -24), (150, -40), (180, -46)]     # азимут от носа -> высота края


def hair_dir(b, th):
    return AXIS * math.cos(th) + (FRONT * math.cos(b) + SIDE * math.sin(b)) * math.sin(th)


def hair_end(b):
    th = 0.3
    while th < 2.9:
        d = hair_dir(b, th)
        az = abs(math.degrees(math.atan2(d.x, -d.y)))
        if math.degrees(math.asin(d.z)) < table(LINE_EL, az)[0]:
            return th
        th += 0.01
    return th


HN = 32
ends = [hair_end(math.tau * i / HN) for i in range(HN)]
rings, groove = [], []
for t, lift in ((1.0, -0.02), (1.0, 0.018), (0.93, 0.040), (0.78, 0.050), (0.58, 0.046), (0.36, 0.036), (0.16, 0.030)):
    ring = []
    for i in range(HN):
        b = math.tau * i / HN
        d = hair_dir(b, ends[i] * t)
        c, r = skull(d)
        front = max(math.cos(b), 0) ** 0.5
        wave = (0.5 if i % 2 else -0.5) * 0.017 if t < 1.0 else 0.0
        part = -0.022 * math.exp(-(math.sin(b / 2) / 0.07) ** 2)       # пробор
        ring.append(c + d * (r + lift + (0.020 * front if lift > 0 else 0) + wave + (part if lift > 0 else 0)))
        groove.append(1.0 if i % 2 else 0.55)
    rings.append(ring)
M.loft(rings, HAIR, w_head, caps=(False, True), shade=lambda i, v: groove[i])

c, r = skull(AXIS)
BUN = c + AXIS * (r + 0.105)


def swirl(c, v):
    """Пучок закручен улиткой."""
    d = v - c
    up = d.dot(AXIS) / 0.11
    a = math.atan2(d.dot(SIDE), d.dot(FRONT))
    return c + d * (1 + 0.075 * math.cos(3 * a + up * 3.6) * (1 - abs(up) ** 3))


vs, fs = ellipsoid((0, 0, 0), (0.138, 0.138, 0.112), 18, 9)
R = AXIS.to_track_quat("Z", "Y").to_matrix()
vs = [swirl(BUN, BUN + R @ v) for v in vs]
M.add(vs, fs, HAIR, w_head, shade=lambda i, v: 0.55 + 0.45 * smooth(((v - BUN).length / 0.125 - 0.90) / 0.2))
M.loft([[BUN + R @ V((q * math.sin(math.tau * k / 12), q * math.cos(math.tau * k / 12), h)) for k in range(12)]
        for q, h in ((0.095, -0.112), (0.122, -0.096), (0.120, -0.072), (0.09, -0.06))], SHAWL, w_head)
# шпилька с шариком
pa, pb = BUN + V((-0.215, -0.045, 0.085)), BUN + V((0.185, -0.035, -0.055))
M.tube([pa, (pa + pb) / 2, pb], [0.013, 0.012, 0.005], GOLD, w_head, seg=5)
M.ball(pa, (0.034, 0.034, 0.034), GOLD, w_head, 8, 5)
# выбившийся завиток у виска
for s in (-1, 1):
    pts = []
    for k in range(8):
        t = k / 7
        a = 2.2 + t * 5.6
        q = 0.040 * (1 - 0.72 * t)
        p = V((s * (0.262 + 0.012 * t), -0.120 + math.cos(a) * q, 1.335 + math.sin(a) * q - 0.02))
        pts.append(p)
    M.tube([V((s * 0.262, -0.105, 1.42)), V((s * 0.272, -0.135, 1.375))] + pts, [0.020, 0.023] + [0.021 - 0.013 * k / 7 for k in range(8)],
           HAIR, w_head, seg=5, face=(s, 0, 0), flat=0.8)


# ------------------------------------------------------------------ тело: шея, блузка, горбик на спине
M.loft([oval(w, -d, d, z, 10) for z, w, d in ((1.00, 0.095, 0.09), (1.16, 0.085, 0.08))], SKIN,
       lambda p: {"neck.x": smooth((p.z - 1.02) / 0.1), "spine_02.x": 1 - smooth((p.z - 1.02) / 0.1)}, caps=(False, False))
BODY = [(0.600, 0.235, -0.215, 0.200), (0.690, 0.225, -0.205, 0.200), (0.780, 0.235, -0.220, 0.215), (0.880, 0.235, -0.215, 0.245),
        (0.980, 0.205, -0.170, 0.235), (1.060, 0.130, -0.115, 0.150)]
M.loft([oval(w, f, b, z, 18) for z, w, f, b in BODY], DRESS, w_torso, caps=(False, True))

# ------------------------------------------------------------------ юбка с фартуком
SKIRT = [(0.015, 0.400, -0.365, 0.375), (0.090, 0.388, -0.352, 0.362), (0.180, 0.372, -0.336, 0.345), (0.280, 0.350, -0.316, 0.325), (0.380, 0.325, -0.294, 0.300),
         (0.480, 0.295, -0.268, 0.272), (0.570, 0.262, -0.240, 0.242), (0.640, 0.240, -0.220, 0.215), (0.690, 0.228, -0.209, 0.205)]


def skirt_pt(a, z, out=0.0, folds=1.0):
    """a — угол от носа, рад."""
    w, f, b = table(SKIRT, z)
    amp = 0.022 * smooth((0.60 - z) / 0.5) * folds
    k = 1 + out / 0.3 + amp / 0.35 * math.cos(9 * a)
    s, c = math.sin(a), -math.cos(a)
    return V((w * s * k, (-f if c < 0 else b) * c * k, z))


def fold_shade(v):
    a = math.atan2(v.x, -v.y)
    return 1 - 0.45 * smooth((0.60 - v.z) / 0.5) * (0.5 - 0.5 * math.cos(9 * a))


def hem(_, v):
    return max(0.0, min(1.0, v.z / 0.34))


SN = 36
M.loft([[skirt_pt(math.tau * i / SN, z) for i in range(SN)] for z, *_ in SKIRT], lambda r, c: DRESS, w_skirt, caps=(False, False),
       shade=lambda i, v: fold_shade(v), fade=hem)
AN, AR = 14, 9
SPAN = math.radians(58)
rings, sh = [], []
for r in range(AR):
    t = r / (AR - 1)
    ring = []
    for i in range(AN + 1):
        u = i / AN * 2 - 1
        low = 0.150 + 0.17 * abs(u) ** 5                            # низ скруглён к углам
        z = lerp(low, 0.665, t)
        ring.append(skirt_pt(u * SPAN * (0.80 + 0.20 * smooth((0.62 - z) / 0.2)), z, 0.016, 0.55))
    rings.append(ring)
M.loft(rings, lambda r, c: TRIM if r == 0 or c in (0, AN - 1) else APRON, w_skirt, caps=(False, False), closed=False, fade=hem,
       shade=lambda i, v: 0.75 + 0.25 * fold_shade(v))
# карман и пояс с бантом
rings = [[skirt_pt(math.radians(a), z, o, 0.3) for a in (-22, -20, -10, 0, 10, 20, 22)] for z, o in
         ((0.345, 0.018), (0.352, 0.032), (0.42, 0.034), (0.475, 0.034), (0.482, 0.040), (0.508, 0.040), (0.514, 0.018))]
M.loft(rings, lambda r, c: SHAWL if r >= 3 else TRIM, w_skirt, caps=(False, False), closed=False)
M.loft([[skirt_pt(math.tau * i / 20, z, o, 0) for i in range(20)] for z, o in ((0.632, 0.006), (0.640, 0.026), (0.676, 0.026), (0.684, 0.006))],
       SHAWL, w_torso, caps=(False, False))
back = V((0, 0.238, 0.655))
for s in (-1, 1):
    M.loft([[back + V((s * x, y, z + h * k)) for y, k in ((-0.012, 1), (0.022, 0.7), (0.022, -0.7), (-0.012, -1))][::s] for x, h, y, z in
            ((0.0, 0.016, 0, 0), (0.05, 0.040, 0.02, 0.012), (0.115, 0.052, 0.012, 0.016), (0.140, 0.030, 0.0, 0.006))], SHAWL, w_torso)
    tail = [(0.010, 0.0, 0.016, 0.020), (0.045, -0.10, 0.026, 0.055), (0.070, -0.21, 0.036, 0.085), (0.085, -0.235, 0.004, 0.095)]
    M.loft([[back + V((s * x + k, y + e, z)) for k, e in ((-h, 0), (0, 0.014), (h, 0), (0, -0.008))] for x, z, h, y in tail], SHAWL, w_skirt)
M.ball(back + V((0, 0.022, 0)), (0.030, 0.026, 0.030), SHAWL, w_torso, 8, 5)

# ------------------------------------------------------------------ шаль: на плечах, уголок на спине, бахрома
#          t     бок    перед    зад     z бок   z перед z зад
# Бок лежит поверх плеча и кончается выше локтя: рука выходит из-под края и не протыкает накидку
SHAWL_T = [(0.00, 0.135, -0.120, 0.130, 1.100, 1.050, 1.120), (0.18, 0.225, -0.185, 0.215, 1.095, 1.020, 1.080), (0.42, 0.330, -0.232, 0.275, 1.070, 0.978, 0.985),
           (0.66, 0.385, -0.250, 0.298, 1.035, 0.931, 0.850), (0.86, 0.408, -0.252, 0.298, 1.000, 0.910, 0.715), (1.00, 0.420, -0.250, 0.290, 0.980, 0.885, 0.615)]
SH = 40


def shawl_pt(a, t, inset=0.0):
    w, f, b, zs, zf, zb = table(SHAWL_T, t)
    s, c = math.sin(a), -math.cos(a)
    side = abs(s) ** 1.6
    z = lerp(zf if c < 0 else zb, zs, side)
    if c > 0:
        z = lerp(z, zs, 0.25 * (1 - side) * (1 - abs(c) ** 3))
    k = 1 - inset
    sag = 0.012 * math.cos(6 * a) * t
    return V((w * s * k, (-f if c < 0 else b) * c * k + 0.02 * side, z + sag))


rings, tooth = [], []
for t, inset, drop in ((1.0, 0.09, 0), (1.0, 0.0, 1), (0.90, 0, 0), (0.76, 0, 0), (0.60, 0, 0), (0.42, 0, 0), (0.25, 0, 0), (0.08, 0, 0), (0.0, 0.12, 0)):
    ring = []
    for i in range(SH):
        p = shawl_pt(math.tau * i / SH, t, inset)
        if drop and i % 2:
            p.z -= 0.040
        ring.append(p)
        tooth.append(0.75 if drop and i % 2 else 1.0)
    rings.append(ring)
M.loft(rings, lambda r, c: TRIM if r in (1, 3) else SHAWL, w_shawl, caps=(False, False), shade=lambda i, v: tooth[i])
# узел: два ушка, хвосты и камень поверх, как застёжка у Тико


def w_chest(_):
    return {"spine_02.x": 1.0}


for s in (-1, 1):
    M.ball((s * 0.078, -0.252, 0.955), (0.066, 0.034, 0.046), SHAWL, w_chest, 8, 6, (0, s * 14, 0))
    tail = [(0.020, 0.930, 0.030, -0.262), (0.062, 0.850, 0.046, -0.284), (0.100, 0.745, 0.058, -0.292), (0.108, 0.700, 0.010, -0.290)]
    M.loft([[V((s * x + k, y + e, z)) for k, e in ((-h, 0), (0, -0.016), (h, 0), (0, 0.010))] for x, z, h, y in tail],
           lambda r, c: TRIM if r == 2 else SHAWL, w_chest)
sc = V((0, -0.292, 0.952))
M.loft([[sc + V((q * math.sin(math.tau * k / 14), y, q * math.cos(math.tau * k / 14))) for k in range(14)]
        for q, y in ((0.066, 0.035), (0.080, 0.012), (0.080, -0.008), (0.064, -0.020))], GOLD, w_chest)
M.ball(sc + V((0, -0.010, 0)), (0.063, 0.042, 0.063), STONE, w_chest, 12, 8)


# ------------------------------------------------------------------ руки и сапожки Тико
def hero_parts():
    bpy.ops.import_scene.gltf(filepath=HERO, bone_heuristic="BLENDER")
    ob = next(o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("Character_mesh"))
    names = [g.name for g in ob.vertex_groups]
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    deform = bm.verts.layers.deform.active
    bm.verts.ensure_lookup_table()
    weights = [{names[g]: w for g, w in v[deform].items()} for v in bm.verts]
    seen = set()
    for v in bm.verts:
        if v in seen:
            continue
        seen.add(v)
        stack, isl = [v], []
        while stack:
            a = stack.pop()
            isl.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen:
                    seen.add(b)
                    stack.append(b)
        xs, zs = [a.co.x for a in isl], [a.co.z for a in isl]
        if max(map(abs, xs)) > 0.8:
            arm(isl, weights, bm.loops.layers.uv[0])
        elif min(zs) < 0.01:
            boots(isl, weights)
    for o in list(bpy.data.objects):
        if o.type != "ARMATURE":
            bpy.data.objects.remove(o)
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    rig.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    for b in rig.pose.bones:
        b.matrix_basis.identity()
        b.custom_shape = None
    return rig


#         t      радиус  сплющен  часть до следующего кольца
SLEEVE = [(-0.10, 0.060, 1.00, DRESS), (0.06, 0.074, 1.00, DRESS), (0.20, 0.078, 1.00, DRESS), (0.32, 0.077, 1.00, DRESS), (0.41, 0.075, 1.00, DRESS), (0.50, 0.074, 1.00, DRESS),
          (0.59, 0.077, 1.00, DRESS), (0.69, 0.084, 1.00, DRESS), (0.79, 0.092, 1.00, DRESS), (0.86, 0.097, 1.00, TRIM), (0.95, 0.103, 1.00, TRIM), (0.945, 0.070, 1.00, SHAWL), (0.80, 0.050, 1.00, SHAWL)]


def arm(isl, weights, uv):
    """Кисть Тико, а рукав свой: ровная трубка, которая плавно гнётся в локте. Начало спрятано под накидкой."""
    side = "l" if isl[0].co.x > 0 else "r"
    s = 1 if side == "l" else -1
    a, b = V((s * 0.278, 0.046, 0.959)), V((s * 0.652, 0.033, 0.724))       # плечо и запястье, локоть ровно посередине
    d = (b - a).normalized()
    u = d.cross(V((0, 1, 0))).normalized()
    v = d.cross(u)
    rings = [[a + (b - a) * t + (u * math.cos(k) + v * math.sin(k) * f) * r for k in (math.tau * i / 12 for i in range(12))] for t, r, f, _ in SLEEVE]

    def bend(p):
        t = (p - a).dot(d) / (b - a).length
        fore = smooth((t - 0.34) / 0.32)
        return {"arm_stretch." + side: 1 - fore, "forearm_stretch." + side: fore}
    M.loft(rings, lambda r, c: SLEEVE[r][3], bend, caps=(False, False))

    ids = {q: k for k, q in enumerate(isl)}
    pts, along = [], []
    for q in isl:
        t = (q.co - a).dot(d) / (b - a).length
        grow = 1 + 0.20 * smooth((t - 0.92) / 0.12)                        # кисти чуть крупнее: жесты читаются издалека
        pts.append(b + (q.co - b) * grow)
        along.append(t)
    faces = [[ids[q] for q in f.verts] for f in {f for q in isl for f in q.link_faces} if min(along[ids[q]] for q in f.verts) > 0.84]
    used = sorted({i for f in faces for i in f})
    new = {i: k for k, i in enumerate(used)}
    M.add([pts[i] for i in used], [[new[i] for i in f] for f in faces], SKIN, [weights[isl[i].index] for i in used])


def boots(isl, weights):
    keep = [v for v in isl if v.co.z < 0.26]
    ids = {v: k for k, v in enumerate(keep)}
    faces = [[ids[v] for v in f.verts] for f in {f for v in keep for f in v.link_faces} if all(v in ids for v in f.verts)]
    M.add([v.co.copy() for v in keep], faces, DRESS, [weights[v.index] for v in keep], fade=lambda i, v: 0.30 + v.z)


# ------------------------------------------------------------------ сборка
def build(rig):
    me = bpy.data.meshes.new("Vabita_mesh")
    me.from_pydata([v[0] for v in M.vs], [], M.fs)
    me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="shade")
    uv, sh = me.uv_layers["UVMap"], me.uv_layers["shade"]
    for p in me.polygons:
        p.use_smooth = True
        for li in p.loop_indices:
            co, shade, fade = M.vs[me.loops[li].vertex_index]
            uv.data[li].uv = ((M.info[p.index] + 0.5) / PARTS, 1 - fade)     # glTF переворачивает V
            sh.data[li].uv = (shade, 1 - co.z / 2)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("Vabita_mesh", me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(bpy.data.materials.new("Vabita"))
    for i, w in enumerate(M.ws):
        top = sorted(((x, b) for b, x in w.items() if x > 0.004), reverse=True)[:4]
        total = sum(x for x, _ in top)
        for x, b in top:
            (ob.vertex_groups.get(b) or ob.vertex_groups.new(name=b)).add([i], x / total, "REPLACE")
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig
    print("MESH tris", sum(len(p.vertices) - 2 for p in me.polygons), "verts", len(me.vertices))


def read_glb(path):
    data = open(path, "rb").read()
    return json.loads(data[20:20 + struct.unpack("<I", data[12:16])[0]])


def check_rests():
    """Позы покоя обязаны совпасть с Тико, иначе его анимации её покорёжат."""
    a, b = ({n["name"]: n for n in read_glb(p)["nodes"]} for p in (HERO, OUT))
    worst = 0.0
    for name, n in a.items():
        if name == "Character_mesh":
            continue
        for key, size in (("translation", 3), ("rotation", 4)):
            zero = [0, 0, 0] if size == 3 else [0, 0, 0, 1]
            p, q = n.get(key, zero), b[name].get(key, zero)
            sign = -1 if size == 4 and sum(x * y for x, y in zip(p, q)) < 0 else 1
            worst = max(worst, max(abs(x - y * sign) for x, y in zip(p, q)))
    print("RESTS worst diff %.6f" % worst)
    assert worst < 1e-3


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rig = hero_parts()
    rig.name = "root"
    build(rig)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_texcoords=True, export_normals=True,
                              export_skins=True, export_def_bones=False, export_animations=False, export_rest_position_armature=True)
    check_rests()


main()
