# Выгружает морскую свинку из GuineaPig.blend в игру: сетки, скелет и все анимации. Сам .blend не меняет.
#   blender -b --factory-startup tools/blender/GuineaPig.blend -P tools/blender/export_guinea_pig.py
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import guinea_pig_rig as rig  # noqa: E402

rig.export(os.path.join(HERE, "..", "..", "assets", "models", "characters", "guinea_pig", "guinea_pig.glb"))
print("PIG EXPORT", [a.name for a in bpy.data.actions])
