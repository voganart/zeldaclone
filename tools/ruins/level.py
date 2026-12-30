# Содержание уровня «Руины Зари»: что где стоит. Выполняется внутри build_scene.py, помощники оттуда.
# Координаты мировые, как на карте: python tools/ruins/layout.py карта.png


# ---------------------------------------------------------------- системные узлы: слово в слово из старого уровня
def old_nodes(names):
    text = open(OLD, encoding="utf-8").read()
    blocks = re.split(r"\n(?=\[)", text)
    ext = {}
    for b in blocks:
        m = re.match(r'\[ext_resource type="(\w+)".*? path="([^"]+)" id="([^"]+)"\]', b)
        if m:
            ext[m[3]] = (m[1], m[2])
    subs = {re.search(r' id="([^"]+)"', b)[1]: b.strip() for b in blocks if b.startswith("[sub_resource")}
    done = set()

    def fix(b):
        return re.sub(r'ExtResource\("([^"]+)"\)', lambda m: s.res(ext[m[1]][1], ext[m[1]][0]), b)

    def need(b):
        for i in re.findall(r'SubResource\("([^"]+)"\)', b):
            if i not in done:
                done.add(i)
                need(subs[i])
                s.sub.append(fix(subs[i]) + "\n")

    need('SubResource("GradientTexture2D_gohh7")')
    out = {}
    for b in blocks:
        m = re.match(r'\[node name="([^"]+)"(.*?)\]\n', b + "\n")
        if not m:
            continue
        parent = re.search(r' parent="([^"]+)"', m[2])
        key = m[1] if not parent or parent[1] == "." else parent[1] + "/" + m[1]
        if key in names:
            need(b)
            out[key] = re.sub(r" unique_id=\d+", "", fix(b.strip())) + "\n"
    return [out[n] for n in names]


s.nodes += old_nodes(["Level01", "TutorialManager", "WakeUpCutscene", "DebugOverlay", "PlayerHUD", "OcclusionManager", "EnvironmentSystem",
                      "Camera3D", "Camera3D/PhantomCameraHost", "PhantomCamera3D", "PhantomCamera3D/CameraShaker", "PhantomCamera3D/CameraInput", "EnemySpawner"])
s.node("PlayerStart", ".", "Marker3D", props={"transform": T(-4, ground("Island1_Bowl", -4, 0) + 0.05, 0, 90)})


def hint(isle, name, x, z, key, action, scale=1.6):
    put(isle, "Hints", name, HINT, x, z, 0, scale, 0.4, props={"action_label_key": '"%s"' % key, "input_action": '"%s"' % action})


def altar(isle, name, ident, x, z, yaw, teaches=False):
    p = {"checkpoint_id": '&"%s"' % ident}
    if teaches:
        p["teaches"] = "true"
    return put(isle, "Checkpoints", name, MEMORY, x, z, yaw, r=2.6, props=p)


def autosave(isle, name, ident, x, z, yaw):
    put(isle, "Checkpoints", name, AUTOSAVE, x, z, yaw, props={"checkpoint_id": '&"%s"' % ident})


def beam(isle, x, z, yaw=0):
    """Низкая балка поперёк прохода. yaw 0 — перекрывает по z, идти вдоль x; 90 — наоборот"""
    put(isle, "Beams", "Beam", BEAM, x, z, yaw, r=2.0, nav=True)


def meeting_mark(name, isle, x, z, yaw, y=None):
    h = ground(isle, x, z) if y is None else y
    if isle:
        keep(isle, x, z, 1.4)
    s.node(name, "Meetings", "Marker3D", props={"transform": T(x, h, z, yaw)})


HOUSES = "res://assets/models/environment/houses/"


def home(isle, piece, x, z, yaw=0.0, r=0.8):
    put(isle, "Homes", piece, HOUSES + piece + ".tscn", x, z, yaw, r=r, nav=True)


# ================================================================ 1. Чаша: проснуться и осмотреться
I = "Island1_Bowl"
begin(I)
keep(I, -1.6, -1.8, 1.6)  # Камера ролика пробуждения: трава не закрывает лицо
keep(I, -2.6, -0.9, 1.5)
for x, z in ((0.5, 0.4), (4.6, 0.3), (8.8, -0.2)):
    vabo(I, x, z)
hint(I, "JumpHint", 10.9, 0, "tutorial_jump_prompt", "jump")
rock_group(I, "010", "moss", -3.6, -9.6, 0.8, (0, 0))
rock_group(I, "005", "moss", 8.6, -6.6, 0.75, (0, 0))
rock_group(I, "013", "layered", -5.6, 9.0, 0.62, (0, 0))
rock(I, "006", "moss", 8.9, 6.2, 0.8)
rock(I, "004", "clean", -9.6, 0.2, 0.9)
ruin(I, "Pillar_Broken", 3.4, -7.0, 20, r=1.2)
ruin(I, "Pillar_Full", 9.7, -3.4, 0, r=1.0)
ruin(I, "Pillar_Broken", 9.9, 3.5, 140, r=1.0)
ruin(I, "Wall_Low", -1.0, 7.4, 190)
home(I, "House_PieceDoor", 3.3, 4.1, 210, 1.8)
home(I, "Prop_ChairFallen", 1.2, 5.6, 40)
grove(I, [("Tree1_warm", 1.6, -9.6, 1.5), ("Tree4", 5.2, 8.6, 1.35), ("Tree1", -8.4, -5.2, 1.45), ("Bush1_warm", 5.4, -8.3, 1.2), ("Bush2_cool", -2.6, 9.6, 1.2),
          ("Bush1", 1.6, 9.4, 1.1), ("Tree3", -9.4, 7.0, 1.3)])
