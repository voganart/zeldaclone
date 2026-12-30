"""Реквизит для встреч с воспоминанием о Вабите (levels/components/MemoryMeeting).
  blender.exe -b --factory-startup --python tools/blender/gen_memory_props.py
-> assets/models/environment/memory/
kitchen.glb — кухня Вабиты: стол, табурет, очаг с трубой. UV — клетка палитры, UV2 — градиент по высоте (MasterPalette.tres).
ghosts.glb  — то, что видно только в воспоминании: тесто и маленький у стола; yarn.glb — клубок. UV как у Вабиты (vabita.gdshader).
house.glb   — дом в день катастрофы, по кускам. Цвет вершин R: 1 — контур, 0 — грань (memory_outline.gdshader).
Все координаты — в осях Godot: x вправо, y вверх, z к игроку за спину; вниз по уровню — +z."""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gogo_common import ROOT, ellipsoid, reset_scene  # noqa: E402

OUT = os.path.join(ROOT, "assets", "models", "environment", "memory")
WOOD, WOOD_LIGHT, WOOD_DARK, ROCK, ROCK_LIGHT, ROCK_DARK, CLAY, SOOT = (1, 1), (7, 2), (4, 1), (0, 4), (2, 3), (4, 4), (5, 6), (2, 4)
SKIN, BLUSH, HAIR, SHAWL, TRIM, DRESS, APRON, LINE, STONE, GOLD = range(10)      # части в vabita.gdshader
V = Vector
HEARTH_SCALE = 1.3


def G(p):
    """Godot -> Blender"""
    return V((p[0], -p[2], p[1]))


class Part:
    def __init__(self):
        self.vs, self.fs, self.colors = [], [], []

    def add(self, verts, faces, color):
        base = len(self.vs)
        self.vs += [V(v) for v in verts]
        self.fs += [[base + i for i in f] for f in faces]
        self.colors += [color] * len(faces)

    def solid(self, verts, faces, color, bevel=0.0, edge=None):
        """Замкнутое тело со снятой фаской: кромка светлее."""
        bm = bmesh.new()
        vs = [bm.verts.new(v) for v in verts]
        for f in faces:
            bm.faces.new([vs[i] for i in f])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        mark = bm.faces.layers.int.new("edge")
        if bevel:
            for f in bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)["faces"]:
                f[mark] = 1
        bm.verts.index_update()
        verts = [v.co.copy() for v in bm.verts]
        for kind, c in ((0, color), (1, edge or color)):
            self.add(verts, [[v.index for v in f.verts] for f in bm.faces if f[mark] == kind], c)
        bm.free()

    def box(self, center, size, color, rot=(0, 0, 0), bevel=0.02, edge=None, jitter=0.0, rnd=None):
        turn = Euler([math.radians(a) for a in rot]).to_matrix()
        verts = []
        for x in (-1, 1):
            for y in (-1, 1):
                for z in (-1, 1):
                    p = V((x * size[0] / 2, y * size[1] / 2, z * size[2] / 2))
                    if jitter:
                        p += V([rnd.uniform(-jitter, jitter) for _ in range(3)])
                    verts.append(V(center) + turn @ p)
        self.solid(verts, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], color, bevel, edge)

    def ball(self, center, radii, color, seg=12, rings=8, rot=(0, 0, 0), warp=None):
        # ellipsoid строит полюса по z: здесь это уже оси Godot, поворачиваем вверх сами
        vs, fs = ellipsoid((0, 0, 0), (radii[0], radii[2], radii[1]), seg, rings)
        turn = Euler([math.radians(a) for a in rot]).to_matrix()
        out = []
        for v in vs:
            p = V((v.x, v.z, v.y))
            out.append(V(center) + turn @ (warp(p) if warp else p))
        self.add(out, fs, color)

    def tube(self, pts, radii, color, seg=6, closed=False):
        pts = [V(p) for p in pts]
        n, rings = len(pts), []
        for i, p in enumerate(pts):
            d = (pts[(i + 1) % n] - pts[i - 1]).normalized() if closed else (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
            w = V((0, 1, 0)) if abs(d.y) < 0.9 else V((1, 0, 0))
            u = d.cross(w).normalized()
            w = u.cross(d)
            r = radii if isinstance(radii, (int, float)) else radii[i]
            rings.append([p + (u * math.cos(math.tau * k / seg) + w * math.sin(math.tau * k / seg)) * r for k in range(seg)])
        verts = [p for r in rings for p in r]
        faces = [(a * seg + i, a * seg + (i + 1) % seg, (a + 1) % n * seg + (i + 1) % seg, (a + 1) % n * seg + i)
                 for a in range(n if closed else n - 1) for i in range(seg)]
        if not closed:
            faces += [tuple(range(seg)), tuple(range((n - 1) * seg, n * seg))]
        self.add(verts, faces, color)

    def build(self, name, uv_of, uv2_of, origin=(0, 0, 0), smooth=False, color=False, at=None):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(G(v - V(origin))) for v in self.vs], [], self.fs)
        uv, uv2 = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="UV2")
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER") if color else None
        for p in me.polygons:
            p.use_smooth = smooth
            for li in p.loop_indices:
                v = self.vs[me.loops[li].vertex_index]
                uv.data[li].uv = uv_of(self.colors[p.index], v)
                uv2.data[li].uv = uv2_of(self.colors[p.index], v)
                if col:
                    c = float(self.colors[p.index])
                    col.data[li].color = (c, c, c, 1)
        bm = bmesh.new()
        bm.from_mesh(me)
        if not color:
            if not smooth:  # Фаски и грани лежат отдельными кусками: без сшивки нормали у них считаются вразнобой
                bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        ob.location = G(at if at is not None else origin)
        bpy.context.scene.collection.objects.link(ob)
        print("PART", name, len(me.polygons))
        return ob


