# Руины Зари (уровень 1): острова и набор развалин.
# Запуск: blender.exe -b --factory-startup -P tools/blender/gen_ruins.py
# Пишет assets/models/environment/ruins/ruins_islands.glb и ruins_kit.glb, затем нужны импорт и
# tools/ruins/bake_kit.gd (раскладывает их на .res и .tscn). Формы островов — tools/ruins/layout.py.
# Все координаты в осях Godot (x вправо, y вверх, z к зрителю), см. P().
# Цвет вершин: у камня G — запечённая тень, R — тропа; у мелочей Col — сам цвет.
import bpy
import bmesh
import math
import os
import random
import sys
from mathutils import Vector, Matrix, Euler
from mathutils.geometry import delaunay_2d_cdt

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "ruins"))
sys.dont_write_bytecode = True
import layout as L

OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "models", "environment", "ruins"))
TAU = math.tau


def P(x, y, z):
    return Vector((x, -z, y))


class Kit:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.col = self.bm.loops.layers.float_color.new("Col")
        self.mats = []
        self.rnd = random.Random(name)

    def mat(self, name):
        if name not in self.mats:
            self.mats.append(name)
        return self.mats.index(name)

    def face(self, vs, colors, mat, smooth=False, uvs=None):
        try:
            f = self.bm.faces.new(vs)
        except ValueError:
            return None
        f.smooth = smooth
        f.material_index = self.mat(mat)
        for i, l in enumerate(f.loops):
            c = colors[i] if isinstance(colors, list) else colors
            l[self.col] = (c[0], c[1], c[2], 1.0)
            if uvs:
                l[self.uv].uv = uvs[i]
        return f

    def block(self, center, size, rot=(0, 0, 0), mat="RuinStone", color=(0, 1, 0), bevel=0.12, jitter=0.05, taper=0.0):
        """Камень кладки: скруглённый неровный брусок. center — середина, оси Godot, rot в градусах."""
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        r = self.rnd
        for v in tmp.verts:
            k = 1.0 - taper * (v.co.z + 0.5)
            v.co = Vector((v.co.x * size[0] * k + r.uniform(-1, 1) * jitter, v.co.y * size[2] * k + r.uniform(-1, 1) * jitter,
                           v.co.z * size[1] + r.uniform(-1, 1) * jitter))
        b = min(bevel, min(size) * 0.3)
        bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=b, segments=1, profile=0.6, affect="EDGES", clamp_overlap=True)
        m = Euler((math.radians(rot[0]), -math.radians(rot[2]), math.radians(rot[1])), "XYZ").to_matrix().to_4x4()
        m = Matrix.Translation(P(*center)) @ m
        self.merge(tmp, m, mat, color, smooth=False, shade_y=size[1])

    def merge(self, tmp, m, mat, color, smooth, shade_y=None):
        lo = min(v.co.z for v in tmp.verts)
        hi = max(v.co.z for v in tmp.verts)
        idx = {}
        for v in tmp.verts:
            idx[v] = self.bm.verts.new(m @ v.co)
        for f in tmp.faces:
            cols = []
            for v in f.verts:
                k = 0.62 + 0.38 * ((v.co.z - lo) / max(hi - lo, 1e-4))
                cols.append((color[0], color[1] * k, color[2]) if mat == "RuinStone" else tuple(c * (0.7 + 0.3 * k) for c in color))
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            u, w = [(1, 2), (0, 2), (0, 1)][ax]
            uvs = [((v.co)[u] * 0.5, (v.co)[w] * 0.5) for v in f.verts]
            if mat == "RuinCrown":
                uvs = [(0.0247, 0.9176)] * len(f.verts)  # прозрачный угол листа: видна только листва, меш даёт тень
            self.face([idx[v] for v in f.verts], cols, mat, smooth, uvs)
        tmp.free()

    def lathe(self, profile, center=(0, 0, 0), n=10, mat="RuinProps", color=(1, 1, 1), rot=None, smooth=True, squash=1.0):
        """profile: (радиус, высота) снизу вверх"""
        tmp = bmesh.new()
        rings = []
        for rad, y in profile:
            rings.append([tmp.verts.new((math.cos(i / n * TAU) * max(rad, 1e-3), math.sin(i / n * TAU) * max(rad, 1e-3) * squash, y)) for i in range(n)])
        for a, b in zip(rings, rings[1:]):
            for i in range(n):
                tmp.faces.new([a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]])
        tmp.faces.new(rings[0][::-1])
        tmp.faces.new(rings[-1])
        tmp.normal_update()
        m = Matrix.Translation(P(*center))
        if rot:
            m = m @ Euler((math.radians(rot[0]), -math.radians(rot[2]), math.radians(rot[1])), "XYZ").to_matrix().to_4x4()
        self.merge(tmp, m, mat, color, smooth)

    def tube(self, pts, radii, n=6, mat="RuinBark", color=(1, 1, 1)):
        rings = []
        for i, p in enumerate(pts):
            d = (Vector(pts[min(i + 1, len(pts) - 1)]) - Vector(pts[max(i - 1, 0)])).normalized()
            s = d.cross(Vector((0.3, 0.2, 0.9))).normalized()
            t = d.cross(s)
            rings.append([self.bm.verts.new(P(*(Vector(p) + (s * math.cos(j / n * TAU) + t * math.sin(j / n * TAU)) * radii[i]))) for j in range(n)])
        for q, (a, b) in enumerate(zip(rings, rings[1:])):
            for j in range(n):
                uv = [(j / n, q * 0.4), ((j + 1) / n, q * 0.4), ((j + 1) / n, q * 0.4 + 0.4), (j / n, q * 0.4 + 0.4)]
                self.face([a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]], color, mat, True, uv)

    def done(self, col, recalc=True):
        if recalc:
            bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        if me.validate(verbose=False, clean_customdata=False):
            print("FIX", self.name)
        for m in self.mats:
            me.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
        ob = bpy.data.objects.new(self.name, me)
        col.objects.link(ob)
        me.color_attributes.active_color_name = "Col"
        print("TRIS %-24s %d" % (self.name, sum(len(p.vertices) - 2 for p in me.polygons)))
        return ob


