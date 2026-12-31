"""Бонус «Кормёжка»: открытая лужайка со свинками. python tools/blockout/bonus_pigs.py"""
import math
from blockout import Raw
from parts46 import Map

L = Map("Bonus_PigFeeding", sky=("#4f9fe0", "#d9f0ff"), sun=("#fff0cf", 1.2), fog=("#cfe8ff", 0.002), ambient=("#c9e2ff", 0.75), dark="#7a6a5c")
L.start(0, 0.1, 8)
L.island("Meadow", 0, 0, 0, 46, 46, "#8fc46a", thick=2.5, form="cylinder")
spots = [(-13, -9), (13, -9), (0, 14)]
for i, (x, z) in enumerate(spots):
    L.block(f"Hay{i}", (x, 1.5, z), (3, 1.5, 3), "#8fce5a", yaw=i * 25, group="Hay")
    L.block(f"HayTop{i}", (x, 2.4, z), (1.7, 0.9, 1.7), "#a4dc6c", yaw=i * 25 + 20, group="Hay")
for i in range(18):  # Кусты по краю: лужайка открытая, но край виден
    a = math.radians(i * 20 + 6)
    L.block(f"Bush{i}", (21.3 * math.sin(a), 1 + i % 3 * 0.4, 21.3 * math.cos(a)), (2.6, 1 + i % 3 * 0.4, 2.6), "#5fa35a", form="cylinder", group="Bushes")
L.scripted("Feeding", "Node3D", "pig_feeding/pig_feeding.gd", (0, 0, 0), links=["stacks"],
           stacks=Raw("[" + ", ".join(f'NodePath("../Hay/Hay{i}")' for i in range(3)) + "]"))
L.finish()
