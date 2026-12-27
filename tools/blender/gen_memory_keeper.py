"""Хранитель Памяти: сутулый старик в лоскутном плаще, маска из обломков со щелью-глазом, борода, посох и рама с кристаллами.
Части — отдельные объекты с опорной точкой в суставе, скелета нет. Лицо смотрит в -Y (в Godot +Z), низ на z=0.
  blender -b --python tools/blender/gen_memory_keeper.py [-- --anims]
-> assets/models/characters/memory_keeper/memory_keeper.glb
--anims ещё и перезапишет entities/npc/memory_keeper/memory_keeper_anims.tres (правки аниматора пропадут)."""
import math
import os
import random
import sys

import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gogo_common as gc  # noqa: E402
from gogo_common import ROOT, ellipsoid, emissive_material, palette_material, reset_scene  # noqa: E402

OUT_DIR = os.path.join(ROOT, "assets", "models", "characters", "memory_keeper")
ANIMS = os.path.join(ROOT, "entities", "npc", "memory_keeper", "memory_keeper_anims.tres")
H = 2.7
gc.PAL.update({
    "teal": (2, 5), "teal_light": (3, 5), "teal_dark": (1, 5), "moss": (1, 2), "ochre": (3, 8), "sand": (3, 3), "rust": (6, 2), "grey": (4, 4),
    "robe": (4, 4), "dark": (1, 4), "beard": (5, 4), "beard_light": (6, 4), "wood": (4, 1), "wood_light": (7, 2),
    "brass": (4, 8), "brass_dark": (2, 8), "skin": (2, 1), "leather": (1, 1), "ivory": (5, 2), "red": (4, 3),
})
PALETTE, CRYSTAL, GLOW, WARM = range(4)
RND = random.Random(7)
V = Vector