flagstones(I, [(1.8, 1.4), (3.2, -0.6), (6.4, 0.8), (7.6, -0.9), (10.2, 0.7), (-2.0, -1.2)])
plants(I)
hanging(I, 7, 5, 5)

I = "Island1b_LookBack"   # тайник 1: за спиной у того, кто проснулся
begin(I)
chest(I, "ChestLookBack", "level_01_look_back", -18.4, 5.0, 100, [1, 1, 1])
tree(I, "Tree4_warm", -19.4, 6.6, 0.95)
rock(I, "047", "moss", -17.4, 2.9, 0.8)
plants(I, props=0.6)
hanging(I, 2, 2, 2)

# ================================================================ 2. Двор с ящиками: первый удар
I = "Island2_Yard"
begin(I)
punch_crates = []
for i in range(7):
    for level in (0, 1):
        punch_crates.append(crate(I, 23.9 + R.uniform(-0.04, 0.04), -3.0 + i * 1.02, level, R.uniform(-3, 3), "PunchCrate"))
wall(I, (24, -8), (24, -4))
wall(I, (24, 8), (24, 4))
rock(I, "006", "moss", 24.0, -9.0, 0.62)
rock(I, "003", "moss", 24.0, 8.9, 0.42)
s.node("FirstPunch", ".", scene=MEETINGS + "FirstPunch.tscn", paths=["crates", "hint", "next_place"], props={
    "transform": T(22, ground(I, 22, 0), 0, 90), "crates": "[%s]" % ", ".join('NodePath("../%s")' % c for c in punch_crates),
    "hint": 'NodePath("../%s/Hints/PunchHint")' % I, "next_place": 'NodePath("../Meetings/Roll")'})
hint(I, "PunchHint", 22.2, 0, "tutorial_attack_prompt", "first_attack", 1.3)
keep(I, 22, 0, 2.0)
# Первый бой: один, за стеной — двое
a = enemy(I, "Runt1", RUNT, 34.0, -4.0, 220)
zone(I, "ZoneFirst", 34.5, -0.4, (17, 5, 17.6), [a])
b = enemy(I, "Runt2", RUNT, 37.6, -17.5, 200)
c = enemy(I, "Runt3", RUNT, 32.6, -20.0, 160)
d = enemy(I, "Runt4", RUNT, 35.4, -22.6, 180)
m = altar(I, "AltarAfterCrates", "level_01_after_crates", 40.6, -23.0, 215, True)
zone(I, "ZoneSecond", 35.8, -18.8, (17, 5, 15), [b, c, d], memory=m)
wall(I, (28, -10), (32, -10), low=(0,))
wall(I, (38, -10), (44, -10), low=(2,))
ruin(I, "Wall_Arch", 35, -10, 0)
ruin(I, "Rubble", 30.2, -11.6, 40, r=1.5)
ruin(I, "Pipe", 29.4, -4.6, 65, r=1.6)
ruin(I, "Gear_Big", 43.0, -7.4, 280, r=1.4)
for x, z, lv in ((40.2, -13.0, 0), (41.3, -12.6, 0), (40.8, -12.8, 1), (29.6, -16.0, 0), (30.4, 6.4, 0), (31.4, 6.9, 0)):
    crate(I, x, z, lv)
# Тайник 2: угол за ящиками
wall(I, (38, 4), (38, 2), (44, 2), low=(2,))
for z in (5.1, 6.1, 7.1, 8.0):
    crate(I, 38.1, z, 0)
    crate(I, 38.1, z, 1)
chest(I, "ChestHidden", "level_01_hidden_chest", 41.6, 5.4, 270, [0, 1, 1, 1, 1])
rock_group(I, "008", "moss", 28.4, 7.0, 0.72, (31, 2))
rock_group(I, "013", "layered", 43.4, -14.6, 0.62, (38, -14), small=1)
rock_group(I, "011", "moss", 28.8, -24.4, 0.62, (33, -20))
rock(I, "004", "moss", 17.6, 5.2, 0.9)
rock(I, "003", "clean", 17.8, -5.4, 0.5)
home(I, "House_Shed", 33.5, 4.3, 150, 2.6)
home(I, "Prop_Barrel", 36.6, 5.4, 20)
home(I, "Prop_BookOpen", 31.4, 2.4, 70)
grove(I, [("Tree1", 20.6, -6.4, 1.45), ("Bush2_warm", 19.0, 5.6, 1.3), ("Tree2_warm", 28.3, -7.0, 1.5), ("Tree1_cool", 43.6, -3.2, 1.6), ("Bush1", 42.6, -0.4, 1.3),
          ("Tree3_cool", 29.0, -19.6, 1.45), ("Tree3", 30.6, -25.0, 1.25), ("Bush1_warm", 28.6, -13.8, 1.2), ("Tree2", 43.4, -20.4, 1.45), ("Bush2", 34.0, 7.9, 1.3)])
for x, z in ((28.4, 0.4), (32.0, -1.0), (35.0, -11.6), (36.4, -25.4)):
    vabo(I, x, z)
flagstones(I, [(17, 0.6), (19.4, -0.8), (27, 0.6), (30, -0.7), (32.6, -3.0), (34.6, -7.6), (35.2, -13), (34.6, -16.4), (36, -21), (36.6, -24.4), (36.2, -27)])
plants(I)
hanging(I, 10, 8, 8)

# ================================================================ 3. Лабиринт: перекат
I = "Island3_Labyrinth"
begin(I)
wall(I, (24, -46), (64, -46), low=(3, 12))
wall(I, (24, -46), (24, -34), low=(2,))
wall(I, (24, -34), (36, -34), low=(1,))
wall(I, (40, -34), (64, -34), low=(4, 9))
wall(I, (64, -46), (64, -42))
wall(I, (64, -38), (64, -34))
for x in (34, 44):
    wall(I, (x, -46), (x, -42))
    wall(I, (x, -38), (x, -34))
