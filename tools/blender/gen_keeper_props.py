# Keeper props generator: memory shrine, level gate, slam seal, portal rune circle.
# Usage:
#   blender.exe -b --factory-startup -P tools/blender/gen_keeper_props.py
# Writes assets/models/interactive/keeper_props/keeper_props.glb and tools/blender/keeper_props.blend.
# Everything is authored in Godot axes (x right, y up, z to the viewer), see P().
# KeeperStone:   vertex colour = albedo with baked shade.
# KeeperRune:    UV.x = order in which the groove lights up (0..1), UV.y = position across the groove.
# KeeperCrystal: vertex colour R = facet shade, UV.y = height (0 bottom, 1 top).
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "interactive", "keeper_props")
TAU = math.tau
MATS = ["KeeperStone", "KeeperRune", "KeeperCrystal"]
STONE, RUNE, CRYSTAL = range(3)
STATS = []


def srgb(r, g, b):
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in (r, g, b))


TINTS = [srgb(0.69, 0.655, 0.595), srgb(0.73, 0.70, 0.64), srgb(0.655, 0.63, 0.59), srgb(0.71, 0.665, 0.59)]
EDGE = srgb(0.86, 0.835, 0.77)
SEAM = srgb(0.27, 0.26, 0.29)
SLATE = [srgb(0.36, 0.38, 0.42), srgb(0.395, 0.415, 0.45), srgb(0.335, 0.355, 0.40)]
SLATE_EDGE = srgb(0.56, 0.59, 0.62)
CLAW = srgb(0.52, 0.53, 0.55)
BRONZE = [srgb(0.62, 0.37, 0.19)]
BRONZE_EDGE = srgb(0.88, 0.60, 0.32)

# Keeper alphabet, unit square, v is up
GLYPHS = [
    [[(0, -1), (0, 1)], [(-0.6, 0.35), (0, 0.95), (0.6, 0.35)]],
    [[(-0.55, -0.9), (-0.55, 0.5), (0, 1), (0.55, 0.5), (0.55, -0.9)], [(0, -0.45), (0, 0.25)]],
    [[(0, 1), (0.6, 0), (0, -1), (-0.6, 0), (0, 1)]],
    [[(-0.5, 0.95), (-0.5, -0.95)], [(-0.5, 0.35), (0.55, 0.9)], [(-0.5, -0.35), (0.55, 0.2)]],
    [[(-0.6, 0.9), (0.6, 0.9), (-0.6, -0.9), (0.6, -0.9)]],
    [[(0, -1), (0, 0)], [(-0.6, 1), (0, 0), (0.6, 1)], [(-0.45, -0.55), (0.45, -0.55)]],
    [[(-0.6, 0.45), (0, 0.95), (0.6, 0.45)], [(-0.6, -0.3), (0, 0.2), (0.6, -0.3)], [(0, -1), (0, -0.4)]],
    [[(0.5, 0.95), (-0.5, 0.35), (0.5, -0.35), (-0.5, -0.95)]],
]


def P(p):
    return Vector((p[0], -p[2], p[1]))


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


