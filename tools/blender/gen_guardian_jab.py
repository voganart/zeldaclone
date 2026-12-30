"""Быстрый прямой удар Древнего Стража. Риг берёт из AncientGuardian.blend (сам файл не меняет),
выгружает только новое действие, меш остаётся в AncientGuardian.glb.
blender -b --python tools/blender/gen_guardian_jab.py
-> entities/enemies/boss/guardian_moves.glb (в Godot импортируется как AnimationLibrary)"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
src = open(os.path.join(HERE, "gen_ancient_guardian.py"), encoding="utf-8").read()
g = {"__file__": os.path.join(HERE, "gen_ancient_guardian.py"), "__name__": "guardian"}
exec(compile(src[:src.rindex("\nmain()")], "gen_ancient_guardian.py", "exec"), g)
merge, STANCE, lerp_pose = g["merge"], g["STANCE"], g["lerp_pose"]

# Левая рука целится в игрока, правый кулак взведён у бедра
COIL = merge(STANCE, {"root.x": dict(l=(-0.06, 0.14, -0.17), r=(8, 0, -24)), "spine_01.x": dict(r=(10, 0, -44)), "head.x": dict(r=(-10, 0, 56)),
                      "shoulder.r": dict(r=(0, 0, -14)), "arm_stretch.r": dict(r=(46, 20, 0)), "forearm_stretch.r": dict(r=(-98, 0, 0)),
                      "arm_stretch.l": dict(r=(-74, 0, 44)), "forearm_stretch.l": dict(r=(-22, 0, 0)),
                      "ik_foot.l": dict(l=(0.10, -0.20, 0)), "ik_foot.r": dict(l=(-0.12, 0.22, 0))})
# Прямая рука, плечо вложено, вес на передней ноге
HIT = merge(STANCE, {"root.x": dict(l=(0.04, -0.30, -0.20), r=(14, 0, 24)), "spine_01.x": dict(r=(20, 0, 42)), "head.x": dict(r=(-26, 0, -52)),
                     "shoulder.r": dict(r=(0, 0, 16)), "arm_stretch.r": dict(r=(-92, 6, -82)), "forearm_stretch.r": dict(r=(-2, 0, 0)),
                     "arm_stretch.l": dict(r=(40, -26, 0)), "forearm_stretch.l": dict(r=(-70, 0, 0)),
                     "ik_foot.l": dict(l=(0.10, -0.46, 0)), "ik_foot.r": dict(l=(-0.12, 0.16, 0))})
ACTIONS = {
    # Удар — кадр 16 (0.53 с), рука вытянута до 24-го, конец — кадр 42
    "Boss_jab": (42, {0: STANCE, 8: COIL, 12: lerp_pose(STANCE, COIL, 1.07), 16: HIT, 23: lerp_pose(STANCE, HIT, 1.05), 42: STANCE}),
}

bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, "AncientGuardian.blend"))
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
for o in list(bpy.data.objects):
    if o.type == "MESH":
        bpy.data.objects.remove(o)
g["authored"] = lambda: ACTIONS
g["author"](arm)
bpy.ops.export_scene.gltf(
    filepath=os.path.normpath(os.path.join(HERE, "..", "..", "entities", "enemies", "boss", "guardian_moves.glb")),
    export_format="GLB", use_selection=False, export_yup=True, export_skins=True, export_def_bones=True,
    export_rest_position_armature=True, export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True,
    export_frame_range=False, export_anim_slide_to_zero=False, export_reset_pose_bones=True,
    export_anim_single_armature=True, export_optimize_animation_size=False)
print("EXPORTED guardian_moves")