wall(I, (48, -42), (48, -38), (52, -38), (52, -46))
wall(I, (56, -38), (56, -42), (60, -42), (60, -38), (56, -38))
wall(I, (60, -38), (64, -38))
beam(I, 44, -40)                  # встреча: клубок укатился под неё
beam(I, 34, -40)                  # в западный закуток, тайник 3
beam(I, 54, -38, 90)              # дальше только перекатом: две подряд
beam(I, 54, -42, 90)
beam(I, 56, -36)                  # в тупик с сундуком
chest(I, "ChestRoll", "level_01_roll_chest", 26.4, -40.0, 90, [0, 1, 1, 1])
chest(I, "ChestDeadEnd", "level_01_labyrinth_chest", 61.8, -36.0, 270, [1, 1, 1])
e1 = enemy(I, "Runt1", RUNT, 50.4, -35.8, 270)
e1b = enemy(I, "Runt4", RUNT, 52.2, -36.4, 270)
zone(I, "ZoneCorner1", 50, -36, (12, 4, 4), [e1, e1b])
e2 = enemy(I, "Runt2", RUNT, 55.6, -44.0, 200)
zone(I, "ZoneCorner2", 56, -44, (8, 4, 4), [e2])
e3 = enemy(I, "Runt3", RUNT, 62.0, -40.6, 180)
e3b = enemy(I, "Runt5", RUNT, 63.2, -42.8, 200)
m = altar(I, "AltarObstacles", "level_01_obstacles", 68.4, -43.2, 270)
zone(I, "ZoneCorner3", 62.6, -42, (5, 4, 8), [e3, e3b], memory=m)
for x, z in ((38, -34.6), (54, -40), (62.2, -39.6), (49.4, -40.2), (50.6, -40.2)):
    vabo(I, x, z)
rock(I, "008", "moss", 41.8, -32.4, 0.72)
rock(I, "003", "moss", 40.9, -31.3, 0.4)
rock(I, "008", "moss", 34.0, -32.4, 0.6)
rock(I, "010", "moss", 58, -40, 0.55)
rock_group(I, "011", "moss", 23.0, -39.4, 0.5, (24, -36), small=1)
rock_group(I, "013", "layered", 66.8, -46.4, 0.55, (66, -42), small=1)
rock(I, "006", "moss", 46.0, -44.6, 0.6)
rock(I, "047", "moss", 30.6, -44.4, 1.1)
rock(I, "004", "clean", 68.6, -35.8, 0.9)
ruin(I, "Pillar_Broken", 36.0, -44.2, 0, r=1.2)
ruin(I, "Pillar_Full", 42.0, -44.4, 0, r=1.0)
ruin(I, "Pillar_Full", 42.0, -35.6, 0, r=1.0)
ruin(I, "Rubble", 29.4, -36.0, 70, 0.9, r=1.4)
ruin(I, "Gear_Big", 36.0, -45.2, 180, 0.8, r=1.2)
grove(I, [("Tree3", 35.8, -36.0, 1.2), ("Tree1_cool", 30.6, -42.6, 1.2), ("Bush1_warm", 26.0, -44.4, 1.0), ("Bush2", 27.2, -35.6, 1.0), ("Tree3_cool", 60.4, -44.9, 0.95),
          ("Tree2_warm", 67.8, -38.6, 1.35), ("Bush1", 70.2, -41.0, 1.0), ("Bush2_cool", 49.6, -44.4, 0.9), ("Bush1_cool", 45.4, -45.0, 0.8), ("Tree3", 23.0, -44.6, 1.2)])
flagstones(I, [(38, -32.6), (37.4, -35.4), (38.6, -38), (40.6, -41.2), (46.2, -41), (48.4, -35.4), (52, -36.6), (56.6, -43.4), (60.4, -43), (65.6, -40), (69.4, -39.6)])
plants(I, 0.8)
hanging(I, 10, 9, 9)

# ================================================================ 4. Расколотый: двойной прыжок
I = "Island4_SplitNear"
begin(I)
rock_group(I, "014", "moss", 78.2, -48.6, 0.52, (80, -44))
rock_group(I, "005", "moss", 79.6, -35.4, 0.66, (78, -38), small=1)
ruin(I, "Wall_Broken", 82.2, -47.6, 90)
grove(I, [("Tree1_warm", 81.6, -50.0, 1.4), ("Bush2", 76.2, -44.9, 1.1), ("Tree3", 82.4, -34.0, 1.25)])
vabo(I, 78.0, -41.4)
flagstones(I, [(76.6, -40.6), (78.4, -42.6), (80.8, -41.4), (82.8, -42.4)])
plants(I)
hanging(I, 5, 5, 4)

I = "Island4_SplitFar"
begin(I)
# Дорожка Вабо висит дугой над трещиной: видно, куда и как высоко прыгать
for x, dy in ((86.2, 2.7), (88.0, 3.3), (89.8, 2.9)):
    vabo(I, x, -42, y=dy + 0.4)
