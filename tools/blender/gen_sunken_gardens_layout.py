# Sunken Gardens (level 2): island outlines, heights and crossings. Pure Python, no bpy.
# Used by gen_sunken_gardens.py. Coordinates are Godot's: x right, y up, z towards the viewer;
# y = 0 is the water surface.
import json
import math

WATER_GAP = 2.3      # main path gap, metres (one running jump = 3.9 m, limit in the brief 2.6 m)
PAD_R = {"S": 1.25, "M": 1.65, "L": 2.2}
PAD_Y = 0.45         # pad top above water at rest
PIER_LEN = 4.4
PIER_OVERLAP = 0.7

# rx, rz, H (plateau height), seed, squareness; mounds: (x, z, radius, height)
ISLANDS = {
    "Start":      dict(rx=9.5, rz=8.5, h=1.2, seed=1, mounds=[(5.5, 4.5, 5.0, 0.9), (-6.5, 4.5, 4.0, 0.6)]),
    "Planters":   dict(rx=11.0, rz=10.0, h=1.2, seed=2, mounds=[(-8.0, 2.0, 5.0, 1.0), (6.5, -6.0, 3.5, 0.5)]),
    "Greenhouse": dict(rx=9.0, rz=14.0, h=1.4, seed=3, mounds=[(-7.5, -6.0, 3.0, 0.6), (-7.5, 8.0, 3.0, 0.5)]),
    "Columns":    dict(rx=10.5, rz=9.5, h=1.2, seed=4, mounds=[(-4.0, -7.0, 4.0, 0.9)]),
    "Gate":       dict(rx=5.0, rz=4.6, h=1.4, seed=5, mounds=[]),
    "Arena":      dict(rx=20.0, rz=22.0, h=1.6, seed=6, mounds=[(-12.5, 16.0, 4.0, 0.7), (12.5, 16.5, 4.0, 0.8)]),
    "SideRock":   dict(rx=2.9, rz=2.7, h=1.4, seed=7, mounds=[]),
    "LotusIsle":  dict(rx=7.0, rz=6.5, h=1.6, seed=8, mounds=[(1.0, -3.5, 3.5, 0.7)]),
}
# from, to, direction (x, z), crossing, anchor on the target island
CHAIN = [
    ("Start", "Planters", (-0.64, -0.77), [("L", 0.6), ("M", -0.6)], (0, 0)),
    ("Planters", "Greenhouse", (-0.36, -0.93), [("M", -0.7), ("S", 0.7)], (0, 0)),
    ("Greenhouse", "Columns", (0.93, -0.37), [("S", 0.8), ("M", -0.5), ("S", 0.6)], (0, 0)),
    ("Columns", "Gate", (0.90, -0.42), [("L", 0.0)], (0, 0)),
    ("Gate", "Arena", (1.0, 0.0), "pier", (0, 7.0)),
    ("Greenhouse", "SideRock", (0.95, 0.31), 5.0, (0, 0)),
    ("SideRock", "LotusIsle", (0.97, 0.22), 5.2, (0, 0)),
]
SEGMENTS = {"Arena": 96, "SideRock": 32, "Gate": 44}


def _hash(n):
    v = math.sin(n * 127.1 + 311.7) * 43758.5453
    return v - math.floor(v)


def radius(name, a):
    d = ISLANDS[name]
    n = 2.5
    c, s = abs(math.cos(a)) / d["rx"], abs(math.sin(a)) / d["rz"]
    r = (c ** n + s ** n) ** (-1.0 / n)
    w = 1.0
    for k, amp in ((2, 0.025), (3, 0.05), (5, 0.035), (8, 0.018)):
        w += amp * math.cos(k * a + _hash(d["seed"] * 7.0 + k) * math.tau)
    return r * w


def outline(name, count=None):
    n = count or SEGMENTS.get(name, 72)
    return [(math.cos(i / n * math.tau) * radius(name, i / n * math.tau),
             math.sin(i / n * math.tau) * radius(name, i / n * math.tau)) for i in range(n)]


def _smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def height(name, x, z):
    d = ISLANDS[name]
    y = d["h"]
    for mx, mz, mr, mh in d["mounds"]:
        y += mh * _smooth(1.0 - math.hypot(x - mx, z - mz) / mr)
    y += 0.05 * math.sin(x * 0.9 + d["seed"]) * math.cos(z * 0.8 + d["seed"] * 2.0)
    return y


