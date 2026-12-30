# Собирает levels/Level_01.tscn: острова, стены, скалы, рощи, мелочи, враги, Вабо, зоны.
#   python tools/ruins/build_scene.py [--force]
# Формы островов — layout.py. Высоты считаются той же формулой, что и меш, лучи не нужны.
# Сцену можно править руками в редакторе. Повторный запуск собирает её заново и СТИРАЕТ ручные правки,
# поэтому поверх существующего файла скрипт пишет только с ключом --force.
# После сдвига островов, стен или скал: godot --path . -s res://tools/ruins/bake_nav.gd
import math
import os
import random
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import layout as L
from tscn import Scene, T, V, num, xform

ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUTPUT = os.path.join(ROOT, "levels", "Level_01.tscn")
OLD = os.path.join(ROOT, "levels", "old", "Level_01_old.tscn")
RUINS = "res://assets/models/environment/ruins/"
PLANT_MESHES = "res://assets/models/environment/sunken_gardens/meshes/"
VABO = "res://entities/PickupItems/VaboPickup/VaboPickup.tscn"
CRATE = "res://entities/interactive/WoodenCrate/WoodenCrate.tscn"
CHEST = "res://entities/interactive/Chest_1/Chest_1.tscn"
RUNT = "res://entities/enemies/enemy_gogo_runt.tscn"
GOGO = "res://entities/enemies/enemy.tscn"
BOSS = "res://entities/enemies/boss/ancient_guardian.tscn"
ZONE = "res://levels/components/EnemyZone/EnemyZone.tscn"
AUTOSAVE = "res://entities/interactive/AutosaveZone/AutosaveZone.tscn"
MEMORY = "res://entities/interactive/MemoryNode/MemoryNode.tscn"
HINT = "res://common/interaction/InteractionArea.tscn"
BEAM = "res://levels/components/ThornBeam/ThornBeam.tscn"
PLATFORM = "res://levels/components/MovingPlatform/MovingPlatform.tscn"
TREES = {"Tree1": "res://entities/environment/trees_generated/Tree1.tscn", "Tree2": "res://entities/environment/trees_generated/Tree2.tscn",
         "Bush1": "res://entities/environment/trees_generated/Bush1.tscn", "Bush2": "res://entities/environment/trees_generated/Bush2.tscn"}
MEETINGS = "res://levels/components/MemoryMeeting/"

s = Scene()
R = random.Random(20261229)
solid = {}   # остров -> [(x, z, радиус)]: сюда не сажаем траву и мелочи
vabo_count = {}


# ---------------------------------------------------------------- помощники
def yaw_to(dx, dz):
    return math.degrees(math.atan2(dx, dz))


def local(isle, x, y, z):
    ox, oy, oz = L.origin(isle)
    return x - ox, y - oy, z - oz


def ground(isle, x, z):
    return L.height(isle, x, z)


def keep(isle, x, z, r):
    solid.setdefault(isle, []).append((x, z, r))


def group(isle, name, kind="Node3D", nav=False, props=None):
    key = (isle, name)
    if key not in group.made:
        group.made[key] = s.node(name, isle, kind, groups=["nav_" + isle.lower()] if nav else None, props=props)
    return group.made[key]


group.made = {}


def put(isle, folder, name, scene, x, z, yaw=0.0, scale=1.0, dy=0.0, r=0.0, y=None, nav=False, props=None, paths=None, tilt=(0, 0)):
    """Ставит сцену на землю острова в мировой точке x, z"""
    h = (ground(isle, x, z) if y is None else y) + dy
    if r:
        keep(isle, x, z, r)
    p = {"transform": T(*local(isle, x, h, z), yaw=yaw, scale=scale, tilt=tilt)}
    p.update(props or {})
    return s.node(name, group(isle, folder, nav=nav), scene=scene, props=p, paths=paths)