class Part:
    """Меш одного узла: вершины в общих координатах, при сборке сдвигаются к опорной точке."""

    def __init__(self, name, pivot=(0, 0, 0), parent=None):
        self.name, self.pivot, self.parent = name, V(pivot), parent
        self.vs, self.fs, self.info = [], [], []

    def add(self, verts, faces, color, mat=PALETTE, light=None):
        """color — клетка палитры или список по граням; light — своя яркость градиента вместо высоты."""
        base = len(self.vs)
        self.vs += [V(v) for v in verts]
        for k, f in enumerate(faces):
            self.fs.append([base + i for i in f])
            self.info.append((color if isinstance(color, str) else color[k], mat, light))

    def loft(self, rings, color, caps=(True, True), closed=True, **kw):
        """color(ряд, столбец) или имя."""
        n = len(rings[0])
        fs, cols = [], []
        pick = color if callable(color) else (lambda r, c: color)
        for r in range(len(rings) - 1):
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                fs.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
                cols.append(pick(r, i))
        if caps[0]:
            fs.append(tuple(reversed(range(n)))); cols.append(pick(0, 0))
        if caps[1]:
            fs.append(tuple(range((len(rings) - 1) * n, len(rings) * n))); cols.append(pick(len(rings) - 2, 0))
        self.add([p for r in rings for p in r], fs, cols, **kw)

    def tube(self, pts, radii, color, seg=8, flat=1.0, **kw):
        """Труба по точкам; radii — число или (по X, по второй оси)."""
        pts = [V(p) for p in pts]
        rings = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            u = V((1, 0, 0)) - d * d.x
            if u.length < 0.2:
                u = V((0, 0, 1)) - d * d.z
            u.normalize()
            w = d.cross(u)
            r = radii[i]
            rings.append([p + (u * math.cos(math.tau * k / seg) + w * math.sin(math.tau * k / seg) * flat) * r for k in range(seg)])
        self.loft(rings, color, **kw)

    def box(self, center, size, color, rot=(0, 0, 0), bevel=0.2, **kw):
        """Брусок со срезанными рёбрами."""
        M = Euler([math.radians(a) for a in rot]).to_matrix()
        x, y, z = (s / 2 for s in size)
        b = min(size) * bevel
        ring = lambda dx, zz: [V(center) + M @ V(p + (zz,)) for p in (
            (x - dx, -y + b), (x - dx, y - b), (x - b - dx, y - dx), (-x + b + dx, y - dx), (-x + dx, y - b), (-x + dx, -y + b), (-x + b + dx, -y + dx), (x - b - dx, -y + dx))]
        self.loft([ring(b, -z), ring(0, -z + b), ring(0, z - b), ring(b, z)], color, **kw)

    def ball(self, center, radii, color, seg=10, rings=6, rot=(0, 0, 0), **kw):
        vs, fs = ellipsoid(center, radii, seg, rings, rot)
        self.add(vs, fs, color, **kw)

    def crystal(self, center, r, h, sides=4, rot=(0, 0, 0)):
        """Ромб Вабо: каждая грань сама по себе, тон грани в цвете вершин, высота в UV.y."""
        M = Matrix.Translation(V(center)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
        ring = [V((r * math.cos(math.tau * (k + 0.5) / sides), r * math.sin(math.tau * (k + 0.5) / sides), h * 0.06)) for k in range(sides)]
        for k in range(sides):
            a, b = ring[k], ring[(k + 1) % sides]
            for tri in ((a, b, V((0, 0, h / 2))), (b, a, V((0, 0, -h / 2)))):
                tone = 0.35 + 0.65 * RND.random()
                self.add([M @ p for p in tri], [(0, 1, 2)], "ivory", CRYSTAL, (tone, [p.z / h + 0.5 for p in tri]))

    def gear(self, center, r, thick, color, teeth=8, rot=(90, 0, 0), hole="dark"):
        """Шестерня лицом по локальной Z."""
        M = Matrix.Translation(V(center)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
        prof = []
        for k in range(teeth):
            for da, rr in ((-0.34, 0.80), (-0.22, 1.0), (0.22, 1.0), (0.34, 0.80)):
                a = math.tau * (k + da) / teeth
                prof.append((rr * r * math.cos(a), rr * r * math.sin(a)))
        self.loft([[M @ V((x * s, y * s, z)) for x, y in prof] for s, z in ((1, -thick / 2), (1, thick * 0.3), (0.9, thick / 2))], color, light=0.60)
        disc = [(math.cos(math.tau * k / 8) * r * 0.34, math.sin(math.tau * k / 8) * r * 0.34) for k in range(8)]
        self.loft([[M @ V((x, y, z)) for x, y in disc] for z in (thick * 0.3, thick * 0.62)], hole, light=0.6)

    def build(self, mats):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(v - self.pivot) for v in self.vs], [], self.fs)
        me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="gradient")
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        uv, grad = me.uv_layers["UVMap"], me.uv_layers["gradient"]      # новый слой сбивает старые ссылки
        for m in mats:
            me.materials.append(m)
        for p in me.polygons:
            c, mat, light = self.info[p.index]
            p.material_index, p.use_smooth = mat, mat != CRYSTAL
            u = gc.pal_uv(c)
            for k, li in enumerate(p.loop_indices):
                z = self.vs[me.loops[li].vertex_index].z
                tone = 1.0
                if mat == CRYSTAL:
                    tone, u = light[0], (0.5, 1.0 - light[1][k])
                uv.data[li].uv = u
                # Низ градиента темнит в лиловый: держим его выше, чтобы лоскуты читались
                grad.data[li].uv = (0.5, light if isinstance(light, float) else 0.40 + 0.26 * min(z / H, 1.0))
                col.data[li].color = (tone, tone, tone, 1)
        if CRYSTAL not in {i[1] for i in self.info} or PALETTE in {i[1] for i in self.info}:
            import bmesh
            bm = bmesh.new(); bm.from_mesh(me)
            bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if f.material_index != CRYSTAL])
            bm.to_mesh(me); bm.free()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def oval(cx, cy, z, rx, ry, n=20, a0=0.0, a1=math.tau, jag=None):
    """Кольцо; угол 0 — вперёд (-Y), растёт к +X."""
    full = abs(a1 - a0 - math.tau) < 1e-6
    out = []
    for k in range(n):
        a = a0 + (a1 - a0) * k / (n if full else n - 1)
        out.append(V((cx + rx * math.sin(a), cy - ry * math.cos(a), z + (jag(k) if jag else 0.0))))
    return out


def ragged(depth, seed):
    r = random.Random(seed)
    vals = [(depth if k % 2 else 0.0) * r.uniform(0.5, 1.2) + r.uniform(-0.02, 0.02) for k in range(64)]
    return lambda k: vals[k]