def _seg_dist(p, a, b):
    ax, az = a
    dx, dz = b[0] - ax, b[1] - az
    t = max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - az) * dz) / (dx * dx + dz * dz)))
    return math.hypot(p[0] - ax - dx * t, p[1] - az - dz * t)


def poly_dist(p, poly):
    inside, best, n = False, 1e9, len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        best = min(best, _seg_dist(p, a, b))
        if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]:
            inside = not inside
    return -best if inside else best


def poly_poly(pa, pb):
    return min(min(poly_dist(p, pb) for p in pa), min(poly_dist(p, pa) for p in pb))


def _solve(fn, target, lo=0.0, hi=80.0):
    # first t where fn(t) >= target
    t = lo
    while t < hi and fn(t) < target:
        t += 0.05
    return t


def solve():
    centers = {"Start": (0.0, 0.0)}
    pads, piers, links = [], [], {n: [] for n in ISLANDS}

    def world(name, c):
        return [(x + c[0], z + c[1]) for x, z in outline(name, 72)]

    for src, dst, d, crossing, anchor in CHAIN:
        ln = math.hypot(*d)
        d = (d[0] / ln, d[1] / ln)
        side = (-d[1], d[0])
        c0 = centers[src]
        pa = world(src, c0)

        def at(o, t, lat=0.0):
            return (o[0] + d[0] * t + side[0] * lat, o[1] + d[1] * t + side[1] * lat)

        if crossing == "pier":
            edge = _solve(lambda t: poly_dist(at(c0, t), pa), 0.0)
            total = 2 * (PIER_LEN - PIER_OVERLAP) + WATER_GAP
            s0, s1 = at(c0, edge - PIER_OVERLAP), at(c0, edge + total + PIER_OVERLAP)
            piers += [dict(pos=s0, dir=d, island=src), dict(pos=s1, dir=(-d[0], -d[1]), island=dst)]
            hit = at(c0, edge + total)
            loc = outline(dst, 720)
            # target outline point lying on the line through its anchor
            t = _solve(lambda q: poly_dist((anchor[0] - d[0] * q, anchor[1] - d[1] * q), loc), 0.0)
            centers[dst] = (hit[0] + d[0] * t - anchor[0], hit[1] + d[1] * t - anchor[1])
        elif isinstance(crossing, float):
            t = _solve(lambda q: poly_poly(pa, world(dst, at(c0, q))), crossing, 4.0)
            centers[dst] = at(c0, t)
        else:
            prev, prev_r = None, 0
            for size, lat in crossing:
                r = PAD_R[size]
                if prev is None:
                    t = _solve(lambda q: poly_dist(at(c0, q, lat), pa) - r, WATER_GAP)
                else:
                    t = _solve(lambda q: math.dist(at(c0, q, lat), prev) - r - prev_r, WATER_GAP, t)
                prev, prev_r = at(c0, t, lat), r
                pads.append(dict(size=size, pos=prev, src=src, dst=dst))
            t = _solve(lambda q: poly_dist(prev, world(dst, at(c0, q))) - prev_r, WATER_GAP, t)
            centers[dst] = at(c0, t)
        c1 = centers[dst]
        links[src].append((c1[0] + anchor[0] - c0[0], c1[1] + anchor[1] - c0[1]))
        links[dst].append((c0[0] - c1[0], c0[1] - c1[1] ))
    return dict(centers=centers, pads=pads, piers=piers, links=links,
                islands=ISLANDS,
                outlines={k: outline(k, 72) for k in ISLANDS}, pad_y=PAD_Y, pad_r=PAD_R)


if __name__ == "__main__":
    import sys
    L = solve()
    json.dump(L, open(sys.argv[1], "w"), indent=1)
    for k, v in L["centers"].items():
        print(k, [round(q, 1) for q in v])
    names = list(ISLANDS)
    W = {n: [(x + L["centers"][n][0], z + L["centers"][n][1]) for x, z in L["outlines"][n]] for n in names}
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            q = poly_poly(W[a], W[b])
            if q < 12:
                print("  ", a, b, round(q, 2))
