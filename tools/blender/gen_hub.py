# Hub "Hearth Shard" generator: the island, what is left of the house, the dead garden, the Keeper's stall.
# Usage:
#   blender.exe -b --factory-startup -P tools/blender/gen_hub.py
# Writes assets/models/environment/hub/hub_kit.glb, tools/blender/hub.blend and the scenes built on it:
# hub/<Piece>.tscn (mesh + colliders) and hub/Hub_Plants.tscn (grass and flowers as MultiMesh).
# After a change of the outline or HEIGHT run it again, then let Godot import. levels/Hub.tscn is edited by hand.
# Everything is authored in Godot axes (x right, y up, z to the viewer). Building bricks (Kit) are the ones of
# gen_sunken_gardens.py.
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "gen_sunken_gardens.py"), encoding="utf-8") as src:
    exec(compile(src.read().split("\ndef main():")[0], "gen_sunken_gardens.py", "exec"))

OUT = os.path.join(ROOT, "assets", "models", "environment", "hub")
RES = "res://assets/models/environment/hub"
MATS.append("KeeperCrystal")
C.update(red=(3, 6), red_dark=(1, 6), mustard=(3, 8), plaster=(5, 2), plaster_old=(2, 1), beam=(3, 0), beam_light=(1, 1),
         plank=(0, 0), plank_old=(7, 2), stone_dark=(3, 4), stone=(5, 4), stone_light=(6, 4), ash=(2, 4), coal=(1, 4), ember=(1, 11),
         clay=(3, 2), dry=(3, 3), dry_dark=(2, 3), straw=(5, 8), linen=(1, 3))
S = "GardenStone"
H = math.hypot

# ------------------------------------------------------------------ where things stand (used by the island and the plants)
START = (0.0, 9.4)
CENTER = (0.0, 1.0)
HOUSE = (-9.2, 1.5)
KEEPER = (6.6, 0.6)
GARDEN = (-6.0, 8.0)
PORTALS = [(math.sin(math.radians(a)) * 9.6, -math.cos(math.radians(a)) * 9.6) for a in (-46.5, -15.5, 15.5, 46.5)]
PATHS = [(START, CENTER), (CENTER, KEEPER), (CENTER, (-6.0, 1.4)), ((-1.0, 6.0), (-4.5, 7.4))] + [(CENTER, p) for p in PORTALS]
MOUNDS = [(-12.0, -3.5, 5.0, 0.9), (11.0, -2.5, 4.5, 0.8), (9.0, 7.5, 4.0, 0.45), (-10.5, 9.0, 3.5, 0.5)]


def rim(a):
    c, s = abs(math.cos(a)) / 15.0, abs(math.sin(a)) / 13.8
    r = (c ** 2.4 + s ** 2.4) ** (-1.0 / 2.4)
    w = 1.0
    for k, amp in ((2, 0.02), (3, 0.04), (5, 0.035), (9, 0.018)):
        w += amp * math.cos(k * a + layout._hash(17.0 + k) * TAU)
    return r * w


def height(x, z):
    y = 0.0
    for mx, mz, mr, mh in MOUNDS:
        y += mh * layout._smooth(1.0 - H(x - mx, z - mz) / mr)
    flat = min(1.0, max(0.0, (H(x - HOUSE[0], z - HOUSE[1]) - 3.6) / 1.5))
    return y * flat + 0.05 * math.sin(x * 0.9 + 1.0) * math.cos(z * 0.8 + 2.0)


def path(x, z):
    wob = 0.3 * math.sin(x * 1.1 + z * 0.7)
    w = max(1.0 - max(0.0, min(1.0, (layout._seg_dist((x, z), a, b) + wob - 0.55) / 1.1)) for a, b in PATHS)
    return max(w, 1.0 - max(0.0, min(1.0, (H(x - CENTER[0], z - CENTER[1]) + wob - 1.7) / 1.2)))