def flip(x, y):
    """glTF считает V сверху, Blender снизу"""
    return (x, 1 - y)


def cell(c, _):
    return flip((c[0] * 51.75 + 26) / 1024, (c[1] * 51.8 + 26) / 1024)


def export(name):
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", export_yup=True, export_materials="NONE",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=True, export_animations=False)


# ------------------------------------------------------------------ развалины кухни
def kitchen():
    reset_scene()
    rnd = random.Random(4)

    def grad(h):
        return lambda c, v: flip(0.5 + v.x * 0.2, 1 - min(0.35 + 0.65 * v.y / h, 1.0))
    t = Part()                                                  # стол: столешница из трёх досок
    for x0, x1, z, dy in ((-0.92, 0.92, -0.27, 0.0), (-0.90, 0.94, 0.0, 0.006), (-0.93, 0.91, 0.27, -0.004)):
        t.box(((x0 + x1) / 2, 0.60 + dy, z), (x1 - x0, 0.065, 0.255), WOOD_LIGHT, bevel=0.018, edge=(2, 1))
    for x in (-0.76, 0.76):
        for z in (-0.28, 0.28):
            t.box((x, 0.285, z), (0.105, 0.57, 0.105), WOOD, bevel=0.014, edge=WOOD_LIGHT)
    for x in (-0.76, 0.76):
        t.box((x, 0.50, 0), (0.07, 0.09, 0.56), WOOD_DARK, bevel=0.01)
    # миска и кувшин на дальнем краю
    for r0, r1, y0, y1, c in ((0.07, 0.15, 0.635, 0.72, CLAY),):
        rings = [[V((0.70 + r * math.cos(math.tau * k / 12), y, -0.24 + r * math.sin(math.tau * k / 12))) for k in range(12)]
                 for r, y in ((r0, y0), (r1, y1), (r1 - 0.025, y1), (r0 - 0.01, y0 + 0.03))]
        vs = [p for r in rings for p in r]
        t.add(vs, [(a * 12 + i, a * 12 + (i + 1) % 12, (a + 1) * 12 + (i + 1) % 12, (a + 1) * 12 + i) for a in range(3) for i in range(12)] + [tuple(range(36, 48))], c)
    t.build("Table", cell, grad(0.64))

    s = Part()                                                  # низкий табурет: до стола с него не достать, поэтому на нём стоят
    s.box((0, 0.215, 0), (0.42, 0.055, 0.34), WOOD_LIGHT, bevel=0.018, edge=(2, 1))
    for x in (-0.15, 0.15):
        for z in (-0.11, 0.11):
            s.box((x * 1.08, 0.095, z * 1.08), (0.06, 0.19, 0.06), WOOD, rot=(z * 60, 0, -x * 60), bevel=0.008)
    s.build("Stool", cell, grad(0.3))

    h = Part()                                                  # очаг: каменная арка и труба до крыши
    blocks = [(-0.72, 0.21, 0.42, 0.40), (0.72, 0.20, 0.44, 0.40), (-0.70, 0.60, 0.46, 0.36), (0.73, 0.59, 0.42, 0.37)]
    for i, (x, y, w, k) in enumerate(blocks):
        h.box((x, y, 0), (w, k, 0.74), (ROCK, ROCK_LIGHT, ROCK_LIGHT, ROCK)[i], bevel=0.04, edge=ROCK_LIGHT, jitter=0.02, rnd=rnd)
    for i, a in enumerate((-62, -31, 0, 31, 62)):               # свод из клиньев
        c = V((0.60 * math.sin(math.radians(a)), 0.66 + 0.46 * math.cos(math.radians(a)), 0.0))
        h.box(c, (0.36, 0.30, 0.80 if a == 0 else 0.74), ROCK if i % 2 else ROCK_LIGHT, rot=(0, 0, -a), bevel=0.035, edge=ROCK_LIGHT, jitter=0.012, rnd=rnd)
    h.box((0, 0.045, 0.02), (1.02, 0.09, 0.80), ROCK_DARK, bevel=0.02)
    h.box((0, 0.50, 0.33), (1.04, 0.90, 0.08), SOOT, bevel=0.0)

    def courses(p, first, count):                               # труба: ряды вперевязку
        for i in range(first, first + count):
            cuts = (-0.55, 0.02, 0.55) if i % 2 else (-0.55, -0.24, 0.27, 0.55)
            for n, (x0, x1) in enumerate(zip(cuts, cuts[1:])):
                p.box(((x0 + x1) / 2, 1.27 + 0.25 * (i + 0.5), 0.06), (x1 - x0, 0.25, 0.60), ROCK if (i + n) % 2 else ROCK_LIGHT, bevel=0.035, edge=ROCK_LIGHT, jitter=0.012, rnd=rnd)
    low = random.Random(9)                                      # низ трубы утоплен в свод: иначе по бокам щели
    for side in (-1, 1):
        h.box((side * 0.40, 1.10, 0.06), (0.30, 0.36, 0.60), ROCK_LIGHT if side > 0 else ROCK, bevel=0.03, edge=ROCK_LIGHT, jitter=0.008, rnd=low)
    h.box((0, 1.16, 0.06), (0.56, 0.24, 0.60), ROCK, bevel=0.03, edge=ROCK_LIGHT, jitter=0.008, rnd=low)
    courses(h, 0, 8)
    top = Part()                                                # над крышей: тает вместе с ней
    courses(top, 8, 5)
    top.box((0, 4.58, 0.06), (1.30, 0.13, 0.80), ROCK_DARK, bevel=0.03, edge=ROCK, jitter=0.012, rnd=rnd)
    h.box((0.93, 0.13, -0.42), (0.40, 0.25, 0.34), ROCK, rot=(8, 30, 5), bevel=0.04, edge=ROCK_LIGHT, jitter=0.03, rnd=rnd)
    h.box((1.18, 0.08, -0.10), (0.24, 0.16, 0.22), ROCK_LIGHT, rot=(0, 60, 0), bevel=0.03, jitter=0.02, rnd=rnd)
    for x, z, a in ((-0.16, -0.05, 20), (0.14, 0.04, -28), (0.0, 0.0, 85)):  # старые поленья
        h.box((x, 0.14 + (0.07 if a == 85 else 0), z), (0.10, 0.10, 0.52), WOOD_DARK, rot=(0, a, 0), bevel=0.02)
    # котелок на полу
    h.ball((-1.02, 0.15, -0.36), (0.19, 0.17, 0.19), SOOT, 10, 6, warp=lambda p: V((p.x, min(p.y, 0.10), p.z)))
    for part in (h, top):
        part.vs = [v * HEARTH_SCALE for v in part.vs]
    h.build("Hearth", cell, grad(1.9 * HEARTH_SCALE), at=(0, 0, 0))
    top.build("HearthTop", cell, grad(1.9 * HEARTH_SCALE), at=(0, 0, 0))
    export("kitchen")


