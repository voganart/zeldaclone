"""Уровень 9. Механическое кладбище: двор с краном, вокруг три цеха в любом порядке, мост из трёх големов, большой голем, стол.

Сверху: свалка на юге -> двор. Запад — прессовый цех, восток — сборочный (ленты над кислотой), северо-запад — лифт на ключе.
В каждом цехе голем с ключом: три ключа открывают северные ворота. Обратно во двор везёт быстрый конвейер.
"""
from blockout import Raw
from common710 import Blockout, PROMPT

L = Blockout("Level_09_ClockworkGraveyard", sky=("#26282e", "#8a6f5a"), sun=("#ffd9a8", 0.85), fog=("#7a6a5e", 0.004), ambient=("#a89c98", 0.55))
FLOOR, STEP, WALL, IRON, RUST = "#86878f", "#9a9aa4", "#5e6068", "#6f7f8a", "#a8705a"
BELT = "#50525e"
V2 = lambda a, b: Raw(f"Vector2({a}, {b})")
P3 = lambda *ps: Raw("PackedVector3Array(" + ", ".join("%g, %g, %g" % p for p in ps) + ")")
L.start(0, 0.1, 4, 180)
halls = {}


def hall(n, x, y, z, w, d, color=FLOOR, h=2.0, **k):
    halls[n] = (x, y, z, w, d)
    L.floor(n, x, y, z, w, d, color, h, **k)


def wall(n, side, h=5.0, *holes, **k):
    L.edge(n, halls[n], side, WALL, h, holes, **k)


def gear(n, x, y, z, r, h=0.5, color=RUST):
    L.block(n, (x, y + h, z), (r * 2, h, r * 2), color, form="cylinder", group="Props")


def scrap(n, x, y, z):
    """Куча лома: корпус, плита, шестерня сверху."""
    L.cut(n + "A", (x, y + 1.5, z), (2.2, 1.5, 1.6), IRON, "Props", yaw=20)
    L.cut(n + "B", (x + 1.4, y + 0.8, z + 0.8), (1.6, 0.8, 1.4), RUST, "Props", yaw=-30)
    L.block(n + "C", (x, y + 1.9, z), (1.6, 0.4, 1.6), "#b08a5a", form="cylinder", group="Props")


def machine(n, x, y, z, yaw=180, script="windup", **props):
    """yaw 180 — лицом к герою."""
    L.code(n, f"level_09/{script}.gd", (x, y, z), yaw, kind="AnimatableBody3D", group="Machines", **props)


def belt(n, x, y, z, w, d, push, flip=0.0, walk=True, h=1.0):
    """Конвейер: пол, который везёт. push — м/с по X и Z."""
    halls[n] = (x, y, z, w, d)
    script = Raw(f'ExtResource("{L._res("res://levels/components/Blockout/level_09/conveyor.gd", "Script")}")')
    L.put(n, "block", (x, y, z), group="Belts", script=script, size=(w, h, d), color=BELT, walk=walk, push=(push[0], 0, push[1]), flip=flip)


def lift_door(n, x, y, z, w, d, source, event="&stopped", h=5.0, color="#c08a4a"):
    L.cut(n, (x, y + h, z), (w, h, d), color, "Doors")
    L.mover(n + "Opens", source, f"Doors/{n}", (0, -h - 0.3, 0), event)


# 1. Свалка: первый голем спит спиной, ключ виден
hall("Dump", 0, 0, 0, 16, 16)
scrap("Scrap1", -5.6, 0, 1); scrap("Scrap2", 5, 0, 4); gear("Gear1", 5.6, 0, -4.6, 1.4)
machine("Sleeper", 0, 0, -4, 0, sleepy=True)
L.sign("KeySign", "Ключ в спине: ударь сзади — голем встанет", (0, 3.4, -4), 40)
L.vabo((0, 0, 1.6), (-5.6, 0, -5))
# 2. Конвейер против хода: первый раз без помех
belt("BeltIn", 0, -0.5, -17, 7, 18, (0, 1.6))
L.path.append(("BeltIn", 0, -0.5, -17, 7, 18, ""))
L.foes("InRunt", "runt", -0.5, [(-1.5, -20), (1.5, -22), (0, -24)])
for s in (-1, 1): gear(f"BeltWheel{s + 1}", s * 4.4, -1.2, -9.5, 0.9, 1.4, IRON); gear(f"BeltWheelB{s + 1}", s * 4.4, -1.2, -24.5, 0.9, 1.4, IRON)