# ---------------------------------------------------------------- острова
def island(col, name):
    d = L.ISLANDS[name]
    k = Kit(name)
    ox, oy, oz = L.origin(name)
    rim = L.outline(name)
    n = len(rim)
    if L.area(rim) < 0:
        rim = rim[::-1]
    nrm = L.normals(rim)
    ring = lambda off: [(p[0] - q[0] * off, p[1] - q[1] * off) for p, q in zip(rim, nrm)]
    pts, edges = [], []

    def loop(points, closed=True):
        s = len(pts)
        pts.extend(points)
        m = len(points)
        edges.extend((s + i, s + (i + 1) % m) for i in range(m if closed else m - 1))

    loop(rim)
    loops = []
    for poly, dh, w in L.cut_loops(name):
        for off in (w * 0.5, 0.0, -w * 0.5):
            run = L.offset(poly, off)
            if off == 0.0:
                run = [(x + (L.hash2(x, z) - 0.5) * w * 0.5, z + (L.hash2(z, x) - 0.5) * w * 0.5) for x, z in run]
            loops.append(run)
            # Куски внутри острова
            keep = [L.sdf(p, rim) < 0.9 for p in run]
            if all(keep):
                loop(run)
            else:
                start = next(i for i in range(len(run)) if keep[i] and not keep[i - 1]) if any(keep) else 0
                cur = []
                for i in range(len(run) + 1):
                    j = (start + i) % len(run)
                    if keep[j] and i < len(run):
                        cur.append(run[j])
                    else:
                        if len(cur) > 1:
                            loop(cur, False)
                        cur = []
    near_loops = [p for r in loops for p in r]

    def free(p, r):
        return all((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 > r * r for q in near_loops)

    for off in (0.45, 0.95):
        pts.extend(p for p in ring(off) if L.sdf(p, rim) < -off * 0.8 and free(p, 0.35))
    xs, zs = [p[0] for p in rim], [p[1] for p in rim]
    step = 1.25
    row, z = 0, min(zs)
    while z < max(zs):
        x = min(xs) + (step * 0.5 if row % 2 else 0)
        while x < max(xs):
            q = (x + (L.hash2(x, z) - 0.5) * 0.3, z + (L.hash2(z, x) - 0.5) * 0.3)
            if L.sdf(q, rim) < -1.6 and free(q, 0.6):
                pts.append(q)
            x += step
        z += step * 0.866
        row += 1

    # Триангуляция изредка теряет кусок: сверяем площадь и повторяем с крошечным сдвигом точек
    want = abs(L.area(rim))
    for attempt in range(12):
        jit = [Vector((p[0] + L.hash1(i + attempt * 977.0) * 0.004 * attempt, p[1] + L.hash1(i * 3.1 + attempt * 131.0) * 0.004 * attempt)) for i, p in enumerate(pts)]
        vs, _, fs, _, _, _ = delaunay_2d_cdt(jit, edges, [], 0, 1e-4)
        got = 0.0
        for f in fs:
            if L.sdf((sum(vs[i][0] for i in f) / 3, sum(vs[i][1] for i in f) / 3), rim) <= 0:
                a, b, c = (vs[i] for i in f)
                got += abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])) * 0.5
        if abs(got - want) < want * 0.004:
            break
    print("CDT", name, attempt, round(got, 1), round(want, 1), "" if abs(got - want) < want * 0.004 else "WARN")
    top = {}

    def vert(i):
        if i not in top:
            x, z = vs[i]
            h = L.height(name, x, z)
            v = k.bm.verts.new(P(x, h, z))
            # Тень у подножия уступов
            fl = L.flat_height(name, x, z)
            ao = 1.0
            for poly, dh, w in L.cut_loops(name) if near_loops else []:
                s = L.sdf((x, z), poly) * (1 if dh > 0 else -1)
                if -w < s < 1.4:
                    ao = min(ao, 0.55 + 0.45 * L.smooth(max(s, 0) / 1.4) if s > -w * 0.4 else 1.0)
            top[i] = (v, (L.path_mask(name, x, z), ao, 0.0))
        return top[i]

    for f in fs:
        c = (sum(vs[i][0] for i in f) / 3, sum(vs[i][1] for i in f) / 3)
        if L.sdf(c, rim) > 0:
            continue
        a, b, c2 = (vs[i] for i in f)
        if abs((b[0] - a[0]) * (c2[1] - a[1]) - (b[1] - a[1]) * (c2[0] - a[0])) < 1e-5:
            continue
        q = [vert(i) for i in f]
        k.face([v for v, _ in q], [c for _, c in q], "RuinIsland", True)
    k.bm.normal_update()
    flip = [f for f in k.bm.faces if f.normal.z < 0]
    bmesh.ops.reverse_faces(k.bm, faces=flip)

    # Край верха: обходим открытые рёбра
    border = {}
    for e in k.bm.edges:
        if len(e.link_faces) == 1:
            f = e.link_faces[0]
            for lp in f.loops:
                if lp.edge == e:
                    border[lp.vert] = lp.link_loop_next.vert
    start = next(iter(border))
    order, v = [], start
    while True:
        order.append(v)
        v = border[v]
        if v == start:
            break
    if len(order) != len(border):
        print("WARN border", name, len(order), len(border))
    m = len(order)
    flat = [(v.co.x, -v.co.y) for v in order]
    if L.area(flat) < 0:
        pass
    out = L.normals(flat)
    seed = L.SEEDS[name]
    depth = d["depth"]
    spine = d["spine"]
    # (вынос наружу, к оси, глубина, доля шума, тень)
    prof = [(0.16, 0.0, 0.50, 0.06, 0.95), (0.05, 0.0, 1.05, 0.14, 0.62), (-0.35, 0.02, 1.55, 0.3, 0.5), (0.0, 0.14, depth * 0.24, 1.1, 0.62),
            (0.0, 0.34, depth * 0.42, 1.4, 0.55), (0.0, 0.6, depth * 0.63, 1.3, 0.45), (0.0, 0.80, depth * 0.84, 1.0, 0.36), (0.0, 1.0, depth, 0.0, 0.3)]
    prev = [(v, (0.0, 1.0, 1.0)) for v in order]
    # На маленьком острове и у острия низа крупный шум заворачивал грани спиралью
    size = min(1.0, math.sqrt(abs(L.area(flat)) / math.pi) / 9.0)
    for li, (o, s, dep, ns, sh) in enumerate(prof):
        cur = []
        for i in range(m):
            (x, z), (nx, nz) = flat[i], out[i]
            y0 = order[i].co.z
            sx, sz = L.line_near((x, z), spine)
            ln = math.dist((x, z), (sx, sz)) or 1.0
            # Крупные грани: шум по кускам в три вершины
            fa = L.hash1(math.floor(i / 3) + seed * 13.0 + li * 5.0) - 0.5
            fb = L.hash1(math.floor((i + 1) / 2) + seed * 3.0 + li * 11.0) - 0.5
            off = o * max(size, 0.5) + (fa * 0.7 + fb * 0.3) * ns * (2.0 if li > 2 else 1.0) * size * (1.0 - 0.55 * s)
            t = s
            px, pz = x + (sx - x) * t + nx * off, z + (sz - z) * t + nz * off
            deep = dep * (1.0 + (L.noise2(sx * 0.16 + seed, sz * 0.16) - 0.5) * (0.7 if li > 2 else 0.0)) + fb * (0.9 * size if li > 2 else 0.12)
            v2 = k.bm.verts.new(P(px, y0 - deep if li < 3 else min(y0 - 1.8, d["y"] - deep + (y0 - d["y"]) * (1 - t)), pz))
            cur.append((v2, (0.0, sh, 1.0)))
        for i in range(m):
            j = (i + 1) % m
            a, b, c, e = prev[i], prev[j], cur[j], cur[i]
            smooth = li < 2
            k.face([a[0], e[0], c[0], b[0]], [a[1], e[1], c[1], b[1]], "RuinIsland", smooth)
        prev = cur
    bmesh.ops.remove_doubles(k.bm, verts=[v for v, _ in prev], dist=0.45)
    # Низ к оси схлопывается: лишние и двойные грани сбивают пересчёт нормалей
    bmesh.ops.dissolve_degenerate(k.bm, edges=list({e for v, _ in prev if v.is_valid for e in v.link_edges}), dist=0.01)
    bmesh.ops.triangulate(k.bm, faces=k.bm.faces[:])
    seen, twins = set(), []
    for f in k.bm.faces:
        key = frozenset(f.verts)
        if key in seen:
            twins.append(f)
        seen.add(key)
    bmesh.ops.delete(k.bm, geom=twins, context="FACES_ONLY")
    # Пересчёт нормалей не нужен: обход боков согласован с верхом
    k.bm.normal_update()
    bmesh.ops.translate(k.bm, verts=k.bm.verts[:], vec=-P(ox, oy, oz))
    return k.done(col, recalc=False)