# ------------------------------------------------------------------ призрачное: части и цвета как у Вабиты
def ghosts():
    reset_scene()

    def uv(c, v):
        return flip((c + 0.5) / 16, 1.0)

    def tall(h):
        return lambda c, v: flip(1.0, max(0.0, min(v.y / h, 1.0)))
    d = Part()                                                  # тесто: пышный ком и рядом крошечный, для маленького
    d.ball((0, 0.075, 0), (0.27, 0.105, 0.19), HAIR, 16, 8, warp=lambda p: V((p.x * (1 + 0.10 * math.sin(3 * math.atan2(p.z, p.x))), max(p.y, -0.072), p.z)))
    d.build("Dough", uv, tall(0.3), smooth=True)
    b = Part()
    b.ball((0, 0.045, 0), (0.09, 0.055, 0.08), HAIR, 10, 6, warp=lambda p: V((p.x, max(p.y, -0.04), p.z)))
    b.build("DoughSmall", uv, tall(0.3), smooth=True)

    k = Part()                                                  # кто-то маленький: вихры, рубашка, ладошки на краю стола. Смотрит в +z
    k.ball((0, 0.735, 0.0), (0.158, 0.165, 0.158), SKIN, 14, 10)
    k.ball((0, 0.775, -0.022), (0.176, 0.158, 0.170), HAIR, 14, 8, warp=lambda p: V((p.x, p.y if p.z < 0.06 else max(p.y, 0.035 + 0.02 * math.sin(p.x * 60)), p.z)))
    for x, z, r, a in ((0.02, -0.03, 0.055, 10), (-0.055, -0.05, 0.042, -28), (0.08, -0.06, 0.040, 34)):
        base = V((x, 0.915, z))
        tip = base + V((math.sin(math.radians(a)) * 0.13, 0.10, -0.05))
        k.tube([base, base.lerp(tip, 0.5) + V((0, 0.012, 0)), tip], [r, r * 0.62, 0.006], HAIR, 7)
    for s in (-1, 1):
        k.ball((s * 0.158, 0.725, 0.0), (0.026, 0.042, 0.034), SKIN, 8, 5)
        k.ball((s * 0.056, 0.748, 0.146), (0.017, 0.028, 0.013), LINE, 8, 5)
        k.ball((s * 0.090, 0.700, 0.128), (0.030, 0.021, 0.018), BLUSH, 8, 5)
        k.tube([(s * 0.095, 0.52, 0.0), (s * 0.155, 0.47, 0.10), (s * 0.115, 0.475, 0.22)], [0.050, 0.047, 0.040], DRESS, 8)
        k.ball((s * 0.110, 0.480, 0.250), (0.042, 0.034, 0.045), SKIN, 8, 6)
    k.ball((0, 0.710, 0.158), (0.020, 0.018, 0.020), BLUSH, 8, 5)
    k.ball((0, 0.36, 0.0), (0.130, 0.235, 0.115), DRESS, 12, 8, warp=lambda p: V((p.x * (1.25 if p.y < 0 else 1.0), p.y, p.z * (1.2 if p.y < 0 else 1.0))))
    k.tube([(0.115 * math.sin(math.tau * i / 12), 0.565, 0.105 * math.cos(math.tau * i / 12)) for i in range(12)], 0.042, SHAWL, 6, closed=True)
    for s in (-1, 1):
        k.tube([(s * 0.065, 0.20, 0.0), (s * 0.068, 0.03, 0.0)], [0.055, 0.05], APRON, 8)
        k.ball((s * 0.068, 0.025, 0.030), (0.052, 0.035, 0.080), SHAWL, 8, 5)
    k.build("Little", uv, tall(1.0), smooth=True)

    export("ghosts")

    reset_scene()
    y = Part()                                                  # клубок: шар и нити вокруг него
    y.ball((0, 0, 0), (0.158, 0.158, 0.158), DRESS, 14, 10)
    rnd = random.Random(2)
    for i in range(11):
        axis = Euler((rnd.uniform(0, math.pi), rnd.uniform(0, math.pi), i * 0.6)).to_matrix()
        lift = rnd.uniform(-0.09, 0.09)
        r = math.sqrt(0.166 ** 2 - lift ** 2)
        y.tube([axis @ V((r * math.cos(math.tau * j / 16), lift, r * math.sin(math.tau * j / 16))) for j in range(16)], 0.017, HAIR if i % 3 else TRIM, 5, closed=True)
    y.build("Yarn", uv, lambda c, v: flip(1.0, 0.6), smooth=True)
    export("yarn")