# 3. Двор: кран посередине, отсюда видно все цеха
hall("Yard", 0, -1, -47, 34, 42)
wall("Yard", "S", 5, (-3.5, 3.5)); wall("Yard", "N", 6, (-3, 3), bumpy=False)
wall("Yard", "W", 5, (-44, -36), (-56, -50), (-66, -61)); wall("Yard", "E", 5, (-48, -40), (-59, -53), (-66, -62))
L.cut("Crane", (0, 21, -47), (3.6, 22, 3.6), "#d08a3a", "Crane", form="cylinder")
L.cut("CraneCabin", (0, 24, -47), (5, 3.4, 5), "#c8b070", "Crane")
L.cut("CraneArm", (0, 22.6, -58), (1.6, 1.4, 26), "#d08a3a", "Crane"); L.cut("CraneTail", (0, 22.6, -41), (3, 2.4, 6), IRON, "Crane")
L.cut("CraneRope", (0, 21.2, -68.4), (0.25, 13.5, 0.25), "#e8dcc0", "Crane")
L.block("CraneBase", (0, -0.4, -47), (6.4, 0.6, 6.4), IRON, form="cylinder", group="Crane")
L.put("AltarYard", "altar", (-5.5, -1, -31), checkpoint_id="&level_09_yard")
belt("YardBeltW", -10.5, -0.94, -47, 4, 30, (0, -2.2), 6.0, False, 0.4)
belt("YardBeltE", 10.5, -0.94, -47, 4, 30, (0, 2.2), 6.0, False, 0.4)
L.foes("YardRunt", "runt", -1, [(-4, -40), (4, -41), (6, -51), (-6, -53), (0, -57), (13, -45)])
L.foes("YardGogo", "gogo", -1, [(0, -54)]); L.foes("YardPull", "vyukolaec", -1, [(6, -60)])
scrap("Scrap3", 14.4, -1, -31.6); gear("Gear2", -14.4, -1, -31.4, 1.5)
for n, t, x, z in (("W", "Прессовый цех", -16.2, -40), ("E", "Сборочный цех", 16.2, -44), ("L", "Верхний цех", -16.2, -63.5)): L.sign(f"Shop{n}", t, (x, 4.6, z), 52, "#ffe0a0")
L.vabo((-10.5, -1, -40), (10.5, -1, -52), (0, -1, -64))
# Полка над двором: сундук и шкатулка
L.block("Shelf", (24, 1, -65), (7, 2, 8), STEP, walk=True, group="Floors")
L.put("Chest1", "chest", (26, 1, -63), yaw=-90, persistent_id="&level_09_chest_shelf")
L.put("FindMusicBox", "find", (26, 2, -67.4), find_id="&find_music_box")
L.vabo((21.5, 1, -65),)

# 4. Запад, прессовый цех: лента везёт обратно, прессы во всю ширину
belt("PressBelt", -29, -1, -40, 24, 8, (1.8, 0))
halls["PressBelt"] = (-29, -1, -40, 24, 8); wall("PressBelt", "N", 5, bumpy=False); wall("PressBelt", "S", 5, bumpy=False)
L.put("SaveShop", "autosave", (-15, -1, -40), yaw=90, checkpoint_id="&level_09_shop")
for i, x in enumerate((-22.5, -29, -35.5)): L.put(f"Crusher{i + 1}", "crusher", (x, -1, -40), group="Traps", size=V2(3, 7.8), period=3.6, delay=i * 1.2)
L.block("PressHall", (-51, -1, -45), (20, 2, 24), FLOOR, walk=True, group="Floors"); halls["PressHall"] = (-51, -1, -45, 20, 24)
wall("PressHall", "W"); wall("PressHall", "N"); wall("PressHall", "S"); wall("PressHall", "E", 5, (-44, -36), (-56, -50))
L.foes("PressRunt", "runt", -1, [(-46, -40), (-49, -36), (-53, -40), (-48, -47), (-55, -46)]); L.foes("PressPot", "armored", -1, [(-52, -44)])
machine("GolemPress", -52, -1, -51, 90, persistent_id="&level_09_key_press")
scrap("Scrap4", -58, -1, -36); scrap("Scrap5", -57.6, -1, -54.6)
belt("PressBack", -29, -1, -53, 24, 6, (6.0, 0)); wall("PressBack", "N", 5, bumpy=False); wall("PressBack", "S", 5, bumpy=False)
lift_door("PressDoor", -40.5, -1, -53, 0.8, 6, "Machines/GolemPress")
L.vabo((-26, -1, -40), (-32.4, -1, -40), (-58, -1, -46), (-30, -1, -53))

