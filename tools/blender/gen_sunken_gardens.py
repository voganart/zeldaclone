# Sunken Gardens (level 2) kit generator: islands, lily pads, lotuses, greenhouse, ruins, plants.
# Usage:
#   blender.exe -b --factory-startup -P tools/blender/gen_sunken_gardens.py -- [--out DIR] [--layout PATH.json]
# Writes sunken_gardens_kit.glb, sunken_gardens_islands.glb and tools/blender/sunken_gardens.blend.
# Everything is authored in Godot axes (x right, y up, z to the viewer), see P().
# Vertex colour: kit = baked shade (rgb), islands = R path, G shade, B wet edge.
import bpy
import bmesh
import json
import math
import os
import random
import sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import gen_sunken_gardens_layout as layout

ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "environment", "sunken_gardens")
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
LAYOUT_JSON = argv[argv.index("--layout") + 1] if "--layout" in argv else None
if "--out" in argv:
    OUT = argv[argv.index("--out") + 1]
TAU = math.tau
R = random.Random(11)

# MasterTexture_v2.png cells: (column, row), 8 x 12 grid, cell about 51.8 px
C = dict(
    pad=(0, 1), pad_light=(4, 2), pad_mid=(7, 0), pad_dark=(0, 2), pad_under=(2, 7),
    pink=(4, 7), pink_light=(6, 7), pink_pale=(7, 7), pink_deep=(3, 7), yellow=(5, 8), gold=(4, 8),
    iron=(4, 5), iron_light=(5, 5), iron_dark=(1, 5), brown=(1, 1), brown_dark=(3, 0), soil=(2, 0),
    leaf=(0, 1), leaf_teal=(1, 2), leaf_dark=(0, 2), lime=(4, 2), olive=(7, 1), bright=(7, 0),
    husk=(2, 3), husk_dark=(0, 4), husk_pale=(6, 4), violet=(3, 10), cyan=(5, 9), cream=(5, 2), white=(7, 5),
    wood=(7, 2), orange=(5, 6),
)
MATS = ["GardenPalette", "GardenStone", "GardenGlass", "GardenIsland", "GardenFoliage", "GardenGlow", "GardenIvy"]


def P(x, y, z):
    return Vector((x, -z, y))


