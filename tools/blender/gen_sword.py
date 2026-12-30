"""Меч Тико: широкий клинок со сколами, бронзовая гарда, в навершии кристалл Вабо.
Начало координат — в середине рукояти, клинок смотрит вверх (+Z), ширина по X.
Запуск: blender -b -P tools/blender/gen_sword.py"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gogo_common import PALETTE_PNG, ROOT, reset_scene  # noqa: E402,F401

OUT = os.path.join(ROOT, "assets", "models", "characters", "sword", "Sword.glb")
PAL = {"bronze": (2, 8), "dark": (1, 8), "gold": (4, 8), "iron": (2, 4), "steel": (4, 4), "light": (5, 4), "teal": (2, 5)}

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


def slab(rows, y, mat=0):
    """Пластина с гранью посередине: rows — (левый край, правый край, высота)"""
    for l, r, z in (rows[0], rows[-1]):
        add([(l, 0, z), ((l + r) / 2, y, z), (r, 0, z), ((l + r) / 2, -y, z)], [(0, 1, 2, 3)], "steel", mat)
    for a, b in zip(rows, rows[1:]):
        for side in (-1, 1):
            m0, m1 = (a[0] + a[1]) / 2, (b[0] + b[1]) / 2
            add([(a[0], 0, a[2]), (m0, y * side, a[2]), (m1, y * side, b[2]), (b[0], 0, b[2])], [(0, 1, 2, 3)], "steel" if side < 0 else "light", mat)
            add([(m0, y * side, a[2]), (a[1], 0, a[2]), (b[1], 0, b[2]), (m1, y * side, b[2])], [(0, 1, 2, 3)], "light" if side < 0 else "steel", mat)


def octa(r, h, z, color, mat=0, flat=0.7):
    add([(0, 0, z - h), (r, 0, z), (0, r * flat, z), (-r, 0, z), (0, -r * flat, z), (0, 0, z + h)],
        [(0, 2, 1), (0, 3, 2), (0, 4, 3), (0, 1, 4), (5, 1, 2), (5, 2, 3), (5, 3, 4), (5, 4, 1)], color, mat)


# Рукоять с намоткой
loft([ring(0.017, -0.085), ring(0.022, -0.06), ring(0.017, -0.035), ring(0.022, -0.01), ring(0.017, 0.015), ring(0.022, 0.04), ring(0.017, 0.07)], "dark")
# Навершие: оправа и кристалл
loft([ring(0.020, -0.100), ring(0.032, -0.094), ring(0.026, -0.080)], "bronze")
octa(0.032, 0.045, -0.128, "teal", 1)
# Гарда: концы чуть загнуты к клинку
rows = []
for x, z, r in ((-0.125, 0.112, 0.014), (-0.105, 0.092, 0.024), (-0.045, 0.080, 0.022), (0.0, 0.080, 0.030), (0.045, 0.080, 0.022), (0.105, 0.092, 0.024), (0.125, 0.112, 0.014)):
    rows.append([(x, r * 0.8, z - r), (x, r * 0.8, z + r), (x, -r * 0.8, z + r), (x, -r * 0.8, z - r)])
loft(rows, "bronze")
octa(0.026, 0.030, 0.080, "gold", 0, 1.35)
# Клинок: к концу чуть шире, пара сколов
slab([(-0.040, 0.040, 0.10), (-0.044, 0.044, 0.24), (-0.032, 0.045, 0.262), (-0.046, 0.046, 0.285), (-0.050, 0.050, 0.46),
      (-0.051, 0.036, 0.485), (-0.052, 0.052, 0.51), (-0.052, 0.052, 0.60), (-0.002, 0.002, 0.72)], 0.014)

reset_scene()
me = bpy.data.meshes.new("Sword")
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
ob = bpy.data.objects.new("Sword", me)
bpy.context.scene.collection.objects.link(ob)
for name in ("SwordPalette", "SwordCrystal"):
    me.materials.append(bpy.data.materials.new(name))
for p, i in zip(me.polygons, info):
    p.material_index = i[1]
print("TRIS", sum(len(p.vertices) - 2 for p in me.polygons))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_materials="EXPORT",
                          export_image_format="NONE", export_animations=False)