class Kit:
    def __init__(self, name, seed=1):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.col = self.bm.loops.layers.float_color.new("Col")
        self.rnd = random.Random(seed)
        self.shade = lambda x, y, z: 1.0

    # ---------------------------------------------------------------- stone
    def solid(self, faces_pts, tint=None, edge=EDGE, bevel=0.03, chips=0, chip=0.09, drop=None, grad=0.16, angle=30):
        """Closed convex-ish solid from point loops: bevelled, chipped, painted. drop = unit axis whose hidden faces are removed."""
        part = bmesh.new()
        verts = {}

        def v(p):
            key = tuple(round(c, 5) for c in p)
            if key not in verts:
                verts[key] = part.verts.new(P(p))
            return verts[key]

        for loop in faces_pts:
            part.faces.new([v(p) for p in loop])
        bmesh.ops.recalc_face_normals(part, faces=part.faces)
        lim = math.radians(angle)
        tag = part.faces.layers.int.new("edge")
        if chips:
            corners = [w for w in part.verts if sum(1 for e in w.link_edges if e.calc_face_angle(0) > lim) >= 3]
            if drop:
                corners = [w for w in corners if not any(f.normal.dot(P(drop)) > 0.9 for f in w.link_faces)]
            for w in self.rnd.sample(corners, min(chips, len(corners))):
                r = bmesh.ops.bevel(part, geom=[w], offset=chip * self.rnd.uniform(0.7, 1.35), segments=1, affect="VERTICES", profile=0.5)
                for f in r["faces"]:
                    f[tag] = 2
        if bevel:
            sharp = [e for e in part.edges if e.calc_face_angle(0) > lim]
            r = bmesh.ops.bevel(part, geom=sharp, offset=bevel, segments=1, affect="EDGES", profile=0.5, clamp_overlap=True)
            for f in r["faces"]:
                f[tag] = 1
        part.normal_update()
        if drop:
            d = P(drop)
            bmesh.ops.delete(part, geom=[f for f in part.faces if f.normal.dot(d) > 0.9], context="FACES")
        ys = [w.co.z for w in part.verts]
        y0, y1 = min(ys), max(ys)
        tint = tint or self.rnd.choice(TINTS)
        for f in part.faces:
            base = {0: tint, 1: edge, 2: tuple(a * 0.72 + b * 0.28 for a, b in zip(tint, edge))}[f[tag]]
            k = 1.0
            if f[tag] == 1 and f.normal.z < -0.3:
                base, k = tint, 0.75
            self.copy(f, base, k, (y0, y1, grad))
        part.free()

    def copy(self, f, color, k, g):
        nf = self.bm.faces.new([self.bm.verts.new(l.vert.co) for l in f.loops])
        nf.material_index = STONE
        for l in nf.loops:
            c = l.vert.co
            t = (c.z - g[0]) / max(g[1] - g[0], 0.001)
            s = k * (1.0 - g[2] * (1.0 - t)) * self.shade(c.x, c.z, -c.y)
            l[self.col] = (*[min(1.0, q * s) for q in color], 1.0)

    def ring_block(self, r0, r1, a0, a1, y0, y1, seg=2, **kw):
        """Annular sector standing on the ground (axis y)."""
        at = lambda r, a, y: (math.cos(a) * r, y, math.sin(a) * r)
        self._sector(at, r0, r1, a0, a1, y0, y1, seg, drop=kw.pop("drop", (0, -1, 0)), **kw)

    def arch_block(self, c, r0, r1, a0, a1, z0, z1, seg=1, **kw):
        """Annular sector of a vertical ring (axis z)."""
        at = lambda r, a, z: (c[0] + math.cos(a) * r, c[1] + math.sin(a) * r, c[2] + z)
        self._sector(at, r0, r1, a0, a1, z0, z1, seg, **kw)

    def _sector(self, at, r0, r1, a0, a1, h0, h1, seg, **kw):
        an = [a0 + (a1 - a0) * i / seg for i in range(seg + 1)]
        faces = []
        for i in range(seg):
            a, b = an[i], an[i + 1]
            faces.append([at(r0, a, h0), at(r1, a, h0), at(r1, b, h0), at(r0, b, h0)])
            faces.append([at(r0, a, h1), at(r1, a, h1), at(r1, b, h1), at(r0, b, h1)])
            faces.append([at(r1, a, h0), at(r1, b, h0), at(r1, b, h1), at(r1, a, h1)])
            faces.append([at(r0, a, h0), at(r0, b, h0), at(r0, b, h1), at(r0, a, h1)])
        for a in (a0, a1):
            faces.append([at(r0, a, h0), at(r1, a, h0), at(r1, a, h1), at(r0, a, h1)])
        self.solid(faces, **kw)

    def prism(self, prof, n, center=(0, 0, 0), a0=0.0, tint=None, edge=EDGE, bevel=0.0, drop=None, squash=1.0, **kw):
        """Stack of n-gons, prof = [(radius, y)] from the bottom up."""
        at = lambda r, i, y: (center[0] + math.cos(a0 + i / n * TAU) * r, center[1] + y, center[2] + math.sin(a0 + i / n * TAU) * r * squash)
        faces = [[at(prof[0][0], i, prof[0][1]) for i in range(n)], [at(prof[-1][0], i, prof[-1][1]) for i in range(n)]]
        for (r, y), (q, w) in zip(prof, prof[1:]):
            for i in range(n):
                faces.append([at(r, i, y), at(r, i + 1 if i + 1 < n else 0, y), at(q, i + 1 if i + 1 < n else 0, w), at(q, i, w)])
        self.solid(faces, tint=tint, edge=edge, bevel=bevel, drop=drop, **kw)

    def box(self, c, size, yaw=0.0, roll=0.0, taper=1.0, **kw):
        cy, sy, cr, sr = math.cos(yaw), math.sin(yaw), math.cos(roll), math.sin(roll)

        def at(x, y, z):
            k = 1.0 + (taper - 1.0) * (y + 0.5)
            x, y, z = x * size[0] * k, y * size[1], z * size[2] * k
            x, y = x * cr - y * sr, x * sr + y * cr
            return c[0] + x * cy + z * sy, c[1] + y, c[2] - x * sy + z * cy

        h = 0.5
        q = [[(-h, -h, -h), (h, -h, -h), (h, -h, h), (-h, -h, h)], [(-h, h, -h), (h, h, -h), (h, h, h), (-h, h, h)],
             [(-h, -h, -h), (h, -h, -h), (h, h, -h), (-h, h, -h)], [(-h, -h, h), (h, -h, h), (h, h, h), (-h, h, h)],
             [(-h, -h, -h), (-h, -h, h), (-h, h, h), (-h, h, -h)], [(h, -h, -h), (h, -h, h), (h, h, h), (h, h, -h)]]
        self.solid([[at(*p) for p in f] for f in q], **kw)

    def claw(self, yaw, path, widths, thick, tint, cap_from):
        """Curved stone petal, chamfered section; path = [(radius, y)]."""
        cy, sy = math.cos(yaw), math.sin(yaw)
        n = len(path)
        sec = [(-0.5, -0.35), (0.5, -0.35), (0.5, 0.12), (0.26, 0.5), (-0.26, 0.5), (-0.5, 0.12)]
        rings, outer = [], []
        for i, (r, y) in enumerate(path):
            a, b = path[max(i - 1, 0)], path[min(i + 1, n - 1)]
            t = Vector((b[0] - a[0], b[1] - a[1])).normalized()
            o = Vector((t.y, -t.x))
            ring = []
            for s, d in sec:
                rr, yy = r + o.x * d * thick[i], y + o.y * d * thick[i]
                w = s * widths[i]
                ring.append((cy * rr - sy * w, yy, sy * rr + cy * w))
            rings.append(ring)
            outer.append((r + o.x * (0.5 * thick[i] + 0.006), y + o.y * (0.5 * thick[i] + 0.006)))
        for i in range(n - 1):
            bronze = i >= cap_from
            base, edge = (BRONZE[0], BRONZE_EDGE) if bronze else (tint, EDGE)
            for j in range(6):
                k = (j + 1) % 6
                quad = [rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]]
                self.poly(quad[::-1], edge if j in (2, 4) else base, 0.72 if j == 0 else 1.0)
        self.poly(rings[-1][::-1], BRONZE_EDGE)
        return lambda u, v: self._claw_point(outer, cy, sy, u, v)

    @staticmethod
    def _claw_point(outer, cy, sy, u, v):
        f = max(0.0, min(0.9999, v)) * (len(outer) - 1)
        i = int(f)
        r = outer[i][0] + (outer[i + 1][0] - outer[i][0]) * (f - i)
        y = outer[i][1] + (outer[i + 1][1] - outer[i][1]) * (f - i)
        return cy * r - sy * u, y, sy * r + cy * u

    def poly(self, pts, color, k=1.0):
        f = self.bm.faces.new([self.bm.verts.new(P(p)) for p in pts])
        f.material_index = STONE
        for l, p in zip(f.loops, pts):
            s = k * self.shade(*p)
            l[self.col] = (*[min(1.0, q * s) for q in color], 1.0)

    # ---------------------------------------------------------------- grooves
    def groove(self, line, width, to3d, normal, phase=0.0, phase2=None, mat=RUNE, tips=True, color=SEAM):
        """Carved line with pointed ends on a surface; line in the 2D space of to3d(u, v)."""
        pts = [Vector(p) for p in line]
        closed = (pts[0] - pts[-1]).length < 1e-5
        if closed:
            pts = pts[:-1]
        n = len(pts)
        h = width / 2
        rows = []
        for i, p in enumerate(pts):
            prev = pts[i - 1] if (i or closed) else None
            nxt = pts[(i + 1) % n] if (i < n - 1 or closed) else None
            d0 = (p - prev).normalized() if prev is not None else (nxt - p).normalized()
            d1 = (nxt - p).normalized() if nxt is not None else d0
            m = Vector((-(d0.y + d1.y), d0.x + d1.x))
            m = m.normalized() if m.length > 1e-4 else Vector((-d0.y, d0.x))
            m *= h / max(0.45, m.dot(Vector((-d1.y, d1.x))))
            ph = phase if phase2 is None else phase + (phase2 - phase) * i / max(n - (0 if closed else 1), 1)
            rows.append((p - m, p, p + m, ph))
        nrm = P(normal) if normal else None

        def add(loop):
            vs = [self.bm.verts.new(P(to3d(q[0].x, q[0].y))) for q in loop]
            f = self.bm.faces.new(vs)
            f.material_index = mat
            f.normal_update()
            if nrm is not None and f.normal.dot(nrm) < 0:
                f.normal_flip()
            look = {v: q for v, q in zip(vs, loop)}
            for l in f.loops:
                q = look[l.vert]
                l[self.uv].uv = (q[1], 1.0 - q[2])
                l[self.col] = (*color, 1.0)

        cnt = n if closed else n - 1
        for i in range(cnt):
            a, b = rows[i], rows[(i + 1) % n]
            pa, pb = a[3], b[3] if not (closed and i == n - 1 and phase2 is not None) else phase2
            add([(a[0], pa, 0), (b[0], pb, 0), (b[1], pb, 0.5), (a[1], pa, 0.5)])
            add([(a[1], pa, 0.5), (b[1], pb, 0.5), (b[2], pb, 1), (a[2], pa, 1)])
        if tips and not closed:
            for r, q in ((rows[0], pts[0] - pts[1]), (rows[-1], pts[-1] - pts[-2])):
                t = r[1] + q.normalized() * width * 0.6
                add([(r[0], r[3], 0), (t, r[3], 0.5), (r[1], r[3], 0.5)])
                add([(r[1], r[3], 0.5), (t, r[3], 0.5), (r[2], r[3], 1)])

    def glyph(self, idx, size, width, to3d, normal, phase, wide=1.0):
        for line in GLYPHS[idx % len(GLYPHS)]:
            self.groove([(u * size * wide, v * size) for u, v in line], width, to3d, normal, phase)

    def crack(self, line, width, to3d, normal):
        self.groove(line, width, to3d, normal, mat=STONE, color=SEAM)

    # ---------------------------------------------------------------- crystal
    def crystal(self, c, r, h, n=6, axis=(0, 1, 0), prof=None, spin=0.0):
        """Faceted crystal; c = bottom tip. prof = [(radius factor, height factor, half-step offset)]."""
        prof = prof or [(0.62, 0.2, 0), (1.0, 0.46, 1), (0.66, 0.8, 0)]
        ax = Vector(axis).normalized()
        s = ax.cross(Vector((0, 0, 1)) if abs(ax.z) < 0.9 else Vector((1, 0, 0))).normalized()
        t = ax.cross(s)
        o = Vector(c)

        def at(q, y, a):
            return o + ax * (y * h) + (s * math.cos(a) + t * math.sin(a)) * (r * q)

        rows = [[(at(q, y, spin + (i + 0.5 * off) / n * TAU), y) for i in range(n)] for q, y, off in prof]
        bot, top = (o, 0.0), (o + ax * h, 1.0)
        tris = [(bot, rows[0][i], rows[0][(i + 1) % n]) for i in range(n)]
        for k in range(len(rows) - 1):
            lo, hi = rows[k], rows[k + 1]
            flip = prof[k + 1][2] > prof[k][2]
            for i in range(n):
                j = (i + 1) % n
                if flip:
                    tris += [(lo[i], lo[j], hi[i]), (lo[j], hi[j], hi[i])]
                else:
                    tris += [(lo[i], lo[j], hi[j]), (lo[i], hi[j], hi[i])]
        tris += [(rows[-1][i], rows[-1][(i + 1) % n], top) for i in range(n)]
        mid = o + ax * (h * 0.46)
        for tri in tris:
            f = self.bm.faces.new([self.bm.verts.new(P(p[0])) for p in tri])
            f.normal_update()
            cen = sum((p[0] for p in tri), Vector()) / 3 - mid
            if f.normal.dot(P(cen)) < 0:
                f.normal_flip()
            f.material_index = CRYSTAL
            v = self.rnd.uniform(0.0, 1.0)
            ys = {tuple(round(q, 5) for q in P(p[0])): p[1] for p in tri}
            for l in f.loops:
                l[self.col] = (v, v, v, 1.0)
                l[self.uv].uv = (0.0, 1.0 - ys[tuple(round(q, 5) for q in l.vert.co)])

    def done(self, collection):
        me = bpy.data.meshes.new(self.name)
        for f in self.bm.faces:
            f.smooth = False
        self.bm.to_mesh(me)
        self.bm.free()
        used = sorted({p.material_index for p in me.polygons})
        idx = [used.index(p.material_index) for p in me.polygons]
        for u in used:
            me.materials.append(bpy.data.materials[MATS[u]])
        me.polygons.foreach_set("material_index", idx)
        me.attributes.active_color_name = "Col"
        me.attributes.default_color_name = "Col"
        ob = bpy.data.objects.new(self.name, me)
        collection.objects.link(ob)
        me.calc_loop_triangles()
        STATS.append((self.name, len(me.loop_triangles), len(used)))
        return ob