class Kit:
    """One output mesh; everything goes into the same bmesh."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.col = self.bm.loops.layers.float_color.new("Col")
        self.shade = lambda x, y, z: 1.0

    def face(self, pts, color, mat="GardenPalette", smooth=False, uvs=None):
        vs = [p if isinstance(p, bmesh.types.BMVert) else self.bm.verts.new(P(*p)) for p in pts]
        try:
            f = self.bm.faces.new(vs)
        except ValueError:
            return None
        self.paint([f], color, mat, smooth, uvs)
        return f

    def paint(self, faces, color, mat, smooth=False, uvs=None):
        c = C.get(color, (0, 0))
        uv = ((c[0] * 51.8 + 26) / 1024.0, 1.0 - (c[1] * 51.85 + 26) / 1024.0)
        for f in faces:
            f.material_index = MATS.index(mat)
            f.smooth = smooth
            for i, l in enumerate(f.loops):
                l[self.uv].uv = uvs[i] if uvs else uv
                co = l.vert.co
                s = max(0.0, min(1.0, self.shade(co.x, co.z, -co.y)))
                l[self.col] = (s, s, s, 1.0)

    def v(self, x, y, z):
        return self.bm.verts.new(P(x, y, z))

    def box(self, c, size, color, mat="GardenPalette", bevel=0.0, rot=(0, 0, 0), jitter=0.0):
        """rot: degrees about Godot x, y, z."""
        m = (Matrix.Translation(P(*c)) @ Matrix.Rotation(math.radians(rot[1]), 4, "Z")
             @ Matrix.Rotation(math.radians(rot[0]), 4, "X") @ Matrix.Rotation(-math.radians(rot[2]), 4, "Y")
             @ Matrix.Diagonal((size[0], size[2], size[1], 1)))
        vs = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)["verts"]
        if jitter:
            for v in vs:
                v.co += Vector([R.uniform(-jitter, jitter) for _ in range(3)])
        faces = {f for v in vs for f in v.link_faces}
        if bevel:
            es = {e for v in vs for e in v.link_edges}
            res = bmesh.ops.bevel(self.bm, geom=list(es), offset=bevel, segments=1, affect="EDGES", profile=0.5)
            faces = {f for f in faces if f.is_valid} | set(res["faces"]) | {f for v in res["verts"] for f in v.link_faces}
        self.paint(faces, color, mat)

    def lathe(self, prof, n, color, mat="GardenPalette", center=(0, 0, 0), smooth=True, cap=True, a0=0.0, colors=None, wob=0.0):
        """prof: [(radius, y)] from the bottom up."""
        rings = []
        for r, y in prof:
            rings.append([self.v(center[0] + math.cos(a0 + i / n * TAU) * r * (1 + (R.uniform(-wob, wob) if wob else 0)),
                                 center[1] + y, center[2] + math.sin(a0 + i / n * TAU) * r) for i in range(n)])
        for k in range(len(rings) - 1):
            for i in range(n):
                j = (i + 1) % n
                self.face([rings[k][j], rings[k][i], rings[k + 1][i], rings[k + 1][j]],
                          colors[k] if colors else color, mat, smooth)
        if cap:
            self.face(list(rings[-1])[::-1], colors[-1] if colors else color, mat)
        return rings

    def sweep(self, pts, w, h, color, mat="GardenPalette", side=None, smooth=False, taper=None):
        """Rectangular bar along points; side = constant 'width' axis (Godot)."""
        rings = []
        n = len(pts)
        for i, p in enumerate(pts):
            a, b = Vector(pts[max(i - 1, 0)]), Vector(pts[min(i + 1, n - 1)])
            t = (b - a).normalized()
            s = Vector(side) if side else (t.cross(Vector((0, 1, 0))) if abs(t.y) < 0.95 else Vector((1, 0, 0)))
            s = (s - t * s.dot(t)).normalized()
            u = s.cross(t).normalized()
            k = taper(i / (n - 1)) if taper else 1.0
            q = Vector(p)
            rings.append([self.v(*(q + s * (sx * w / 2 * k) + u * (sy * h / 2 * k)))
                          for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        for k in range(n - 1):
            for i in range(4):
                j = (i + 1) % 4
                self.face([rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]], color, mat, smooth)
        self.face(rings[0][::-1], color, mat)
        self.face(rings[-1], color, mat)

    def leaf(self, base, yaw, length, width, lift, droop, color, mat="GardenFoliage", segs=3, cup=0.0, tip=0.0, light=None, thick=False):
        """Leaf / petal: strip that rises by 'lift' and bends down by 'droop'. UV.y = 0 at the root, 1 at the tip."""
        dx, dz = math.cos(yaw), math.sin(yaw)
        rows = []
        for i in range(segs + 1):
            t = i / segs
            w = width * (math.sin(min(1.0, t * 1.15 + 0.12) * math.pi) ** 0.8 if t < 1 else tip) * 0.5
            d = length * t * (1 - 0.25 * lift * t)
            y = length * (lift * t - droop * t * t)
            cx, cy, cz = base[0] + dx * d, base[1] + y, base[2] + dz * d
            rows.append((self.v(cx - dz * w, cy + cup * w, cz + dx * w), self.v(cx, cy, cz),
                         self.v(cx + dz * w, cy + cup * w, cz - dx * w)))
        for i in range(segs):
            a, b = rows[i], rows[i + 1]
            col = light if light and i == segs - 1 else color
            self.face([a[1], a[0], b[0], b[1]], col, mat, True)
            self.face([a[2], a[1], b[1], b[2]], col, mat, True)

    def done(self, collection, weld=True):
        bm = self.bm
        if weld:
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(self.name)
        bm.to_mesh(me)
        bm.free()
        for m in MATS:
            me.materials.append(bpy.data.materials[m])
        used = sorted({p.material_index for p in me.polygons})
        remap = {o: i for i, o in enumerate(used)}
        idx = [remap[p.material_index] for p in me.polygons]
        me.materials.clear()
        for u in used:
            me.materials.append(bpy.data.materials[MATS[u]])
        me.polygons.foreach_set("material_index", idx)
        me.attributes.active_color_name = "Col"
        me.attributes.default_color_name = "Col"
        ob = bpy.data.objects.new(self.name, me)
        collection.objects.link(ob)
        me.calc_loop_triangles()
        STATS.append((self.name, len(me.loop_triangles)))
        return ob


STATS = []


def grad(y0, y1, lo=0.55, hi=1.0):
    return lambda x, y, z: lo + (hi - lo) * max(0.0, min(1.0, (y - y0) / (y1 - y0)))


# ------------------------------------------------------------------ water plants
def lily_pad(col, name, r, seed):
    """Top at y = 0, so the scene and the collider share the same level."""
    k = Kit(name)
    rnd = random.Random(seed)
    sectors = 11
    notch = 0.20
    span = TAU - notch * 2
    k.shade = lambda x, y, z: 0.62 + 0.38 * min(1.0, math.hypot(x, z) / r * 1.25)
    center = k.v(0, 0.0, 0)
    under = k.v(0, -0.2, 0)
    rows = []
    for i in range(sectors * 2 + 1):
        a = notch + span * i / (sectors * 2)
        wob = 1.0 + 0.018 * math.sin(a * 5 + seed)
        c, s = math.cos(a), math.sin(a)
        vein = i % 2 == 1
        rows.append([
            k.v(c * r * 0.42, 0.015 if vein else 0.0, s * r * 0.42),
            k.v(c * r * 0.86 * wob, 0.02 if vein else -0.01, s * r * 0.86 * wob),
            k.v(c * r * wob, 0.16 + 0.03 * math.sin(a * 3 + seed), s * r * wob),
            k.v(c * r * 0.985 * wob, -0.06, s * r * 0.985 * wob),
            k.v(c * r * 0.6, -0.17, s * r * 0.6)])
    for i in range(len(rows) - 1):
        a, b = rows[i], rows[i + 1]
        main = "pad" if (i // 2) % 2 == 0 else "pad"
        k.face([center, b[0], a[0]], main, smooth=True)
        k.face([a[0], b[0], b[1], a[1]], main, smooth=True)
        k.face([a[1], b[1], b[2], a[2]], "olive", smooth=True)
        k.face([a[2], b[2], b[3], a[3]], "pad_under", smooth=False)
        k.face([a[3], b[3], b[4], a[4]], "pad_dark", smooth=True)
        k.face([a[4], b[4], under], "pad_dark", smooth=True)
    for row in (rows[0], rows[-1]):
        pts = [center, row[0], row[1], row[2], row[3], row[4], under]
        k.face(pts if row is rows[-1] else pts[::-1], "olive")
    # raised veins
    for i in range(sectors):
        a = notch + span * (i + 0.5) / sectors
        c, s = math.cos(a), math.sin(a)
        w = 0.035 * r
        k.face([(c * r * 0.1, 0.03, s * r * 0.1), (c * r * 0.5 - s * w, 0.035, s * r * 0.5 + c * w),
                (c * r * 0.84, 0.035, s * r * 0.84), (c * r * 0.5 + s * w, 0.035, s * r * 0.5 - c * w)][::-1], "lime")
    k.done(col)


def lotus(col, name, r, open_, palette, petals=(9, 8, 6), husk=False):
    k = Kit(name)
    k.shade = lambda x, y, z: 0.6 + 0.4 * min(1.0, (math.hypot(x, z) / r + y / r) * 0.8)
    for ring, n in enumerate(petals):
        for i in range(n):
            a = (i + 0.5 * (ring % 2)) / n * TAU
            lift = (0.35 + ring * 0.55) * (1.6 - open_)
            ln = r * (1.0 - ring * 0.14)
            droop = 0.25 * open_ if not husk else R.uniform(0.35, 0.9)
            k.leaf((math.cos(a) * r * 0.10, 0.04 * r * ring, math.sin(a) * r * 0.10), a, ln, r * 0.58, lift, droop,
                   palette[min(ring, 2)], "GardenPalette", 4, 0.45, 0.0, light=palette[3])
    if not husk:
        k.lathe([(r * 0.10, 0), (r * 0.17, r * 0.24), (r * 0.15, r * 0.30)], 9, "yellow")
    k.done(col, weld=False)


def pad_cluster(col, name, n, seed, bloom=False):
    """Small floating leaves, decoration only."""
    k = Kit(name)
    rnd = random.Random(seed)
    placed = []
    while len(placed) < n:
        r = rnd.uniform(0.22, 0.5)
        x, z = rnd.uniform(-1.3, 1.3), rnd.uniform(-1.3, 1.3)
        if all(math.hypot(x - q[0], z - q[1]) > (r + q[2]) * 0.92 for q in placed):
            placed.append((x, z, r))
    for x, z, r in placed:
        a0 = rnd.uniform(0, TAU)
        col_ = rnd.choice(["pad", "olive", "leaf_dark", "pad"])
        c = k.v(x, 0.02, z)
        ring = [k.v(x + math.cos(a0 + 0.25 + i / 9 * (TAU - 0.5)) * r, 0.05, z + math.sin(a0 + 0.25 + i / 9 * (TAU - 0.5)) * r) for i in range(10)]
        for i in range(9):
            k.face([c, ring[i + 1], ring[i]], col_, smooth=True)
    if bloom:
        x, z, r = placed[0]
        for ring_, m in ((0, 7), (1, 5)):
            for i in range(m):
                a = (i + ring_ * 0.5) / m * TAU
                k.leaf((x, 0.06, z), a, 0.34 - ring_ * 0.08, 0.2, 0.5 + ring_ * 0.7, 0.2,
                       "pink_light" if ring_ == 0 else "pink", "GardenPalette", 2, 0.3, light="pink_pale")
        k.lathe([(0.03, 0.05), (0.06, 0.16)], 5, "yellow", center=(x, 0, z))
    k.done(col, weld=False)


def reeds(col, name, blades, tails, h, seed):
    k = Kit(name)
    rnd = random.Random(seed)
    k.shade = grad(0, h * 0.8, 0.45, 1.0)
    for i in range(blades):
        a = rnd.uniform(0, TAU)
        b = (rnd.uniform(-0.4, 0.4), 0, rnd.uniform(-0.4, 0.4))
        hh = h * rnd.uniform(0.6, 1.0)
        lean = rnd.uniform(0.12, 0.35)
        w = rnd.uniform(0.07, 0.11)
        c = rnd.choice(["leaf", "olive", "leaf", "leaf_teal"])
        px, pz = -math.sin(a) * w, math.cos(a) * w
        prev = None
        for s in range(4):
            t = s / 3
            d = lean * hh * t * t
            q = (b[0] + math.cos(a) * d, hh * (t - 0.12 * t * t), b[2] + math.sin(a) * d)
            f = (1 - t) * 0.85 + 0.15
            row = (k.v(q[0] - px * f, q[1], q[2] - pz * f), k.v(q[0] + px * f, q[1], q[2] + pz * f)) if s < 3 else (k.v(*q),)
            if prev:
                k.face([prev[0], prev[1], row[1], row[0]] if s < 3 else [prev[0], prev[1], row[0]], c, "GardenFoliage", True)
            prev = row
    for i in range(tails):
        x, z = rnd.uniform(-0.35, 0.35), rnd.uniform(-0.35, 0.35)
        hh = h * rnd.uniform(0.85, 1.12)
        lx, lz = rnd.uniform(-0.1, 0.1), rnd.uniform(-0.1, 0.1)
        k.sweep([(x, 0, z), (x + lx, hh, z + lz)], 0.035, 0.035, "olive", "GardenFoliage")
        k.lathe([(0.03, hh * 0.80), (0.085, hh * 0.82), (0.085, hh * 0.97), (0.03, hh * 0.99)], 6, "brown", "GardenFoliage", center=(x + lx * 0.9, 0, z + lz * 0.9))
    k.done(col, weld=False)


def tuft(col, name, n, h, seed, colors=("leaf", "olive", "bright")):
    k = Kit(name)
    rnd = random.Random(seed)
    k.shade = grad(0, h, 0.5, 1.0)
    for i in range(n):
        a = i / n * TAU + rnd.uniform(-0.4, 0.4)
        r0 = rnd.uniform(0.02, 0.16)
        hh, lean, w = h * rnd.uniform(0.65, 1.0), rnd.uniform(0.25, 0.6), rnd.uniform(0.035, 0.055)
        x, z = math.cos(a) * r0, math.sin(a) * r0
        px, pz = -math.sin(a) * w, math.cos(a) * w
        mx, mz = x + math.cos(a) * hh * lean * 0.35, z + math.sin(a) * hh * lean * 0.35
        a0, a1 = k.v(x - px, 0, z - pz), k.v(x + px, 0, z + pz)
        b0, b1 = k.v(mx - px * 0.75, hh * 0.55, mz - pz * 0.75), k.v(mx + px * 0.75, hh * 0.55, mz + pz * 0.75)
        c = rnd.choice(colors)
        k.face([a0, a1, b1, b0], c, "GardenFoliage", True)
        k.face([b0, b1, (x + math.cos(a) * hh * lean, hh, z + math.sin(a) * hh * lean)], c, "GardenFoliage", True)
    k.done(col, weld=False)


def big_leaf(col, name, n, r, colors, seed):
    k = Kit(name)
    rnd = random.Random(seed)
    k.shade = lambda x, y, z: 0.45 + 0.55 * min(1.0, math.hypot(x, z) / r + y / r * 0.5)
    for i in range(n):
        a = i / n * TAU + rnd.uniform(-0.25, 0.25)
        k.leaf((0, 0, 0), a, r * rnd.uniform(0.8, 1.1), r * 0.42, rnd.uniform(0.7, 1.2), rnd.uniform(0.35, 0.7), rnd.choice(colors), cup=0.35, segs=4)
    k.done(col, weld=False)


def flowers(col, name, n, colors, seed):
    k = Kit(name)
    rnd = random.Random(seed)
    for i in range(n):
        x, z, h = rnd.uniform(-0.45, 0.45), rnd.uniform(-0.45, 0.45), rnd.uniform(0.28, 0.5)
        k.face([(x - 0.015, 0, z), (x + 0.015, 0, z), (x, h, z)], "leaf", "GardenFoliage", True)
        c = rnd.choice(colors)
        for p in range(5):
            a = p / 5 * TAU
            k.leaf((x, h, z), a, 0.12, 0.10, 0.45, 0.2, c, segs=1, tip=0.6)
        k.lathe([(0.03, h), (0.028, h + 0.035)], 5, "gold", "GardenFoliage", center=(x, 0, z))
    k.done(col, weld=False)


def ivy_leaf(k, base, d, n, size, color):
    """Pointed six-vertex leaf folded along the midrib; the base sits on the vine."""
    b, d, n = Vector(base), Vector(d).normalized(), Vector(n).normalized()
    d = (d - n * d.dot(n) + n * 0.28).normalized()
    s = d.cross(n).normalized()
    tip = b + d * size - n * size * 0.10
    for sg, lit in ((-1, 0.78), (1, 1.0)):
        k.shade = lambda *a, v=lit: v
        q1 = b + d * size * 0.22 + s * sg * size * 0.40 + n * size * 0.14
        q2 = b + d * size * 0.62 + s * sg * size * 0.27 + n * size * 0.10
        q = [b, q1, q2, tip]
        k.face([tuple(v) for v in (q if sg > 0 else q[::-1])], color, "GardenIvy")


def vine(k, pts, nrm, rnd, size=0.36, step=0.17, width=0.085, tip=0.45):
    """Woody stem along pts (on a surface, nrm(p) = its normal) with alternating leaves."""
    v = [Vector(p) for p in pts]
    v = [v[0] * 2 - v[1]] + v + [v[-1] * 2 - v[-2]]
    line = []
    for i in range(1, len(v) - 2):
        m = max(2, round((v[i + 1] - v[i]).length / 0.28))
        for j in range(m):
            t = j / m
            line.append(0.5 * (2 * v[i] + (v[i + 1] - v[i - 1]) * t + (2 * v[i - 1] - 5 * v[i] + 4 * v[i + 1] - v[i + 2]) * t * t
                               + (3 * v[i] - v[i - 1] - 3 * v[i + 1] + v[i + 2]) * t ** 3))
    line.append(v[-2])
    k.shade = lambda *a: 0.8
    k.sweep([tuple(q) for q in line], width, width, "wood", "GardenPalette", taper=lambda t: 1.0 - 0.6 * t)
    total, walked, nxt, sg = sum((q - r).length for q, r in zip(line, line[1:])), 0.0, 0.12, 1
    for q, r in zip(line, line[1:]):
        seg = (r - q).length
        while nxt <= walked + seg:
            c, t = q.lerp(r, (nxt - walked) / seg), (r - q).normalized()
            n = Vector(nrm(c))
            side = t.cross(n).normalized() * sg
            u = nxt / total
            ivy_leaf(k, c + n * 0.02, side + t * rnd.uniform(0.1, 0.6) + Vector((0, -0.45, 0)), n, size * (1 - (1 - tip) * u) * rnd.uniform(0.85, 1.2),
                     rnd.choice(["leaf", "leaf", "leaf_dark", "leaf_teal", "bright"]))
            sg, nxt = -sg, nxt + step
        walked += seg
    c, t = line[-1], (line[-1] - line[-2])
    ivy_leaf(k, c, t, nrm(c), size * tip * 1.1, "bright")


def ivy_column(col):
    """Vine spiralling up Column_Full, same origin as the column."""
    k = Kit("Ivy_A")
    rnd = random.Random(7)
    radial = lambda c: (c[0], 0, c[2])
    for a0, turns, y0, y1, size in ((0.4, 1.35, 0.42, 3.75, 0.40), (2.6, 0.8, 0.42, 2.3, 0.34)):
        pts = []
        for i in range(13):
            t = i / 12
            y = y0 + (y1 - y0) * t
            r = max(0.55 - 0.02 * y, 0.69 - 0.9 * (y - 0.4))
            a = a0 + turns * math.tau * t
            pts.append((math.cos(a) * r, y, math.sin(a) * r))
        vine(k, pts, radial, rnd, size, 0.19)
    k.done(col, weld=False)


def ivy_arch(col):
    """Vines on Stone_Arch, same origin; they stop before the missing block (40..60 degrees)."""
    k = Kit("Ivy_B")
    rnd = random.Random(8)

    def ring(deg, r, z):
        a = math.radians(deg)
        return (math.cos(a) * r, 3.2 + math.sin(a) * r * 0.95, z)

    def leg(sx, sz):
        return [(sx * 2.62, 0.02, sz * 0.72), (sx * 2.5, 0.5, sz * 0.71), (sx * 2.3, 0.66, sz * 0.56), (sx * 2.0, 1.35, sz * 0.56), (sx * 2.38, 2.1, sz * 0.56),
                (sx * 2.2, 2.8, sz * 0.56), (sx * 2.2, 2.98, sz * 0.66), (sx * 2.2, 3.22, sz * 0.66)]
    for sz in (1, -1):
        face = lambda c, z=sz: (0, 0, z)
        vine(k, leg(-1, sz) + [ring(165, 2.2, sz * 0.52), ring(148, 1.95, sz * 0.51), ring(130, 2.25, sz * 0.51), ring(112, 2.0, sz * 0.52), ring(97, 2.2, sz * 0.57), ring(86, 2.1, sz * 0.57)],
             face, rnd, 0.44, 0.20, 0.10)
        vine(k, leg(1, sz)[:6], face, rnd, 0.40, 0.20, 0.09)
        # strands rooted in the underside of the vault
        for deg, ln in ((128, 1.05), (104, 0.7)) if sz > 0 else ((116, 0.85),):
            x, y, _ = ring(deg, 1.72, 0)
            z = sz * 0.2
            vine(k, [(x, y, z), (x + 0.03, y - ln * 0.35, z + 0.03), (x - 0.04, y - ln * 0.7, z), (x, y - ln, z + 0.02)], face, rnd, 0.32, 0.15, 0.06)
    k.done(col, weld=False)


# ------------------------------------------------------------------ stone
def planter_box(col):
    k = Kit("Planter_Box")
    k.shade = grad(0, 0.5, 0.6, 1.0)
    L, W, H = 3.6, 1.5, 0.75
    S = "GardenStone"
    k.box((0, 0.12, 0), (L + 0.24, 0.24, W + 0.24), "husk", S, 0.06)
    for sx in (-1, 1):
        k.box((sx * (L / 2 - 0.14), H / 2 + 0.1, 0), (0.28, H, W), "husk", S, 0.05)
        k.box((0, H / 2 + 0.1, sx * (W / 2 - 0.14)), (L - 0.56, H - 0.06, 0.28), "husk", S, 0.04)
    k.shade = lambda *a: 0.75
    k.box((0, 0.42, 0), (L - 0.5, 0.6, W - 0.5), "soil")
    k.done(col)


def planter_urn(col):
    k = Kit("Planter_Urn")
    k.shade = grad(0, 0.7, 0.6, 1.0)
    k.lathe([(0.5, 0), (0.5, 0.16), (0.3, 0.26), (0.34, 0.4), (0.72, 0.75), (0.84, 1.02), (0.95, 1.06), (0.95, 1.2), (0.76, 1.2), (0.72, 1.06)],
            10, "husk", "GardenStone", smooth=False, cap=False)
    k.shade = lambda *a: 0.75
    k.lathe([(0.75, 1.0), (0.72, 1.08)], 10, "soil")
    k.done(col)


def column(col, name, h, broken, seed):
    k = Kit(name)
    rnd = random.Random(seed)
    k.shade = grad(0, 1.6, 0.62, 1.0)
    S = "GardenStone"
    k.box((0, 0.2, 0), (1.5, 0.4, 1.5), "husk", S, 0.08)
    k.lathe([(0.62, 0.4), (0.62, 0.55), (0.5, 0.68)], 10, "husk", S, smooth=False)
    y, drum = 0.66, (h - 0.66 - (0 if broken else 0.75)) / max(2, round(h / 1.2))
    top = h if broken else h - 0.75
    while y < top - 0.05:
        r0, r1 = 0.5 - 0.02 * y, 0.5 - 0.02 * (y + drum)
        ox, oz = rnd.uniform(-0.035, 0.035), rnd.uniform(-0.035, 0.035)
        k.lathe([(r0 - 0.05, y), (r0, y + 0.05), (r1, y + drum - 0.05), (r1 - 0.05, y + drum)], 10, "husk", S, center=(ox, 0, oz), smooth=False, a0=rnd.uniform(0, 0.4))
        y += drum
    if broken:
        k.box((0.05, y + 0.08, -0.05), (0.62, 0.42, 0.55), "husk", S, 0.12, (18, 25, 14), 0.06)
    else:
        k.lathe([(0.42, y), (0.62, y + 0.28)], 10, "husk", S, smooth=False)
        k.box((0, y + 0.5, 0), (1.45, 0.44, 1.45), "husk", S, 0.08)
    k.done(col)


def arch(col):
    """Ruined garden arch, opening 3 m wide along X."""
    k = Kit("Stone_Arch")
    k.shade = grad(0, 2.0, 0.6, 1.0)
    S = "GardenStone"
    rnd = random.Random(5)
    for sx in (-1, 1):
        k.box((sx * 2.15, 0.25, 0), (1.35, 0.5, 1.35), "husk", S, 0.08)
        y = 0.5
        for i in range(3):
            h = 0.82
            k.box((sx * 2.15 + rnd.uniform(-0.04, 0.04), y + h / 2, 0), (1.05, h - 0.02, 1.05), "husk", S, 0.07, (0, rnd.uniform(-3, 3), 0))
            y += h
        k.box((sx * 2.15, y + 0.14, 0), (1.3, 0.28, 1.25), "husk", S, 0.06)
    n = 9
    for i in range(n):
        a = math.pi * (i + 0.5) / n
        if i == 2:
            continue
        rr = 2.12
        big = 0.12 if i == n // 2 else 0.0
        k.box((math.cos(a) * rr, 3.2 + math.sin(a) * rr * 0.95, 0), (0.95 + big, 0.70, 0.95 + big), "husk", S, 0.07, (0, 0, math.degrees(a)))
    k.box((3.4, 0.28, 0.9), (0.95, 0.7, 0.9), "husk", S, 0.08, (12, 35, 20))
    k.done(col)


def pier(col):
    """Broken bridge half: goes from x = 0 (island) to x = PIER_LEN, deck top at y = 0."""
    k = Kit("Bridge_Pier")
    k.shade = grad(-1.8, -0.2, 0.55, 1.0)
    S = "GardenStone"
    rnd = random.Random(9)
    L = layout.PIER_LEN
    n = 4
    for i in range(n):
        x0 = L * i / n
        for j in range(3):
            w = 0.95
            ln = L / n - 0.03
            k.box((x0 + ln / 2, -0.19, (j - 1) * w), (ln, 0.38, w - 0.03), "husk", S, 0.045, (0, 0, 0))
    k.box((L / 2, -0.5, 0), (L - 0.3, 0.3, 2.5), "husk", S, 0.05)
    for i, x in enumerate((0.45, 1.5, 2.55)):
        for sz in (-1, 1):
            if i == 2 and sz == 1:
                continue
            k.box((x, 0.24, sz * 1.36), (0.95, 0.5 + rnd.uniform(-0.04, 0.05), 0.34), "husk", S, 0.07, (0, rnd.uniform(-3, 3), 0))
    k.box((L - 1.1, -2.6, 0), (1.3, 4.0, 2.1), "husk", S, 0.12)
    k.box((L - 1.1, -0.85, 0), (1.7, 0.5, 2.5), "husk", S, 0.1)
    k.done(col)


def dais(col):
    k = Kit("Boss_Dais")
    k.shade = lambda x, y, z: 0.75 + 0.25 * min(1.0, math.hypot(x, z) / 4)
    S = "GardenStone"
    k.lathe([(6.3, -0.4), (6.2, 0.0), (5.5, 0.22), (5.4, 0.22)], 28, "husk", S, smooth=False, cap=False)
    k.lathe([(5.4, 0.22), (4.9, 0.18), (4.8, 0.18)], 28, "iron_dark", smooth=False, cap=False)
    k.lathe([(4.8, 0.18), (4.3, 0.24), (1.6, 0.24)], 28, "husk", S, smooth=False, cap=False)
    k.lathe([(1.6, 0.24), (1.45, 0.20), (1.4, 0.20)], 28, "iron_dark", smooth=False)
    for i in range(8):
        a = i / 8 * TAU
        c, s = math.cos(a), math.sin(a)
        w = 0.42
        k.face([(c * 1.75, 0.255, s * 1.75), (c * 2.9 - s * w, 0.255, s * 2.9 + c * w), (c * 4.1, 0.255, s * 4.1), (c * 2.9 + s * w, 0.255, s * 2.9 - c * w)][::-1], "iron")
    k.done(col)


# ------------------------------------------------------------------ greenhouse
GW, GSPRING, GRISE, GL = 7.0, 2.6, 3.2, 4.0


def gh_pt(t):
    """t: 0..1 along the section from the left sill to the right one."""
    x = -math.cos(t * math.pi)
    # vertical wall below the spring line, elliptical vault above
    return (x * GW / 2, GSPRING + math.sin(t * math.pi) * GRISE)


def gh_profile():
    return [(-GW / 2, 0.7)] + [gh_pt(i / 8) for i in range(9)] + [(GW / 2, 0.7)]


def gh_bay(col):
    """Greenhouse bay: ribs at z = 0, bay continues to z = GL."""
    k = Kit("GH_Rib")
    prof = gh_profile()
    k.shade = grad(0.5, 4.5, 0.65, 1.0)
    k.sweep([(x, y, 0) for x, y in prof], 0.20, 0.24, "iron", side=(0, 0, 1))
    for sx in (-1, 1):
        k.box((sx * GW / 2, GSPRING, 0), (0.42, 0.22, 0.36), "iron_light", bevel=0.05)
    k.box((0, GSPRING + GRISE + 0.16, 0), (0.34, 0.34, 0.34), "gold", bevel=0.1)
    k.done(col)

    k = Kit("GH_Frame")
    k.shade = grad(0.5, 4.5, 0.65, 1.0)
    for i in (1, 3, 5, 7, 9):
        x, y = prof[i]
        w = 0.17 if i in (1, 5, 9) else 0.11
        k.sweep([(x, y, 0), (x, y, GL)], w, w, "iron_light" if i == 5 else "iron", side=(1, 0, 0))
    mid = [(x, y, GL / 2) for x, y in prof]
    k.sweep(mid, 0.10, 0.12, "iron", side=(0, 0, 1))
    k.done(col)

    k = Kit("GH_Frame_Broken")
    k.shade = grad(0.5, 4.5, 0.65, 1.0)
    for i, z1 in ((1, GL), (3, GL), (5, GL * 0.55), (7, GL * 0.3), (9, GL)):
        x, y = prof[i]
        k.sweep([(x, y, 0), (x, y, z1 * 0.8), (x, y - (0 if z1 == GL else 0.35), z1)], 0.14, 0.14, "iron", side=(1, 0, 0))
    k.sweep(mid[:5] + [(mid[5][0] - 0.3, mid[5][1] - 0.35, mid[5][2] + 0.2)], 0.10, 0.12, "iron", side=(0, 0, 1))
    k.done(col)

    k = Kit("GH_Sill")
    k.shade = grad(0, 0.6, 0.6, 1.0)
    for sx in (-1, 1):
        for j in range(3):
            k.box((sx * GW / 2, 0.33, GL * (j + 0.5) / 3), (0.6, 0.66, GL / 3 - 0.03), "husk", "GardenStone", 0.05)
        k.box((sx * GW / 2, 0.70, GL / 2), (0.44, 0.1, GL), "iron_dark")
    k.done(col)

    for name, keep, seed in (("GH_Glass", 0.86, 1), ("GH_Glass_Broken", 0.42, 2)):
        k = Kit(name)
        rnd = random.Random(seed)
        for i in range(len(prof) - 1):
            for j in range(2):
                a, b = prof[i], prof[i + 1]
                z0, z1 = GL * j / 2 + 0.07, GL * (j + 1) / 2 - 0.07
                q = [(a[0], a[1], z0), (a[0], a[1], z1), (b[0], b[1], z1), (b[0], b[1], z0)]
                glass_pane(k, q, rnd, keep)
        k.done(col, weld=False)

    # end wall: half-open front with a doorway
    k = Kit("GH_Front")
    k.shade = grad(0.5, 4.5, 0.65, 1.0)
    for x in (-1.5, 1.5):
        k.box((x, 1.75, 0), (0.2, 3.5, 0.2), "iron", bevel=0.03)
        k.box((x * 1.75, 0.33, 0), (1.75, 0.66, 0.5), "husk", "GardenStone", 0.05)
    k.sweep([(-GW / 2 + 0.1, 3.4, 0), (GW / 2 - 0.1, 3.4, 0)], 0.16, 0.16, "iron", side=(0, 0, 1))
    for x in (-1.5, 0, 1.5):
        top = GSPRING + GRISE * math.sqrt(max(0, 1 - (x / (GW / 2)) ** 2))
        k.sweep([(x, 3.4, 0), (x * 0.9, top, 0)], 0.11, 0.11, "iron", side=(0, 0, 1))
    k.done(col)


def glass_pane(k, q, rnd, keep):
    roll = rnd.random()
    if roll < keep:
        k.face(q, "white", "GardenGlass", uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
    elif roll < keep + (1 - keep) * 0.55:
        c = rnd.randrange(4)
        v = [Vector(p) for p in q]
        o, e0, e1 = v[c], v[(c + 1) % 4], v[(c - 1) % 4]
        k.face([o, o.lerp(e0, rnd.uniform(0.5, 0.95)), o.lerp((e0 + e1) / 2, rnd.uniform(0.35, 0.6)), o.lerp(e1, rnd.uniform(0.3, 0.8))],
               "white", "GardenGlass", uvs=[(0, 0), (1, 0), (0.5, 0.5), (0, 1)])


def conservatory(col):
    """Landmark: twelve-sided dome, open to +Z. Origin on the floor in the centre."""
    n, rad, wall = 12, 9.0, 8.0
    k = Kit("Conservatory_Frame")
    k.shade = grad(0, 14, 0.62, 1.0)
    ang = [math.pi / 2 + (i + 0.5) / n * TAU for i in range(n)]   # opening is centred on +Z

    def pt(a, r, y):
        return (math.cos(a) * r, y, math.sin(a) * r)

    dome = [(rad, wall), (rad * 0.965, wall + 2.4), (rad * 0.86, wall + 4.7), (rad * 0.68, wall + 6.8), (rad * 0.43, wall + 8.4), (1.5, wall + 9.2)]
    broken = {3, 4}
    for i, a in enumerate(ang):
        if i not in (0, n - 1):      # the two front posts are replaced by the portal
            k.sweep([pt(a, rad, 0.0), pt(a, rad, wall)], 0.55, 0.55, "iron")
            k.box(pt(a, rad, 0.45), (0.95, 0.9, 0.95), "husk", "GardenStone", 0.08, (0, -math.degrees(a), 0))
        k.box(pt(a, rad, wall), (0.85, 0.4, 0.85), "gold", bevel=0.08, rot=(0, -math.degrees(a), 0))
        pts = [pt(a, r, y) for r, y in dome]
        if i in broken:
            pts = pts[:3]
            pts[-1] = pt(a + 0.10, rad * 0.92, wall + 4.1)
        k.sweep(pts, 0.34, 0.40, "iron", side=(-math.sin(a), 0, math.cos(a)))

    def ring(r, y, w, h, color, skip=(), y_off=0.0):
        for i in range(n):
            if i in skip:
                continue
            k.sweep([pt(ang[i], r, y), pt(ang[(i + 1) % n], r, y)], w, h, color, side=None)

    front = {n - 1, 0, n - 2}   # sectors around the +Z opening
    ring(rad, wall, 0.45, 0.5, "iron_light")
    ring(rad, wall * 0.62, 0.22, 0.22, "iron", front)
    ring(dome[1][0], dome[1][1], 0.2, 0.2, "iron", {3})
    ring(dome[2][0], dome[2][1], 0.2, 0.2, "iron", {2, 3, 4})
    ring(dome[3][0], dome[3][1], 0.2, 0.2, "iron", {2, 3, 4})
    ring(dome[4][0], dome[4][1], 0.24, 0.24, "iron_light", {3})
    # lantern
    y0 = dome[-1][1]
    k.lathe([(1.7, y0 - 0.15), (1.7, y0 + 0.2), (1.45, y0 + 0.25)], n, "iron_light", smooth=False)
    for i in range(6):
        a = i / 6 * TAU
        k.sweep([pt(a, 1.35, y0 + 0.2), pt(a, 1.35, y0 + 2.0)], 0.2, 0.2, "iron")
    k.lathe([(1.7, y0 + 1.95), (1.75, y0 + 2.2), (1.2, y0 + 3.0), (0.35, y0 + 3.9), (0.18, y0 + 4.2)], n, "iron_dark", smooth=False)
    k.lathe([(0.12, y0 + 4.1), (0.5, y0 + 4.5), (0.5, y0 + 4.8), (0.12, y0 + 5.2), (0.02, y0 + 6.6)], 8, "gold")
    # portal over the opening
    pz = rad * 0.97
    k.sweep([(4.4, 0.0, pz)] + [(math.cos(math.pi * t) * 4.4, 4.4 + math.sin(math.pi * t) * 3.3, pz) for t in [i / 12 for i in range(13)]] + [(-4.4, 0.0, pz)],
            0.45, 0.5, "iron_light", side=(0, 0, 1))
    for sx in (-1, 1):
        k.box((sx * 4.4, 0.45, pz), (1.0, 0.9, 1.0), "husk", "GardenStone", 0.08)
        k.box((sx * 4.4, 4.4, pz), (0.75, 0.3, 0.75), "gold", bevel=0.08)
    k.lathe([(0.1, 7.75), (0.42, 8.1), (0.42, 8.4), (0.1, 8.8)], 8, "gold", center=(0, 0, pz + 0.1))
    k.done(col)

    k = Kit("Conservatory_Sill")
    k.shade = grad(0, 0.9, 0.6, 1.0)
    for i in range(n):
        if i in front or i in {2, 8}:       # front and the passages to the wings
            continue
        a, b = Vector(pt(ang[i], rad, 0)), Vector(pt(ang[(i + 1) % n], rad, 0))
        m, d = (a + b) / 2, b - a
        k.box((m.x, 0.45, m.z), (d.length - 0.9, 0.9, 0.6), "husk", "GardenStone", 0.07, (0, -math.degrees(math.atan2(d.z, d.x)), 0))
    k.done(col)

    k = Kit("Conservatory_Glass")
    rnd = random.Random(21)
    for i in range(n):
        a, b = ang[i] + 0.03, ang[(i + 1) % n] + (TAU if i == n - 1 else 0) - 0.03
        m = (a + b) / 2
        rows = [(rad, 0.95), (rad, wall * 0.62), (rad, wall - 0.25)] + dome[1:]
        for j in range(len(rows) - 1):
            if i in front and j < 2:
                continue
            if i in {2, 8} and j < 1:
                continue
            for h0, h1 in ((a, m), (m, b)):
                rm = math.cos((b - a) / 2)
                (r0, y0_), (r1, y1_) = rows[j], rows[j + 1]
                f0, f1 = (1, rm) if h0 == a else (rm, 1)
                q = [pt(h0, r0 * f0, y0_), pt(h1, r0 * f1, y0_), pt(h1, r1 * f1, y1_), pt(h0, r1 * f0, y1_)]
                glass_pane(k, q[::-1], rnd, 0.12 if i in (2, 3, 4) else 0.68)
    k.done(col, weld=False)


def heart(col):
    """The withered giant: a drained lotus the size of a house, last sparks inside."""
    k = Kit("Withered_Heart")
    k.shade = lambda x, y, z: 0.45 + 0.55 * min(1.0, (math.hypot(x, z) + y) / 6.0)
    # stalk and roots
    pts = [(0, -0.4, 0), (0.25, 1.2, 0.1), (-0.15, 2.6, 0.25), (0.1, 3.9, 0.55)]
    rings = []
    for (x, y, z), r in zip(pts, (1.15, 0.72, 0.6, 0.85)):
        rings.append([k.v(x + math.cos(i / 8 * TAU) * r, y, z + math.sin(i / 8 * TAU) * r) for i in range(8)])
    for a, b in zip(rings, rings[1:]):
        for i in range(8):
            j = (i + 1) % 8
            k.face([a[j], a[i], b[i], b[j]], "husk_dark", smooth=False)
    for i in range(7):
        a = i / 7 * TAU + 0.3
        ln = 3.0 + (i % 3) * 0.8
        c, s = math.cos(a), math.sin(a)
        k.sweep([(c * 0.7, 0.9, s * 0.7), (c * ln * 0.45, 0.55, s * ln * 0.45), (c * ln * 0.8 - s * 0.4, 0.15, s * ln * 0.8 + c * 0.4), (c * ln - s * 0.3, -0.3, s * ln + c * 0.3)],
                0.62, 0.55, "husk_dark", taper=lambda t: 1.0 - 0.7 * t)
    top = pts[-1]
    for ringi, (m, ln, lift, droop, c0, c1) in enumerate(((8, 4.2, 0.55, 1.15, "husk", "husk_dark"), (7, 3.4, 1.2, 0.75, "husk_pale", "husk"), (5, 2.5, 2.1, 0.55, "husk", "violet"))):
        for i in range(m):
            a = (i + ringi * 0.4) / m * TAU
            k.leaf((top[0] + math.cos(a) * 0.45, top[1] + 0.1, top[2] + math.sin(a) * 0.45), a, ln * R.uniform(0.85, 1.05), ln * 0.55, lift, droop * R.uniform(0.8, 1.15),
                   c0, "GardenPalette", 5, 0.4, light=c1)
    k.shade = lambda *a: 1.0
    k.lathe([(0.35, top[1] + 0.2), (0.75, top[1] + 0.8), (0.6, top[1] + 1.4), (0.1, top[1] + 1.7)], 7, "cyan", "GardenGlow", center=(top[0], 0, top[2]), smooth=False)
    k.done(col, weld=False)


# ------------------------------------------------------------------ islands
def island(col, name, links):
    k = Kit("Island_" + name)
    bm = k.bm
    n = layout.SEGMENTS.get(name, 72)
    seed = layout.ISLANDS[name]["seed"]
    rim = layout.outline(name, n)
    size = max(layout.ISLANDS[name]["rx"], layout.ISLANDS[name]["rz"])
    steps = max(4, int(size / 1.7))
    fr = [i / steps for i in range(1, steps)] + [0.965, 1.0]
    h = layout.height

    def pathmask(x, z):
        w = 0.0
        hub = (0.0, 7.0) if name == "Arena" else (0.0, 0.0)
        for lx, lz in links + ([(0.0, -8.0), (18.0, 7.0)] if name == "Arena" else []):
            d = layout._seg_dist((x, z), hub, (lx, lz))
            wob = 0.5 * math.sin(x * 1.1 + z * 0.7 + seed)
            w = max(w, 1.0 - max(0.0, min(1.0, (d + wob * 0.6 - 0.7) / 1.3)))
        return w

    # rings: (verts, colour callback)
    rings = []
    for f in fr:
        ring = []
        for x, z in rim:
            y = h(name, x * f, z * f)
            if f == 1.0:
                y -= 0.10
            ring.append((k.v(x * f, y, z * f), (pathmask(x * f, z * f), 1.0, 0.0)))
        rings.append(ring)
    ledge = [(-0.42, 0.10, 0.75), (-0.62, -0.06, 0.55), (None, 0.22, 0.55), (-0.45, 0.45, 0.45), (-1.4, 1.1, 0.4), (-3.6, 2.6, 0.35), (-6.5, 5.0, 0.3)]
    for li, (yy, off, sh) in enumerate(ledge):
        ring = []
        for i, (x, z) in enumerate(rim):
            top = h(name, x, z)
            # wide stone facets instead of noise per vertex
            facet = layout._hash(math.floor(i / 3) + seed * 13.0)
            facet2 = layout._hash(math.floor((i + 1) / 4) + seed * 5.0 + li)
            r = math.hypot(x, z)
            o = off + (facet - 0.5) * (0.0 if li == 0 else 0.28) + (facet2 - 0.5) * (0.35 if li > 3 else 0.1)
            y = (top + yy) if li < 2 else (0.12 if yy is None else yy)
            if li == 1:
                y -= facet2 * 0.15
            ring.append((k.v(x * (r + o) / r, y, z * (r + o) / r), (0.0, sh, 1.0)))
        rings.append(ring)
    cv = k.v(0, h(name, 0, 0), 0)
    data = {cv: (1.0 if links else 0.0, 1.0, 0.0)}
    for ring in rings:
        for v, c in ring:
            data[v] = c
    nt = len(fr)

    def add(vs, smooth):
        f = bm.faces.new(vs)
        f.smooth = smooth
        f.material_index = MATS.index("GardenIsland")
        for l in f.loops:
            l[k.uv].uv = (l.vert.co.x * 0.1, l.vert.co.y * 0.1)
            l[k.col] = (*data[l.vert], 1.0)

    for i in range(n):
        j = (i + 1) % n
        add([cv, rings[0][j][0], rings[0][i][0]], True)
        for q in range(len(rings) - 1):
            a, b = rings[q], rings[q + 1]
            add([a[i][0], a[j][0], b[j][0], b[i][0]], q < nt)
    bm.normal_update()
    if cv.normal.z < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    ob = k.done(col, weld=False)
    return ob


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for m in MATS:
        mat = bpy.data.materials.new(m)
        mat.use_nodes = True
        if m != "GardenGlass":
            nt = mat.node_tree
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = bpy.data.images.load(os.path.join(ROOT, "assets", "_master", "MasterTexture_v2.png"), check_existing=True)
            tex.interpolation = "Closest"
            nt.links.new(tex.outputs[0], nt.nodes["Principled BSDF"].inputs["Base Color"])
        mat.use_backface_culling = m in ("GardenStone", "GardenIsland")
    kit = bpy.data.collections.new("Kit")
    isl = bpy.data.collections.new("Islands")
    for c in (kit, isl):
        bpy.context.scene.collection.children.link(c)

    for s, r in layout.PAD_R.items():
        lily_pad(kit, "LilyPad_" + s, r, ord(s))
    lotus(kit, "Lotus_Open", 1.0, 1.0, ("pink_light", "pink", "pink_deep", "pink_pale"))
    lotus(kit, "Lotus_Giant", 1.7, 0.75, ("pink_pale", "pink_light", "pink", "white"))
    lotus(kit, "Lotus_Bud", 0.6, 0.05, ("pink", "pink_deep", "pink_deep", "pink_light"), (5, 4))
    pad_cluster(kit, "PadCluster_A", 6, 1)
    pad_cluster(kit, "PadCluster_B", 4, 2, True)
    reeds(kit, "Reeds_A", 9, 3, 2.3, 1)
    reeds(kit, "Reeds_B", 11, 0, 1.7, 2)
    tuft(kit, "Grass_A", 7, 0.42, 1)
    tuft(kit, "Grass_B", 9, 0.62, 2, ("leaf", "leaf_teal", "olive"))
    big_leaf(kit, "BigLeaf_A", 7, 1.0, ("leaf", "leaf_teal", "leaf_dark"), 3)
    big_leaf(kit, "BigLeaf_B", 6, 0.7, ("pink_deep", "pad_under", "leaf_dark"), 4)
    flowers(kit, "Flowers_Pink", 7, ("pink", "pink_light", "pink_pale"), 5)
    flowers(kit, "Flowers_White", 7, ("white", "cream", "yellow"), 6)
    ivy_column(kit)
    ivy_arch(kit)
    planter_box(kit)
    planter_urn(kit)
    column(kit, "Column_Full", 4.6, False, 1)
    column(kit, "Column_Broken", 2.3, True, 2)
    arch(kit)
    pier(kit)
    dais(kit)
    gh_bay(kit)
    conservatory(kit)
    heart(kit)

    L = layout.solve()
    if LAYOUT_JSON:
        json.dump(L, open(LAYOUT_JSON, "w"))
    for name in layout.ISLANDS:
        island(isl, name, L["links"][name])
    for s in STATS:
        print("TRIS %-22s %d" % s)

    os.makedirs(OUT, exist_ok=True)
    for c, fn in ((kit, "sunken_gardens_kit.glb"), (isl, "sunken_gardens_islands.glb")):
        bpy.ops.object.select_all(action="DESELECT")
        for o in c.objects:
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, fn), export_format="GLB", use_selection=True, export_yup=True,
                                  export_materials="EXPORT", export_image_format="NONE", export_vertex_color="NAME", export_vertex_color_name="Col",
                                  export_all_vertex_colors=False, export_normals=True, export_tangents=False, export_animations=False)
    # spread out for editing
    x = 0.0
    for o in kit.objects:
        w = max(o.dimensions.x, 1.0)
        o.location.x = x + w / 2
        x += w + 1.0
    for name, o in zip(layout.ISLANDS, isl.objects):
        c = L["centers"][name]
        o.location = (c[0], -c[1] + 160, 0)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "sunken_gardens.blend"), compress=True)


main()
