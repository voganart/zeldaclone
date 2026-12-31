"""Зал печатей под Руинами Зари: python tools/blockout/level_01_seals.py. Логика — levels/components/SealHall/seal_hall.gd"""
from blockout import Level, transform

L = Level("Level_01_Seals", sky=("#1d1a30", "#3d3a5c"), sun=("#9fb4e8", 0.55), fog=("#3a3860", 0.012), ambient=("#8c8cc0", 0.6),
          script="res://levels/components/SealHall/seal_hall.gd")
FLOOR, WALL, ROCK, STEP, STONE, ARMOR = "#6d6a8c", "#4a476a", "#3b3956", "#8480a4", "#8f8a80", "#b98a4a"
L.start(0, 4.1, 8, yaw=180)

# Один пол на весь зал и коридор: враги ходят без швов
L.block("Floor", (-9, 0, -14), (52, 1.5, 34), FLOOR, walk=True, group="Hall")
L.block("Entry", (0, 4, 8), (9, 5.5, 10), STEP, group="Hall")
L.block("EntryStep", (6, 2, 5), (3, 2, 4), STEP, group="Hall") # Назад наверх: осмотреться
L.block("WallRight", (17.5, 8, -14), (1, 8, 34), WALL, group="Hall")
L.block("WallBack", (0, 9, -31.5), (36, 9, 1), WALL, group="Hall")
L.block("WallFrontL", (-11, 8, 3.5), (13, 8, 1), ROCK, group="Hall")
L.block("WallFrontR", (11, 8, 3.5), (13, 8, 1), ROCK, group="Hall")
L.block("RockNear", (-26, 7, -8.5), (17, 7, 23), ROCK, group="Hall")
L.block("RockFar", (-26, 7, -28.5), (17, 7, 5), ROCK, group="Hall")
L.block("PassageEnd", (-35, 7, -23), (1, 7, 6), ROCK, group="Hall")
for i, (x, z, h) in enumerate(((-13.5, -2, 7), (13.5, -2, 7), (-13.5, -17, 6), (13.5, -18, 7))):
    L.block(f"Column{i + 1}", (x, h, z), (1.8, h, 1.8), STEP, form="cylinder", group="Hall")

# Печати на разной высоте: на полу, на плите, на высокой плите
L.block("SealBase2", (9.5, 1.4, -8), (7, 1.4, 7), STEP, group="Hall")
L.block("SealBase3", (0, 2.6, -17), (7, 2.6, 7), STEP, group="Hall")
L.block("SealStep3", (5, 1.3, -17), (3, 1.3, 4), STEP, group="Hall")
for i, pos in enumerate(((-8.5, 0, -8), (9.5, 1.4, -8), (0, 2.6, -17))):
    L.put(f"Seal{i + 1}", "seal", pos, group="Seals", start_available=True)

# Великан сидит у стены. Молот держит как посох
for name, top, size in (("Body", (0, 6.0, -29), (5.4, 4.8, 3.4)), ("Hips", (0, 1.6, -29), (5.8, 1.6, 3.8)), ("Head", (0, 8.7, -28.6), (3.0, 2.6, 2.6)),
                        ("Brow", (0, 8.1, -27.1), (2.6, 0.5, 0.6)), ("LegL", (-1.8, 1.5, -25.6), (1.9, 1.5, 4.0)), ("LegR", (1.8, 1.5, -25.6), (1.9, 1.5, 4.0)),
                        ("FootL", (-1.8, 2.3, -23.4), (2.1, 2.3, 1.1)), ("FootR", (1.8, 2.3, -23.4), (2.1, 2.3, 1.1)),
                        ("ArmL", (-3.7, 5.2, -28.4), (1.6, 3.2, 1.8)), ("ArmR", (3.7, 5.2, -28.4), (1.6, 3.6, 1.8)),
                        ("ForearmL", (-3.9, 3.2, -26.6), (1.5, 1.4, 3.2)), ("HandL", (-4.0, 3.3, -24.6), (1.4, 1.2, 1.4)), ("ForearmR", (3.7, 1.7, -26.8), (1.5, 1.4, 3.2))):
    L.block(name, top, size, STONE, group="Giant")
for i, (top, size) in enumerate((((-3.7, 6.2, -28.4), (2.4, 1.5, 2.6)), ((3.7, 6.2, -28.4), (2.4, 1.5, 2.6)), ((0, 5.5, -27.1), (4.4, 3.2, 0.7)))):
    L.block(f"Plate{i + 1}", top, size, ARMOR, group="Armor")
L.put("HammerProp", "res://entities/player/hammer/HammerProp.tscn", (-4.0, 1.5, -24.6), yaw=20, scale=3.2)
# Лежит на полу перед плитой: рукоять к герою. Молот здесь чуть крупнее, чем в руках
s = 1.5
L.node(f'''[node name="HammerLanding" type="Marker3D" parent="."]
transform = Transform3D(0, {s}, 0, {s}, 0, 0, 0, 0, -{s}, -7, 0.45, -18)''')

# Выход: дверь, коридор со стражей, вторая дверь
L.block("GateIn", (-18, 6, -23), (1, 6, 6), ARMOR)
L.put("Guard1", "armored", (-22, 0.1, -21.8), yaw=90, group="Guards")
L.put("Guard2", "armored", (-24.5, 0.1, -24.2), yaw=90, group="Guards")
L.block("GateOut", (-29.5, 6, -23), (1, 6, 6), ARMOR)
L.node('''[node name="WayOut" type="Area3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -32.3, 0, -23)
collision_layer = 0
collision_mask = 4294967295''')
box, beam = L._res("res://levels/components/SealHall/out_shape.tres", "Shape3D"), L._res("res://vfx/beacon/Beacon.tscn")
L.node(f'''[node name="Shape" type="CollisionShape3D" parent="WayOut"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.5, 0)
shape = ExtResource("{box}")''')
L.node(f'[node name="Beam" parent="WayOut" instance=ExtResource("{beam}")]')
for name, pos, color, power, reach in (("LightEntry", (0, 9, 6), "0.7, 0.85, 1", 2.5, 14), ("LightGiant", (0, 7, -22), "1, 0.8, 0.55", 3.0, 16), ("LightExit", (-24, 5, -23), "1, 0.75, 0.5", 2.0, 11)):
    L.node(f'''[node name="{name}" type="OmniLight3D" parent="."]
transform = {transform(pos)}
light_color = Color({color}, 1)
light_energy = {power}
omni_range = {reach}.0''')
L.save()