# ------------------------------------------------------------------ дом в день катастрофы
W, BACK, FRONT, H, RIDGE = 2.9, 3.2, -2.4, 2.35, 4.0             # полуширина, задняя и передняя стены, высота стен и конька


def slab(name, poly, place, thick, lines=(), wire=0.028, origin=None):
    """Кусок стены или кровли: многоугольник poly (u, v) толщиной thick; place(u, v, w) -> точка дома. lines — швы на гранях."""
    p = Part()
    n = len(poly)
    front = [place(u, v, -thick / 2) for u, v in poly]
    back = [place(u, v, thick / 2) for u, v in poly]
    p.add(front + back, [tuple(range(n)), tuple(reversed(range(n, 2 * n)))] + [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)], 0)
    for side in (front, back):
        for i in range(n):
            p.tube([side[i], side[(i + 1) % n]], wire, 1, 4)
    for i in range(n):
        p.tube([front[i], back[i]], wire, 1, 4)
    for a, b in lines:
        for w in (-thick / 2 - 0.004, thick / 2 + 0.004):
            p.tube([place(*a, w), place(*b, w)], wire * 0.45, 0.6, 3)
    mid = sum((v for v in front + back), V((0, 0, 0))) / (2 * n)
    low = min(v.y for v in front + back)
    piece(p, name, origin or (mid.x, low, mid.z))