# 5. Восток, сборочный цех: ленты над кислотой несут вбок и меняют сторону
for i, (x, f) in enumerate(((23.5, 4.0), (34, 4.0), (44.5, 3.2))):
    belt(f"DriftBelt{i + 1}", x, -1, -44, 7, 9, (0, 2.0 if i % 2 else -2.0), f, False)
L.put("Acid", "pool", (34.5, -3.4, -44), group="Traps", size=V2(34, 18), kind="acid")
L.put("SpinBelt", "spinner", (34, -1, -44), group="Traps", length=3.8, speed=70.0)
L.put("SwingBelt", "swing", (44.5, -1, -44), yaw=90, group="Traps", height=6.0, swing=45.0, period=3.2)
L.block("DriftHall", (60, -1, -48), (18, 2, 24), FLOOR, walk=True, group="Floors"); halls["DriftHall"] = (60, -1, -48, 18, 24)
wall("DriftHall", "E"); wall("DriftHall", "N"); wall("DriftHall", "S"); wall("DriftHall", "W", 5, (-49, -39), (-59, -53))
L.foes("DriftRunt", "runt", -1, [(57, -42), (62, -40), (64, -46), (57, -49)]); L.foes("DriftShm", "shmyakalaec", -1, [(63, -43)]); L.foes("DriftBlow", "blower", -1, [(66, -52)])
machine("GolemDrift", 61, -1, -54, -90, persistent_id="&level_09_key_drift")
scrap("Scrap6", 66.6, -1, -38.6); L.crates("DriftCrate", 65.4, -1, -57.6, 4)
belt("DriftBack", 34, -1, -56, 34, 6, (-6.0, 0)); wall("DriftBack", "N", 5, bumpy=False); wall("DriftBack", "S", 5, (17, 25), bumpy=False)
lift_door("DriftDoor", 50.5, -1, -56, 0.8, 6, "Machines/GolemDrift")
L.vabo((23.5, -1, -44), (34, -1, -47), (67, -1, -48), (34, -1, -56))

# 6. Северо-запад: лифт на ключе, наверху балка, пресс и третий голем
L.block("LiftHall", (-25, -1, -67.5), (16, 2, 15), FLOOR, walk=True, group="Floors"); halls["LiftHall"] = (-25, -1, -67.5, 16, 15)
wall("LiftHall", "N"); wall("LiftHall", "S", 5, bumpy=False); wall("LiftHall", "W", 5, (-69.6, -65.4)); L.edge("LiftHall2", (-25, -1, -71.5, 16, 7), "E", WALL, 5)
L.put("AltarLift", "altar", (-20.4, -1, -72), checkpoint_id="&level_09_lift")
machine("KeyMachine", -27, -1, -68, -90)
L.foes("LiftRunt", "runt", -1, [(-23, -65), (-29, -63), (-30, -72)])
L.sign("LiftSign", "Лифт стоит: ему нужен ключ", (-33, 3.4, -67.5), 40)
L.block("LiftPost", (-32, 0.2, -64.6), (0.6, 1.2, 0.6), RUST, group="Props")
L.put("LiftPrompt", PROMPT, (-31.6, 0.2, -64.9))
L.code("Lift", "level_09/key_lift.gd", (-35.05, -1, -67.5), kind="AnimatableBody3D", refs={"machine": "Machines/KeyMachine", "prompt": "LiftPrompt"}, rise=7.0)
L.block("UpperHall", (-46.1, 6, -67.5), (18, 2, 14), FLOOR, walk=True, group="Floors"); halls["UpperHall"] = (-46.1, 6, -67.5, 18, 14)
wall("UpperHall", "W"); wall("UpperHall", "S"); wall("UpperHall", "E", 5, (-69.6, -65.4)); wall("UpperHall", "N", 5, (-52, -44))
L.put("SpinUp", "spinner", (-42, 6, -67.5), group="Traps", length=4.6, high=True)
L.foes("UpperRunt", "runt", 6, [(-50, -64), (-52, -70), (-49, -68)])
L.put("CrusherUp", "crusher", (-48, 6, -72.4), group="Traps", size=V2(8, 3.2), delay=1.0)
L.block("UpperShop", (-46, 7, -89), (18, 2, 16), FLOOR, walk=True, group="Floors"); halls["UpperShop"] = (-46, 7, -89, 18, 16)
wall("UpperShop", "W"); wall("UpperShop", "N"); wall("UpperShop", "E", 5, (-85, -81))
L.foes("ShopRunt", "runt", 7, [(-50, -86), (-42, -86)]); L.foes("ShopAcorn", "acorn", 7, [(-51, -93), (-41, -93)])
machine("GolemUpper", -46, 7, -91, 180, persistent_id="&level_09_key_upper")
L.put("FindSpringKey", "find", (-53.4, 8, -95), find_id="&find_spring_key"); scrap("Scrap7", -40, 7, -95)
L.sign("DownSign", "Вниз, во двор", (-37.5, 10, -83), 44, "#ffe0a0")
L.vabo((-46.1, 6, -62), (-48, 6, -77.5), (-40, 7, -83))