ROCK_SIZE = {"003": 2.6, "004": 1.2, "005": 2.7, "006": 1.6, "008": 2.4, "010": 2.7, "011": 3.0, "013": 2.6, "014": 4.4, "015": 3.7, "016": 5.0,
             "019": 5.4, "027": 5.6, "047": 1.2, "081": 4.0, "125": 7.0, "002": 0.6}


def inland(isle, x, z, reach, scale=1.0):
    """Отодвигает вещь от края, чтобы она не висела над пустотой; не хватает места — уменьшает"""
    rim, need, moved = L.outline(isle), reach * 0.95 + 0.25, 0.0
    while L.sdf((x, z), rim) > -need and moved < 1.4:
        e = 0.2
        gx = L.sdf((x + e, z), rim) - L.sdf((x - e, z), rim)
        gz = L.sdf((x, z + e), rim) - L.sdf((x, z - e), rim)
        ln = math.hypot(gx, gz) or 1.0
        x, z, moved = x - gx / ln * 0.1, z - gz / ln * 0.1, moved + 0.1
    room = -L.sdf((x, z), rim)
    return x, z, scale if room >= need else scale * max(0.35, (room - 0.25) / (reach * 0.95))


def rock(isle, rid, look, x, z, scale, yaw=None, sink=0.12, y=None):
    yaw = R.uniform(0, 360) if yaw is None else yaw
    if y is None:
        x, z, scale = inland(isle, x, z, ROCK_SIZE[rid] * scale, scale)
    put(isle, "Rocks", "Rock_" + rid, RUINS + "rocks/Rock_%s_%s.tscn" % (rid, look), x, z, yaw, scale, -sink * scale - 0.05, ROCK_SIZE[rid] * scale, y=y, nav=True)


SMALL_ROCKS = ["003", "004", "005", "006", "047", "015"]


def rock_group(isle, rid, look, x, z, scale, toward=None, small=2, side=1.0):
    """Большая скала и две малые у её ног"""
    rock(isle, rid, look, x, z, scale)
    base = ROCK_SIZE[rid] * scale
    a0 = math.atan2(toward[1] - z, toward[0] - x) if toward else R.uniform(0, math.tau)
    for i in range(small):
        sid = R.choice(SMALL_ROCKS)
        want = R.uniform(0.5, 1.0) * (0.75 if i else 1.0)
        a = a0 + side * (0.75 if i == 0 else -0.8) + R.uniform(-0.25, 0.25)
        d = base * 0.82 + want * 0.6
        px, pz = x + math.cos(a) * d, z + math.sin(a) * d
        if L.sdf((px, pz), L.outline(isle)) < -0.5:
            rock(isle, sid, look, px, pz, want / ROCK_SIZE[sid] * 1.15)


def tree(isle, kind, x, z, scale=1.0, yaw=None):
    name = kind.split("_")[0]
    path = TREES.get(kind) or RUINS + kind + ".tscn"
    bush = name.startswith("Bush")
    put(isle, "Trees", kind, path, x, z, R.uniform(0, 360) if yaw is None else yaw, scale * R.uniform(0.92, 1.1), -0.1, 0.9 if bush else 0.7, nav=not bush)


def grove(isle, spots):
    for kind, x, z, scale in spots:
        tree(isle, kind, x, z, scale)


def ruin(isle, piece, x, z, yaw=0.0, scale=1.0, r=2.2, dy=-0.08, y=None):
    put(isle, "Ruins", piece, RUINS + piece + ".tscn", x, z, yaw, scale, dy, r, y=y, nav=True)


def crate(isle, x, z, level=0, yaw=None, name="Crate"):
    return put(isle, "Crates", name, CRATE, x, z, R.uniform(-7, 7) if yaw is None else yaw, 1.0, level * 1.0 + 0.02, 0.8)


def vabo(isle, x, z, dy=0.28, y=None):
    vabo_count[isle] = vabo_count.get(isle, 0) + 1
    put(isle, "Vabo", "Vabo", VABO, x, z, dy=dy, y=y)