# ---------------------------------------------------------------- развалины
def course(k, x0, x1, y, h, depth, mean=1.0, z=0.0, tone=1.0):
    """Ряд камней кладки от x0 до x1"""
    r = k.rnd
    x = x0
    while x < x1 - 0.05:
        w = min(mean * r.uniform(0.75, 1.3), x1 - x)
        if x1 - x - w < 0.35:
            w = x1 - x
        k.block((x + w / 2, y + h / 2, z + r.uniform(-0.05, 0.05)), (w + 0.03, h + 0.03, depth * r.uniform(0.92, 1.06)),
                (r.uniform(-1.5, 1.5), r.uniform(-2.5, 2.5), r.uniform(-1.2, 1.2)), color=(0, tone * r.uniform(0.88, 1.0), 0), bevel=0.085, jitter=0.035)
        x += w


def wall_arch(col):
    k = Kit("Wall_Arch")
    for side in (-1, 1):
        a, b = (-2.1, -1.15) if side < 0 else (1.15, 2.1)
        for y in (0.0, 0.85, 1.7):
            course(k, a, b, y - 0.1 if y == 0 else y, 0.95 if y == 0 else 0.85, 1.35, 1.0)
    # Клинчатые камни свода
    for i in range(7):
        t = math.pi * (i + 0.5) / 7
        rr = 1.55
        k.block((math.cos(t) * rr, 2.25 + math.sin(t) * rr * 0.92, 0), (0.74, 0.66, 1.42), (0, 0, 90 - math.degrees(t)), taper=-0.18, bevel=0.1,
                color=(0, k.rnd.uniform(0.85, 1), 0))
    course(k, -2.15, -1.2, 2.55, 0.8, 1.25)
    course(k, 1.2, 1.9, 2.55, 0.55, 1.2)
    course(k, -1.9, 0.5, 3.98, 0.42, 1.2, 0.9)
    k.done(col)