def floor_at(y, a=0.0, r=0.0):
    """Local frame on the floor: v points away from the centre at angle a, distance r."""
    c, s = math.cos(a), math.sin(a)
    return lambda u, v: (c * (r + v) - s * u, y, s * (r + v) + c * u)


def polar_at(y):
    return lambda u, v: (u, y, v)


def arc(r, a0, a1, n):
    return [(math.cos(a0 + (a1 - a0) * i / n) * r, math.sin(a0 + (a1 - a0) * i / n) * r) for i in range(n + 1)]


UP = (0, 1, 0)


# ---------------------------------------------------------------------- shrine
def shrine(col):
    k = Kit("Shrine_Base", 5)
    k.shade = lambda x, y, z: 1.0 if y > 0.3 else 0.86 + 0.14 * smooth(math.hypot(x, z) / 0.8 - 0.4)
    # foundation: sits in the ground, shows as a third step on uneven terrain
    for i in range(13):
        a = (i + k.rnd.uniform(-0.1, 0.1)) / 13 * TAU
        k.ring_block(1.2, 1.64 + k.rnd.uniform(-0.05, 0.05), a, a + TAU / 13 * 0.92, -0.75, -0.11 + k.rnd.uniform(-0.03, 0.02), bevel=0.035, chips=k.rnd.choice([0, 1, 1]), chip=0.09)
    k.prism([(1.5, -0.75), (1.5, -0.17)], 13, tint=SEAM, drop=(0, -1, 0))
    n = 11
    for i in range(n):
        a = (i + k.rnd.uniform(-0.12, 0.12)) / n * TAU
        b = a + TAU / n * k.rnd.uniform(0.86, 0.93)
        k.ring_block(0.88, 1.3 + k.rnd.uniform(-0.035, 0.035), a, b, -0.2, 0.13 + k.rnd.uniform(-0.012, 0.012), bevel=0.028, chips=k.rnd.choice([0, 1, 1, 2]), chip=0.07)
    k.prism([(1.2, -0.1), (1.2, 0.085)], 22, tint=SEAM, drop=(0, -1, 0))
    m = 8
    for i in range(m):
        a = (i + 0.03) / m * TAU
        k.ring_block(0.42, 0.95, a, a + TAU / m * 0.94, 0.05, 0.27, bevel=0.026, tint=SLATE[i % 3], edge=SLATE_EDGE, chips=k.rnd.choice([0, 1]), chip=0.06)
        mid = a + TAU / m * 0.47
        k.glyph(i, 0.13, 0.058, floor_at(0.277, mid, 0.72), UP, i / m)
    k.prism([(0.88, 0.05), (0.88, 0.225)], 16, tint=SEAM, drop=(0, -1, 0))
    # bronze inlay between the steps
    k.groove(arc(0.535, 0, TAU, 32), 0.045, polar_at(0.277), UP, 0.0, 1.0)
    # pedestal
    a0 = TAU / 16
    k.prism([(0.47, 0.25), (0.47, 0.36), (0.36, 0.44)], 8, a0=a0, tint=TINTS[1], bevel=0.02, drop=(0, -1, 0))
    k.prism([(0.3, 0.42), (0.265, 0.56), (0.3, 0.68)], 8, a0=a0, tint=TINTS[2], drop=(0, -1, 0))
    k.prism([(0.335, 0.53), (0.335, 0.6)], 8, a0=a0, tint=BRONZE[0], edge=BRONZE_EDGE, bevel=0.016)
    k.prism([(0.3, 0.66), (0.43, 0.76), (0.43, 0.84), (0.3, 0.84)], 8, a0=a0, tint=TINTS[1], bevel=0.018)
    # petals
    for i in range(5):
        yaw = (i + 0.25) / 5 * TAU
        path = [(0.33, 0.72), (0.5, 0.86), (0.615, 1.05), (0.64, 1.27), (0.585, 1.48), (0.47, 1.67)]
        to3d = k.claw(yaw, path, [0.3, 0.33, 0.31, 0.26, 0.18, 0.055], [0.16, 0.16, 0.145, 0.125, 0.1, 0.045], CLAW, 4)
        k.groove([(0, t) for t in (0.14, 0.24, 0.34, 0.44, 0.54, 0.64, 0.74)], 0.062, to3d, (math.cos(yaw), 0, math.sin(yaw)), 0.55, 1.0)
    # cracks
    for a, r in ((0.6, 1.0), (2.9, 1.02), (4.6, 0.98)):
        k.crack([(0.0, 0.0), (0.05, 0.09), (0.02, 0.16), (0.08, 0.25)], 0.014, floor_at(0.146, a, r), UP)
    k.done(col)

    k = Kit("Shrine_Crystal", 3)
    k.crystal((0, -0.5, 0), 0.31, 1.12, 6)
    k.done(col)
    k = Kit("Shard", 9)
    k.crystal((0, -0.5, 0), 0.22, 1.0, 5, prof=[(0.7, 0.24, 0), (1.0, 0.5, 1), (0.5, 0.84, 0)])
    k.done(col)


