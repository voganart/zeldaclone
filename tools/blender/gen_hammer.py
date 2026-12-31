"""Молот Тико: деревянная рукоять, каменная голова в бронзовых обручах, в навершии кристалл Вабо.
Начало координат — где держит правая рука, голова вверху (+Z), бьёт торцами по X.
Запуск: blender -b --factory-startup -P tools/blender/gen_hammer.py"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gogo_common import PALETTE_PNG, ROOT, reset_scene  # noqa: E402,F401

OUT = os.path.join(ROOT, "assets", "models", "characters", "hammer", "Hammer.glb")
PAL = {"wood": (1, 1), "wood_dark": (7, 2), "stone": (5, 4), "stone_dark": (4, 4), "stone_light": (6, 4), "leather": (5, 0), "bronze": (2, 8), "dark": (0, 8), "gold": (4, 8), "iron": (2, 4), "steel": (4, 4), "light": (5, 4), "teal": (2, 5)}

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


def octa(r, h, z, color, mat=0, flat=0.7):
    add([(0, 0, z - h), (r, 0, z), (0, r * flat, z), (-r, 0, z), (0, -r * flat, z), (0, 0, z + h)],
        [(0, 2, 1), (0, 3, 2), (0, 4, 3), (0, 1, 4), (5, 1, 2), (5, 2, 3), (5, 3, 4), (5, 4, 1)], color, mat)


def slice_x(x, w, h, z, cut=0.3):
    """Срез головы поперёк X: прямоугольник со срезанными углами"""
    a, b = w * (1 - cut), h * (1 - cut)
    return [(x, a, z - h), (x, w, z - b), (x, w, z + b), (x, a, z + h), (x, -a, z + h), (x, -w, z + b), (x, -w, z - b), (x, -a, z - h)]


HEAD = 0.72
# Рукоять: сук, чуть гуляет по толщине; две обмотки — под каждую руку
loft([ring(0.026, -0.36), ring(0.031, -0.20), ring(0.026, 0.0), ring(0.030, 0.22), ring(0.027, 0.44), ring(0.034, HEAD - 0.10), ring(0.034, HEAD + 0.20)], "wood")
for z in (-0.26, 0.0):
    loft([ring(0.031, z - 0.075), ring(0.036, z - 0.05), ring(0.031, z - 0.025), ring(0.036, z), ring(0.031, z + 0.025), ring(0.036, z + 0.05), ring(0.031, z + 0.075)], "leather")
# Навершие
loft([ring(0.030, -0.385), ring(0.043, -0.375), ring(0.036, -0.350)], "bronze")
octa(0.040, 0.055, -0.415, "teal", 1)
# Голова: валун, к торцам шире, один угол сколот
loft([slice_x(-0.285, 0.125, 0.130, HEAD), slice_x(-0.255, 0.160, 0.165, HEAD), slice_x(-0.150, 0.150, 0.155, HEAD)], "stone")
loft([slice_x(-0.150, 0.135, 0.140, HEAD), slice_x(0.0, 0.128, 0.132, HEAD), slice_x(0.150, 0.135, 0.140, HEAD)], "stone_dark", 0, (False, False))
loft([slice_x(0.150, 0.150, 0.155, HEAD), slice_x(0.235, 0.158, 0.160, HEAD + 0.004), slice_x(0.285, 0.120, 0.118, HEAD - 0.010, 0.42)], "stone_light")
# Обручи и клин сверху
for x in (-0.135, 0.135):
    loft([slice_x(x - 0.022, 0.158, 0.163, HEAD), slice_x(x + 0.022, 0.158, 0.163, HEAD)], "bronze")
loft([ring(0.060, HEAD - 0.165), ring(0.050, HEAD - 0.125)], "bronze")
loft([ring(0.062, HEAD + 0.125), ring(0.048, HEAD + 0.175)], "bronze")
# Кристалл в обеих щеках
for side in (-1, 1):
    y = 0.128 * side
    add([(0.052, y, HEAD), (0, y, HEAD + 0.075), (-0.052, y, HEAD), (0, y, HEAD - 0.075), (0, y + 0.050 * side, HEAD)],
        [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], "teal", 1)

reset_scene()
me = bpy.data.meshes.new("Hammer")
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
ob = bpy.data.objects.new("Hammer", me)
bpy.context.scene.collection.objects.link(ob)
for name in ("HammerPalette", "HammerCrystal"):
    me.materials.append(bpy.data.materials.new(name))
for p, i in zip(me.polygons, info):
    p.material_index = i[1]
print("TRIS", sum(len(p.vertices) - 2 for p in me.polygons))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_materials="EXPORT",
                          export_image_format="NONE", export_animations=False)