def wall_window(col):
    k = Kit("Wall_Window")
    course(k, -2.05, 2.05, -0.1, 0.75, 1.2)
    course(k, -2.05, 2.05, 0.65, 0.6, 1.15)
    k.block((0, 1.32, 0), (1.9, 0.16, 1.45), bevel=0.05, jitter=0.02)
    for y in (1.25, 1.95):
        course(k, -2.05, -0.8, y, 0.7, 1.15, 1.2)
        course(k, 0.8, 2.05, y, 0.7, 1.15, 1.2)
    k.block((0.05, 2.88, 0), (2.7, 0.5, 1.25), (0, 0, 1.5))
    course(k, -2.0, -1.3, 2.65, 0.5, 1.1)
    course(k, -1.9, 0.4, 3.12, 0.5, 1.1)
    k.done(col)


def wall_broken(col):
    k = Kit("Wall_Broken")
    for y, x1 in ((-0.1, 2.1), (0.7, 1.5), (1.45, 0.3), (2.15, -0.7), (2.8, -1.3)):
        course(k, -2.05, x1, y, 0.8 if y < 0 else 0.72, 1.2)
    for c, s, a in (((2.5, 0.16, 0.9), 0.6, 20), ((1.6, 0.2, -1.0), 0.7, 50), ((2.9, 0.1, -0.3), 0.4, 10), ((0.6, 0.15, 1.1), 0.5, 70)):
        k.block(c, (s, s * 0.7, s * 0.85), (12, a, 9))
    k.done(col)


def wall_low(col):
    k = Kit("Wall_Low")
    course(k, -2.0, 2.0, -0.1, 0.7, 1.1)
    course(k, -1.7, 0.4, 0.6, 0.5, 1.05)
    course(k, 1.1, 1.9, 0.6, 0.35, 1.0)
    k.done(col)


def rubble(col):
    k = Kit("Rubble")
    r = k.rnd
    for i in range(13):
        a, q = r.uniform(0, TAU), r.uniform(0.0, 1.25) ** 0.9
        s = r.uniform(0.35, 0.8) * (1.15 - q * 0.45)
        k.block((math.cos(a) * q, s * 0.3 + max(0, 0.55 - q * 0.6), math.sin(a) * q), (s * 1.2, s * 0.75, s), (r.uniform(-25, 25), r.uniform(0, 180), r.uniform(-25, 25)),
                color=(0, r.uniform(0.8, 1), 0))
    k.done(col)


def pillar(k, h, x=0.0, z=0.0, broken=False):
    k.block((x, 0.12, z), (1.35, 0.45, 1.35), bevel=0.1)
    y, i = 0.34, 0
    while y < h - 0.1:
        dh = min(0.8, h - y)
        k.lathe([(0.47, y), (0.5, y + 0.06), (0.49, y + dh - 0.07), (0.45, y + dh)], (x + k.rnd.uniform(-0.04, 0.04), 0, z + k.rnd.uniform(-0.04, 0.04)),
                9, "RuinStone", (0, k.rnd.uniform(0.85, 1), 0), smooth=False)
        y += dh
        i += 1
    if not broken:
        k.block((x, h + 0.18, z), (1.3, 0.4, 1.3), (0, 4, 0), bevel=0.1)
    else:
        k.block((x + 0.06, h + 0.06, z), (0.62, 0.3, 0.55), (14, 20, 12))


def pillars(col):
    k = Kit("Pillar_Full")
    pillar(k, 3.7)
    k.done(col)
    k = Kit("Pillar_Broken")
    pillar(k, 1.5, broken=True)
    k.lathe([(0.46, -0.4), (0.49, -0.34), (0.49, 0.34), (0.45, 0.4)], (1.25, 0.42, 0.5), 9, "RuinStone", (0, 0.95, 0), rot=(90, 35, 0), smooth=False)
    k.done(col)


def flagstones(col, name, n, spread):
    k = Kit(name)
    r = k.rnd
    placed = []
    for i in range(200):
        if len(placed) >= n:
            break
        a, q = r.uniform(0, TAU), r.uniform(0, spread)
        s = r.uniform(0.38, 0.62)
        x, z = math.cos(a) * q, math.sin(a) * q
        if any(math.hypot(x - px, z - pz) < (s + ps) * 0.98 for px, pz, ps in placed):
            continue
        placed.append((x, z, s))
        m = r.choice([5, 6, 6, 7])
        a0 = r.uniform(0, TAU)
        pts = [(x + math.cos(a0 + j / m * TAU) * s * r.uniform(0.82, 1.1), z + math.sin(a0 + j / m * TAU) * s * r.uniform(0.82, 1.1)) for j in range(m)]
        tilt = (r.uniform(-0.04, 0.04), r.uniform(-0.04, 0.04))
        hi = [k.bm.verts.new(P(px * 1 - (px - x) * 0.1, 0.075 + (px - x) * tilt[0] + (pz - z) * tilt[1], pz - (pz - z) * 0.1)) for px, pz in pts]
        lo = [k.bm.verts.new(P(px, -0.08, pz)) for px, pz in pts]
        c = (0, r.uniform(0.82, 1.0), 0)
        k.face(hi, c, "RuinStone")
        for j in range(m):
            k.face([hi[j], hi[(j + 1) % m], lo[(j + 1) % m], lo[j]], (0, 0.6, 0), "RuinStone")
    k.done(col)


