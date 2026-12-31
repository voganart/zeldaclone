"""Hub, the upper island: six gates for levels 5-10 and three steps leading there.

blender.exe -b --factory-startup -P tools/blender/gen_hub_high.py
Shapes, grass and scene writer come from gen_hub.py; the main island is not touched.
"""
import math
import os

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
__file__ = os.path.join(HERE, "gen_hub.py")
source = open(__file__, encoding="utf-8").read()
assert source.rstrip().endswith("\nmain()")
exec(compile(source.rstrip()[:-len("main()")].replace("Hub_Plants", "Hub_PlantsHigh").replace("hub_kit", "hub_high"), __file__, "exec"))

R = 9.0
START = (6.0, 11.0)  # the last step lands here
CENTER = (0.0, 0.0)
HOUSE = GARDEN = KEEPER = (60.0, 60.0)  # no dry corner up here
PORTALS = [(math.sin(math.radians(a)) * R, -math.cos(math.radians(a)) * R) for a in (-82.5, -49.5, -16.5, 16.5, 49.5, 82.5)]
PATHS = [(START, CENTER)] + [(CENTER, p) for p in PORTALS]
MOUNDS = [(-7.5, 7.0, 4.5, 0.6), (11.0, 5.5, 3.0, 0.4)]


def rim(a):
    w = 1.0
    for k, amp in ((2, 0.02), (3, 0.03), (5, 0.03), (9, 0.018)):
        w += amp * math.cos(k * a + layout._hash(31.0 + k) * TAU)
    return 12.6 * w


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for m in MATS:
        bpy.data.materials.new(m).use_nodes = True
    kit = bpy.data.collections.new("HubHigh")
    bpy.context.scene.collection.children.link(kit)
    islands = [floating("Hub_IslandHigh", rim, height, path, 72, 9, 10.0)]
    for i, r in enumerate((2.3, 2.1, 2.3)):
        islands.append(floating("Hub_Step%d" % (i + 1), lambda a, r=r, i=i: r * (1 + 0.09 * math.cos(3 * a + i * 2) + 0.05 * math.cos(5 * a + i)),
                                lambda x, z: 0.03 * math.sin(x * 2), lambda x, z, r=r: max(0.0, 1.0 - math.hypot(x, z) / (r * 0.75)), 24, 3, 3.4 + 0.5 * i))
    names, faces = [], []
    for k in islands:
        o = k.done(kit, weld=False)
        o.data.calc_loop_triangles()
        names.append(o.name)
        faces.append([(v.x, v.z, -v.y) for t in o.data.loop_triangles for v in (o.data.vertices[i].co for i in reversed(t.vertices))])
    write_import(names)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "hub_high.glb"), export_format="GLB", use_selection=True, export_yup=True,
                              export_materials="EXPORT", export_image_format="NONE", export_vertex_color="NAME", export_vertex_color_name="Col",
                              export_all_vertex_colors=False, export_normals=True, export_tangents=False, export_animations=False)
    for name, f in zip(names, faces):
        write_scene(name, f)
    write_plants()


main()