autosave(I, "AutosaveSplit", "level_01_split", 93.4, -43.0, 90)
a = enemy(I, "Runt1", RUNT, 100.0, -46.0, 270)
b = enemy(I, "Runt2", RUNT, 103.4, -42.6, 290)
c = enemy(I, "Gogolaec", GOGO, 101.6, -46.6, 280)
zone(I, "Zone", 101.6, -45.2, (12.5, 4, 11), [a, b, c])
rock_group(I, "010", "moss", 105.0, -47.0, 0.72, (101, -44))
rock_group(I, "081", "layered", 92.8, -33.6, 0.5, (96, -35))
rock(I, "004", "moss", 93.6, -50.4, 0.9)
rock(I, "006", "moss", 106.4, -34.0, 0.7)
ruin(I, "Wall_Window", 106.4, -41.2, 90)
ruin(I, "Wall_Broken", 98.6, -51.4, 0)
ruin(I, "Pillar_Broken", 97.2, -36.2, 60, r=1.2)
crate(I, 101.8, -49.0)
crate(I, 102.8, -48.6)
grove(I, [("Tree4", 104.2, -31.0, 1.4), ("Tree1_cool", 92.6, -48.0, 1.4), ("Bush1_warm", 97.4, -30.6, 1.2), ("Tree2", 95.4, -30.8, 1.4), ("Bush2", 107.0, -44.2, 1.1)])
vabo(I, 100.4, -36.6)
flagstones(I, [(92.4, -42.4), (95.2, -44.4), (98.2, -42.6), (101, -36), (101.8, -32.4), (102.4, -29.6)])
plants(I)
hanging(I, 7, 6, 6)

I = "Island4b_Islet"      # тайник 4: первый прыжок не по дороге
begin(I)
chest(I, "ChestIslet", "level_01_double_jump_chest_a", 95.2, -63.4, 0, [0, 1, 1, 1])
tree(I, "Tree3_cool", 93.4, -64.0, 1.2)
rock(I, "047", "moss", 97.0, -62.2, 0.8)
plants(I, props=0.6)
hanging(I, 2, 2, 2)

# ================================================================ 5. Двор стражи: тихо или боем
I = "Island5_Guards"
begin(I)
autosave(I, "AutosaveGuards", "level_01_zone04", 102.8, -19.6, 180 + 170)
hint(I, "CrouchHint", 103.0, -18.4, "tutorial_crouch_prompt", "crouch", 2.0)
G = [enemy(I, "Guard1", RUNT, 106.6, -12.4, 180), enemy(I, "Guard2", RUNT, 100.0, -8.0, 90), enemy(I, "Guard3", RUNT, 92.2, 3.0, 40), enemy(I, "Guard4", GOGO, 96.6, 9.4, 270),
     enemy(I, "Guard5", RUNT, 107.6, -9.8, 160), enemy(I, "Guard6", RUNT, 89.6, 8.4, 90)]
zone(I, "Zone", 99.8, -1.2, (27, 5, 31), G)
beacon = put(I, "Chests", "Beacon", "res://vfx/beacon/Beacon.tscn", 100.0, 10.4, props={"color": "Color(1, 0.78, 0.3, 1)", "height": 16.0, "width": 1.8, "strength": 1.0})
c = chest(I, "ChestGuards", "level_01_guard_yard", 100.0, 10.4, 235, [0, 1, 1, 1, 1, 1, 1], {"beacon": 'NodePath("../Beacon")'}, ["beacon"])
# Эхо помнит этот двор ночным: стражу сменяют духи
s.node("Routes", I, "Node3D")
for i, route in enumerate((((104.0, -15.8), (107.4, -11.4), (104.4, -9.4), (100.0, -11.6)), ((99.0, -8.6), (97.6, -4.8), (98.6, 1.0), (93.4, -0.2)),
                           ((94.4, 3.8), (88.6, 5.4), (91.2, 9.6), (96.2, 8.6)))):
    s.node("Route%d" % i, I + "/Routes", "Node3D")
    for j, (x, z) in enumerate(route):
        s.node("P%d" % j, I + "/Routes/Route%d" % i, "Marker3D", props={"transform": T(*local(I, x, ground(I, x, z), z))})
s.node("Night", group(I, "Zones"), "Area3D", paths=["challenge", "routes"], props={
    "transform": T(*local(I, 99.4, 6.0, -3.0)), "collision_layer": 0, "script": s.res("res://levels/components/Echo/echo_night.gd", "Script"),
    "challenge": 'NodePath("../Stealth")', "routes": 'NodePath("../../Routes")', "size": V(34, 26, 42)})
here = group(I, "Zones") + "/Stealth"
s.node("Stealth", group(I, "Zones"), scene="res://levels/components/StealthChallenge/StealthChallenge.tscn", paths=["chest", "guards"], props={
    "transform": T(*local(I, 99.8, 2.9, -1.2)), "size": V(27, 5, 31), "chest": rel(here, c), "guards": "[%s]" % ", ".join(rel(here, g) for g in G)})
wall(I, (98, -14), (102, -14), low=(1,))
wall(I, (106, -8), (110, -8), low=(0,))
wall(I, (96, -2), (96, 2), low=(0,))
wall(I, (92, 6), (96, 6), low=(1,))
wall(I, (98, 6), (98, 10), low=(1,))
ruin(I, "Wall_Arch", 98.4, -3.4, 140)
ruin(I, "Wall_Low", 103.6, -6.0, 20)
ruin(I, "Pillar_Full", 88.2, 2.4, 0, r=1.0)
ruin(I, "Pillar_Broken", 88.0, 8.6, 0, r=1.2)
ruin(I, "Pillar_Full", 104.8, -18.4, 0, r=1.0)
ruin(I, "Gear_Big", 90.6, 11.6, 190, r=1.4)
for x, z in ((108.4, -15.0), (109.2, -14.2), (95.0, 12.6), (96.0, 13.0)):
    crate(I, x, z)