def cracked_slab(col):
    k = Kit("Cracked_Slab")
    r = k.rnd
    n = 7
    rim = [(math.cos(i / n * TAU) * 1.62 * r.uniform(0.94, 1.05), math.sin(i / n * TAU) * 1.62 * r.uniform(0.94, 1.05)) for i in range(n)]
    hub = (0.12, -0.08)
    mid = [(hub[0] + (p[0] - hub[0]) * r.uniform(0.35, 0.5), hub[1] + (p[1] - hub[1]) * r.uniform(0.35, 0.5)) for p in rim]

    def shard(pts):
        cx, cz = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
        y = r.uniform(-0.035, 0.03)
        inn = [(p[0] + (cx - p[0]) * 0.055, p[1] + (cz - p[1]) * 0.055) for p in pts]
        hi = [k.bm.verts.new(P(p[0], 0.06 + y, p[1])) for p in inn]
        lo = [k.bm.verts.new(P(p[0], -0.3, p[1])) for p in inn]
        g = r.uniform(0.85, 1.0)
        k.face(hi, (0, g, 0), "RuinStone")
        for j in range(len(pts)):
            k.face([hi[j], hi[(j + 1) % len(pts)], lo[(j + 1) % len(pts)], lo[j]], (0, 0.35, 0), "RuinStone")

    for i in range(n):
        j = (i + 1) % n
        shard([rim[i], rim[j], mid[j], mid[i]])
        shard([mid[i], mid[j], hub])
    k.done(col)


RUST = [(0.36, 0.15, 0.07), (0.44, 0.2, 0.08), (0.28, 0.13, 0.08), (0.5, 0.27, 0.12)]
CLAY = [(0.62, 0.3, 0.17), (0.7, 0.38, 0.22), (0.55, 0.26, 0.16), (0.76, 0.6, 0.42)]


def gear_part(k, r0, teeth, thick, m, color):
    """Шестерня в плоскости xz, m — матрица"""
    tmp = bmesh.new()
    n = teeth * 4
    outer = []
    for i in range(n):
        rr = r0 if i % 4 in (0, 1) else r0 * 0.82
        a = (i + (0.15 if i % 4 in (0, 2) else -0.15)) / n * TAU
        outer.append((math.cos(a) * rr, math.sin(a) * rr))
    inner = [(math.cos(i / n * TAU) * r0 * 0.56, math.sin(i / n * TAU) * r0 * 0.56) for i in range(n)]
    hi_o = [tmp.verts.new((x, y, thick / 2)) for x, y in outer]
    lo_o = [tmp.verts.new((x, y, -thick / 2)) for x, y in outer]
    hi_i = [tmp.verts.new((x, y, thick / 2)) for x, y in inner]
    lo_i = [tmp.verts.new((x, y, -thick / 2)) for x, y in inner]
    for i in range(n):
        j = (i + 1) % n
        tmp.faces.new([hi_o[i], hi_o[j], hi_i[j], hi_i[i]])
        tmp.faces.new([lo_o[j], lo_o[i], lo_i[i], lo_i[j]])
        tmp.faces.new([lo_o[i], lo_o[j], hi_o[j], hi_o[i]])
        tmp.faces.new([hi_i[i], hi_i[j], lo_i[j], lo_i[i]])
    tmp.normal_update()
    k.merge(tmp, m, "RuinProps", color, False)
    for q in range(3):
        a = q / 3 * TAU
        t2 = bmesh.new()
        bmesh.ops.create_cube(t2, size=1.0)
        for v in t2.verts:
            v.co = Vector((v.co.x * r0 * 1.15, v.co.y * r0 * 0.16, v.co.z * thick * 0.7))
        k.merge(t2, m @ Matrix.Rotation(a / 2, 4, "Z"), "RuinProps", tuple(c * 0.85 for c in color), False)
    t3 = bmesh.new()
    bmesh.ops.create_cone(t3, cap_ends=True, segments=8, radius1=r0 * 0.24, radius2=r0 * 0.2, depth=thick * 1.7)
    k.merge(t3, m, "RuinProps", tuple(c * 1.2 for c in color), False)


def gears(col):
    k = Kit("Gear_Big")
    m = Matrix.Translation(P(0, 0.55, 0)) @ Euler((math.radians(74), 0, math.radians(12)), "XYZ").to_matrix().to_4x4()
    gear_part(k, 1.35, 10, 0.26, m, RUST[1])
    k.lathe([(0.09, -0.8), (0.09, 0.9)], (0.1, 0.6, 0.1), 7, "RuinProps", RUST[2], rot=(74, 12, 0))
    k.done(col)
    k = Kit("Gear_Small")
    r = k.rnd
    for x, z, s, t in ((0, 0, 0.3, 6), (0.42, 0.3, 0.17, 14), (-0.3, 0.36, 0.12, -9)):
        m = Matrix.Translation(P(x, 0.05, z)) @ Euler((math.radians(t), math.radians(r.uniform(-8, 8)), r.uniform(0, 3)), "XYZ").to_matrix().to_4x4()
        gear_part(k, s, 7, 0.07, m, r.choice(RUST))
    k.done(col)
    k = Kit("Pipe")
    k.lathe([(0.3, 0), (0.3, 1.9)], (0, 0.24, -0.9), 9, "RuinProps", RUST[0], rot=(-86, 0, 0))
    k.lathe([(0.38, 0), (0.38, 0.22)], (0, 0.24, -0.9), 9, "RuinProps", RUST[3], rot=(-86, 0, 0))
    k.lathe([(0.38, 0), (0.38, 0.22)], (0, 0.32, 0.7), 9, "RuinProps", RUST[1], rot=(-86, 0, 0))
    k.done(col)