# ---------------------------------------------------------------------- gate
GATE_C = (0.0, 3.0, 0.0)
GATE_IN, GATE_OUT, GATE_TOP = 2.75, 3.62, 0.6


def gate_face(k, a, r, depth, idx, phase, size=0.23):
    """Glyph on both faces of a ring block."""
    c, s = math.cos(a), math.sin(a)
    for sign in (1, -1):
        z = sign * (depth + 0.007)
        to3d = lambda u, v, z=z: (GATE_C[0] + c * (r + v) - s * u, GATE_C[1] + s * (r + v) + c * u, z)
        k.glyph(idx, size, 0.092, to3d, (0, 0, sign), phase)


def gate_phase(a):
    return 0.3 + 0.7 * (1.0 - abs(a - math.pi / 2) / math.radians(140))


def gate(col):
    rnd = random.Random(21)
    k = Kit("Gate_Platform", 8)
    k.shade = lambda x, y, z: 0.9 + 0.1 * smooth((math.hypot(x, z) - 0.8) / 1.6)
    for r0, r1, y1, n in ((3.8, 4.6, 0.2, 24), (3.15, 3.95, 0.4, 20), (2.2, 3.3, 0.6, 16)):
        for i in range(n):
            a = (i + k.rnd.uniform(-0.08, 0.08)) / n * TAU
            k.ring_block(r0, r1 + k.rnd.uniform(-0.05, 0.05), a, a + TAU / n * k.rnd.uniform(0.92, 0.95), y1 - (0.42 if y1 > 0.3 else 1.0), y1 + k.rnd.uniform(-0.012, 0.012) * (y1 < 0.5),
                         bevel=0.04, chips=k.rnd.choice([0, 0, 1, 2]), chip=0.13)
        k.prism([(r1 - 0.14, y1 - 0.42), (r1 - 0.14, y1 - 0.06)], n, tint=SEAM, drop=(0, -1, 0))
    for i in range(8):
        a = (i + 0.02) / 8 * TAU
        k.ring_block(1.12, 2.17, a, a + TAU / 8 * 0.965, 0.3, 0.6, bevel=0.035, tint=SLATE[i % 3], edge=SLATE_EDGE, chips=i % 2, chip=0.1)
        k.glyph(i + 3, 0.26, 0.105, floor_at(0.608, a + TAU / 16, 1.62), UP, 0.22 + 0.06 * (i % 2))
    k.prism([(1.06, 0.3), (1.06, 0.6)], 20, tint=TINTS[1], bevel=0.035, drop=(0, -1, 0))
    k.groove(arc(0.86, 0, TAU, 40), 0.09, polar_at(0.608), UP, 0.2)
    k.groove(arc(0.42, 0, TAU, 4), 0.1, polar_at(0.608), UP, 0.24)
    k.groove(arc(2.72, 0, TAU, 72), 0.1, polar_at(0.608), UP, 0.16)
    # rune path on the steps, front and back
    for side in (math.pi / 2, -math.pi / 2):
        for j, (y, r) in enumerate(((0.215, 4.28), (0.415, 3.62), (0.608, 3.02))):
            k.glyph(0, 0.22, 0.115, floor_at(y, side, r), UP, 0.04 + 0.06 * j, wide=1.5)
            for da in (-1, 1):
                k.glyph(6 - j, 0.16, 0.08, floor_at(y, side + da * 0.72 / r, r), UP, 0.05 + 0.06 * j)
    # obelisks with crystals
    for i in range(4):
        a = math.radians(45 + 90 * i)
        c = (math.cos(a) * 3.62, 0.0, math.sin(a) * 3.62)
        yaw = -a + math.pi / 2
        k.box((c[0], 0.55, c[2]), (0.86, 0.4, 0.86), yaw, bevel=0.045, chips=1, drop=(0, -1, 0))
        k.box((c[0], 1.22, c[2]), (0.62, 0.98, 0.62), yaw, taper=0.86, bevel=0.045, chips=1, chip=0.12, tint=TINTS[1])
        k.box((c[0], 1.76, c[2]), (0.66, 0.12, 0.66), yaw, bevel=0.025, tint=BRONZE[0], edge=BRONZE_EDGE)
        k.box((c[0], 1.9, c[2]), (0.5, 0.18, 0.5), yaw, taper=0.7, bevel=0.03, tint=TINTS[0])
        out = (math.cos(a), 0, math.sin(a))
        for s in (1, -1):
            to3d = lambda u, v, s=s: (c[0] + out[0] * s * (0.296 - v * 0.041) - out[2] * u, 1.22 + v, c[2] + out[2] * s * (0.296 - v * 0.041) + out[0] * u)
            k.glyph(i + 1, 0.22, 0.085, to3d, tuple(q * s for q in out), 0.35)
        k.crystal((c[0], 1.9, c[2]), 0.2, 0.95, 6)
        k.crystal((c[0] + 0.13, 1.88, c[2] + 0.05), 0.1, 0.5, 5, axis=(0.45, 1, 0.15))
        k.crystal((c[0] - 0.12, 1.88, c[2] - 0.07), 0.09, 0.42, 5, axis=(-0.5, 1, -0.2))
    k.done(col)

    # ring
    k = Kit("Gate_Ring", 14)
    k.shade = lambda x, y, z: 0.86 + 0.14 * smooth((y - 0.4) / 2.0)
    step = math.radians(14)
    gap = (math.radians(20), math.radians(76))
    ang = math.radians(-50)
    frags = []
    i = 0
    while ang < math.radians(229):
        a0, a1 = ang + 0.008, ang + step - 0.008
        big = i % 2 == 0
        r1 = GATE_OUT + (0.2 if big else -0.05) + rnd.uniform(-0.03, 0.03)
        d = 0.58 if big else 0.46
        mid = (a0 + a1) / 2
        if gap[0] < mid < gap[1]:
            frags.append((a0, a1, r1, d, i, mid))
        else:
            k.arch_block(GATE_C, GATE_IN + (0 if big else 0.05), r1, a0, a1, -d, d, bevel=0.05, chips=k.rnd.choice([0, 1, 1, 2]), chip=0.16)
            if mid > math.radians(-42) and mid < math.radians(222) and abs(mid - math.pi / 2) > 0.05:
                gate_face(k, mid, 3.12, d, i, gate_phase(mid))
        ang += step
        i += 1
    # bronze clamps with gems
    for deg in (-15, 195, 132, 90):
        a = math.radians(deg)
        w = 0.085 if deg != 90 else 0.13
        k.arch_block(GATE_C, GATE_IN - 0.06, GATE_OUT + 0.28, a - w, a + w, -0.66, 0.66, bevel=0.035, tint=BRONZE[0], edge=BRONZE_EDGE)
        c = Vector((math.cos(a), math.sin(a), 0))
        for sign in (1, -1):
            g = Vector(GATE_C) + c * 3.12 + Vector((0, 0, sign * 0.56))
            k.crystal(g, 0.2 if deg != 90 else 0.28, 0.42, 6, axis=(0, 0, sign), prof=[(1.0, 0.24, 0), (0.62, 0.72, 1)])
        tip = Vector(GATE_C) + c * (GATE_OUT + 0.12)
        if deg == 90:
            k.crystal(tip, 0.34, 1.35, 6, axis=(0, 1, 0))
            k.crystal(tip + Vector((0.2, -0.05, 0.02)), 0.18, 0.8, 5, axis=(0.55, 1, 0.1))
            k.crystal(tip + Vector((-0.2, -0.05, -0.02)), 0.19, 0.9, 5, axis=(-0.5, 1, -0.1))
        else:
            k.crystal(tip, 0.17, 0.75, 5, axis=(c.x, c.y + 0.25, 0))
    # buttresses
    for s in (1, -1):
        k.box((s * 2.95, 0.95, 0), (1.05, 0.8, 1.5), bevel=0.06, chips=2, chip=0.16, drop=(0, -1, 0))
        k.box((s * 3.02, 1.55, 0), (0.8, 0.44, 1.28), bevel=0.05, chips=1, chip=0.14, tint=TINTS[1])
        k.box((s * 2.95, 1.31, 0), (0.98, 0.1, 1.42), bevel=0.02, tint=BRONZE[0], edge=BRONZE_EDGE)
        for z in (1, -1):
            to3d = lambda u, v, z=z: (s * 2.98 + u, 0.95 + v, z * 0.757)
            k.glyph(2, 0.25, 0.1, to3d, (0, 0, z), 0.3)
    k.done(col)

    # floating pieces of the broken arc, origin in the centre of each piece
    for q, (a0, a1, r1, d, idx, mid) in enumerate(frags):
        k = Kit("Gate_Frag_%d" % (q + 1), 30 + q)
        rm = (GATE_IN + GATE_OUT) / 2
        home = (GATE_C[0] + math.cos(mid) * rm, GATE_C[1] + math.sin(mid) * rm, 0)
        c = (GATE_C[0] - home[0], GATE_C[1] - home[1], 0)
        k.arch_block(c, GATE_IN, r1, a0, a1, -d, d, bevel=0.05, chips=3, chip=0.2)
        cs, sn = math.cos(mid), math.sin(mid)
        for sign in (1, -1):
            to3d = lambda u, v: (c[0] + cs * (3.12 + v) - sn * u, c[1] + sn * (3.12 + v) + cs * u, sign * (d + 0.007))
            k.glyph(idx, 0.23, 0.092, to3d, (0, 0, sign), gate_phase(mid))
        k.done(col)
        print("HOME Gate_Frag_%d %.4f %.4f %.4f" % (q + 1, *home))


