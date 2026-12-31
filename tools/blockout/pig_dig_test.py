"""Полигон нюхача: лужайка с пригорком, две свинки со следом. python tools/blockout/pig_dig_test.py"""
from blockout import transform
from parts46 import Map

L = Map("test_level/PigDigTest", sky=("#4f9fe0", "#d9f0ff"), sun=("#fff0cf", 1.2), fog=("#cfe8ff", 0.002), ambient=("#c9e2ff", 0.75), dark="#7a6a5c")
L.start(0, 0.1, 12, yaw=180)
L.block("Meadow", (0, 0, 0), (44, 3, 44), "#8fc46a", walk=True, group="Ground")
L.block("Ramp", (-7, 1.5, -6), (6, 1.5, 6), "#a4cf74", form="ramp", group="Ground")
L.block("Hill", (-7, 1.5, -13), (12, 1.5, 8), "#9ccb72", walk=True, group="Ground")
for i, (x, z) in enumerate([(4, 2), (9, -4), (2, -8), (-14, 3), (13, 9), (-4, 6)]):
    L.block(f"Rock{i}", (x, 1.2 + i % 3 * 0.4, z), (2 + i % 2, 1.4 + i % 3 * 0.4, 2), "#a79fbd", yaw=i * 33, group="Ground")

def digger(name, pos, points, **props):
    from blockout import _value
    L.put(name, "res://entities/npc/guinea_pig/digger_pig.tscn", pos, yaw=0, **props)
    for i, p in enumerate(points):
        L.node(f'[node name="P{i + 1}" type="Marker3D" parent="{name}"]\ntransform = {transform(tuple(a - b for a, b in zip(p, pos)))}')
digger("DiggerField", (3, 0, 7), [(7, 0, 0), (12, 0, -8), (5, 0, -13)], persistent_id="&test_dig_field", loot=8, coat=0)
digger("DiggerHill", (-9, 0, 5), [(-7, 0, -2.5), (-7, 1.5, -10), (-10, 1.5, -14)], persistent_id="&test_dig_hill", loot=10, coat=3)
L.note("Свинка с поясом: по лугу", (3, 2.4, 7))
L.note("Розовая: на пригорок", (-9, 2.4, 5))
L.finish()