rock_group(I, "013", "moss", 110.0, -11.6, 0.66, (106, -12))
rock_group(I, "010", "layered", 96.0, -15.0, 0.6, (99, -13))
rock_group(I, "005", "moss", 90.0, -0.4, 0.62, (92, 2), small=1)
rock(I, "006", "moss", 101.8, 3.4, 0.7)
grove(I, [("Tree1", 107.0, -17.8, 1.5), ("Bush1", 98.6, -17.4, 1.3), ("Bush2_warm", 105.0, -10.6, 1.2), ("Tree2_cool", 95.4, -9.6, 1.35), ("Bush1_cool", 101.4, -4.4, 1.1),
          ("Tree1_warm", 90.0, 13.2, 1.5), ("Bush2", 93.6, 8.6, 1.2), ("Bush1", 87.4, 11.4, 1.2), ("Tree3", 102.0, 7.6, 1.3)])
for x, z in ((102.6, -15.8), (98.6, -4.6), (86.6, 5.4)):
    vabo(I, x, z)
flagstones(I, [(102.4, -20.4), (103.4, -17), (102.4, -11.6), (100.8, -6.4), (97.6, -1), (94.4, 2.6), (91, 4.4), (87.4, 5.8)])
plants(I, 1.1)
hanging(I, 8, 7, 7)

# ================================================================ 6. Терраса: кухня наверху, толпа за аркой
I = "Island6_Terrace"
begin(I)
# Кухня без крыши, дверь на восток, к уступу. Стол и очаг приносит встреча
wall(I, (62, -14), (62, -8))
wall(I, (62, 0), (62, 2), (58, 2))
wall(I, (54, 2), (50, 2), (50, -12))
wall(I, (50, -12), (60, -12))
ruin(I, "Wall_Arch", 56, 2, 0)
put(I, "Dough", "DoughDoor", "res://levels/components/DoughDoor/DoughDoor.tscn", 56, 2)  # Выход держит тесто, пока не пробьёшь серией
ruin(I, "Shelf", 53.4, -11.2, 0, r=1.0)
ruin(I, "Pot_Whole", 51.4, -10.9, 0, r=0.7)
ruin(I, "Pot_Whole", 60.6, -0.2, 70, 0.8, r=0.7)
ruin(I, "Rubble", 52.0, -1.0, 10, 0.8, r=1.2)
# Толпа: четверо и гоголаец
crowd = [enemy(I, "Runt%d" % (i + 1), RUNT, x, z, yaw) for i, (x, z, yaw) in enumerate(((54.4, 7.6, 20), (57.0, 6.6, 340), (59.4, 8.0, 300), (55.6, 10.0, 170)))]
crowd.append(enemy(I, "Gogolaec", GOGO, 57.0, 9.0, 180))
m = altar(I, "AltarTerrace", "level_01_terrace", 51.8, 10.4, 60)
zone(I, "ZoneCrowd", 56.4, 8.0, (13, 5, 10.6), crowd, memory=m)
# Кромка уступа закрыта везде, кроме двери кухни
rock_group(I, "013", "moss", 62.4, 4.6, 0.62, (60, 6), small=1)
rock(I, "010", "moss", 62.6, 9.0, 0.62)
rock(I, "005", "moss", 62.4, 12.0, 0.6)
rock(I, "006", "layered", 61.6, -16.0, 0.7)
# Нижний ярус: сад
rock_group(I, "014", "moss", 75.0, -9.0, 0.55, (72, -4))
rock_group(I, "011", "layered", 66.6, 9.4, 0.5, (69, 6))
rock(I, "004", "moss", 78.4, 6.0, 0.9)
ruin(I, "Pillar_Full", 77.6, 0.2, 0, r=1.0)
ruin(I, "Pillar_Broken", 77.8, 5.0, 40, r=1.1)
ruin(I, "Pillar_Broken", 66.4, -4.4, 0, r=1.1)
ruin(I, "Wall_Window", 71.0, -11.4, 10)
ruin(I, "Pipe", 72.2, 9.2, 100, r=1.6)
crate(I, 65.6, 3.4)
crate(I, 65.9, 4.5)
# Жили двое соседей: одни не доужинали, другой не дочинил утку
home(I, "Set_LateSupper", 74.4, -3.6, 0, 4.6)
home(I, "Set_DuckRepair", 67.4, -7.8, 0, 4.6)
home(I, "House_Shed", 70.4, 4.2, 180, 2.8)
grove(I, [("Tree4_blossom", 52.4, -14.4, 1.75), ("Tree1", 66.6, -12.4, 1.5), ("Bush1", 69.0, -10.8, 1.3), ("Tree2_cool", 74.0, 7.2, 1.5), ("Bush2_warm", 76.4, 7.6, 1.2),
          ("Tree1_warm", 78.4, -6.0, 1.3), ("Bush1_warm", 50.6, 5.0, 1.1), ("Bush2", 60.0, 12.0, 1.1), ("Tree3_cool", 49.8, -14.0, 1.2), ("Bush1_cool", 57.4, -15.6, 1.2)])
for x, z in ((72.4, 1.0), (66.4, -2.6), (60.6, -4.0), (57.4, 12.6)):
    vabo(I, x, z)
flagstones(I, [(79.6, 3.4), (76.0, 2.2), (72.6, 0.0), (69.2, 0.6), (66.2, -1.6), (61.4, -4.6), (56, 4.4), (56.8, 11.6), (57.4, 13.2)])
plants(I)
hanging(I, 11, 8, 8)

for name, small in (("Shortcut_Step1", 48.4), ("Shortcut_Step2", 53.6)):   # от двора обратно наверх
    begin(name)
    vabo(name, *L.ISLANDS[name]["spine"][0])
    plants(name, props=0.4, flowers=0.5)
    hanging(name, 1, 1, 1)