def small_props(col):
    k = Kit("Shards")
    r = k.rnd
    for i in range(7):
        a, q, s = r.uniform(0, TAU), r.uniform(0.05, 0.5), r.uniform(0.07, 0.15)
        c = r.choice(CLAY)
        x, z = math.cos(a) * q, math.sin(a) * q
        pts = [(x + math.cos(j / 4 * TAU + a) * s * r.uniform(0.6, 1.2), z + math.sin(j / 4 * TAU + a) * s * r.uniform(0.6, 1.2)) for j in range(4)]
        t = r.uniform(-0.5, 0.5)
        hi = [k.bm.verts.new(P(p[0], 0.045 + (p[0] - x) * t, p[1])) for p in pts]
        lo = [k.bm.verts.new(P(p[0], -0.02 + (p[0] - x) * t, p[1])) for p in pts]
        k.face(hi, c, "RuinProps")
        for j in range(4):
            k.face([hi[j], hi[(j + 1) % 4], lo[(j + 1) % 4], lo[j]], tuple(v * 0.6 for v in c), "RuinProps")
    k.done(col)
    k = Kit("Pebbles")
    r = k.rnd
    for i in range(6):
        a, q, s = r.uniform(0, TAU), r.uniform(0.0, 0.6), r.uniform(0.09, 0.24)
        g = r.uniform(0.42, 0.62)
        k.block((math.cos(a) * q, s * 0.25, math.sin(a) * q), (s * 1.3, s * 0.9, s), (r.uniform(-20, 20), r.uniform(0, 180), r.uniform(-20, 20)), "RuinProps",
                (g, g * 0.97, g * 0.9), bevel=s * 0.3, jitter=s * 0.12)
    k.done(col)
    k = Kit("Twigs")
    r = k.rnd
    for i in range(4):
        a = r.uniform(0, TAU)
        x, z, ln = r.uniform(-0.3, 0.3), r.uniform(-0.3, 0.3), r.uniform(0.35, 0.75)
        c = r.choice([(0.3, 0.19, 0.11), (0.38, 0.25, 0.14), (0.24, 0.16, 0.1)])
        dx, dz = math.cos(a), math.sin(a)
        k.tube([(x - dx * ln / 2, 0.03, z - dz * ln / 2), (x, 0.07, z + 0.04), (x + dx * ln / 2, 0.03, z + dz * ln / 2)], [0.03, 0.026, 0.012], 4, "RuinProps", c)
        if i < 2:
            k.tube([(x, 0.06, z), (x + dz * 0.12 + dx * 0.1, 0.12, z - dx * 0.12 + dz * 0.1)], [0.018, 0.008], 4, "RuinProps", c)
    k.done(col)
    for name, broken in (("Pot_Whole", False), ("Pot_Broken", True)):
        k = Kit(name)
        prof = [(0.2, 0), (0.36, 0.16), (0.42, 0.38), (0.34, 0.62), (0.2, 0.74), (0.26, 0.84), (0.21, 0.83), (0.15, 0.72)]
        if broken:
            prof = [(0.2, 0), (0.36, 0.16), (0.42, 0.36), (0.38, 0.4), (0.3, 0.2)]
        k.lathe(prof, n=10, color=CLAY[0], smooth=True)
        if not broken:
            k.lathe([(0.425, 0.36), (0.425, 0.44)], n=10, color=CLAY[3], smooth=False)
        k.done(col)


