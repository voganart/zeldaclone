"""Фонарь Тико: бронзовая клетка, толстая крыша, стекло со светом, дужка.
Начало координат — в дужке: за неё фонарь держат и вешают. Низ около z=-0.27.
Запуск: blender -b -P tools/blender/gen_lantern.py"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gogo_common import PALETTE_PNG, ROOT, reset_scene  # noqa: E402,F401

OUT = os.path.join(ROOT, "assets", "models", "characters", "lantern", "Lantern.glb")
PAL = {"bronze": (2, 8), "dark": (1, 8), "gold": (4, 8), "iron": (2, 4), "teal": (2, 5)}

verts, faces, info = [], [], []  # info: (цвет, материал)


def uv_of(name):
    c, r = PAL[name]
    return ((c * 51.75 + 26) / 1024.0, 1.0 - (r * 51.8 + 26) / 1024.0)


def add(vs, fs, color, mat=0):
    base = len(verts)
    verts.extend(Vector(v) for v in vs)
    for f in fs:
        faces.append([base + i for i in f])
        info.append((color, mat))


def ring(r, z, cut=0.38):
    """Квадрат со срезанными углами: 8 точек, против часовой"""
    k = r * (1.0 - cut)
    return [(r, -k, z), (r, k, z), (k, r, z), (-k, r, z), (-r, k, z), (-r, -k, z), (-k, -r, z), (k, -r, z)]


def loft(rings, color, mat=0, caps=(True, True)):
    n = len(rings[0])
    fs = [(a * n + i, a * n + (i + 1) % n, (a + 1) * n + (i + 1) % n, (a + 1) * n + i)
          for a in range(len(rings) - 1) for i in range(n)]
    if caps[0]:
        fs.append(tuple(reversed(range(n))))
    if caps[1]:
        fs.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
    add([p for r in rings for p in r], fs, color, mat)


# Дно
loft([ring(0.050, -0.272), ring(0.066, -0.262), ring(0.066, -0.246), ring(0.056, -0.238)], "dark")
# Стекло: чуть пузатое
loft([ring(0.046, -0.239), ring(0.055, -0.20), ring(0.055, -0.165), ring(0.046, -0.128)], "gold", 1)
# Стойки по углам
for sx in (-1, 1):
    for sy in (-1, 1):
        d = Vector((sx, sy, 0)).normalized()
        s = Vector((-d.y, d.x, 0))
        rows = []
        for r, z in ((0.062, -0.242), (0.070, -0.183), (0.062, -0.124)):
            c = d * r + Vector((0, 0, z))
            rows.append([tuple(c + s * 0.010 - d * 0.012), tuple(c - s * 0.010 - d * 0.012), tuple(c - s * 0.008 + d * 0.006), tuple(c + s * 0.008 + d * 0.006)])
        loft(rows, "bronze")
# Поясок, крыша с широким свесом, шишка
loft([ring(0.058, -0.132), ring(0.060, -0.120)], "bronze")
loft([ring(0.080, -0.124), ring(0.084, -0.114), ring(0.050, -0.082), ring(0.026, -0.062), ring(0.022, -0.050)], "teal")
loft([ring(0.014, -0.052), ring(0.022, -0.043), ring(0.014, -0.032)], "gold")
# Дужка — граненое кольцо
R, r, n, m = 0.030, 0.0065, 10, 5
vs = [((R + r * math.cos(math.tau * j / m)) * math.cos(math.tau * i / n), r * math.sin(math.tau * j / m),
       (R + r * math.cos(math.tau * j / m)) * math.sin(math.tau * i / n)) for i in range(n) for j in range(m)]
add(vs, [(i * m + j, i * m + (j + 1) % m, ((i + 1) % n) * m + (j + 1) % m, ((i + 1) % n) * m + j) for i in range(n) for j in range(m)], "iron")

reset_scene()
me = bpy.data.meshes.new("Lantern")
me.from_pydata([tuple(v) for v in verts], [], faces)
uv = me.uv_layers.new(name="UVMap")
for p in me.polygons:
    color, p.material_index = info[p.index]
    for li in p.loop_indices:
        uv.data[li].uv = uv_of(color)
import bmesh  # noqa: E402
bm = bmesh.new()
bm.from_mesh(me)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)  # Без сварки нормали пересчитываются вразнобой
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(me)
bm.free()
ob = bpy.data.objects.new("Lantern", me)
bpy.context.scene.collection.objects.link(ob)
for name in ("LanternPalette", "LanternGlass"):
    me.materials.append(bpy.data.materials.new(name))
for p, i in zip(me.polygons, info):
    p.material_index = i[1]
print("TRIS", sum(len(p.vertices) - 2 for p in me.polygons))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_materials="EXPORT",
                          export_image_format="NONE", export_animations=False)