# ================================================================ 7. Обрыв: плащ и рывок
I = "Island7_Cliff"
begin(I)
autosave(I, "AutosaveCliff", "level_01_platforms", 59.2, 19.0, 65)
rock_group(I, "010", "moss", 64.4, 18.6, 0.5, (64, 21), small=1)
rock_group(I, "013", "moss", 75.4, 28.6, 0.5, (73, 30), small=1)
rock(I, "004", "moss", 66.0, 27.6, 0.8)
ruin(I, "Pillar_Broken", 60.2, 22.4, 0, r=1.1)
# Засада на узкой тропе над обрывом: гоголаец держит проход, мелочь заходит сбоку
E = [enemy(I, "Gogolaec", GOGO, 71.4, 30.0, 215), enemy(I, "Runt1", RUNT, 69.4, 28.6, 215), enemy(I, "Runt2", RUNT, 73.2, 32.6, 215)]
zone(I, "ZonePath", 70.8, 29.4, (11, 5, 12), E)
ruin(I, "Pillar_Full", 68.4, 32.4, 0, r=1.0)
ruin(I, "Pillar_Full", 75.8, 32.6, 0, r=1.0)
grove(I, [("Tree3", 71.6, 22.8, 1.3), ("Bush1_warm", 76.0, 31.0, 0.9), ("Bush2", 62.8, 23.6, 0.9)])
for x, z in ((58.6, 18.0), (66.6, 23.2), (72.0, 34.6)):
    vabo(I, x, z)
flagstones(I, [(58, 17.6), (61.4, 19.6), (66.4, 23), (69, 26), (72, 38), (71.4, 42), (70.6, 45)])
plants(I)
hanging(I, 8, 7, 7)

A, B, C = L.POINTS["step_a"], L.POINTS["step_b"], L.POINTS["secret"]
I = "Island7b_StepA"
begin(I)
vabo(I, *A)
plants(I, props=0.4)
hanging(I, 2, 2, 1)
I = "Island7c_Secret"     # тайник 5: рывок вбок
begin(I)
chest(I, "ChestDash", "level_01_dash_chest", C[0] + 0.6, C[1] + 0.4, 240, [0, 1, 1, 1, 1])
tree(I, "Tree4", C[0] + 1.6, C[1] - 1.4, 0.95)
plants(I, props=0.4)
hanging(I, 2, 2, 2)
I = "Island7d_StepB"
begin(I)
vabo(I, *B)
autosave(I, "AutosaveDash", "level_01_dash_ledge", B[0], B[1], 253)
plants(I, props=0.4)
hanging(I, 2, 2, 1)
s.node("FallingStones", ".", "Node3D")
for i, (x, y, z, yaw) in enumerate(((61.7, 5.2, 64.1, 25), (57.6, 4.6, 68.6, 80))):
    s.node("FalseStone%d" % (i + 1), "FallingStones", scene=PLATFORM, props={"transform": T(x, y, z, yaw), "is_fragile": "true", "stand_time": 1.0, "collapse_delay": 0.6, "respawn_time": 4.0})

# ================================================================ 8. Арена, урок удара и яма
I = "Island8_Arena"
begin(I)
autosave(I, "AutosaveArena", "level_01_arena_gate", 43.2, 70.4, 253)
s.node("BattleArena", I, scene="res://levels/components/BattleArena/BattleArena.tscn", props={
    "transform": T(*local(I, 30, 2.0, 66)), "enemy_scene_to_spawn": s.res(GOGO), "portal_scene": s.res("res://entities/enemies/spawners/EnemyPortal.tscn"),
    "wave_enemy_scenes": "Array[PackedScene]([%s])" % ", ".join(s.res(q) for q in (RUNT, GOGO, BOSS)), "wave_portal_scales": "Array[float]([1.0, 1.0, 1.8])",
    "waves": "Array[int]([6, 5, 1])", "max_active_enemies": 3, "persistent_id": '&"level_01_arena"'})
# Обойти круг стороной нельзя: зона начала боя шире, чем в сцене арены
s.node("CollisionShape3D", I + "/BattleArena/TriggerArea", index=0, props={"shape": s.add_sub("SphereShape3D", "arena_trigger", "radius = 8.4")})
s.node("Dressing", I + "/BattleArena", index=2, props={"pillar_count": 1})
s.tail.append('[editable path="%s/BattleArena"]' % I)
keep(I, 30, 66, 8.0)
# Кольцо скал: пролом на восток, откуда прилетают, и на запад, к уроку
ring = [("014", 0.62), ("013", 0.9), ("010", 0.95), ("081", 0.72), ("011", 0.85), ("005", 1.0), ("014", 0.58), ("013", 0.85), ("019", 0.46), ("010", 0.9), ("011", 0.82), ("081", 0.66), ("005", 0.95), ("013", 0.8)]
spots = [17.2 + 27.0 + i * (180 - 17.2 - 27.0 - 21.0) / 6 for i in range(7)] + [201.0 + i * (360 + 17.2 - 27.0 - 201.0) / 6 for i in range(7)]
for (rid, q), deg in zip(ring, spots):
    a = math.radians(deg)
    d = 10.0 + ROCK_SIZE[rid] * q * 1.02
    rock(I, rid, R.choice(["moss", "moss", "clean", "layered"]), 30 + math.cos(a) * d, 66 + math.sin(a) * d, q)
    a += math.radians(9.5)
    d = 10.6 + R.uniform(0, 0.6)
    rock(I, R.choice(["003", "004", "006", "047"]), "moss", 30 + math.cos(a) * d, 66 + math.sin(a) * d, R.uniform(0.32, 0.5))
ruin(I, "Pillar_Broken", 40.2, 74.0, 0, r=1.0)
for x, z in ((17.6, 66.6),):
    vabo(I, x, z)