def kitchen(col):
    k = Kit("Oven")
    k.block((0, 0.35, 0), (2.3, 0.9, 1.7), bevel=0.12)
    k.block((0, 0.86, 0.12), (2.5, 0.2, 2.0), bevel=0.06, jitter=0.02)
    n = 11
    for j in range(4):
        y0, rr = 0.98 + j * 0.33, [1.0, 0.95, 0.78, 0.46][j]
        for i in range(n):
            a = i / n * TAU + j * 0.3
            if j < 2 and abs(math.atan2(math.sin(a - math.pi / 2), math.cos(a - math.pi / 2))) < 0.45:
                continue
            w = rr * TAU / n
            k.block((math.cos(a) * rr * 0.93, y0 + 0.16, math.sin(a) * rr * 0.78), (w * 1.05, 0.36, 0.34), (0, 90 - math.degrees(a), 0),
                    color=(0, k.rnd.uniform(0.75, 1), 0), bevel=0.07)
    k.block((0, 2.22, 0), (0.85, 0.24, 0.75), bevel=0.08)
    k.block((0.0, 1.7, 0.72), (1.0, 0.26, 0.4), bevel=0.06)
    k.block((0.05, 2.75, -0.25), (0.6, 1.0, 0.6), (0, 6, 3), bevel=0.08)
    k.block((0.12, 3.4, -0.25), (0.52, 0.5, 0.52), (4, 20, -6), bevel=0.08)
    k.lathe([(0.55, 0.97), (0.5, 1.02)], (0, 0, 0.1), 9, "RuinProps", (0.07, 0.06, 0.06))
    k.done(col)

    k = Kit("Table")
    for x in (-0.95, 0.95):
        k.block((x, 0.38, 0), (0.34, 0.85, 0.85), bevel=0.06)
    for i in range(4):
        k.block((k.rnd.uniform(-0.05, 0.05), 0.86, -0.45 + i * 0.3), (2.6 + k.rnd.uniform(-0.15, 0.15), 0.1, 0.28), mat="RuinWood", color=(1, 1, 1), bevel=0.02, jitter=0.012)
    k.lathe([(0.2, 0.91), (0.3, 0.97), (0.33, 1.06), (0.28, 1.04), (0.1, 0.97)], (-0.6, 0, 0.05), 9, color=CLAY[1])
    k.lathe([(0.06, 0), (0.06, 0.6)], (0.25, 0.98, -0.15), 7, color=(0.55, 0.38, 0.2), rot=(90, 60, 0))
    k.lathe([(0.12, 0.91), (0.16, 1.0), (0.13, 1.12), (0.09, 1.15)], (0.85, 0, -0.2), 8, color=CLAY[3])
    k.done(col)

    k = Kit("Shelf")
    for x in (-0.85, 0.85):
        k.block((x, 0.95, 0), (0.12, 2.0, 0.42), mat="RuinWood", color=(1, 1, 1), bevel=0.02, jitter=0.01)
    for y, t in ((0.35, 0), (0.95, 0), (1.55, 7)):
        k.block((0, y, 0), (1.75, 0.08, 0.44), (0, 0, t), mat="RuinWood", color=(1, 1, 1), bevel=0.02, jitter=0.01)
    for x, y, s in ((-0.5, 0.39, 1.0), (0.1, 0.39, 0.8), (0.5, 0.39, 1.1), (-0.3, 0.99, 0.9), (0.45, 0.99, 0.75)):
        k.lathe([(0.1 * s, 0), (0.17 * s, 0.1 * s), (0.17 * s, 0.24 * s), (0.09 * s, 0.34 * s), (0.12 * s, 0.38 * s)], (x, y, 0), 8, color=k.rnd.choice(CLAY))
    k.done(col)


def thorns(col):
    # Колючая лоза под низкой балкой: середина балки в нуле, балка вдоль z. Острия красные: видно, что уколет
    k = Kit("Thorns")
    r = k.rnd
    bark, tip = (0.16, 0.07, 0.10), (0.85, 0.08, 0.10)
    for q in range(5):
        x0, ph = -0.62 + q * 0.31, q * 1.7
        pts = []
        for i in range(19):
            t = i / 18
            z = -1.95 + 3.9 * t
            sag = 0.10 + 0.07 * math.sin(t * 9 + ph)
            pts.append((x0 + math.sin(t * 7 + ph) * 0.16, 1.08 - sag, z))
        k.tube(pts, [0.028 + 0.034 * math.sin(math.pi * min(max(i / 18, 0.08), 0.92)) for i in range(19)], 5, "RuinThorn", bark)
        for i in range(1, 18):
            for side in range(2):
                c = Vector(pts[i]) + Vector((0, 0, r.uniform(-0.08, 0.08)))
                a = r.uniform(-1.25, 1.25)
                ln = r.uniform(0.14, 0.27)
                d = Vector((math.sin(a), -math.cos(a), r.uniform(-0.5, 0.5))).normalized()
                u = d.cross(Vector((0.1, 0.2, 1))).normalized()
                w = d.cross(u)
                base = [k.bm.verts.new(P(*(c + (u * math.cos(j / 4 * TAU) + w * math.sin(j / 4 * TAU)) * 0.04))) for j in range(4)]
                top = k.bm.verts.new(P(*(c + d * ln)))
                for j in range(4):
                    k.face([base[j], base[(j + 1) % 4], top], [bark, bark, tip], "RuinThorn")
    k.done(col)


def hanging(col):
    # Корни и плети, свисающие с края. Точка крепления в нуле, наружу +Z
    for i in range(3):
        k = Kit("Root_%s" % "ABC"[i])
        r = k.rnd
        for q in range(3):
            x = r.uniform(-0.7, 0.7)
            ln = r.uniform(2.2, 5.0)
            pts, rad = [], []
            for s in range(8):
                t = s / 7
                pts.append((x + math.sin(t * 5 + q) * 0.28 * t, 0.25 - ln * t, -0.6 + 0.95 * math.sin(min(t * 4, 1) * 1.57) - 0.9 * t * t + math.cos(t * 4 + q * 2) * 0.12))
                rad.append(0.17 * (1 - t) ** 0.8 + 0.02)
            k.tube(pts, rad, 5)
        k.done(col)
    for i in range(3):
        k = Kit("Vine_%s" % "ABC"[i])
        r = k.rnd
        for q in range(3):
            x, ln = -0.8 + q * 0.8 + r.uniform(-0.2, 0.2), r.uniform(1.4, 3.4)
            s = 0
            while s < ln:
                w = r.uniform(0.75, 1.05) * (1.0 - 0.45 * s / ln)
                y, zz = 0.15 - s, 0.28 + r.uniform(-0.05, 0.08)
                a = r.uniform(-0.5, 0.5)
                tip = r.uniform(0.05, 0.3)
                cx = x + math.sin(s * 2 + q) * 0.15
                c = [(-w / 2, 0, 0), (w / 2, 0, 0), (w / 2, -w, tip), (-w / 2, -w, tip)]
                vs = [k.bm.verts.new(P(cx + p[0] * math.cos(a) + p[2] * math.sin(a), y + p[1], zz + p[2] * math.cos(a) - p[0] * math.sin(a))) for p in c]
                g = 1.0 - 0.5 * s / ln
                k.face(vs, (g, g, g), "RuinVine", True, [(0, 1), (1, 1), (1, 0), (0, 0)])
                s += w * 0.55
        k.done(col, recalc=False)


