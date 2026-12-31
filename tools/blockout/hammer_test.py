"""Полигон молота: python tools/blockout/hammer_test.py (F10 → «Молот»)"""
from blockout import Level

L = Level("test_level/HammerTest", sky=("#5a7fb0", "#d8e2e8"), sun=("#fff0d8", 1.1), fog=("#c8d6e0", 0.002), ambient=("#b8c4d8", 0.6),
          script="res://levels/test_level/hammer_test.gd")
L.start(0, 0.1, 0, yaw=180)
L.block("Floor", (0, 0, -15), (26, 1.5, 38), "#8d95a3", walk=True, group="Yard")
for x, side in ((-13.5, "Left"), (13.5, "Right")):
    L.block("Wall" + side, (x, 2.5, -15), (1, 4, 38), "#6f7787", group="Yard")
L.block("WallEnd", (0, 2.5, -34.5), (28, 4, 1), "#6f7787", group="Yard")
L.block("WallStart", (0, 1.2, 4.5), (28, 2.7, 1), "#6f7787", group="Yard")

# Ящики сразу у старта: первые взмахи
for i, (x, z, yaw) in enumerate(((-6, -3, 10), (-7.2, -3.6, 35), (-6.4, -4.8, -12), (-8, -5, 60))):
    L.put(f"Crate{i + 1}", "crate", (x, 0, z), yaw=yaw, group="Crates")

# Кучка: молот достаёт всех одним ударом
for i, (x, z) in enumerate(((0, -9), (-0.9, -9.6), (0.9, -9.6), (-0.5, -10.6), (0.5, -10.6), (0, -11.6))):
    L.put(f"Runt{i + 1}", "runt", (x, 0.05, z), group="Enemies")

L.block("ShieldMark", (-7, 0.04, -20), (4, 0.2, 4), "#5fa6c8", form="cylinder", group="Marks")
L.put("ShieldGogo", "gogo", (-7, 0.1, -20), group="Enemies")
L.block("ArmorMark", (7, 0.04, -20), (4, 0.2, 4), "#c88a5a", form="cylinder", group="Marks")
L.put("ArmorGogo", "armored", (7, 0.1, -20), group="Enemies")

# Площадка для удара сверху: с неё удобно прыгать в толпу
L.block("Ledge", (0, 2.6, -29), (6, 2.6, 5), "#7d88a0", walk=True, group="Yard")
L.block("LedgeStep", (4.2, 1.3, -29), (2.4, 1.3, 4), "#8d95a3", group="Yard")
L.save()