# ---------------------------------------------------------------------- seal
# fist outline, wrist up, knuckles down: the plate has to be punched into the ground
FIST = [(-0.32, 0.72), (-0.32, 0.4), (-0.56, 0.24), (-0.58, -0.4), (-0.46, -0.56), (0.46, -0.56), (0.58, -0.4), (0.56, 0.24), (0.32, 0.4), (0.32, 0.72), (-0.32, 0.72)]


def seal(col):
    k = Kit("Seal_Frame", 17)
    n = 12
    for i in range(n):
        a = (i + k.rnd.uniform(-0.05, 0.05)) / n * TAU
        k.ring_block(1.14, 1.5 + k.rnd.uniform(-0.03, 0.03), a, a + TAU / n * 0.93, -0.4, 0.16 + k.rnd.uniform(-0.01, 0.01), bevel=0.03, chips=k.rnd.choice([0, 1, 1, 2]), chip=0.08)
        if i % 3 == 0:
            k.box((math.cos(a - 0.02) * 1.33, 0.12, math.sin(a - 0.02) * 1.33), (0.44, 0.16, 0.13), -a + 0.02, bevel=0.022, tint=BRONZE[0], edge=BRONZE_EDGE, drop=(0, -1, 0))
    k.prism([(1.42, -0.4), (1.42, 0.05)], 24, tint=SEAM, drop=(0, -1, 0))
    k.done(col)

    k = Kit("Seal_Plate", 4)
    k.prism([(1.1, -0.2), (1.1, 0.0)], 28, tint=SLATE[1], edge=SLATE_EDGE, bevel=0.045, drop=(0, -1, 0), grad=0.3)
    y = 0.007
    k.groove(arc(0.97, 0, TAU, 48), 0.075, polar_at(y), UP, 0.62)
    s, dz = 0.86, -0.02
    k.groove([(u * s, v * s) for u, v in FIST], 0.085, lambda u, v: (u, y, dz - v), UP, 0.0, 0.2)
    stone = dict(tint=TINTS[1], edge=EDGE, drop=(0, -1, 0))
    relief = lambda u, v, w, h, top, **kw: k.box((u * s, top / 2, dz - v * s), (w * s, top, h * s), bevel=0.016, **{**stone, **kw})
    for i in range(4):
        relief(-0.36 + 0.24 * i, -0.24 + 0.02 * (i in (1, 2)) * -1, 0.215, 0.44, 0.075)
    relief(0.0, 0.135, 0.94, 0.25, 0.055, tint=TINTS[0])
    relief(0.0, 0.385, 0.46, 0.2, 0.045, tint=TINTS[2])
    relief(0.0, 0.56, 0.5, 0.13, 0.06, tint=BRONZE[0], edge=BRONZE_EDGE)
    relief(0.12, 0.075, 0.62, 0.17, 0.1, yaw=math.radians(-9))
    # shock rays under the fist and small arrows around
    for deg, r0, r1 in ((90, 0.58, 0.84), (64, 0.6, 0.85), (116, 0.6, 0.85), (40, 0.64, 0.86), (140, 0.64, 0.86)):
        a = math.radians(deg)
        k.groove([(0, r0), (0, r1)], 0.1, floor_at(y, a), UP, 0.3, 0.55)
    for deg in (8, 172, 205, 335, 232, 308):
        k.glyph(6, 0.1, 0.055, floor_at(y, math.radians(deg), 0.8), UP, 0.5)
    # cracks light up on activation too
    for a, pts in ((0.45, [(0, 0.5), (0.06, 0.66), (-0.02, 0.78), (0.05, 0.92)]), (2.35, [(0, 0.55), (-0.07, 0.68), (0.0, 0.8), (-0.05, 0.93)]),
                   (3.75, [(0, 0.48), (0.07, 0.6), (0.0, 0.74), (0.06, 0.92)]), (5.55, [(0, 0.5), (-0.05, 0.64), (0.04, 0.78), (0.0, 0.92)])):
        k.crack(pts, 0.022, floor_at(y - 0.002, a), UP)
    k.done(col)


