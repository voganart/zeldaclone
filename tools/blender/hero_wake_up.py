"""Анимация пробуждения Тико на контроллерах рига и её экспорт в игру.

Собрать blend из текущей анимации игры (затрёт hero_wake_up.blend!):
  godot --headless --path . --script tools/wake_up_dump.gd -- poses.json
  blender -b assets/models/characters/character.blend -P tools/blender/hero_wake_up.py -- build poses.json
Отдать поправленную анимацию в игру:
  blender -b tools/blender/hero_wake_up.blend -P tools/blender/hero_wake_up.py -- export poses.json frames.json
  godot --headless --path . --script tools/wake_up_apply.gd -- frames.json
"""
import json
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
BLEND = Path(__file__).with_name("hero_wake_up.blend")
ACTION = "Boy_wake_up"
FPS = 30
MARKERS = ["лежит", "лежит (конец)", "поднял голову", "голова упала", "на четвереньках", "на колене",
           "встаёт", "трёт затылок 1", "трёт затылок 2", "трёт затылок 3", "стоит (Boy_idle)"]
TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))

rig = bpy.data.objects["rig"]
bones = rig.pose.bones


def unpack(a):
    return TO_BLENDER @ Matrix((a[0:4], a[4:8], a[8:12], (0, 0, 0, 1)))


def bone_for(name):
    """Кость игры -> кость рига: часть пальцев Auto-Rig Pro отдаёт прямо с контроллеров."""
    return name if name in bones else "c_" + name


def set_matrix(name, target):
    """Ставит кость в target с учётом её же ограничителей (Child Of у полюсов и IK)."""
    bone = bones[name]
    old = bone.rotation_euler.copy()
    placed = target
    for _ in range(3):
        bone.matrix = placed
        bpy.context.view_layer.update()
        shift = bone.matrix @ placed.inverted()
        if (bone.matrix.translation - target.translation).length < 1e-4 and _:
            break
        placed = shift.inverted() @ target
    bone.scale = (1, 1, 1)
    bone.rotation_euler.make_compatible(old)
    bpy.context.view_layer.update()


def build(poses_path):
    data = json.loads(Path(poses_path).read_text())
    rest = {n: unpack(a) for n, a in data["rest"].items()}
    scene = bpy.context.scene
    rig.animation_data.action = bpy.data.actions["Boy_idle"]
    scene.frame_set(0)
    idle = {b.name: (b.location.copy(), b.rotation_euler.copy()) for b in bones}
    rig.animation_data.action = None
    action = bpy.data.actions.new(ACTION)
    action.use_fake_user = True
    rig.animation_data.action = action

    sides = ("l", "r")
    controls = [("c_root_master.x", "root.x"), ("c_spine_01.x", "spine_01.x"), ("c_spine_02.x", "spine_02.x"),
                ("c_neck.x", "neck.x"), ("c_head.x", "head.x")]
    controls += [(f"c_shoulder.{s}", f"shoulder.{s}") for s in sides]
    controls += [(f"c_hand_ik.{s}", f"hand.{s}") for s in sides] + [(f"c_foot_ik.{s}", f"foot.{s}") for s in sides]
    poles = [(f"c_arms_pole.{s}", f"arm_stretch.{s}", f"forearm_stretch.{s}", f"hand.{s}") for s in sides]
    poles += [(f"c_leg_pole.{s}", f"thigh_stretch.{s}", f"leg_stretch.{s}", f"foot.{s}") for s in sides]
    fingers = [(f"c_{f}.{s}", f"{f}.{s}") for s in sides for f in
               ("thumb1", "thumb2", "thumb3", "middle1_base", "middle1", "middle2", "middle3")]
    toes = [(f"c_toes_ik.{s}", f"toes_01.{s}") for s in sides]
    zero = ["c_pos", "c_traj", "c_root.x", "c_spine_master.x", "c_foot_01.l", "c_foot_01.r", "c_stretch_arm.l", "c_stretch_arm.r"]
    keyed = zero + [c for c, _ in controls + fingers + toes] + [p[0] for p in poles]

    for index, time in enumerate(data["times"]):
        pose = {n: unpack(a) for n, a in data["poses"][index].items()}
        frame = round(time * FPS)
        for name in zero:
            bones[name].location = (0, 0, 0)
            bones[name].rotation_euler = (0, 0, 0)
        bpy.context.view_layer.update()
        for _ in range(2): # второй проход: кисти и стопы зависят от уже стоящего тела
            for control, deform in controls + toes + fingers:
                offset = rest[deform].inverted() @ rig.data.bones[control].matrix_local
                set_matrix(control, pose[deform] @ offset)
            for control, upper, lower, end in poles:
                a, b, c = (pose[n].translation for n in (upper, lower, end))
                a = pose[upper].translation if "thigh" in upper else (pose[f"arm_twist.{upper[-1]}"].translation)
                if "thigh" in upper:
                    a = pose[f"thigh_twist.{upper[-1]}"].translation
                axis = (c - a).normalized()
                side = (b - a) - axis * (b - a).dot(axis)
                home = rig.data.bones[control].matrix_local
                reach = (home.translation - rest[lower].translation).length
                if side.length < 0.02: # почти прямая конечность: сторону сгиба берём из поворота кости
                    side = (pose[lower] @ rest[lower].inverted() @ home.translation) - b
                    side -= axis * side.dot(axis)
                place = home.copy()
                place.translation = b + side.normalized() * reach
                set_matrix(control, place)
        for name in dict.fromkeys(keyed):
            bones[name].keyframe_insert("location", frame=frame, group=name)
            bones[name].keyframe_insert("rotation_euler", frame=frame, group=name)
        worst = max(((bones[bone_for(n)].matrix.translation - pose[n].translation).length, n) for n in
                    ("head.x", "hand.l", "hand.r", "foot.l", "foot.r", "forearm_stretch.l", "forearm_stretch.r", "leg_stretch.l", "leg_stretch.r"))
        print("BUILD frame %3d %-18s худшая кость %s %.3f м" % (frame, MARKERS[index], worst[1], worst[0]))

    for curve in action.fcurves:
        for key in curve.keyframe_points:
            key.interpolation = "BEZIER"
            key.handle_left_type = key.handle_right_type = "AUTO_CLAMPED"
        curve.update()
    scene.timeline_markers.clear()
    for index, time in enumerate(data["times"]):
        scene.timeline_markers.new(MARKERS[index], frame=round(time * FPS))
    scene.render.fps = FPS
    scene.frame_start, scene.frame_end = 0, round(data["times"][-1] * FPS)
    scene.frame_set(0)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND))
    print("BUILD saved", BLEND)


def export(poses_path, out_path):
    names = list(json.loads(Path(poses_path).read_text())["rest"].items())
    action = bpy.data.actions[ACTION]
    rig.animation_data.action = action
    scene = bpy.context.scene
    first, last = (round(f) for f in action.frame_range)
    # Кость игры может стоять в покое иначе, чем в риге (root.x), поэтому переносим сдвиг покоя
    link = {n: (bone_for(n), rig.data.bones[bone_for(n)].matrix_local.inverted() @ unpack(a)) for n, a in names}
    frames = []
    for frame in range(first, last + 1):
        scene.frame_set(frame)
        frames.append({n: [v for row in (TO_BLENDER.inverted() @ bones[b].matrix @ shift)[:3] for v in row]
                       for n, (b, shift) in link.items()})
    Path(out_path).write_text(json.dumps({"fps": scene.render.fps, "frames": frames}))
    print("EXPORT кадры", first, last)


{"build": build, "export": export}[ARGS[0]](*ARGS[1:])