# 7. Ворота: три лампы, три ключа
L.code("KeyGate", "level_09/key_gate.gd", (0, 7.6, -67.4), refs={"sources": ["Machines/GolemPress", "Machines/GolemDrift", "Machines/GolemUpper"]})
L.sign("GateSign", "Три ключа — три цеха", (0, 9, -67.4), 44)
L.cut("NorthGate", (0, 5, -68.5), (6, 6, 0.9), "#c08a4a", "Doors")
L.mover("NorthOpens", "KeyGate", "Doors/NorthGate", (0, 6.2, 0))

# 8. Испытание: завести трёх големов и поставить мостом через кислоту
hall("Trial", 0, -1, -79.5, 30, 23)
wall("Trial", "W", 6); wall("Trial", "E", 6)
L.put("SaveCombo", "autosave", (0, -1, -71.5), yaw=180, checkpoint_id="&level_09_combo")
L.sign("TrialSign", "Выбей ключ, вставь обратно — голем пойдёт сам", (0, 3.6, -89), 44, "#ffe0a0")
for i, (x, z) in enumerate([(-8, -80), (0, -85), (8, -80)]):
    post = -91 - 5.2 - 1.2 - i * 7.6
    machine(f"Bridge{i + 1}", x, -1, z, persistent_id="", route=P3((x * 0.3, -1, -89.5), (0, -2.5, -93), (0, -2.5, post)))
L.foes("TrialRunt", "runt", -1, [(-4, -77), (4, -77), (-11, -86), (11, -86)])
L.put("AcidTrial", "pool", (0, -3, -105), group="Traps", size=V2(30, 28), kind="acid")
for s in (-1, 1): L.cut(f"PoolWall{s + 1}", (s * 15.5, 6, -105), (1, 13, 28), WALL)
for i in range(3): gear(f"PostMark{i}", 0, -3.1, -91 - 6.4 - i * 7.6, 1.3, 0.16, "#ffd166")
L.vabo((0, 0.2, -97.4), (0, 0.2, -105), (0, 0.2, -112.6))

# 9. Главный цех: лента против хода, ловушки во всю ширину
belt("ComboBelt", 0, 0.8, -130, 8, 22, (0, 1.5), 0.0, False, 2.0)
L.path.append(("ComboBelt", 0, 0.8, -130, 8, 22, "мост"))
wall("ComboBelt", "W", 5, bumpy=False); wall("ComboBelt", "E", 5, bumpy=False)
L.put("Swing2", "swing", (0, 0.8, -124.5), group="Traps", height=5.0, swing=38.0, period=2.8)
L.put("Crusher4", "crusher", (0, 0.8, -130), group="Traps", size=V2(7.6, 3), period=3.0)
L.put("Spin3", "spinner", (0, 0.8, -136.4), group="Traps", length=3.8, speed=75.0)
L.vabo((0, 0.8, -127.3), (0, 0.8, -133))
hall("Rest", 0, 0.8, -146, 14, 10, STEP)
wall("Rest", "W", 3); wall("Rest", "E", 3)
L.put("AltarCourt", "altar", (4, 0.8, -145), checkpoint_id="&level_09_court"); L.crates("RestCrate", -5.4, 0.8, -147, 4)