# Западный пролом закрыт скалой, пока на арене не выучен удар о землю
s.node("ArenaLesson", I, "Node3D", paths=["arena", "meeting"], props={"transform": T(*local(I, 19.2, 1.9, 66)), "script": s.res(RUINS + "arena_lesson.gd", "Script"),
       "arena": 'NodePath("../BattleArena")', "meeting": 'NodePath("../../Meetings/SlamMeeting")'})
s.node("Rock", I + "/ArenaLesson", scene=RUINS + "rocks/Rock_014_moss.tscn", props={"transform": T(0, 0, 0, 90, 0.62)})
s.node("RockSmall", I + "/ArenaLesson", scene=RUINS + "rocks/Rock_005_moss.tscn", props={"transform": T(-0.6, -0.1, 2.3, 30, 0.6)})
s.node("RockSmall2", I + "/ArenaLesson", scene=RUINS + "rocks/Rock_003_moss.tscn", props={"transform": T(-0.4, -0.1, -2.3, 200, 0.7)})
hint(I, "PitHint", 5.4, 67.2, "tutorial_slam_prompt", "first_attack", 1.6)
# Перешеек между ареной и ямой: алтарь и передышка
altar(I, "AltarIsthmus", "level_01_after_arena", 13.4, 70.8, 200)
rock_group(I, "013", "moss", 13.0, 60.8, 0.62, (13, 64), small=1)
rock(I, "011", "moss", 11.4, 75.4, 0.55)
ruin(I, "Wall_Broken", 8.4, 62.6, 100)
ruin(I, "Pillar_Broken", 6.4, 70.6, 0, r=1.1)
home(I, "House_Corner", -15.7, 62.3, 0, 2.8)
home(I, "Prop_BookStack", -14.2, 65.2, 30)
grove(I, [("Tree1_cool", 9.0, 59.9, 1.4), ("Tree2", 7.4, 74.6, 1.4), ("Bush1", 16.4, 62.4, 1.1), ("Bush2_warm", 6.0, 61.6, 1.1)])
# Яма: края по бокам закрыты скалами, вниз — только прыжком, внизу тесная куча
for rid, x, z, q in (("014", 0.6, 58.9, 0.48), ("010", -4.6, 58.4, 0.7), ("013", -9.4, 59.8, 0.66), ("081", 0.6, 76.6, 0.5), ("011", -4.6, 77.4, 0.62), ("013", -9.8, 75.4, 0.66),
                     ("005", 3.8, 60.4, 0.62), ("005", 4.0, 75.6, 0.62), ("010", -11.9, 60.4, 0.6), ("010", -13.6, 74.0, 0.55)):
    rock(I, rid, "moss", x, z, q)
pile = []
for i in range(8):
    a = i * math.tau / 7
    x, z = (-1.6, 67.2) if i == 7 else (-1.6 + math.cos(a) * 1.6, 67.2 + math.sin(a) * 1.6)
    n = enemy(I, "PitRunt%d" % (i + 1), RUNT, x, z, math.degrees(-a) + 90)
    s.nodes[-1] += "elite_chance = 0.0\n"
    pile.append(n)
zone(I, "ZonePit", -1.9, 67.2, (5.6, 3.0, 5.6), pile, y=-1.7)
crack = group(I, "Secrets")
under = s.node("Treasure", crack, "Node3D", props={"transform": T(*local(I, -4.2, ground(I, -4.2, 72.6), 72.6))})
for i in range(4):
    a = i * math.tau / 4
    s.node("Vabo", under, scene=VABO, props={"transform": T(math.cos(a) * 0.6, 0.28, math.sin(a) * 0.6)})
vabo_count[I] += 4
s.node("CrackedFloor", crack, scene=RUINS + "CrackedFloor.tscn", paths=["treasure"], props={"transform": T(*local(I, -4.2, -1.68, 72.6)), "treasure": 'NodePath("../Treasure")'})
keep(I, -4.2, 72.6, 1.9)
for i in range(4):
    for lv in (0, 1):
        crate(I, -11.3, 66.4 + i * 1.03, lv, R.uniform(-3, 3))
vabo(I, -13.6, 68.0)
grove(I, [("Tree3_cool", -17.4, 64.4, 1.3), ("Bush2", -18.4, 72.6, 0.8)])
rock_group(I, "004", "moss", -19.4, 65.0, 0.9, (-18, 67), small=1)
flagstones(I, [(42, 69.6), (39.4, 69), (18.8, 66), (15.6, 66.8), (12, 66.4), (8.6, 67.6), (5.4, 67), (-7.4, 68), (-9.4, 67.4), (-13.4, 68.6), (-19.6, 67.8)])
plants(I, 0.8)
hanging(I, 15, 11, 10)

# Печать, бег по камням и врата. +Z узла — к вратам
rd = L.POINTS["run_dir"]
ryaw = yaw_to(*rd)
start = L.POINTS["run_start"]
s.node("CollapseRun", ".", "Node3D", paths=["arena", "seal", "gate", "seal_hint"], props={
    "transform": T(start[0], -1.7, start[1], ryaw), "script": s.res("res://levels/components/CollapseRun/collapse_run.gd", "Script"),
    "arena": 'NodePath("../%s/BattleArena")' % I, "seal": 'NodePath("SlamSeal")', "gate": 'NodePath("LevelGate")', "seal_hint": 'NodePath("SealHint")'})
s.node("Stones", "CollapseRun", "Node3D")
for i, (x, y) in enumerate(((0.0, 0.1), (1.1, 0.3), (0.0, 0.6), (-1.2, 0.8), (-0.4, 0.8), (0.8, 0.9), (0.0, 1.0))):
    s.node("Stone%d" % (i + 1), "CollapseRun/Stones", scene=PLATFORM, props={"transform": T(x, y, 3.8 + i * 4.65, 90), "enabled": "false", "is_fragile": "true"})