def tree_parts(col):
    # Новые силуэты: тополь (узкий, высокий) и зонт (низкий, широкий). Листву сажает tree_generator в Godot
    def crown(name, blobs):
        k = Kit(name)
        for (x, y, z), (rx, ry, rz) in blobs:
            tmp = bmesh.new()
            bmesh.ops.create_icosphere(tmp, subdivisions=2, radius=1.0)
            for v in tmp.verts:
                q = 1.0 + (L.hash2(v.co.x * 3 + x, v.co.y * 3 + v.co.z * 5) - 0.5) * 0.16
                v.co = Vector((v.co.x * rx * q, v.co.y * rz * q, v.co.z * ry * q))
            k.merge(tmp, Matrix.Translation(P(x, y, z)), "RuinCrown", (1, 1, 1), True)
        k.done(col)

    k = Kit("Tree3_Trunk")
    k.tube([(0, -0.3, 0), (0.03, 0.1, 0), (0.06, 0.8, 0.03), (-0.04, 1.8, 0.02), (0.02, 3.2, -0.02), (0, 4.6, 0)], [0.34, 0.24, 0.17, 0.14, 0.1, 0.04], 7)
    for a in (0.4, 2.4, 4.4):
        k.tube([(0, 0.12, 0), (math.cos(a) * 0.3, 0.02, math.sin(a) * 0.3), (math.cos(a) * 0.6, -0.15, math.sin(a) * 0.6)], [0.14, 0.1, 0.03], 5)
    k.done(col)
    crown("Tree3_Crown", [((0, 2.1, 0), (0.85, 0.95, 0.85)), ((0.08, 3.2, 0.05), (0.95, 1.1, 0.92)), ((-0.05, 4.4, 0), (0.75, 1.1, 0.75)), ((0.02, 5.5, 0), (0.42, 0.95, 0.42))])
    k = Kit("Tree4_Trunk")
    k.tube([(0, -0.3, 0), (0.05, 0.1, 0), (0.25, 0.8, 0.05), (0.2, 1.5, 0.0), (-0.15, 2.3, 0.1)], [0.46, 0.33, 0.25, 0.22, 0.14], 7)
    k.tube([(0.2, 1.4, 0), (0.9, 2.0, 0.2), (1.6, 2.5, 0.3)], [0.17, 0.12, 0.05], 6)
    k.tube([(0.0, 1.9, 0.05), (-0.7, 2.4, -0.4), (-1.5, 2.7, -0.6)], [0.14, 0.11, 0.05], 6)
    k.tube([(-0.1, 2.0, 0.05), (0.1, 2.5, 0.8), (0.1, 2.8, 1.4)], [0.12, 0.09, 0.04], 6)
    for a in (0.2, 1.9, 3.3, 4.9):
        k.tube([(0.03, 0.16, 0), (math.cos(a) * 0.4, 0.04, math.sin(a) * 0.4), (math.cos(a) * 0.85, -0.18, math.sin(a) * 0.85)], [0.18, 0.13, 0.03], 5)
    k.done(col)
    crown("Tree4_Crown", [((0, 3.1, 0), (1.5, 0.7, 1.4)), ((1.5, 2.85, 0.3), (1.05, 0.55, 1.0)), ((-1.45, 3.0, -0.5), (1.1, 0.6, 1.0)), ((0.1, 3.0, 1.35), (1.05, 0.55, 0.9)), ((0.2, 3.05, -1.2), (1.0, 0.55, 0.85))])


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for m in ("RuinIsland", "RuinStone", "RuinWood", "RuinProps", "RuinBark", "RuinVine", "RuinCrown", "RuinThorn"):
        mat = bpy.data.materials.new(m)
        mat.use_nodes = True
        mat.use_backface_culling = m != "RuinVine"
    kit = bpy.data.collections.new("Kit")
    isl = bpy.data.collections.new("Islands")
    for c in (kit, isl):
        bpy.context.scene.collection.children.link(c)
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if "kit" not in only:
        for name in L.ISLANDS:
            island(isl, name)
    if "islands" not in only:
        wall_arch(kit); wall_window(kit); wall_broken(kit); wall_low(kit); rubble(kit); pillars(kit)
        flagstones(kit, "Flagstones_A", 7, 1.6); flagstones(kit, "Flagstones_B", 5, 1.2)
        cracked_slab(kit); gears(kit); small_props(kit); kitchen(kit); thorns(kit); hanging(kit); tree_parts(kit)
    os.makedirs(OUT, exist_ok=True)
    for c, fn in ((kit, "ruins_kit.glb"), (isl, "ruins_islands.glb")):
        if not c.objects:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        for o in c.objects:
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, fn), export_format="GLB", use_selection=True, export_yup=True, export_materials="EXPORT",
                                  export_image_format="NONE", export_vertex_color="NAME", export_vertex_color_name="Col", export_all_vertex_colors=False,
                                  export_normals=True, export_tangents=False, export_animations=False)


main()