# ---------------------------------------------------------------------- flat rune circle, r = 1
def rune_circle(col):
    k = Kit("Rune_Circle", 2)
    y = 0.0
    k.groove(arc(0.97, 0, TAU, 48), 0.085, polar_at(y), UP, 0.0, 1.0)
    k.groove(arc(0.62, 0, TAU, 40), 0.055, polar_at(y), UP, 0.0, 1.0)
    for i in range(10):
        k.glyph(i, 0.11, 0.065, floor_at(y, i / 10 * TAU, 0.795), UP, i / 10)
    for i in range(3):
        a = i / 3 * TAU
        k.groove([(math.cos(a) * 0.6, math.sin(a) * 0.6), (math.cos(a + TAU / 3) * 0.6, math.sin(a + TAU / 3) * 0.6)], 0.05, polar_at(y), UP, 0.3, tips=False)
    k.done(col)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for m, c in zip(MATS, ((0.8, 0.8, 0.8, 1), (0.1, 0.8, 1, 1), (0.1, 0.8, 1, 1))):
        mat = bpy.data.materials.new(m)
        mat.use_nodes = True
        mat.use_backface_culling = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = c
        if m == "KeeperStone":
            vc = mat.node_tree.nodes.new("ShaderNodeVertexColor")
            vc.layer_name = "Col"
            mat.node_tree.links.new(vc.outputs[0], bsdf.inputs["Base Color"])
    kit = bpy.data.collections.new("KeeperProps")
    bpy.context.scene.collection.children.link(kit)
    shrine(kit)
    gate(kit)
    seal(kit)
    rune_circle(kit)
    for s in STATS:
        print("TRIS %-18s %6d  surfaces %d" % s)

    os.makedirs(OUT, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "keeper_props.glb"), export_format="GLB", use_selection=True, export_yup=True,
                              export_materials="EXPORT", export_image_format="NONE", export_vertex_color="NAME", export_vertex_color_name="Col",
                              export_all_vertex_colors=False, export_normals=True, export_tangents=False, export_animations=False)
    # spread out for editing
    x = 0.0
    for o in kit.objects:
        w = max(o.dimensions.x, 1.0)
        o.location.x = x + w / 2
        x += w + 1.0
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "keeper_props.blend"), compress=True)


main()