s.node("SlamSeal", "CollapseRun", scene="res://entities/interactive/SlamSeal/SlamSeal.tscn", props={"transform": T(0.3, 0, -4.6), "persistent_id": '&"level_01_seal"'})
s.node("SealHint", "CollapseRun", scene=HINT, props={"transform": T(0.3, 0.3, -4.6), "action_label_key": '"seal_prompt"', "input_action": '"first_attack"'})
keep(I, start[0] - rd[0] * 4.6, start[1] - rd[1] * 4.6, 2.8)
s.node("LevelGate", "CollapseRun", scene="res://entities/interactive/LevelGate/LevelGate.tscn", props={"transform": T(0, 1.0, 45.2)})
s.node("LevelExit", "CollapseRun", scene="res://entities/interactive/LevelExit/LevelExit.tscn", paths=["gate"], props={
    "transform": T(0, 1.6, 45.2), "message_key": '&"level_01_restored"', "next_level_path": '"res://levels/Hub.tscn"', "delay_before_menu": 1.8, "gate": 'NodePath("../LevelGate")'})
s.node("CollisionShape3D", "CollapseRun/LevelExit", index=0, props={"transform": T(0, 1.5, 0), "shape": s.add_sub("BoxShape3D", "gate_box", "size = Vector3(2.4, 3, 0.8)")})
s.tail.append('[editable path="CollapseRun/LevelExit"]')

# ================================================================ 9. Врата
I = "Island9_Gate"
begin(I)


def gate_at(x, z):
    """Точка в осях бега: x вбок, z вперёд"""
    c, q = math.cos(math.radians(ryaw)), math.sin(math.radians(ryaw))
    return start[0] + x * c + z * q, start[1] - x * q + z * c


keep(I, *gate_at(0, 45.2), 2.6)
rock_group(I, "014", "moss", *gate_at(5.6, 46.2), 0.5, gate_at(3, 42), small=2)
rock_group(I, "010", "moss", *gate_at(-5.6, 46.0), 0.7, gate_at(-3, 42), small=2)
ruin(I, "Wall_Broken", *gate_at(-6.0, 41.6), ryaw + 90)
ruin(I, "Pillar_Full", *gate_at(3.6, 38.0), 0, r=1.0)
ruin(I, "Pillar_Broken", *gate_at(-3.4, 37.8), 0, r=1.0)
grove(I, [("Tree4_blossom", *gate_at(3.6, 48.6), 1.4), ("Tree1_warm", *gate_at(-3.8, 48.8), 1.4), ("Bush1", *gate_at(6.4, 42.0), 1.2), ("Bush2_warm", *gate_at(-6.0, 39.4), 1.1)])
for q in (39.0,):
    vabo(I, *gate_at(0, q))
flagstones(I, [gate_at(0.6, 36), gate_at(-0.6, 38.4), gate_at(0.5, 40.4), gate_at(-0.4, 42.6)])
plants(I)
hanging(I, 5, 5, 5)

# ================================================================ встречи: метка — место, рядом сама сцена
s.node("Meetings", ".", "Node3D")
meeting_mark("Roll", "Island3_Labyrinth", 41.8, -40, 90)
meeting_mark("Jump", "Island4_SplitNear", 78.6, -42, 90)
meeting_mark("JumpEdge", "Island4_SplitNear", 83.6, -42, 90)
meeting_mark("JumpLanding", "Island4_SplitFar", 91.6, -42, 90)
meeting_mark("Combo", "Island6_Terrace", 56.6, -4, 270)
meeting_mark("Dash", "Island7_Cliff", 72.5, 41.0, yaw_to(-0.398, 0.917))
meeting_mark("Slam", "Island8_Arena", 30, 66, 270)
order = ["Roll", "Jump", "Combo", "Dash", "Slam"]
place = {}
for block in s.nodes:
    m = re.match(r'\[node name="(\w+)" type="Marker3D" parent="Meetings"\]\ntransform = (.*)\n', block)
    if m:
        place[m[1]] = m[2]
for i, name in enumerate(order):
    p, paths = {"transform": place[name]}, []
    if i + 1 < len(order):
        p["next_place"] = 'NodePath("../%s")' % order[i + 1]
        paths.append("next_place")
    if name == "Jump":
        p.update(edge='NodePath("../JumpEdge")', landing='NodePath("../JumpLanding")')
        paths += ["edge", "landing"]
    if name == "Roll":
        p["zone_size"] = V(12, 4, 2.8)
    if name == "Combo":
        p["door"] = 'NodePath("../../Island6_Terrace/Dough/DoughDoor")'
        paths.append("door")
    if name == "Slam":
        p["start_on_enter"] = "false"
    s.node(name + "Meeting", "Meetings", scene=MEETINGS + name + "Meeting.tscn", props=p, paths=paths or None)

# ================================================================ стены и навигация
for isle in walls:
    y = 8.0 if isle == "Island6_Terrace" else L.ISLANDS[isle]["y"]
    flush_walls(isle, y)
for isle in ("Island2_Yard", "Island3_Labyrinth", "Island4_SplitFar", "Island5_Guards", "Island6_Terrace", "Island7_Cliff"):
    nav(isle)
nav("Island8_Arena")

if os.path.exists(OUTPUT) and "--force" not in sys.argv:
    print("Уже есть", OUTPUT, "— ручные правки пропадут. Пересобрать: --force")
    sys.exit(1)
with open(OUTPUT, "w", encoding="utf-8", newline="\n") as f:
    f.write(s.text())
print("nodes", len(s.nodes), "vabo", sum(vabo_count.values()), vabo_count)