def piece(p, name, origin):
    p.build(name, lambda c, v: (0, 0), lambda c, v: (0, 0), origin, color=True)


def beam(p, a, b, size, wire=0.022):
    a, b = V(a), V(b)
    d = (b - a).normalized()
    u = d.cross(V((0, 0, 1)) if abs(d.z) < 0.9 else V((1, 0, 0))).normalized() * size / 2
    w = d.cross(u).normalized() * size / 2
    q = [c + u * i + w * j for c in (a, b) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    p.add(q, [(0, 1, 2, 3), (7, 6, 5, 4)] + [(i, 4 + i, 4 + (i + 1) % 4, (i + 1) % 4) for i in range(4)], 0)
    for i in range(4):
        for s, e in ((i, (i + 1) % 4), (4 + i, 4 + (i + 1) % 4), (i, 4 + i)):
            p.tube([q[s], q[e]], wire, 1, 4)


def bricks(u0, u1, v0, v1, seed, count):
    rnd = random.Random(seed)
    out = []
    for _ in range(count):
        u, v = rnd.uniform(u0, u1 - 0.4), round(rnd.uniform(v0, v1) / 0.28) * 0.28
        out.append(((u, v), (u + rnd.uniform(0.25, 0.45), v)))
        if rnd.random() < 0.6:
            out.append(((u, v), (u, v + 0.2)))
    return out


def house():
    reset_scene()

    def wall_back(u, v, w):
        return V((u, v, BACK + w))
    # Задняя стена: трещины делят её на куски, в середине круглое окно
    window = [(0.52 * math.sin(math.tau * i / 10), 1.52 + 0.52 * math.cos(math.tau * i / 10)) for i in range(10)]
    slab("WallBack1", [(-W, 0), (-1.0, 0), (-0.72, 0.62), (-1.15, 1.05), (-0.95, 1.5), (-1.6, 1.75), (-W, 1.5)], wall_back, 0.2, bricks(-2.6, -1.2, 0.2, 1.2, 1, 7))
    slab("WallBack2", [(-1.0, 0), (1.2, 0), (0.95, 0.55), (0.32, 0.95), (-0.32, 0.95), (-0.72, 0.62)], wall_back, 0.2, bricks(-0.7, 0.9, 0.15, 0.7, 2, 5))
    slab("WallBack3", [(1.2, 0), (W, 0), (W, 1.7), (1.9, 1.95), (0.98, 1.4), (1.25, 1.0), (0.95, 0.55)], wall_back, 0.2, bricks(1.3, 2.6, 0.2, 1.4, 3, 7))
    slab("WallBack4", [(-W, 1.5), (-1.6, 1.75), (-0.95, 1.5), (-0.5, 2.05), (-0.75, 2.75), (-1.45, 3.17), (-W, H)], wall_back, 0.2, bricks(-2.6, -0.9, 1.9, 2.4, 4, 5))
    slab("WallBack5", [(W, 1.7), (W, H), (1.3, 3.26), (0.62, 2.7), (0.5, 2.05), (0.98, 1.4), (1.9, 1.95)], wall_back, 0.2, bricks(0.9, 2.5, 1.9, 2.4, 5, 5))
    slab("WallBack6", [(-0.5, 2.05), (0.5, 2.05), (0.62, 2.7), (1.3, 3.26), (0, RIDGE), (-1.45, 3.17), (-0.75, 2.75)], wall_back, 0.2, bricks(-0.9, 0.8, 2.3, 3.2, 6, 5))
    p = Part()                                                  # окно
    p.tube([wall_back(u, v, 0) for u, v in window], 0.05, 1, 5, closed=True)
    p.tube([wall_back(-0.5, 1.52, 0), wall_back(0.5, 1.52, 0)], 0.026, 1, 4)
    p.tube([wall_back(0, 1.02, 0), wall_back(0, 2.02, 0)], 0.026, 1, 4)
    piece(p, "WallWindow", (0, 1.0, BACK))
    # Боковые стены: слева полка с горшками, справа дверной проём
    for s, tag in ((-1, "L"), (1, "R")):
        def side(u, v, w, s=s):
            return V((s * (W + w), v, u))
        if s < 0:
            cuts = [[(FRONT, 0), (-0.7, 0), (-0.4, 0.9), (-0.9, 1.4), (-0.5, H), (FRONT, H)], [(-0.7, 0), (1.5, 0), (1.2, 0.8), (1.55, 1.5), (1.2, H), (-0.5, H), (-0.9, 1.4), (-0.4, 0.9)],
                    [(1.5, 0), (BACK, 0), (BACK, H), (1.2, H), (1.55, 1.5), (1.2, 0.8)]]
        else:
            cuts = [[(FRONT, 0), (-0.9, 0), (-0.9, 1.75), (-1.2, 2.0), (-1.0, H), (FRONT, H)], [(-0.9, 1.75), (0.2, 1.75), (0.5, H), (-1.0, H), (-1.2, 2.0)],
                    [(0.2, 0), (BACK, 0), (BACK, H), (0.5, H), (0.2, 1.75)]]
        for i, poly in enumerate(cuts):
            us = [u for u, _ in poly]
            slab(f"Wall{tag}{i + 1}", poly, side, 0.2, bricks(min(us) + 0.3, max(us) - 0.3, 0.3, 1.7, 10 + i + s, 6) if len(poly) != 5 else ())
    # Стропила: пара балок со стяжкой
    for i, z in enumerate((FRONT + 0.1, -0.6, 1.2, BACK - 0.35)):
        p = Part()
        beam(p, (-W - 0.25, H - 0.12, z), (0, RIDGE, z), 0.17)
        beam(p, (W + 0.25, H - 0.12, z), (0, RIDGE, z), 0.17)
        beam(p, (-W + 0.75, 2.95, z), (W - 0.75, 2.95, z), 0.13)
        piece(p, f"Beam{i + 1}", (0, 2.95, z))
    p = Part()
    beam(p, (0, RIDGE + 0.12, FRONT), (0.0, RIDGE + 0.12, 0.45), 0.2)
    piece(p, "BeamRidge1", (0, RIDGE, -1.0))
    p = Part()
    beam(p, (0, RIDGE + 0.12, 0.45), (0.0, RIDGE + 0.12, BACK + 0.2), 0.2)
    piece(p, "BeamRidge2", (0, RIDGE, 1.8))
    # Кровля: по два куска на скат, между ними дыра
    for s, tag in ((-1, "L"), (1, "R")):
        def roof(u, v, w, s=s):
            slope = (RIDGE - H) / W
            return V((s * v, RIDGE - v * slope + 0.16 + w, u))
        for i, (a, b) in enumerate(((FRONT - 0.1, 0.1), (0.75, BACK + 0.25))):
            m = (a + b) / 2
            slab(f"Roof{tag}{i + 1}", [(a, 0.12), (b, 0.12), (b - 0.25, 1.2), (b + 0.12, 2.0), (b - 0.1, W + 0.45), (m, W + 0.3), (a + 0.12, W + 0.5), (a - 0.1, 1.5)], roof, 0.12,
                 [((a + 0.05, v), (b - 0.2, v)) for v in (0.8, 1.5, 2.2, 2.9)])
    # Обстановка: полка с горшками, стул и колыбель у стены
    p = Part()
    beam(p, (-W + 0.32, 1.45, -0.25), (-W + 0.32, 1.45, 1.15), 0.07, 0.014)
    for z, r, h in ((0.0, 0.13, 0.26), (0.42, 0.10, 0.18), (0.85, 0.14, 0.30)):
        for y, q in ((1.49, 0.6), (1.49 + h * 0.5, 1.0), (1.49 + h, 0.55)):
            p.tube([(-W + 0.32 + r * q * math.sin(math.tau * k / 10), y, z + r * q * math.cos(math.tau * k / 10)) for k in range(10)], 0.012, 1, 4, closed=True)
        for k in range(4):
            c, s = math.cos(math.tau * k / 4), math.sin(math.tau * k / 4)
            p.tube([(-W + 0.32 + r * q * s, y, z + r * q * c) for y, q in ((1.49, 0.6), (1.49 + h * 0.5, 1.0), (1.49 + h, 0.55))], 0.010, 1, 4)
    piece(p, "Shelf", (-W + 0.32, 1.42, 0.45))
    p = Part()
    for z in (1.45, 2.35):                                      # колыбель на полозьях
        p.tube([(1.55 + 0.55 * math.sin(a), 0.62 - 0.6 * math.cos(a), z) for a in (-0.7, -0.35, 0, 0.35, 0.7)], 0.03, 1, 5)
        q = [(1.25, 0.2, z), (1.85, 0.2, z), (1.98, 0.72, z), (1.55, 0.95 if z > 2 else 0.78, z), (1.12, 0.72, z)]
        for i in range(5):
            p.tube([q[i], q[(i + 1) % 5]], 0.024, 1, 4)
        p.add(q, [(0, 1, 2, 3, 4)], 0)
    for x, y in ((1.25, 0.2), (1.85, 0.2), (1.98, 0.72), (1.12, 0.72)):
        p.tube([(x, y, 1.45), (x, y, 2.35)], 0.024, 1, 4)
    piece(p, "Cradle", (1.55, 0.02, 1.9))
    export("house")


if __name__ == "__main__":
    kitchen()
    ghosts()
    house()