def patches(seed, colors, w=3, base="teal"):
    """Лоскуты: соседние столбцы и ряд одного цвета."""
    r = random.Random(seed)
    table = {}
    return lambda row, c: table.setdefault((row, (c + row) // w), r.choice(colors)) if colors else base


def shell(part, rows, thick, color, n, gap, jag=None):
    """Полотнище с разрезом спереди и толщиной. rows: (cy, z, rx, ry) снизу вверх."""
    a0, a1 = math.radians(gap), math.tau - math.radians(gap)
    outer = [oval(0, cy, z, rx, ry, n, a0, a1, jag if i == 0 else None) for i, (cy, z, rx, ry) in enumerate(rows)]
    inner = [oval(0, cy, z, rx - thick, ry - thick, n, a0, a1, jag if i == 0 else None) for i, (cy, z, rx, ry) in enumerate(rows)]
    part.loft(outer, color, caps=(False, False), closed=False)
    part.loft(inner, "moss", caps=(False, False), closed=False)
    m = len(rows)
    for a, b in ((0, 0), (n - 1, n - 1)):      # края разреза
        part.add([outer[r][a] for r in range(m)] + [inner[r][b] for r in range(m)], [(r, r + 1, m + r + 1, m + r) for r in range(m - 1)], "ochre")
    part.add(outer[0] + inner[0], [(k, k + 1, n + k + 1, n + k) for k in range(n - 1)], "ochre")


def strip(part, pts, w, color, fringe="sand"):
    """Полоса ткани по точкам, внизу бахрома."""
    pts = [V(p) for p in pts]
    rings = [[p + V((-w / 2, 0.012, 0)), p + V((w / 2, 0.012, 0)), p + V((w / 2, -0.02, 0)), p + V((-w / 2, -0.02, 0))] for p in pts]
    part.loft(rings, color if callable(color) else (lambda r, c: color))
    for k in range(3):
        c = pts[-1] + V((w * (k - 1) * 0.33, -0.004, 0.01))
        part.tube([c, c + V((RND.uniform(-0.01, 0.01), 0, -RND.uniform(0.07, 0.11)))], [w * 0.15, w * 0.07], fringe, seg=4)


def bell_sleeve(part, pts, radii, colors, hand, seed):
    part.tube(pts, radii, lambda r, c: colors[r % len(colors)], seg=10, caps=(True, False))
    end, d = V(pts[-1]), (V(pts[-1]) - V(pts[-2])).normalized()
    part.tube([end - d * 0.10, end - d * 0.02], [radii[-1] * 0.9, radii[-1] * 0.98], "dark", seg=10, light=0.4)
    part.tube([end - d * 0.14, hand], [0.055, 0.05], "skin", seg=7)


# ------------------------------------------------------------------ персонаж
def make_body():
    b = Part("Body")
    for s in (-1, 1):       # башмаки
        b.ball((0.17 * s, -0.36, 0.075), (0.12, 0.20, 0.10), "leather", 9, 5)
        b.ball((0.17 * s, -0.42, 0.03), (0.125, 0.18, 0.045), "dark", 9, 4)
    robe = [oval(0, y, z, rx, ry, 20, jag=ragged(0.06, 3) if i == 0 else None) for i, (y, z, rx, ry) in enumerate(
        ((-0.02, 0.10, 0.44, 0.40), (-0.02, 0.55, 0.40, 0.36), (-0.01, 0.95, 0.35, 0.31), (-0.02, 1.25, 0.33, 0.28)))]
    b.loft(robe, "robe")
    colors = ["teal", "teal_dark", "teal", "ochre", "grey", "teal_dark", "sand", "teal"]
    shell(b, [(0.03, 0.13, 0.66, 0.60), (0.03, 0.42, 0.60, 0.54), (0.02, 0.74, 0.53, 0.47), (0.01, 1.02, 0.46, 0.40), (-0.01, 1.30, 0.42, 0.35)],
          0.035, patches(11, colors), 22, 27, ragged(0.15, 5))
    for a, z, w, h, c in ((70, 0.52, 0.17, 0.20, "rust"), (-62, 0.80, 0.16, 0.16, "sand"), (205, 0.62, 0.22, 0.24, "ochre"), (128, 0.88, 0.16, 0.18, "grey")):
        t = (z - 0.13) / 1.17   # нашитые заплаты поверх плаща
        rx, ry = 0.665 - 0.235 * t, 0.605 - 0.25 * t
        r = math.radians(a)
        b.box((rx * math.sin(r), 0.02 - ry * math.cos(r), z), (w, 0.05, h), c, (11, 0, a + 4), 0.25)
    return b


def make_torso():
    t = Part("Torso", (0, 0, 1.12))
    t.loft([oval(0, y, z, rx, ry, 18) for y, z, rx, ry in (
        (0.0, 1.08, 0.37, 0.32), (0.0, 1.22, 0.41, 0.35), (-0.03, 1.46, 0.46, 0.38), (-0.07, 1.70, 0.42, 0.36), (-0.12, 1.88, 0.26, 0.25))],
        patches(4, ["teal", "teal_dark", "teal", "grey"], 3))
    t.loft([oval(0, 0, z, r, r * 0.86, 18) for z, r in ((1.09, 0.42), (1.12, 0.445), (1.18, 0.445), (1.21, 0.42))], "leather", caps=(False, False))
    t.gear((0.16, -0.385, 1.15), 0.075, 0.04, "brass", 7)
    # пелерина с рваным краем
    n = 22
    rows = [oval(0, y, z, rx, ry, n, jag=ragged(0.13, 9) if i == 0 else None) for i, (y, z, rx, ry) in enumerate(
        ((-0.02, 1.32, 0.585, 0.47), (-0.05, 1.52, 0.55, 0.45), (-0.09, 1.72, 0.43, 0.385), (-0.15, 1.88, 0.29, 0.29), (-0.19, 1.95, 0.24, 0.25)))]
    t.loft(rows, patches(2, ["teal", "teal_dark", "ochre", "teal", "sand"], 4), caps=(False, True))
    t.loft([[p + V((0, 0, 0.02)) + (V((0, -0.05, p.z)) - p) * 0.06 for p in r] for r in rows[:2]], "moss", caps=(False, False))
    for s in (-1, 1):       # концы шарфа по бокам от бороды
        strip(t, [(0.16 * s, -0.40, 1.80), (0.20 * s, -0.50, 1.56), (0.22 * s, -0.49, 1.24), (0.23 * s, -0.47, 0.98 + 0.06 * s)], 0.15,
              (lambda r, c: ("ochre", "sand", "rust")[r % 3]) if s > 0 else (lambda r, c: ("sand", "ochre", "ochre")[r % 3]))
    # ноша: рама, короб, скатка
    for s in (-1, 1):
        t.box((0.40 * s, 0.50, 1.50), (0.085, 0.085, 1.95), "wood", (0, 1.5 * s, 0))
        t.tube([(0.26 * s, 0.40, 1.62), (0.33 * s, 0.10, 1.86), (0.30 * s, -0.30, 1.76), (0.30 * s, -0.46, 1.50), (0.37 * s, -0.30, 1.26)], [0.035] * 5, "leather", 6)
        t.box((0.30 * s, -0.485, 1.50), (0.10, 0.04, 0.09), "brass", (-8, 0, 0))
    t.box((0, 0.50, 2.36), (1.86, 0.085, 0.095), "wood_light", (0, -1.5, 0))
    t.box((0, 0.50, 0.80), (0.98, 0.075, 0.075), "wood_light", (0, 2, 0))
    t.box((0, 0.50, 1.18), (0.66, 0.30, 0.66), "leather", bevel=0.16)
    t.box((0, 0.67, 1.28), (0.50, 0.05, 0.34), "wood", bevel=0.2)
    t.gear((0, 0.71, 1.24), 0.085, 0.04, "brass", 8, (-90, 0, 0))
    t.tube([(-0.46, 0.52, 1.66), (-0.43, 0.52, 1.66), (0.43, 0.52, 1.66), (0.46, 0.52, 1.66)], [0.12, 0.155, 0.155, 0.12], lambda r, c: "ochre" if r != 1 else "sand", 10)
    for x in (-0.22, 0.22):
        t.tube([(x - 0.03, 0.52, 1.66), (x + 0.03, 0.52, 1.66)], [0.168, 0.168], "leather", 10)
    return t


HEAD = V((0, -0.24, 2.02))


def make_head():
    h = Part("Head", (0, -0.16, 1.86))
    n = 16

    def ring(y, w, hh, peak, cz=0.0, back=0.0):
        out = []
        for k in range(n):
            a = math.tau * k / n
            c = max(0.0, math.cos(a))
            out.append(HEAD + V((w * math.sin(a) * (1 - 0.10 * c), y + back * c ** 4, cz + hh * math.cos(a) + peak * c ** 5)))
        return out
    # капюшон: кольца от лица к затылку, макушка вытянута вверх и назад
    rows = [ring(-0.16, 0.225, 0.27, 0.05), ring(-0.27, 0.275, 0.315, 0.07), ring(-0.255, 0.315, 0.355, 0.10), ring(-0.10, 0.355, 0.385, 0.24, 0, 0.02), ring(0.07, 0.345, 0.37, 0.40, 0, 0.06),
            ring(0.22, 0.27, 0.29, 0.30, 0, 0.10), ring(0.31, 0.13, 0.15, 0.12, -0.02, 0.08)]
    h.loft(rows, lambda r, c: ("dark", "teal_light", "teal", "teal", "teal", "teal_dark")[r], caps=(True, True))
    # заплата на капюшоне
    h.box(HEAD + V((0.27, 0.02, 0.20)), (0.04, 0.17, 0.15), "ochre", (8, -38, 4), 0.25)
    # маска: доска-основа и разномастные пластины внахлёст
    f = HEAD + V((0, -0.235, -0.02))
    h.loft([[f + V((x * k, y + 0.05 * abs(x) / 0.2, z * k)) for x, z in ((0.10, 0.23), (-0.10, 0.23), (-0.205, 0.10), (-0.20, -0.12), (-0.10, -0.24), (0.10, -0.24), (0.20, -0.12), (0.205, 0.10))]
            for k, y in ((0.98, 0.10), (1.0, 0.0), (0.86, -0.045))], "wood", light=0.56)

    def plate(x, z, w, hh, c, rot, y=0.0, lt=0.58):
        h.box(f + V((x, -0.055 + y + 0.16 * x * x * 4, z)), (w, 0.035, hh), c, (0, rot, math.degrees(math.atan(x * 1.1))), 0.3, light=lt)
    plate(-0.075, 0.135, 0.19, 0.115, "brass_dark", -9)
    plate(0.085, 0.145, 0.17, 0.12, "grey", 8, -0.008)
    plate(0.115, -0.085, 0.14, 0.13, "brass", -12)
    plate(-0.115, -0.09, 0.14, 0.12, "rust", 7, -0.006)
    plate(0.0, -0.075, 0.075, 0.15, "ivory", 2, -0.022, 0.52)
    h.gear(f + V((-0.155, -0.045, 0.035)), 0.082, 0.045, "brass", 8, (90, 0, -14))
    h.gear(f + V((0.10, -0.085, 0.165)), 0.05, 0.03, "brass", 7, (90, 0, 8))
    h.box(f + V((0.018, -0.075, 0.028)), (0.31, 0.04, 0.082), "dark", (0, -2, 0), 0.3, light=0.5)
    h.box(f + V((0.022, -0.092, 0.028)), (0.255, 0.03, 0.036), "ivory", (0, -2, 0), 0.35, mat=GLOW)
    return h


def make_beard():
    b = Part("Beard", (0, -0.49, 1.86))
    # пряди: корень у маски, концы на груди, средняя самая длинная
    for x, dx, z, r, c in ((0.0, 0.01, 1.02, 0.115, "beard"), (-0.075, -0.05, 1.16, 0.10, "beard_light"), (0.078, 0.05, 1.12, 0.10, "beard_light"), (-0.135, -0.09, 1.36, 0.075, "beard"), (0.135, 0.085, 1.33, 0.075, "beard")):
        top = V((x, -0.485, 1.86))
        L = top.z - z
        pts = [top + V((dx * k, -0.10 * math.sin(math.pi * min(k * 1.15, 1)) - (0.02 if c == "beard_light" else 0.0), -L * k)) for k in (0, 0.16, 0.42, 0.70, 0.90, 1.0)]
        b.tube(pts, [r * 0.75, r * 1.05, r, r * 0.72, r * 0.36, r * 0.06], c, 8, 0.75, light=0.54)
    for s in (-1, 1):       # усы
        b.tube([(0.015 * s, -0.555, 1.865), (0.08 * s, -0.60, 1.85), (0.15 * s, -0.585, 1.76), (0.175 * s, -0.56, 1.64)], [0.035, 0.05, 0.036, 0.006], "beard_light", 7, light=0.58)
    return b


def make_arms():
    r = Part("ArmR", (-0.40, -0.05, 1.64))
    bell_sleeve(r, [(-0.34, -0.05, 1.66), (-0.52, -0.08, 1.50), (-0.66, -0.17, 1.33), (-0.70, -0.36, 1.33)], [0.15, 0.16, 0.135, 0.165], ["teal_dark", "ochre", "teal"], (-0.735, -0.47, 1.345), 1)
    r.ball((-0.755, -0.50, 1.35), (0.075, 0.07, 0.085), "skin", 8, 5)
    for k in range(3):      # пальцы обхватили посох
        r.tube([(-0.70, -0.55, 1.30 + 0.05 * k), (-0.76, -0.585, 1.295 + 0.05 * k), (-0.82, -0.55, 1.29 + 0.05 * k)], [0.026, 0.028, 0.022], "skin", 5)
    a = Part("ArmL", (0.40, -0.05, 1.64))
    bell_sleeve(a, [(0.34, -0.05, 1.66), (0.52, -0.10, 1.46), (0.62, -0.22, 1.27), (0.62, -0.45, 1.27)], [0.15, 0.16, 0.135, 0.17], ["teal_dark", "teal", "ochre"], (0.615, -0.56, 1.285), 2)
    a.ball((0.615, -0.62, 1.29), (0.085, 0.10, 0.035), "skin", 8, 5)
    for k in range(4):
        x = 0.555 + 0.04 * k
        a.tube([(x, -0.68, 1.295), (x, -0.745, 1.305), (x, -0.785, 1.34)], [0.024, 0.022, 0.014], "skin", 5)
    a.tube([(0.54, -0.60, 1.30), (0.515, -0.64, 1.34), (0.525, -0.67, 1.375)], [0.026, 0.024, 0.014], "skin", 5)
    c = Part("PalmCrystal", (0.615, -0.64, 1.53))
    c.crystal((0.615, -0.64, 1.53), 0.085, 0.27)
    return r, a, c


def make_staff():
    s = Part("Staff", (-0.77, -0.49, 0))
    s.tube([(-0.80, -0.50, 0.0), (-0.755, -0.485, 0.45), (-0.79, -0.50, 0.92), (-0.755, -0.49, 1.36), (-0.775, -0.48, 1.80), (-0.75, -0.49, 2.12)], [0.036, 0.042, 0.047, 0.043, 0.05, 0.06], "wood_light", 8)
    for pts in ([(-0.75, -0.49, 2.08), (-0.865, -0.49, 2.24), (-0.88, -0.48, 2.42), (-0.83, -0.48, 2.55)], [(-0.75, -0.49, 2.08), (-0.635, -0.49, 2.22), (-0.615, -0.50, 2.38), (-0.65, -0.50, 2.48)], [(-0.785, -0.48, 1.72), (-0.86, -0.46, 1.82), (-0.875, -0.46, 1.90)]):
        s.tube(pts, [0.05, 0.043, 0.032, 0.012][:len(pts)] if len(pts) == 4 else [0.035, 0.028, 0.01], "wood_light", 6)
    s.tube([(-0.765, -0.485, 1.96), (-0.755, -0.487, 2.02)], [0.066, 0.066], "brass", 8)
    s.crystal((-0.748, -0.49, 2.41), 0.10, 0.36)
    return s


def make_hangings():
    out = []
    for i, (x, z, r) in enumerate(((-0.84, 1.98, 0.062), (-0.62, 1.82, 0.075), (0.62, 1.94, 0.07), (0.84, 1.74, 0.062)), 1):
        top = V((x, 0.50, 2.33 + 0.026 * x))
        c = Part("Hang%d" % i, top, "Torso")
        c.tube([top + V((-0.045, 0, 0)), top + V((0.045, 0, 0))], [0.062, 0.062], "leather", 8)
        c.tube([top, V((x, 0.50, z + r * 1.5))], [0.012, 0.012], "leather", 4)
        c.box((x, 0.50, z + r * 1.55), (0.05, 0.05, 0.045), "brass")
        c.crystal((x, 0.50, z), r, r * 3.4)
        out.append(c)
    return out


def make_rug():
    """Прилавок: коврик, низкая доска с кристаллами, фонарь, дневники и шестерни."""
    r = Part("Rug")
    y0, w, d = -1.38, 1.9, 1.05
    xs = [-w / 2 + w * k / 10 for k in range(11)]
    vs = [(x, y0 + sy * d / 2 + 0.02 * math.sin(x * 7 + sy), 0.030) for x in xs for sy in (-1, 1)] + [(x * 1.01, y0 + sy * (d / 2 + 0.012) + 0.02 * math.sin(x * 7 + sy), 0.0) for x in xs for sy in (-1, 1)]
    fs, cols = [], []
    for k in range(10):
        a = 2 * k
        fs.append((a, a + 2, a + 3, a + 1)); cols.append(("ochre", "teal_dark", "teal_dark", "red", "teal_dark", "teal_dark", "red", "teal_dark", "teal_dark", "ochre")[k])
        for s in (0, 1):
            fs.append((a + s, a + 2 + s, a + 24 + s, a + 22 + s)); cols.append("sand")
    for a in (0, 20):
        fs.append((a, a + 1, a + 23, a + 22)); cols.append("sand")
    r.add(vs, fs, cols, light=0.56)
    for s in (-1, 1):
        for k in range(9):
            y = y0 - d / 2 + 0.06 + (d - 0.12) * k / 8
            r.tube([(s * w / 2, y, 0.016), (s * (w / 2 + RND.uniform(0.07, 0.11)), y + RND.uniform(-0.02, 0.02), 0.012)], [0.018, 0.010], "sand", 4, light=0.60)
    ty = y0 + 0.10
    for x in (-0.36, 0.36):
        r.box((x, ty, 0.13), (0.13, 0.34, 0.22), "wood", light=0.5)
    r.box((0, ty, 0.265), (1.06, 0.42, 0.06), "wood_light", (0, 0.8, 0), light=0.56)
    r.box((0.02, ty, 0.300), (0.60, 0.435, 0.018), "teal", light=0.56)
    for x, y, q, h in ((-0.16, 0.02, 0.075, 0.24), (0.04, -0.05, 0.095, 0.31), (0.22, 0.04, 0.065, 0.21)):   # товар в латунных оправах
        r.tube([(x, ty + y, 0.305), (x, ty + y, 0.345)], [q * 0.95, q * 0.55], "brass", 8, light=0.60)
        r.crystal((x, ty + y, 0.345 + h * 0.46), q, h)
    lx, ly = -0.41, ty - 0.02       # фонарь
    r.tube([(lx, ly, 0.295), (lx, ly, 0.335)], [0.095, 0.085], "brass_dark", 8, light=0.6)
    r.tube([(lx, ly, 0.335), (lx, ly, 0.42), (lx, ly, 0.485)], [0.052, 0.062, 0.04], "ivory", 8, mat=WARM)
    for k in range(4):
        a = math.tau * (k + 0.5) / 4
        r.tube([(lx + 0.075 * math.cos(a), ly + 0.075 * math.sin(a), 0.33), (lx + 0.075 * math.cos(a), ly + 0.075 * math.sin(a), 0.50)], [0.010, 0.010], "brass_dark", 4, light=0.6)
    r.tube([(lx, ly, 0.495), (lx, ly, 0.52), (lx, ly, 0.575)], [0.095, 0.085, 0.025], "brass_dark", 8, light=0.60)
    r.tube([(lx - 0.045, ly, 0.565), (lx - 0.035, ly, 0.625), (lx + 0.035, ly, 0.625), (lx + 0.045, ly, 0.565)], [0.009] * 4, "brass_dark", 4, light=0.60)
    for z, c, a in ((0.06, "rust", 12), (0.125, "moss", -9), (0.185, "ochre", 5)):      # дневники ушедших
        r.box((0.71, y0 - 0.14, z), (0.25, 0.33, 0.052), c, (0, 0, a), 0.15, light=0.56)
        r.box((0.722, y0 - 0.146, z), (0.25, 0.30, 0.034), "ivory", (0, 0, a), 0.1, light=0.60)
    r.gear((-0.70, y0 - 0.20, 0.055), 0.13, 0.045, "brass", 9, (4, -5, 0))
    r.gear((-0.56, y0 - 0.33, 0.050), 0.085, 0.04, "brass_dark", 7, (0, 3, 20))
    return r


# ------------------------------------------------------------------ движения
def wave(amp, length, cycles=1, phase=0.0, mid=0.0):
    """Синусоида ключами на краях и пиках: [(время, значение, наклон)]."""
    w = math.tau * cycles / length
    peaks = sorted(((math.pi / 2 + math.pi * k - math.tau * phase) / w) for k in range(-4, 4 * cycles + 4))
    ts = [0.0] + [t for t in peaks if 0.05 * length < t < 0.95 * length] + [length]
    f = lambda t: mid + amp * math.sin(w * t + math.tau * phase)
    return [(t, f(t), amp * w * math.cos(w * t + math.tau * phase) if t in (0.0, length) else 0.0) for t in ts]


def hold(*keys):
    return [(t, v, 0.0) for t, v in keys]


def track(i, path, keys, loop):
    pts = []
    for k, (t, v, s) in enumerate(keys):
        a = (t - keys[k - 1][0]) / 3 if k else 0.0
        b = (keys[k + 1][0] - t) / 3 if k < len(keys) - 1 else 0.0
        pts += [v, -a, -a * s, b, b * s]
    num = lambda xs: ", ".join("%.5g" % x for x in xs)
    return '\n'.join(("tracks/%d/type = \"bezier\"" % i, "tracks/%d/imported = false" % i, "tracks/%d/enabled = true" % i, 'tracks/%d/path = NodePath("%s")' % (i, path),
                      "tracks/%d/interp = 1" % i, "tracks/%d/loop_wrap = %s" % (i, "true" if loop else "false"),
                      'tracks/%d/keys = {\n"handle_modes": PackedInt32Array(%s),\n"points": PackedFloat32Array(%s),\n"times": PackedFloat32Array(%s)\n}' % (
                          i, ", ".join("0" * len(keys)), num(pts), num(k[0] for k in keys))))


def write_anims():
    R = math.radians
    root, L, G = "Model/Keeper/", 6.0, 1.7
    torso, neck = root + "Torso", root + "Torso/Neck/Head"
    idle = [
        (torso + ":rotation:x", wave(R(1.3), L, 2)), (torso + ":rotation:z", wave(R(0.8), L, 1, 0.1)), (torso + ":scale:y", wave(0.009, L, 2, 0.15, 1.0)),
        (neck + ":rotation:x", wave(R(1.8), L, 2, -0.12, R(1.0))), (neck + ":rotation:z", wave(R(2.2), L, 1, -0.1)),
        (neck + "/Beard:rotation:x", wave(R(2.6), L, 2, -0.25)), (neck + "/Beard:rotation:z", wave(R(2.6), L, 1, -0.22)),
        (torso + "/ArmL:rotation:x", wave(R(1.8), L, 2, -0.1)), (torso + "/ArmL/PalmCrystal:position:y", None), (torso + "/ArmL/PalmCrystal:rotation:y", [(0.0, 0.0, math.tau / L), (L, math.tau, math.tau / L)]),
        (root + "Staff:rotation:x", hold((0, 0), (L, 0))), (root + "Staff:position:y", hold((0, 0), (L, 0))),
    ]
    for i in range(1, 5):
        idle += [(torso + "/Hang%d:rotation:z" % i, wave(R(4.5 + i % 2), L, 2, 0.23 * i)), (torso + "/Hang%d:rotation:x" % i, wave(R(2.5), L, 1, 0.31 * i))]
    py = PALM_Y
    idle[8] = (idle[8][0], wave(0.028, L, 2, 0.3, py))
    trade = [       # поклон, кристалл всплывает над ладонью, посох стукнул о землю
        (torso + ":rotation:x", hold((0, 0), (0.55, R(11)), (1.0, R(9)), (G, 0))), (torso + ":rotation:z", hold((0, 0), (G, 0))), (torso + ":scale:y", hold((0, 1), (G, 1))),
        (neck + ":rotation:x", hold((0, R(1)), (0.65, R(15)), (1.05, R(12)), (G, R(1)))), (neck + ":rotation:z", hold((0, 0), (0.7, R(-5)), (G, 0))),
        (neck + "/Beard:rotation:x", hold((0, 0), (0.45, R(8)), (0.85, R(-9)), (1.25, R(4)), (G, 0))), (neck + "/Beard:rotation:z", hold((0, 0), (G, 0))),
        (torso + "/ArmL:rotation:x", hold((0, 0), (0.2, R(5)), (0.65, R(-20)), (1.05, R(-17)), (G, 0))),
        (torso + "/ArmL/PalmCrystal:position:y", hold((0, py), (0.65, py + 0.16), (1.05, py + 0.14), (G, py))), (torso + "/ArmL/PalmCrystal:rotation:y", hold((0, 0), (G, math.tau * 2))),
        (root + "Staff:position:y", hold((0, 0), (0.42, 0.09), (0.6, 0), (G, 0))), (root + "Staff:rotation:x", hold((0, 0), (0.42, R(-2)), (0.62, R(1.5)), (G, 0))),
    ]
    for i in range(1, 5):
        s = 1 if i % 2 else -1
        trade += [(torso + "/Hang%d:rotation:z" % i, hold((0, 0), (0.7, R(9 * s)), (1.1, R(-6 * s)), (G, 0))), (torso + "/Hang%d:rotation:x" % i, hold((0, 0), (0.5, R(-14)), (0.95, R(9)), (1.35, R(-4)), (G, 0)))]
    text = '[gd_resource type="AnimationLibrary" format=3]\n'
    for name, length, loop, tracks in (("idle", L, True, idle), ("trade", G, False, trade)):
        text += '\n[sub_resource type="Animation" id="%s"]\nresource_name = "%s"\nlength = %g\n%s%s\n' % (
            name, name, length, "loop_mode = 1\n" if loop else "", "\n".join(track(i, p, k, loop) for i, (p, k) in enumerate(tracks)))
    text += '\n[resource]\n_data = {\n&"idle": SubResource("idle"),\n&"trade": SubResource("trade")\n}\n'
    os.makedirs(os.path.dirname(ANIMS), exist_ok=True)
    open(ANIMS, "w", encoding="utf-8", newline="\n").write(text)


IMPORT = '''[remap]

importer="scene"
importer_version=1
type="PackedScene"

[deps]

source_file="res://assets/models/characters/memory_keeper/memory_keeper.glb"

[params]

meshes/ensure_tangents=true
meshes/generate_lods=true
meshes/create_shadow_meshes=true
meshes/light_baking=1
animation/import=false
_subresources={
"materials": {
"KeeperPalette": {
"use_external/enabled": true,
"use_external/fallback_path": "res://assets/models/characters/memory_keeper/keeper_palette.tres",
"use_external/path": "res://assets/models/characters/memory_keeper/keeper_palette.tres"
},
"KeeperCrystal": {
"use_external/enabled": true,
"use_external/fallback_path": "res://assets/materials/keeper_props/Mat_keeper_crystal.tres",
"use_external/path": "res://assets/materials/keeper_props/Mat_keeper_crystal.tres"
}
}
}
gltf/naming_version=2
gltf/embedded_image_handling=1
'''

reset_scene()
mats = [palette_material("KeeperPalette"), bpy.data.materials.new("KeeperCrystal"), emissive_material("KeeperGlow", (0.0, 0.8, 0.5), 1.1), emissive_material("KeeperWarm", (1.0, 0.55, 0.16), 2.5)]
armr, arml, palm = make_arms()
tree = [(make_body(), None), (make_torso(), None), (make_staff(), None), (make_head(), "Neck"), (make_beard(), "Head"), (armr, "Torso"), (arml, "Torso"), (palm, "ArmL")] + [(p, "Torso") for p in make_hangings()]
PALM_Y = (palm.pivot - arml.pivot).z
obs, piv = {}, {"Keeper": V((0, 0, 0)), "Neck": V((0, -0.16, 1.86))}
for name in ("Keeper", "Neck"):         # пустые узлы: корпус и шею к игроку поворачивает скрипт
    obs[name] = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obs[name])
for part, _ in tree:
    obs[part.name], piv[part.name] = part.build(mats), part.pivot
for name, parent in [("Neck", "Torso")] + [(p.name, par or "Keeper") for p, par in tree]:
    obs[name].parent = obs[parent]
    obs[name].location = piv[name] - piv[parent]
make_rug().build(mats)
for o in bpy.data.objects:              # лишние слоты материалов не нужны
    if o.type == "MESH":
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.material_slot_remove_unused()
os.makedirs(OUT_DIR, exist_ok=True)
glb = os.path.join(OUT_DIR, "memory_keeper.glb")
bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", export_yup=True, export_image_format="NONE", export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
if not os.path.exists(glb + ".import"):
    open(glb + ".import", "w", encoding="utf-8", newline="\n").write(IMPORT)
if "--anims" in sys.argv or not os.path.exists(ANIMS):
    write_anims()
print("KEEPER tris", sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons))