# 10. Кладбище: большой голем. Ленты по кругу меняют сторону
hall("Court", 0, -0.7, -172, 40, 34)
for side in "WES": wall("Court", side, 6, *([(-5, 5)] if side == "S" else []))
wall("Court", "N", 6, (-3, 3), bumpy=False)
machine("BigGolem", 0, -0.7, -172, 180, "big_golem", persistent_id="&level_09_golem", armor=8.0, jam_time=4.5, speed=3.0, windup=0.85, rest=0.8, turn=130.0, watch=60.0)
L.sign("BigSign", "Ключ под тремя пластинами. Молот сбивает быстрее", (0, 6, -158), 44, "#ffe0a0")
belt("CourtW", -11, -0.64, -172, 5, 24, (0, 2.4), 5.0, False, 0.4); belt("CourtE", 11, -0.64, -172, 5, 24, (0, -2.4), 5.0, False, 0.4)
L.foes("CourtRunt", "runt", -0.7, [(-16, -162), (16, -162), (-16, -182), (16, -182)])
for i, (x, z) in enumerate([(-17.4, -186), (-17.4, -158), (17, -158), (17, -186)]): scrap(f"Row{i + 1}", x, -0.7, z)
L.put("FindGlasses", "find", (-17.6, 0.3, -172), find_id="&find_glasses")
L.vabo((0, -0.7, -160), (-11, -0.7, -172), (11, -0.7, -172), (0, -0.7, -185))
lift_door("CourtDoor", 0, -0.7, -189.5, 6, 0.8, "Machines/BigGolem", h=6.0)

# 11. Тёплая комната: стол вместо босса, как был
O, Y = -8.5, -0.7
L.floor("Porch", 0, Y, -192.75, 9, 7.5, STEP)
L.put("AltarTable", "altar", (2.7, Y, -183.6 + O), checkpoint_id="&level_09_table")
ROOM = "#b08868"
L.floor("Room", 0, Y, -194 + O, 12, 12, "#c09a78")
L.wall("RoomL", -5.6, -199.6 + O, -5.6, -188.4 + O, Y, 4, ROOM, 0.8); L.wall("RoomR", 5.6, -199.6 + O, 5.6, -188.4 + O, Y, 4, ROOM, 0.8)
for n, z in (("Front", -188.4 + O), ("Back", -199.6 + O)):
    for s in (-1, 1): L.cut(f"Room{n}{'L' if s < 0 else 'R'}", (s * 3.35, Y + 4, z), (3.7, 4.5, 0.8), ROOM)
L.cut("RoomDoor", (0, Y + 3.9, -199.6 + O), (3.0, 4, 0.6), "#7a5a48", "Doors")
L.put("TablePrompt", PROMPT, (0, Y + 0.6, -191.6 + O))
L.sign("TableScene", "[Сцена] Накрытый стол и живая Вабита: «Останься». Это обман Пустоты", (0, Y + 3.6, -195 + O), 36, "#ffd9a8")
L.code("Table", "level_09/table_scene.gd", (0, Y, -194.5 + O), refs={"prompt": "TablePrompt", "caption": "Signs/TableScene"})
L.mover("DoorOpens", "Table", "Doors/RoomDoor", (0, -4.6, 0))
L.floor("Out", 0, Y, -206 + O, 6, 12, STEP)
L.put("Exit", "exit", (0, Y, -209.5 + O), persistent_id="&level_09_complete", next_level_path="res://levels/Hub.tscn")
L.sign("OutSign", "Выход", (0, Y + 3.6, -210.5 + O), 64)
# Сердце видно впереди
L.cut("FarHeart", (0, 26, -272), (12, 12, 12), "#ffe9b0", "Far", form="cylinder", glow=1.2)
L.sign("HeartScene", "[Сцена] Темно, но впереди видно Сердце", (0, Y + 1.6, -204 + O), 36, "#a8d8ff")
L.check_path()
L.save()