def enemy(isle, name, scene, x, z, yaw):
    return put(isle, "Enemies", name, scene, x, z, yaw, dy=0.1)


def zone(isle, name, x, z, size, enemies, y=None, memory=None):
    h = (ground(isle, x, z) if y is None else y) - 0.4
    here = group(isle, "Zones") + "/" + name
    props = {"transform": T(*local(isle, x, h, z)), "size": V(*size), "enemies": "[%s]" % ", ".join(rel(here, e) for e in enemies)}
    paths = ["enemies"]
    if memory:
        props["memory_node"] = rel(here, memory)
        paths.append("memory_node")
    s.node(name, group(isle, "Zones"), scene=ZONE, paths=paths, props=props)


def rel(src, dst):
    a, b = src.split("/"), dst.split("/")
    while a and b and a[0] == b[0]:
        a.pop(0)
        b.pop(0)
    return 'NodePath("%s")' % "/".join([".."] * len(a) + b)


def loot(ident, entries):
    out = []
    for i in entries:
        name = "Loot_" + {0: "heart", 1: "vabo"}[i]
        if name not in loot.made:
            loot.made[name] = s.add_sub("Resource", name, "script = %s\nitem_index = %d" % (s.res("res://entities/interactive/Chest_1/chest_loot_entry.gd", "Script"), i))
        out.append(loot.made[name])
    return {"persistent_id": '&"%s"' % ident, "loot_entries": "Array[Object]([%s])" % ", ".join(out)}


loot.made = {}


def chest(isle, name, ident, x, z, yaw, entries, props=None, paths=None):
    p = loot(ident, entries)
    p.update(props or {})
    # yaw — куда смотрит замок: у модели он с обратной стороны, на -Z
    return put(isle, "Chests", name, CHEST, x, z, yaw + 180, r=1.6, props=p, paths=paths)


# Стены из набора GridMap. Узлы сетки — чётные мировые координаты, блок идёт от узла к узлу
ROT = {(1, 0): 0, (-1, 0): 10, (0, -1): 16, (0, 1): 22}
walls = {}


def wall(isle, *points, ends=True, low=()):
    """Стена по узлам. low — номера звеньев, которые обрушены"""
    cells = walls.setdefault(isle, {})
    link = 0
    for (x0, z0), (x1, z1) in zip(points, points[1:]):
        dx, dz = (x1 > x0) - (x1 < x0), (z1 > z0) - (z1 < z0)
        x, z = x0, z0
        while (x, z) != (x1, z1):
            item = 1 if link in low else (0 if R.random() < 0.45 else 3)
            cells.setdefault((x, z), []).append((item, ROT[(dx, dz)]))
            keep(isle, x + dx, z + dz, 1.25)
            x, z = x + 2 * dx, z + 2 * dz
            link += 1
    if ends:
        for p in (points[0], points[-1]):
            cells.setdefault(p, []).append((2, 0))
            keep(isle, p[0], p[1], 1.3)


