"""Мраколаец: чёрный дух-капля с рваным подолом, лапками и злыми глазами.
Меши Body и Eyes, лицо смотрит в -Y (в Godot +Z), низ на z=0.
Запуск: blender -b -P tools/blender/gen_night_spirit.py"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gogo_common import ROOT, reset_scene  # noqa: E402

OUT = os.path.join(ROOT, "assets", "models", "characters", "night_spirit", "NightSpirit.glb")
SIDES = 20
# радиус, высота, сдвиг назад: хвостик на макушке загнут к спине
PROFILE = [(0.50, 0.10, 0.0), (0.47, 0.35, 0.0), (0.42, 0.62, 0.0), (0.40, 0.85, 0.0), (0.45, 1.05, -0.01),
           (0.47, 1.25, -0.02), (0.42, 1.45, 0.0), (0.30, 1.61, 0.05), (0.17, 1.74, 0.13), (0.08, 1.83, 0.23)]


def make(name, vs, fs, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], fs)
    me.update()
    for p in me.polygons:
        p.use_smooth = smooth
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(bpy.data.materials.new("Spirit" + name))


reset_scene()
vs, fs = [], []
for ring, (r, z, back) in enumerate(PROFILE):
    for i in range(SIDES):
        a = math.tau * i / SIDES
        rr, zz = r, z
        if ring == 0:  # рваный подол: зубцы через один
            zz = 0.0 if i % 2 else 0.24
            rr = r * (1.06 if i % 2 else 0.96)
        vs.append((rr * math.sin(a), -rr * math.cos(a) * 0.92 + back, zz))
for ring in range(len(PROFILE) - 1):
    for i in range(SIDES):
        a, b = ring * SIDES + i, ring * SIDES + (i + 1) % SIDES
        fs.append((a, b, b + SIDES, a + SIDES))
vs.append((0, 0.36, 1.86))
top = (len(PROFILE) - 1) * SIDES
fs += [(top + i, top + (i + 1) % SIDES, len(vs) - 1) for i in range(SIDES)]
for s in (-1, 1):  # лапки тянутся вперёд
    start, mid, tip = Vector((s * 0.36, -0.08, 0.92)), Vector((s * 0.58, -0.30, 0.88)), Vector((s * 0.50, -0.62, 0.80))
    base = len(vs)
    for c, r in ((start, 0.13), (mid, 0.10)):
        axis = (tip - start).normalized()
        u = axis.cross(Vector((0, 0, 1))).normalized()
        w = u.cross(axis)
        vs += [tuple(c + (u * math.cos(math.tau * k / 7) + w * math.sin(math.tau * k / 7)) * r) for k in range(7)]
    vs.append(tuple(tip))
    fs += [(base + k, base + (k + 1) % 7, base + 7 + (k + 1) % 7, base + 7 + k) for k in range(7)]
    fs += [(base + 7 + k, base + 7 + (k + 1) % 7, base + 14) for k in range(7)]
make("Body", vs, fs)

vs, fs = [], []
for s in (-1, 1):  # раскосые глаза, внутренний угол ниже
    outline = [(0.05, 1.19), (0.13, 1.14), (0.24, 1.19), (0.29, 1.34), (0.17, 1.29)]
    base = len(vs)
    for x, z in outline:
        y = -math.sqrt(max(0.49 ** 2 - x * x, 0)) * 0.94 - 0.045
        vs.append((s * x, y, z))
    order = list(range(base, base + 5))
    fs.append(tuple(order if s > 0 else reversed(order)))
make("Eyes", vs, fs, False)

os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True)
print("SPIRIT", {o.name: len(o.data.polygons) for o in bpy.data.objects})