def floating(name, radius, top, mask, n, steps, depth):
    """Island hanging in the air: grass on top, stone facets tapering to a tip."""
    k = Kit(name)
    data = {}
    size = max(radius(i / n * TAU) for i in range(n))
    rings = []

    def ring(points, color):
        r = [k.v(*p) for p in points]
        for v, p in zip(r, points):
            data[v] = color(p)
        rings.append(r)

    an = [i / n * TAU for i in range(n)]
    for f in [i / steps for i in range(1, steps)] + [0.97, 1.0]:
        ring([(math.cos(a) * radius(a) * f, top(math.cos(a) * radius(a) * f, math.sin(a) * radius(a) * f) - (0.1 if f == 1.0 else 0.0),
               math.sin(a) * radius(a) * f) for a in an], lambda p: (mask(p[0], p[2]), 1.0, 0.0))
    nt = len(rings)
    for li, (y, f, sh) in enumerate([(-0.06, 1.012, 0.8), (-0.13, 0.985, 0.6), (-0.24, 0.93, 0.62), (-0.42, 0.78, 0.55), (-0.62, 0.58, 0.48), (-0.82, 0.34, 0.42), (-0.96, 0.14, 0.38)]):
        pts = []
        for i, a in enumerate(an):
            facet = layout._hash(math.floor(i / 3) + 13.0 + (li // 2) * 7.0)
            facet2 = layout._hash(math.floor((i + 1) / 4) + 5.0 + li)
            r = radius(a) * f + (facet - 0.5) * size * 0.075 + (facet2 - 0.5) * size * 0.05 * min(li, 2) / 2
            pts.append((math.cos(a) * r, depth * (y - (facet2 - 0.5) * 0.05), math.sin(a) * r))
        ring(pts, lambda p, s=sh: (0.0, s, 0.0))
    mid, tip = k.v(0, top(0, 0), 0), k.v(0.4, -depth * 1.06, -0.3)
    data[mid], data[tip] = (mask(0, 0), 1.0, 0.0), (0.0, 0.35, 0.0)

    def add(vs, soft):
        f = k.bm.faces.new(vs)
        f.smooth = soft
        f.material_index = MATS.index("GardenIsland")
        for l in f.loops:
            l[k.uv].uv = (l.vert.co.x * 0.1, l.vert.co.y * 0.1)
            l[k.col] = (*data[l.vert], 1.0)

    for i in range(n):
        j = (i + 1) % n
        add([mid, rings[0][j], rings[0][i]], True)
        for q, (a, b) in enumerate(zip(rings, rings[1:])):
            add([a[i], a[j], b[j], b[i]], q < nt - 1)
        add([rings[-1][i], rings[-1][j], tip], False)
    k.bm.normal_update()
    if mid.normal.z < 0:
        bmesh.ops.reverse_faces(k.bm, faces=k.bm.faces)
    return k


# ------------------------------------------------------------------ bricks
def slab(k, poly, a, b, color, mat="GardenPalette", side=False):
    """Polygon (u, y) extruded from a to b along z; side = along x, u is z."""
    at = (lambda u, y, w: (w, y, u)) if side else (lambda u, y, w: (u, y, w))
    lo, hi = [k.v(*at(u, y, a)) for u, y in poly], [k.v(*at(u, y, b)) for u, y in poly]
    k.face(lo, color, mat)
    k.face(hi[::-1], color, mat)
    for i in range(len(poly)):
        j = (i + 1) % len(poly)
        k.face([lo[i], hi[i], hi[j], lo[j]], color, mat)


def tube(k, pts, r0, r1, color, n=6, mat="GardenPalette"):
    rings = []
    for i, p in enumerate(pts):
        t = (Vector(pts[min(i + 1, len(pts) - 1)]) - Vector(pts[max(i - 1, 0)])).normalized()
        u = t.cross(Vector((0.3, 0.1, 1.0))).normalized()
        w = t.cross(u)
        r = r0 + (r1 - r0) * i / (len(pts) - 1)
        rings.append([k.v(*(Vector(p) + (u * math.cos(q / n * TAU) + w * math.sin(q / n * TAU)) * r)) for q in range(n)])
    for a, b in zip(rings, rings[1:]):
        for q in range(n):
            k.face([a[q], a[(q + 1) % n], b[(q + 1) % n], b[q]], color, mat, True)
    k.face(rings[0], color, mat)
    k.face(rings[-1][::-1], color, mat)


def crystal(k, c, r, h, tilt=0.0):
    x, y, z = c
    ring = [(x + math.cos(i / 5 * TAU + tilt) * r, y + h * 0.42, z + math.sin(i / 5 * TAU + tilt) * r) for i in range(5)]
    for i in range(5):
        a, b = ring[i], ring[(i + 1) % 5]
        k.shade = lambda *q, v=0.35 + 0.6 * layout._hash(i + x * 7): v
        k.face([a, b, (x, y, z)], "white", "KeeperCrystal", uvs=[(0, 0.42), (0, 0.42), (0, 0)])
        k.face([b, a, (x + tilt * 0.05, y + h, z)], "white", "KeeperCrystal", uvs=[(0, 0.42), (0, 0.42), (0, 1)])


def rubble(k, spots, rnd, size=0.4, color="husk"):
    for x, y, z in spots:
        q = size * rnd.uniform(0.65, 1.25)
        k.box((x, y + q * 0.28, z), (q * 1.25, q * 0.8, q), color, S, 0.05, (rnd.uniform(-14, 14), rnd.uniform(0, 90), rnd.uniform(-14, 14)), 0.03)


# ------------------------------------------------------------------ the house: door side is +Z
def house(col):
    k = Kit("Hub_House")
    rnd = random.Random(4)
    k.shade = grad(-0.1, 1.5, 0.62, 1.0)
    # foundation: big old blocks, one corner has gone down with the rest of the home
    for sz in (-1, 1):
        for i in range(8):
            if sz == 1 and i == 7:
                continue
            k.box((-3.05 + i * 0.87 + rnd.uniform(-0.03, 0.03), 0.02 + rnd.uniform(-0.03, 0.02), sz * 2.55), (0.84, 0.46, 0.72), "husk", S, 0.06, (0, rnd.uniform(-3, 3), 0))
    for sx in (-1, 1):
        for i in range(5):
            if sx == 1 and i == 4:
                continue
            k.box((sx * 3.3, 0.02 + rnd.uniform(-0.03, 0.02), -1.8 + i * 0.9), (0.72, 0.46, 0.86), "husk", S, 0.06, (0, rnd.uniform(-3, 3), 0))
    k.box((3.75, 0.0, 3.0), (0.8, 0.45, 0.7), "husk", S, 0.06, (10, 28, -12))
    k.box((0, 0.03, 0), (6.0, 0.2, 4.6), "soil")
    # floorboards, some are missing
    for i in range(10):
        z, x = -2.03 + i * 0.45, -2.95
        while x < 2.9:
            ln = min(rnd.uniform(1.3, 2.6), 2.95 - x)
            if rnd.random() > 0.16 and ln > 0.35:
                k.box((x + ln / 2, 0.19 + rnd.uniform(-0.012, 0.012), z), (ln - 0.03, 0.08, 0.42), rnd.choice(("plank_old", "beam_light", "plank_old")), bevel=0.012, rot=(0, rnd.uniform(-0.8, 0.8), 0))
            x += ln
    # doorstep
    k.box((1.3, 0.0, 3.2), (1.7, 0.26, 0.7), "husk", S, 0.06, (0, 3, 0))

    k.shade = grad(0.0, 2.4, 0.7, 1.0)
    f0, f1 = 2.24, 2.54
    slab(k, [(-0.35, .2), (-0.35, 1.25), (-0.15, 1.4), (-0.1, 1.95), (0.2, 2.15), (0.3, 2.75), (0.8, 2.95), (1.25, 2.8), (1.7, 3.2), (2.35, 3.05), (2.5, 2.5), (2.95, 2.3),
             (2.95, .2), (2.02, .2), (2.02, 2.32), (0.58, 2.32), (0.58, .2)], f0, f1, "plaster")
    for x, h in ((0.47, 2.35), (2.13, 2.45)):
        k.box((x, .2 + h / 2, 2.39), (0.24, h, 0.46), "beam", bevel=0.03)
    k.box((1.32, 2.48, 2.39), (2.35, 0.26, 0.5), "beam", bevel=0.03, rot=(0, 0, -1.5))
    k.box((2.93, 1.25, 2.39), (0.28, 2.1, 0.44), "beam", bevel=0.03)
    k.sweep([(0.3, 0.45, 2.55), (-0.25, 1.25, 2.55)], 0.16, 0.07, "beam", side=(1, 0, 0))
    # stones showing where the plaster has come off
    for x, y, w in ((-0.2, 0.5, .5), (0.12, 0.78, .42), (-0.12, 1.02, .45), (2.6, 0.5, .5), (2.45, 0.78, .4), (1.5, 2.9, .5), (2.05, 2.9, .45), (0.75, 2.78, .4)):
        k.box((x, y, 2.4), (w, 0.24, 0.4), "husk", S, 0.05, (0, rnd.uniform(-2, 2), 0))
    # the door still hangs, half open
    c, s = math.cos(math.radians(62)), math.sin(math.radians(62))
    for i in range(4):
        u = 0.14 + i * 0.3
        k.box((0.62 + c * u, 1.2 + (0.04 if i == 3 else 0), 2.2 - s * u), (0.28, 1.95 - 0.12 * (i == 3), 0.07), ("red", "red", "red_dark", "red")[i], bevel=0.012, rot=(0, 62, 0))
    for y in (0.6, 1.8):
        k.box((0.62 + c * 0.6, y, 2.2 - s * 0.6), (1.12, 0.15, 0.13), "beam", bevel=0.015, rot=(0, 62, 0))
    # low rest of the front wall
    slab(k, [(-3.4, .2), (-3.4, 1.15), (-3.0, 1.0), (-2.75, 0.62), (-2.2, 0.55), (-1.9, .2)], f0, f1, "plaster")
    for x, y, w in ((-2.4, 0.42, .6), (-1.75, 0.36, .5), (-2.9, 0.5, .5)):
        k.box((x, y, 2.4), (w, 0.3, 0.42), "husk", S, 0.05, (0, rnd.uniform(-4, 4), 0))

    # back wall with a window, goes down to the right
    b0, b1 = -2.54, -2.24
    slab(k, [(-3.4, .2), (-3.4, 1.2), (1.9, 1.2), (2.1, 0.9), (2.55, 0.8), (2.7, .2)], b0, b1, "plaster")
    slab(k, [(-3.4, 1.2), (-3.4, 2.5), (-3.1, 2.75), (-2.5, 2.6), (-2.5, 1.2)], b0, b1, "plaster")
    slab(k, [(-2.5, 2.1), (-2.5, 2.6), (-2.1, 2.95), (-1.7, 2.7), (-1.5, 2.72), (-1.5, 2.1)], b0, b1, "plaster")
    slab(k, [(-1.5, 1.2), (-1.5, 2.72), (-0.9, 3.0), (0.4, 2.9), (0.9, 2.3), (1.2, 2.2), (1.5, 1.6), (1.9, 1.2)], b0, b1, "plaster")
    for y in (1.2, 2.12):
        k.box((-2.0, y, -2.39), (1.25, 0.16, 0.46), "beam", bevel=0.02)
    for x in (-2.5, -1.5):
        k.box((x, 1.66, -2.39), (0.15, 0.95, 0.46), "beam", bevel=0.02)
    k.box((-2.0, 1.66, -2.39), (0.07, 0.8, 0.07), "beam")
    k.box((-2.0, 1.68, -2.39), (0.9, 0.07, 0.07), "beam")
    k.box((-3.3, 1.35, -2.39), (0.3, 2.35, 0.46), "beam", bevel=0.03)
    for x, y, w in ((1.55, 1.2, .5), (1.95, 0.8, .5), (1.1, 1.95, .45), (2.35, 0.6, .5), (1.25, 1.5, .42)):
        k.box((x, y, -2.39), (w, 0.26, 0.42), "husk", S, 0.05, (0, rnd.uniform(-3, 3), 0))
    # side wall
    slab(k, [(-2.3, .2), (-2.3, 2.3), (-1.6, 2.1), (-1.3, 1.5), (-0.5, 1.35), (-0.2, 0.85), (0.6, 0.75), (0.9, .2)], -3.45, -3.15, "plaster", side=True)
    for z, y, w in ((-1.35, 1.45, .5), (-0.35, 1.0, .5), (0.45, 0.6, .55), (0.95, 0.38, .5)):
        k.box((-3.3, y, z), (0.42, 0.26, w), "husk", S, 0.05, (rnd.uniform(-3, 3), 0, 0))
    rubble(k, [(3.3, 0.0, 1.9), (3.9, 0.0, 1.3), (2.7, 0.2, -1.7), (-1.2, -0.02, 3.2), (-2.3, 0.0, 3.4), (3.6, 0, -2.9), (3.0, 0.2, -1.1), (-0.8, 0.2, 2.4)], rnd)
    k.box((2.2, 0.36, -0.6), (2.6, 0.2, 0.22), "beam", bevel=0.03, rot=(0, 38, 5))
    k.done(col)


def hearth(col):
    k = Kit("Hub_Hearth")
    rnd = random.Random(8)
    k.shade = grad(0.0, 1.6, 0.6, 1.0)
    for i in range(3):
        k.box((-0.72 + i * 0.72, 0.14, 0.28), (0.7, 0.3, 1.25), "husk", S, 0.05, (0, rnd.uniform(-2, 2), 0))
    for sx in (-1, 1):
        for i in range(3):
            k.box((sx * 0.78 + rnd.uniform(-0.02, 0.02), 0.47 + i * 0.36, 0.05), (0.46, 0.35, 0.86), "husk", S, 0.05, (0, rnd.uniform(-3, 3), 0))
    k.box((0, 0.8, -0.32), (1.2, 1.1, 0.12), "coal")
    k.box((0, 0.31, 0.1), (1.1, 0.04, 0.8), "coal")
    k.box((0, 1.5, 0.02), (1.95, 0.3, 0.9), "husk", S, 0.05)
    k.box((0, 1.72, 0.12), (2.3, 0.15, 1.05), "beam_light", bevel=0.03, rot=(0, 0, 0.8))
    y = 1.8
    for i in range(6):
        w = 1.32 - i * 0.07
        for sx in ((-1, 1) if i < 5 else (-1,)):
            k.box((sx * w * 0.25, y + 0.18, -0.05), (w * 0.5 - 0.015, 0.35, 0.78 - i * 0.02), "husk", S, 0.05, (0, rnd.uniform(-3, 3), rnd.uniform(-1.5, 1.5)))
        y += 0.36
    # logs
    for z, r, c in ((0.0, 8, "beam_light"), (0.22, -14, "beam"), (0.1, 3, "beam_light")):
        k.box((0.0, 0.42 + (0.13 if r == 3 else 0), z), (0.8, 0.14, 0.15), c, bevel=0.03, rot=(0, r * 1.5, r * 0.3))
    # what still stands on the mantelpiece
    k.lathe([(0.075, 1.8), (0.09, 1.98), (0.085, 2.0)], 8, "clay", center=(-0.85, 0, 0.3))
    k.lathe([(0.07, 1.8), (0.12, 1.88), (0.12, 2.0), (0.05, 2.1), (0.07, 2.16)], 8, "iron", center=(0.8, 0, 0.32))
    k.box((0.45, 1.93, 0.25), (0.26, 0.3, 0.04), "gold", bevel=0.01, rot=(-10, 6, 0))
    k.box((0.45, 1.93, 0.275), (0.18, 0.22, 0.02), "linen", rot=(-10, 6, 0))
    k.done(col)


def chair(col):
    """Her rocking chair, front is +Z. The knitting is still there."""
    k = Kit("Hub_Chair")
    k.shade = grad(0.0, 0.9, 0.65, 1.0)
    W = "beam_light"
    for sx in (-0.3, 0.3):
        k.sweep([(sx, 0.17, -0.62), (sx, 0.05, -0.3), (sx, 0.02, 0.0), (sx, 0.05, 0.3), (sx, 0.15, 0.55)], 0.07, 0.06, W, side=(1, 0, 0))
        k.box((sx, 0.27, 0.26), (0.07, 0.46, 0.07), W, bevel=0.01)
        k.sweep([(sx, 0.05, -0.25), (sx, 0.5, -0.27), (sx, 1.25, -0.48)], 0.07, 0.07, W, side=(1, 0, 0))
        k.box((sx, 0.72, 0.02), (0.08, 0.05, 0.62), W, bevel=0.01)
        k.box((sx, 0.6, 0.26), (0.06, 0.24, 0.06), W)
    k.box((0, 0.48, 0.0), (0.68, 0.07, 0.64), "plank_old", bevel=0.015)
    for x in (-0.15, 0.0, 0.15):
        k.sweep([(x, 0.5, -0.28), (x, 1.2, -0.47)], 0.07, 0.035, "plank_old", side=(1, 0, 0))
    k.sweep([(-0.34, 1.23, -0.48), (0, 1.3, -0.5), (0.34, 1.23, -0.48)], 0.07, 0.13, W, side=(0, 0, 1))
    k.box((0, 0.545, 0.02), (0.55, 0.07, 0.52), "red", bevel=0.03)
    # a scarf with no end and the ball it comes from
    k.sweep([(-0.05, 0.6, 0.12), (0.02, 0.6, 0.28), (0.04, 0.42, 0.34), (0.03, 0.16, 0.36), (0.1, 0.03, 0.5), (0.3, 0.02, 0.62)], 0.2, 0.025, "mustard", side=(1, 0, 0))
    k.lathe([(0.02, 0.0), (0.1, 0.03), (0.14, 0.12), (0.1, 0.21), (0.02, 0.24)], 9, "red", center=(0.52, 0, 0.66))
    for a in (0.5, -0.4):
        k.sweep([(-0.12, 0.62, 0.05), (-0.12 + 0.3 * math.cos(a), 0.68, 0.05 + 0.3 * math.sin(a))], 0.018, 0.018, "linen")
    k.done(col)


def stall(col):
    """Shelves and a patched awning behind the Keeper, front is +Z, he stands at the origin."""
    k = Kit("Hub_Stall")
    rnd = random.Random(3)
    k.shade = grad(0.0, 2.2, 0.6, 1.0)
    for x, h in ((-1.75, 2.75), (1.75, 2.6)):
        tube(k, [(x, -0.1, -1.55), (x + 0.03, h * 0.5, -1.56), (x - 0.02, h, -1.52)], 0.075, 0.06, "beam_light")
        tube(k, [(x * 1.12, -0.1, -0.2), (x * 1.13, h * 0.5, -0.18), (x * 1.1, h + 0.42, -0.22)], 0.07, 0.055, "beam_light")
    for y, w in ((0.45, 3.4), (1.15, 3.35), (1.85, 3.3)):
        k.box((0, y, -1.5), (w, 0.07, 0.5), "plank_old", bevel=0.015, rot=(0, 0, rnd.uniform(-0.8, 0.8)))
    k.box((-0.6, 1.15, -1.72), (0.08, 1.5, 0.05), "beam_light", rot=(0, 0, 22))
    # cloth: striped, sagging, with patches
    n, m = 8, 4
    at = lambda i, j: (-1.98 + 3.96 * i / n, 2.72 + 0.46 * j / m - 0.15 * math.sin(math.pi * i / n) - 0.1 * math.sin(math.pi * j / m) + (0.05 if i % 2 else 0) * (j == m),
                       -1.75 + 1.75 * j / m)
    k.shade = lambda x, y, z: 0.8 + 0.2 * (z + 1.8) / 1.8
    grid = [[k.v(*at(i, j)) for j in range(m + 1)] for i in range(n + 1)]
    for i in range(n):
        for j in range(m):
            c = "red" if i % 2 else "plaster"
            c = {(2, 1): "mustard", (5, 2): "plaster_old", (6, 3): "leaf_teal"}.get((i, j), c)
            k.face([grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]], c, smooth=True)
        a, b = at(i, m), at(i + 1, m)
        mid = ((a[0] + b[0]) / 2, min(a[1], b[1]) - 0.3, a[2] + 0.02)
        k.face([a, mid, b], "red" if i % 2 else "plaster")
    # goods nobody has asked for yet
    k.shade = grad(0.0, 2.2, 0.75, 1.0)
    for x, y, r, h, c in ((-1.4, .49, .15, .34, "clay"), (-1.0, .49, .12, .26, "iron"), (1.35, .49, .17, .4, "plank"), (0.95, 1.19, .11, .3, "leaf_teal"),
                          (1.4, 1.19, .13, .24, "clay"), (-1.45, 1.19, .1, .3, "gold"), (-0.45, 1.89, .12, .22, "clay"), (1.3, 1.89, .1, .3, "iron")):
        k.lathe([(r * 0.7, y), (r, y + h * 0.3), (r * 0.9, y + h * 0.7), (r * 0.5, y + h * 0.85), (r * 0.62, y + h)], 8, c, center=(x, 0, -1.48))
    for x, y, h, c in ((0.55, 1.19, .34, "red"), (0.63, 1.19, .3, "mustard"), (0.71, 1.19, .36, "leaf_teal"), (-1.2, 1.89, .32, "violet"), (-1.12, 1.89, .36, "red_dark"), (-1.03, 1.89, .3, "clay")):
        k.box((x, y + h / 2, -1.5), (0.07, h, 0.26), c, bevel=0.01, rot=(0, 0, rnd.uniform(-4, 4)))
    k.box((0.2, 0.68, -1.5), (0.7, 0.38, 0.4), "plank", bevel=0.02, rot=(0, 5, 0))
    k.box((2.35, 0.3, -0.9), (0.7, 0.62, 0.7), "plank", bevel=0.03, rot=(0, 18, 0))
    k.box((2.35, 0.62, -0.9), (0.76, 0.07, 0.76), "beam_light", bevel=0.02, rot=(0, 18, 0))
    k.lathe([(0.26, 0.0), (0.38, 0.12), (0.36, 0.4), (0.16, 0.56), (0.2, 0.66)], 9, "linen", center=(-2.35, 0, -0.75))
    # what he keeps for himself: every Vabo has its place
    for i, x in enumerate((-0.75, -0.35, 0.05)):
        crystal(k, (x, 1.21, -1.45), 0.09, 0.26, i * 0.4)
    for i, x in enumerate((0.15, 0.5, 0.85)):
        crystal(k, (x, 1.91, -1.45), 0.085, 0.24, i * 0.5)
    k.done(col, weld=False)


# ------------------------------------------------------------------ garden and small things
def fence(col, name, broken):
    k = Kit(name)
    rnd = random.Random(2 + broken)
    k.shade = grad(0.0, 0.9, 0.6, 1.0)
    for i, x in enumerate((-1.1, 0.0, 1.1)):
        k.box((x, 0.42, 0), (0.15, 1.05, 0.15), "beam_light", bevel=0.03, rot=(rnd.uniform(-5, 5), rnd.uniform(-9, 9), rnd.uniform(-5, 5) + 13 * (broken and i == 2)))
    if broken:
        k.box((-0.55, 0.72, 0.09), (1.25, 0.12, 0.05), "plank_old", bevel=0.015, rot=(0, 0, 3))
        k.box((-0.35, 0.38, 0.09), (1.7, 0.12, 0.05), "plank_old", bevel=0.015, rot=(0, 0, -4))
        k.box((0.8, 0.24, 0.12), (1.05, 0.12, 0.05), "plank_old", bevel=0.015, rot=(0, 0, -24))
    else:
        k.box((0, 0.72, 0.09), (2.5, 0.12, 0.05), "plank_old", bevel=0.015, rot=(0, 0, 1.5))
        k.box((0, 0.38, 0.09), (2.45, 0.12, 0.05), "plank_old", bevel=0.015, rot=(0, 0, -1.2))
    k.done(col)


def bed(col):
    k = Kit("Hub_Bed")
    rnd = random.Random(6)
    k.shade = grad(-0.05, 0.3, 0.6, 1.0)
    for sz in (-1, 1):
        k.box((0, 0.12, sz * 0.62), (2.6, 0.3, 0.1), "plank_old", bevel=0.02, rot=(0, rnd.uniform(-1, 1), sz * 1.0))
    for sx in (-1, 1):
        k.box((sx * 1.27, 0.12, 0), (0.1, 0.3, 1.2), "plank_old", bevel=0.02)
        for sz in (-1, 1):
            k.box((sx * 1.27, 0.16, sz * 0.62), (0.14, 0.42, 0.14), "beam_light", bevel=0.02)
    n = 10
    at = lambda i, j: (-1.22 + 2.44 * i / n, 0.17 + 0.09 * math.sin(math.pi * j / 4) * (0.6 + 0.4 * math.sin(i * 1.7)) , -0.57 + 1.14 * j / 4)
    for i in range(n):
        for j in range(4):
            k.face([at(i, j), at(i, j + 1), at(i + 1, j + 1), at(i + 1, j)], "brown" if (i + j) % 3 else "soil")
    k.done(col)


def withered(col):
    k = Kit("Hub_Withered")
    rnd = random.Random(12)
    k.shade = grad(0.1, 0.8, 0.6, 1.0)
    for i in range(9):
        x, z = -1.0 + i * 0.25 + rnd.uniform(-0.06, 0.06), rnd.uniform(-0.35, 0.35)
        a, h = rnd.uniform(0, TAU), rnd.uniform(0.45, 0.85)
        dx, dz = math.cos(a), math.sin(a)
        pts = [(x, 0.15, z), (x + dx * 0.04, 0.2 + h * 0.6, z + dz * 0.04), (x + dx * 0.18, 0.2 + h, z + dz * 0.18), (x + dx * 0.36, 0.2 + h * 0.72, z + dz * 0.36)]
        k.sweep(pts, 0.035, 0.035, "dry_dark", taper=lambda t: 1.0 - 0.5 * t)
        for q in range(2):
            k.leaf((x + dx * 0.03, 0.3 + h * (0.25 + q * 0.3), z + dz * 0.03), a + 2.0 + q * 2.4, 0.3, 0.13, -0.2, 0.9, rnd.choice(("dry", "clay", "dry_dark")))
        k.leaf(pts[3], a, 0.16, 0.16, -1.0, 0.6, rnd.choice(("clay", "brown", "dry")))
    k.done(col, weld=False)


def sprouts(col):
    k = Kit("Hub_Sprouts")
    rnd = random.Random(21)
    for i in range(17):
        x, z = -1.05 + (i % 9) * 0.262 + rnd.uniform(-0.05, 0.05), (-0.25 if i < 9 else 0.24) + rnd.uniform(-0.07, 0.07)
        a, h = rnd.uniform(0, TAU), rnd.uniform(0.16, 0.36)
        k.shade = lambda *q: 0.85
        k.sweep([(x, 0.16, z), (x + 0.02, 0.2 + h, z)], 0.028, 0.028, "bright", "GardenFoliage")
        k.shade = lambda *q: 1.0
        for s in range(3):
            k.leaf((x + 0.015, 0.18 + h * (0.55 + s * 0.2), z), a + s * 2.1, 0.22, 0.13, 0.75, 0.35, ("bright", "lime", "leaf")[s])
        if i in (2, 6, 11, 15):
            for p in range(5):
                k.leaf((x + 0.02, 0.22 + h, z), p / 5 * TAU, 0.12, 0.1, 0.5, 0.2, "white" if i % 2 else "pink_light", segs=1, tip=0.6)
            k.lathe([(0.03, 0.22 + h), (0.026, 0.26 + h)], 5, "gold", "GardenFoliage", center=(x + 0.02, 0, z))
    # a new plank in the old frame: somebody has been here
    k.box((0.35, 0.2, 0.69), (1.5, 0.2, 0.05), "plank", bevel=0.015)
    k.done(col, weld=False)


def bench(col):
    k = Kit("Hub_Bench")
    k.shade = grad(0.0, 0.7, 0.6, 1.0)
    for sx in (-0.78, 0.78):
        k.box((sx, 0.2, 0), (0.3, 0.44, 0.5), "husk", S, 0.05, (0, sx * 4, 0))
        k.sweep([(sx * 0.9, 0.42, -0.18), (sx * 0.9, 0.98, -0.34)], 0.1, 0.08, "beam_light", side=(1, 0, 0))
    for i in range(3):
        k.box((0, 0.455, -0.17 + i * 0.185), (2.1, 0.07, 0.17), "plank" if i != 1 else "beam_light", bevel=0.018, rot=(0, (0.6, -0.4, 0.3)[i], 0))
    for y in (0.7, 0.9):
        k.box((0, y, -0.21 - (y - 0.7) * 0.3), (2.05, 0.15, 0.06), "plank", bevel=0.018, rot=(-15, 0, 0.5))
    k.box((0.62, 0.52, 0.02), (0.44, 0.09, 0.4), "red", bevel=0.035, rot=(0, 9, 0))
    k.done(col)


def lantern(col):
    k = Kit("Hub_Lantern")
    k.shade = grad(0.0, 1.8, 0.6, 1.0)
    for x, z in ((0.15, 0.1), (-0.14, 0.12), (0.02, -0.17)):
        k.box((x, 0.06, z), (0.3, 0.26, 0.28), "husk", S, 0.05, (6, x * 200, 5))
    tube(k, [(0, -0.1, 0), (0.02, 1.2, 0.01), (-0.02, 2.35, 0)], 0.075, 0.055, "beam_light")
    k.sweep([(-0.12, 2.22, 0), (0.62, 2.3, 0)], 0.07, 0.07, "beam_light", side=(0, 0, 1))
    k.sweep([(0.0, 1.85, 0), (0.36, 2.24, 0)], 0.05, 0.05, "beam_light", side=(0, 0, 1))
    k.box((0.52, 2.17, 0), (0.02, 0.2, 0.02), "iron_dark")
    k.shade = lambda *a: 1.0
    k.lathe([(0.15, 1.66), (0.16, 1.7), (0.1, 1.72)], 6, "iron_dark", center=(0.52, 0, 0), smooth=False)
    k.lathe([(0.17, 2.0), (0.13, 2.06), (0.03, 2.12)], 6, "iron_dark", center=(0.52, 0, 0), smooth=False)
    for i in range(6):
        a = i / 6 * TAU
        k.box((0.52 + math.cos(a) * 0.125, 1.86, math.sin(a) * 0.125), (0.022, 0.3, 0.022), "iron_dark")
    k.lathe([(0.07, 1.72), (0.1, 1.8), (0.09, 1.92), (0.03, 2.0)], 6, "ember", "GardenGlow", center=(0.52, 0, 0), smooth=False)
    k.done(col)


def dead_tree(col):
    k = Kit("Hub_DeadTree")
    k.shade = grad(0.0, 2.2, 0.6, 1.0)
    W = "plank_old"
    tube(k, [(0, -0.3, 0), (0.04, 0.35, 0.02), (0.18, 1.3, -0.05), (0.08, 2.2, 0.05), (0.32, 3.1, 0.1), (0.2, 3.9, 0.0)], 0.36, 0.1, W, 7)
    for i in range(5):
        a = i / 5 * TAU + 0.3
        tube(k, [(math.cos(a) * 0.15, 0.3, math.sin(a) * 0.15), (math.cos(a) * 0.45, 0.06, math.sin(a) * 0.45), (math.cos(a) * 0.85, -0.12, math.sin(a) * 0.85)], 0.14, 0.04, W, 5)
    for pts, r in (([(0.12, 1.9, 0), (0.75, 2.5, 0.25), (1.5, 2.75, 0.3), (2.1, 3.2, 0.45)], 0.15), ([(0.1, 2.3, 0), (-0.55, 2.9, -0.2), (-0.9, 3.6, -0.15), (-1.5, 3.95, -0.35)], 0.13),
                   ([(0.3, 3.0, 0.1), (0.7, 3.6, -0.3), (0.75, 4.3, -0.55)], 0.09), ([(0.22, 3.3, 0.05), (-0.1, 3.9, 0.4), (0.05, 4.5, 0.6)], 0.08),
                   ([(1.45, 2.74, 0.3), (1.9, 2.6, 0.75), (2.35, 2.75, 0.95)], 0.07), ([(-0.88, 3.5, -0.15), (-0.75, 4.1, 0.15)], 0.06), ([(0.95, 2.6, 0.27), (1.15, 3.15, 0.05), (1.5, 3.55, 0.0)], 0.06)):
        tube(k, pts, r, 0.02, W, 5)
    # three leaves hold on
    for p, a in (((2.1, 3.18, 0.45), 0.4), ((-1.48, 3.93, -0.35), 2.8), ((0.75, 4.25, -0.55), 1.2)):
        k.leaf(p, a, 0.3, 0.17, -0.3, 0.7, "orange")
    # the swing has one rope left
    k.sweep([(1.2, 2.66, 0.28), (1.22, 0.75, 0.3)], 0.035, 0.035, "dry")
    k.box((1.3, 0.55, 0.3), (0.62, 0.05, 0.24), "plank", bevel=0.012, rot=(8, 12, -58))
    k.done(col, weld=False)


def drift(col):
    """A piece of the house that floats away and does not hurry."""
    k = floating("Hub_Drift", lambda a: 2.5 + 0.35 * math.cos(3 * a) + 0.2 * math.cos(5 * a + 1), lambda x, z: 0.05 * math.sin(x * 2), lambda x, z: 0.0, 24, 3, 3.6)
    k.shade = grad(0.0, 2.2, 0.7, 1.0)
    slab(k, [(-1.5, -.1), (-1.5, 1.3), (-1.1, 1.5), (-0.6, 1.35), (-0.6, -.1)], -0.15, 0.15, "plaster")
    slab(k, [(-0.6, -.1), (-0.6, 0.9), (0.4, 0.9), (0.4, -.1)], -0.15, 0.15, "plaster")
    slab(k, [(0.4, -.1), (0.4, 2.5), (0.7, 2.7), (1.1, 2.2), (1.3, 1.4), (1.6, 1.0), (1.7, -.1)], -0.15, 0.15, "plaster")
    k.box((-0.1, 0.92, 0), (1.25, 0.15, 0.42), "beam", bevel=0.02)
    k.box((0.42, 1.5, 0), (0.15, 1.2, 0.4), "beam", bevel=0.02)
    k.box((-0.35, 2.0, 0), (1.5, 0.16, 0.4), "beam", bevel=0.02, rot=(0, 0, -14))
    k.done(col, weld=False)


# ------------------------------------------------------------------ scenes
WALL, LOW = 64, 256  # the camera bumps into WALL, LOW stops only the feet
BOXES = {  # piece: layer, [(centre, size, yaw)]
    "Hub_House": (WALL, [((0.05, 1.3, 2.39), (0.95, 2.6, 0.34), 0), ((2.55, 1.4, 2.39), (1.05, 2.8, 0.34), 0), ((1.3, 2.75, 2.39), (1.5, 0.8, 0.34), 0), ((-2.65, 0.6, 2.39), (1.6, 0.9, 0.36), 0),
                         ((-1.05, 1.5, -2.39), (4.7, 2.8, 0.34), 0), ((2.0, 0.6, -2.39), (1.5, 1.2, 0.36), 0), ((-3.3, 1.0, -1.1), (0.34, 2.0, 2.6), 0), ((-3.3, 0.5, 0.65), (0.34, 0.7, 1.0), 0)]),
    "Hub_Hearth": (WALL, [((0, 0.15, 0.28), (2.15, 0.32, 1.25), 0), ((0, 1.0, 0.0), (2.0, 2.0, 0.95), 0), ((0, 2.8, -0.05), (1.3, 2.0, 0.8), 0)]),
    "Hub_Chair": (LOW, [((0, 0.6, -0.05), (0.75, 1.2, 0.9), 0)]),
    "Hub_Stall": (WALL, [((0, 1.2, -1.5), (3.6, 2.6, 0.55), 0), ((2.35, 0.32, -0.9), (0.78, 0.68, 0.78), 18), ((-2.35, 0.32, -0.75), (0.7, 0.64, 0.7), 0), ((1.95, 1.3, -0.2), (0.16, 2.6, 0.16), 0), ((-1.95, 1.3, -0.2), (0.16, 2.6, 0.16), 0)]),
    "Hub_Fence": (LOW, [((0, 0.45, 0.03), (2.5, 1.1, 0.22), 0)]),
    "Hub_FenceBroken": (LOW, [((-0.1, 0.45, 0.03), (2.5, 1.0, 0.22), 0)]),
    "Hub_Bed": (LOW, [((0, 0.12, 0), (2.66, 0.34, 1.36), 0)]),
    "Hub_Withered": None, "Hub_Sprouts": None, "Hub_Drift": None,
    "Hub_Bench": (LOW, [((0, 0.25, 0.0), (2.1, 0.5, 0.56), 0), ((0, 0.7, -0.25), (2.1, 0.6, 0.18), 0)]),
    "Hub_Lantern": (LOW, [((0, 1.1, 0), (0.42, 2.3, 0.42), 0)]),
    "Hub_DeadTree": (128, [((0.08, 1.4, 0), (0.6, 3.0, 0.6), 0)]),
}
# the threshold of the house: a low frustum instead of steps, so nobody has to jump into it
RAMP = [(x * a, y, z * b) for y, a, b in ((0.235, 3.62, 2.9), (-0.1, 4.4, 3.75)) for x in (-1, 1) for z in (-1, 1)]


def vec(p):
    return ", ".join("%g" % round(c, 4) for c in p)


def write_scene(name, faces=None):
    head, subs, nodes = [], [], []
    head.append('[ext_resource type="ArrayMesh" path="%s/meshes/%s.res" id="mesh"]' % (RES, name))
    spec = (8, []) if faces else BOXES[name]
    if spec is None:
        nodes.append('[node name="%s" type="MeshInstance3D"]\nmesh = ExtResource("mesh")' % name)
    else:
        nodes.append('[node name="%s" type="StaticBody3D"]\ncollision_layer = %d\ncollision_mask = 0' % (name, spec[0]))
        nodes.append('[node name="Mesh" type="MeshInstance3D" parent="."]\nmesh = ExtResource("mesh")')
        shapes = [("BoxShape3D", "size = Vector3(%s)" % vec(s), c, yaw) for c, s, yaw in spec[1]]
        if name == "Hub_House":
            shapes.append(("ConvexPolygonShape3D", "points = PackedVector3Array(%s)" % ", ".join(vec(p) for p in RAMP), (0, 0, 0), 0))
        if faces:
            shapes.append(("ConcavePolygonShape3D", "data = PackedVector3Array(%s)" % ", ".join(vec(p) for p in faces), (0, 0, 0), 0))
        for i, (kind, body, c, yaw) in enumerate(shapes):
            subs.append('[sub_resource type="%s" id="shape%d"]\n%s' % (kind, i, body))
            a = math.radians(yaw)
            nodes.append('[node name="Shape%d" type="CollisionShape3D" parent="."]\ntransform = Transform3D(%s, 0, %s, 0, 1, 0, %s, 0, %s, %s)\nshape = SubResource("shape%d")'
                         % (i, *("%g" % round(v, 5) for v in (math.cos(a), math.sin(a), -math.sin(a), math.cos(a))), vec(c), i))
    with open(os.path.join(OUT, name + ".tscn"), "w", encoding="utf-8", newline="\n") as f:
        f.write("[gd_scene format=3]\n\n" + "\n".join(head) + "\n\n" + "".join(s + "\n\n" for s in subs) + "\n\n".join(nodes) + "\n")


def write_plants():
    """Thick grass on the living side, dry tufts around the house and the garden."""
    rnd = random.Random(33)
    keep = [(HOUSE, 4.3), (KEEPER, 2.6), (CENTER, 2.3), ((3.6, 6.0), 1.5), ((-2.3, 4.6), 0.6)] + [(p, 2.75) for p in PORTALS]
    beds = [(-6.4, 9.2), (-5.2, 7.2), (-8.4, 7.4)]
    rows = {n: [] for n in ("Grass_A", "Grass_B", "Dry", "BigLeaf_A", "Flowers_White", "Flowers_Pink")}

    def free(x, z, extra=0.0):
        a = math.atan2(z, x)
        return (H(x, z) < rim(a) - 0.45 and path(x, z) < 0.3 and all(H(x - c[0], z - c[1]) > r + extra for c, r in keep)
                and all(H(x - b[0], z - b[1]) > 1.55 for b in beds))

    def put(kind, x, z, lo, hi):
        s, a = rnd.uniform(lo, hi), rnd.uniform(0, TAU)
        c, q = math.cos(a) * s, math.sin(a) * s
        rows[kind] += [c, 0, q, x, 0, s, 0, height(x, z) - 0.02, -q, 0, c, z]

    for i in range(110):
        cx, cz = rnd.uniform(-15, 15), rnd.uniform(-14, 14)
        if not free(cx, cz):
            continue
        dead = min(H(cx - GARDEN[0], cz - GARDEN[1]) - 5.5, H(cx - HOUSE[0], cz - HOUSE[1]) - 5.5) < 0
        for j in range(rnd.randint(7, 13) if dead else rnd.randint(14, 26)):
            r, a = abs(rnd.gauss(0, 1.0)), rnd.uniform(0, TAU)
            x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
            if free(x, z):
                if dead:
                    put("Dry", x, z, 0.8, 1.35)
                else:
                    put(rnd.choice(("Grass_A", "Grass_A", "Grass_B")), x, z, 0.85, 1.35)
        if not dead and rnd.random() < 0.42:
            for j in range(rnd.randint(2, 4)):
                x, z = cx + rnd.uniform(-0.7, 0.7), cz + rnd.uniform(-0.7, 0.7)
                if free(x, z):
                    put(rnd.choice(("Flowers_White", "Flowers_White", "Flowers_Pink")), x, z, 0.75, 1.1)
        if not dead and rnd.random() < 0.2 and free(cx, cz, 0.6):
            put("BigLeaf_A", cx, cz, 0.55, 0.85)
    meshes = {n: "res://assets/models/environment/sunken_gardens/meshes/%s.res" % ("Grass_B" if n == "Dry" else n) for n in rows}
    text = '[gd_scene format=3]\n\n[ext_resource type="Material" path="res://assets/materials/level01_plants/Mat_level01_foliage.tres" id="green"]\n'
    text += '[ext_resource type="Material" path="%s/materials/Mat_hub_dry.tres" id="dry"]\n' % RES
    text += "".join('[ext_resource type="ArrayMesh" path="%s" id="%s"]\n' % (meshes[n], n) for n in rows)
    for n, b in rows.items():
        text += '\n[sub_resource type="MultiMesh" id="mm_%s"]\ntransform_format = 1\ninstance_count = %d\nmesh = ExtResource("%s")\nbuffer = PackedFloat32Array(%s)\n' % (n, len(b) // 12, n, vec(b))
    text += '\n[node name="Hub_Plants" type="Node3D"]\n'
    for n, b in rows.items():
        over = "" if n.startswith("Flowers") else 'material_override = ExtResource("%s")\n' % ("dry" if n == "Dry" else "green")
        text += '\n[node name="%s" type="MultiMeshInstance3D" parent="."]\n%scast_shadow = 0\ngi_mode = 0\nmultimesh = SubResource("mm_%s")\n' % (n, over, n)
        print("PLANTS", n, len(b) // 12)
    with open(os.path.join(OUT, "Hub_Plants.tscn"), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def write_import(names):
    """First import only: external materials and meshes as files. Later Godot keeps the settings itself."""
    where = os.path.join(OUT, "hub_kit.glb.import")
    if os.path.exists(where):
        return
    mats = {"GardenPalette": "res://assets/materials/sunken_gardens/Mat_garden_palette.tres", "GardenFoliage": "res://assets/materials/level01_plants/Mat_level01_foliage.tres",
            "GardenStone": RES + "/materials/Mat_hub_stone.tres", "GardenIsland": RES + "/materials/Mat_hub_island.tres", "GardenGlow": RES + "/materials/Mat_hub_glow.tres",
            "KeeperCrystal": "res://assets/materials/keeper_props/Mat_keeper_crystal.tres"}
    sub = {"materials": {m: {"use_external/enabled": True, "use_external/fallback_path": p, "use_external/path": p} for m, p in mats.items()},
           "meshes": {"hub_kit_" + n: {"generate/lightmap_uv": 0, "generate/lods": 1, "generate/shadow_meshes": 0, "lods/normal_merge_angle": 20.0, "save_to_file/enabled": True,
                                       "save_to_file/fallback_path": "%s/meshes/%s.res" % (RES, n), "save_to_file/path": "%s/meshes/%s.res" % (RES, n)} for n in names}}
    with open(where, "w", encoding="utf-8", newline="\n") as f:
        f.write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\nsource_file="%s/hub_kit.glb"\n\n[params]\n\n_subresources=%s\n' % (RES, json.dumps(sub, indent=0)))


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for m in MATS:
        mat = bpy.data.materials.new(m)
        mat.use_nodes = True
        nt = mat.node_tree
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(os.path.join(ROOT, "assets", "_master", "MasterTexture_v2.png"), check_existing=True)
        tex.interpolation = "Closest"
        nt.links.new(tex.outputs[0], nt.nodes["Principled BSDF"].inputs["Base Color"])
        mat.use_backface_culling = m in ("GardenStone", "GardenIsland")
    kit = bpy.data.collections.new("Hub")
    bpy.context.scene.collection.children.link(kit)
    os.makedirs(os.path.join(OUT, "meshes"), exist_ok=True)

    ground = floating("Hub_Island", rim, height, path, 84, 10, 12.0).done(kit, weld=False)
    ground.data.calc_loop_triangles()
    faces = [(v.x, v.z, -v.y) for t in ground.data.loop_triangles for v in (ground.data.vertices[i].co for i in reversed(t.vertices))]
    house(kit)
    hearth(kit)
    chair(kit)
    stall(kit)
    fence(kit, "Hub_Fence", False)
    fence(kit, "Hub_FenceBroken", True)
    bed(kit)
    withered(kit)
    sprouts(kit)
    bench(kit)
    lantern(kit)
    dead_tree(kit)
    drift(kit)
    for s in STATS:
        print("TRIS %-18s %d" % s)

    write_import([o.name for o in kit.objects])
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "hub_kit.glb"), export_format="GLB", use_selection=True, export_yup=True,
                              export_materials="EXPORT", export_image_format="NONE", export_vertex_color="NAME", export_vertex_color_name="Col",
                              export_all_vertex_colors=False, export_normals=True, export_tangents=False, export_animations=False)
    write_scene("Hub_Island", faces)
    for name in BOXES:
        write_scene(name)
    write_plants()
    # spread out for editing
    x = 18.0
    for o in list(kit.objects)[1:]:
        w = max(o.dimensions.x, 1.0)
        o.location.x = x + w / 2
        x += w + 1.0
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "hub.blend"), compress=True)


main()