def flush_walls(isle, y):
    """В клетке GridMap живёт один предмет, поэтому перекрёстки уходят во второй и третий слой карты"""
    layers = []
    for (x, z), items in walls.get(isle, {}).items():
        items = sorted(set(items), key=lambda q: q[0] != 2)
        for i, it in enumerate(items):
            while len(layers) <= i:
                layers.append([])
            layers[i].append(((x // 2) & 0xFFFF, (z // 2) & 0xFFFF, it[0] | (it[1] << 16)))
    for i, cells in enumerate(layers):
        data = []
        for cx, cz, v in cells:
            # ключ клетки: x и y по 16 бит в первом числе, z во втором
            data += [cx, cz, v]
        s.node("Walls", isle, "GridMap", groups=["nav_" + isle.lower()], props={
            "transform": T(*local(isle, -1, y - 0.2, -1)), "mesh_library": s.res(RUINS + "ruins_walls.res", "MeshLibrary"), "cell_center_y": "false",
            "collision_layer": 64, "collision_mask": 63, "data": '{\n"cells": PackedInt32Array(%s)\n}' % ", ".join(map(str, data))})


def begin(isle):
    ox, oy, oz = L.origin(isle)
    s.node(isle, ".", "Node3D", props={"transform": T(ox, oy, oz)})
    # Порядок важен: враги и алтари должны быть готовы раньше областей, которые их запирают
    if isle in ("Island2_Yard", "Island3_Labyrinth", "Island6_Terrace"):
        group(isle, "Enemies")
        group(isle, "Checkpoints")
    s.node("Ground", isle, scene=RUINS + isle + ".tscn", groups=["nav_" + isle.lower()])


NAV_PARAMS = """[gd_resource type="NavigationMesh" format=3]

[resource]
geometry_parsed_geometry_type = 1
geometry_collision_mask = 456
geometry_source_geometry_mode = 1
geometry_source_group_name = &"nav_%s"
agent_height = %s
region_min_size = 4.0
"""


def nav(isle, height="1.0"):
    path = RUINS + "nav/Nav_%s" % isle
    disk = os.path.join(ROOT, path[6:].replace("/", os.sep))
    if os.path.exists(disk + ".res"):
        path += ".res"
    else:
        path += ".tres"
        with open(disk + ".tres", "w", newline="\n") as f:
            f.write(NAV_PARAMS % (isle.lower(), height))
    s.node("NavigationRegion3D", isle, "NavigationRegion3D", props={"navigation_mesh": s.res(path, "NavigationMesh")})


# ---------------------------------------------------------------- низ острова: каменные сосульки, корни, плети
def hanging(isle, rocks, roots, vines):
    o = L.outline(isle)
    n = L.normals(o)
    d = L.ISLANDS[isle]
    for i in range(rocks):
        k = int((i + R.uniform(0.2, 0.8)) / rocks * len(o))
        sx, sz = L.line_near(o[k], d["spine"])
        t = R.uniform(0.3, 0.55)
        x, z = o[k][0] + (sx - o[k][0]) * t, o[k][1] + (sz - o[k][1]) * t
        rid = R.choice(["010", "011", "013", "008", "014", "081"])
        q = d["depth"] / 17.0 * R.uniform(0.75, 1.15)
        if rid in ("014", "081"):
            q *= 0.8
        s.node("HangRock", group(isle, "Underside"), "MeshInstance3D", props={
            "transform": T(*local(isle, x, min(L.flat_height(isle, x + a * 3.2, z + b * 3.2) for a, b in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (0.7, 0.7), (-0.7, 0.7), (0.7, -0.7), (-0.7, -0.7), (1.5, 0), (-1.5, 0), (0, 1.5), (0, -1.5))) - d["depth"] * 0.13 - 0.4, z), yaw=R.uniform(0, 360), scale=q, tilt=(180 + R.uniform(-9, 9), R.uniform(-9, 9))),
            "cast_shadow": 0, "mesh": s.res("res://assets/models/environment/rocks-meshes/rocks_Cube_%s.res" % rid, "ArrayMesh"),
            "surface_material_override/0": s.res(RUINS + "materials/Mat_ruins_rock_clean.tres", "Material")})
    for kind, count, end in (("Root", roots, 90.0), ("Vine", vines, 75.0)):
        for i in range(count):
            k = int((i + R.uniform(0.1, 0.9)) / count * len(o))
            x, z = o[k][0] - n[k][0] * 0.05, o[k][1] - n[k][1] * 0.05
            piece = kind + "_" + R.choice("ABC")
            s.node(kind, group(isle, "Underside"), "MeshInstance3D", props={
                "transform": T(*local(isle, x, ground(isle, *o[k]) - 0.15, z), yaw=yaw_to(*n[k]) + R.uniform(-12, 12), scale=R.uniform(0.8, 1.25)),
                "cast_shadow": 0, "mesh": s.res(RUINS + "meshes/%s.res" % piece, "ArrayMesh"), "visibility_range_end": end, "visibility_range_end_margin": 8.0})


# ---------------------------------------------------------------- трава, цветы и мелочи: MultiMesh
def multimesh(isle, name, mesh, items, extra):
    if not items:
        return
    buf = []
    for x, z, yaw, scale, tilt, dy in items:
        m = xform(*local(isle, x, ground(isle, x, z) + dy, z), yaw=yaw, scale=scale, tilt=tilt)
        buf += [m[0], m[1], m[2], m[9], m[3], m[4], m[5], m[10], m[6], m[7], m[8], m[11]]
    path = RUINS + "plants/%s_%s.tres" % (isle, name)
    with open(os.path.join(ROOT, path[6:].replace("/", os.sep)), "w", newline="\n") as f:
        f.write('[gd_resource type="MultiMesh" format=3]\n\n[ext_resource type="ArrayMesh" path="%s" id="1"]\n\n[resource]\ntransform_format = 1\n'
                'instance_count = %d\nmesh = ExtResource("1")\nbuffer = PackedFloat32Array(%s)\n' % (mesh, len(items), ", ".join(num(v) for v in buf)))
    groups = extra.pop("_groups", None)
    props = {"multimesh": s.res(path, "MultiMesh")}
    props.update(extra)
    s.node(name, group(isle, "Plants"), "MultiMeshInstance3D", props=props, groups=groups)


def free_spot(isle, x, z, pad, edge=0.55):
    if L.sdf((x, z), L.outline(isle)) > -edge:
        return False
    if abs(L.flat_height(isle, x + 0.5, z) - L.flat_height(isle, x - 0.5, z)) > 0.2 or abs(L.flat_height(isle, x, z + 0.5) - L.flat_height(isle, x, z - 0.5)) > 0.2:
        return False
    return all((x - a) ** 2 + (z - b) ** 2 > (r * 0.8 + pad) ** 2 for a, b, r in solid.get(isle, []))


PROPS = {"Pebbles": (0.030, (0.7, 1.5)), "Twigs": (0.022, (0.8, 1.4)), "Shards": (0.016, (0.9, 1.5)), "Gear_Small": (0.007, (0.8, 1.4)), "Pot_Broken": (0.003, (0.7, 1.0))}


def plants(isle, grass=1.0, props=1.0, flowers=1.0):
    o = L.outline(isle)
    xs, zs = [p[0] for p in o], [p[1] for p in o]
    size = abs(L.area(o))
    rnd = random.Random(isle)
    seed = L.SEEDS[isle]

    def spot():
        return rnd.uniform(min(xs), max(xs)), rnd.uniform(min(zs), max(zs))

    box = (max(xs) - min(xs)) * (max(zs) - min(zs))
    # Куртины: густо в пятнах шума, на тропе пусто
    blades, tuft_a, tuft_b, leaves, pink, white = [], [], [], [], [], []
    for _ in range(int(box * 4.2 * grass)):
        x, z = spot()
        d = L.noise2(x * 0.22 + seed * 5, z * 0.22)
        if d < 0.40 or L.path_mask(isle, x, z) > 0.3 or not free_spot(isle, x, z, 0.0, 0.35):
            continue
        q = rnd.random()
        big = 0.75 + 0.5 * (d - 0.40)
        if q < 0.60:
            blades.append((x, z, rnd.uniform(0, 360), rnd.uniform(0.75, 1.15), (rnd.uniform(-10, 10), rnd.uniform(-10, 10)), -0.03))
        elif q < 0.72:
            tuft_a.append((x, z, rnd.uniform(0, 360), rnd.uniform(0.8, 1.2) * big, (0, 0), -0.02))
        elif q < 0.86:
            tuft_b.append((x, z, rnd.uniform(0, 360), rnd.uniform(0.95, 1.4) * big, (0, 0), -0.02))
        elif q < 0.872:
            leaves.append((x, z, rnd.uniform(0, 360), rnd.uniform(0.6, 0.9), (0, 0), -0.02))
    for _ in range(int(size / 34 * flowers)):
        x, z = spot()
        kind = pink if L.noise2(x * 0.09, z * 0.09 + seed) > 0.55 else white
        for i in range(rnd.randint(2, 5)):
            px, pz = x + rnd.gauss(0, 0.8), z + rnd.gauss(0, 0.8)
            if free_spot(isle, px, pz, 0.2) and L.path_mask(isle, px, pz) < 0.4:
                kind.append((px, pz, rnd.uniform(0, 360), rnd.uniform(0.8, 1.15), (0, 0), -0.02))
    green = s.res("res://assets/materials/level01_plants/Mat_level01_foliage.tres", "Material")
    multimesh(isle, "Grass", "res://assets/models/environment/grass_Plane.res", blades, {
        "layers": 16, "cast_shadow": 0, "script": s.res("res://addons/simplegrasstextured/grass.gd", "Script"),
        "mesh": s.res("res://assets/models/environment/grass_Plane.res", "ArrayMesh"), "albedo": "Color(0.89411765, 1, 0, 1)", "texture_albedo": 'SubResource("GradientTexture2D_gohh7")',
        "texture_filter": 0, "roughness": 0.8, "scale_h": 0.5, "scale_var": 0.5, "optimization_by_distance": "true", "optimization_dist_min": 20.0, "optimization_dist_max": 60.0,
        "visibility_range_end": 85.0, "_groups": ["level_detail_objects"]})
    for name, mesh, items, end, mat in (("TuftsLow", "Grass_A", tuft_a, 42.0, green), ("TuftsTall", "Grass_B", tuft_b, 50.0, green), ("BigLeaves", "BigLeaf_A", leaves, 60.0, green),
                                        ("FlowersPink", "Flowers_Pink", pink, 60.0, None), ("FlowersWhite", "Flowers_White", white, 60.0, None)):
        extra = {"cast_shadow": 0, "visibility_range_end": end, "visibility_range_end_margin": 6.0}
        if mat:
            extra["material_override"] = mat
        multimesh(isle, name, PLANT_MESHES + mesh + ".res", items, extra)
    # Мелочи под ногами (BIOMES.md): камни, ветки, черепки, ржавые шестерёнки
    for name, (density, sc) in PROPS.items():
        items = []
        for _ in range(int(box * density * props) + 1):
            x, z = spot()
            if free_spot(isle, x, z, 0.25, 0.8):
                items.append((x, z, rnd.uniform(0, 360), rnd.uniform(*sc), (0, 0), -0.02))
        multimesh(isle, name, RUINS + "meshes/%s.res" % name, items, {"cast_shadow": 0, "visibility_range_end": 38.0, "visibility_range_end_margin": 5.0})


def flagstones(isle, spots):
    """Плиты старой дороги: ведут взгляд по тропе"""
    a = []
    for i, (x, z) in enumerate(spots):
        k = R.uniform(0.9, 1.15)
        x, z, k = inland(isle, x, z, (1.45 if i % 2 else 1.85) * k, k)
        a.append((x, z, R.uniform(0, 360), k, (0, 0), 0.0))
    multimesh(isle, "Flagstones", RUINS + "meshes/Flagstones_A.res", a[::2], {"cast_shadow": 0, "visibility_range_end": 90.0})
    multimesh(isle, "FlagstonesSmall", RUINS + "meshes/Flagstones_B.res", a[1::2], {"cast_shadow": 0, "visibility_range_end": 90.0})


exec(open(os.path.join(HERE, "level.py"), encoding="utf-8").read())
