"""Блокинг уровней: раскладка на Python -> обычная сцена, где каждый предмет отдельный узел.

    from blockout import Level
    L = Level("Level_04_AshForge", sky=("#3a1420", "#e0683a"), sun=("#ffb27a", 0.9), fog=("#a04030", 0.004), ambient=("#c88a80", 0.55))
    L.start(0, 0.1, 0, yaw=180)                       # yaw 180 — герой смотрит в -Z
    L.block("Floor", (0, 0, -6), (12, 1.5, 16), "#8a7f8c", walk=True, group="Island1")   # y — ВЕРХ кубика
    L.put("Crate1", "crate", (2, 0, -4), yaw=20, group="Island1")
    L.put("Exit", "exit", (0, 0, -90), persistent_id="&level_04_complete", next_level_path="res://levels/Hub.tscn")
    L.save()

Значения полей: "&имя" — StringName, кортеж из 3 — Vector3, "#rrggbb" — Color, Raw("...") — как есть.
Сцену после сборки правят руками: save() не перезапишет её, если файл менялся не этим скриптом (--force стирает правки).
"""
import hashlib, math, os, re, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
KIT = {
    "block": "res://levels/components/Blockout/Block.tscn",
    "crate": "res://entities/interactive/WoodenCrate/WoodenCrate.tscn",
    "chest": "res://entities/interactive/Chest_1/Chest_1.tscn",          # persistent_id, find_id
    "find": "res://entities/interactive/Find/Find.tscn",                  # find_id
    "altar": "res://entities/interactive/MemoryNode/MemoryNode.tscn",     # checkpoint_id: лечит и сохраняет
    "autosave": "res://entities/interactive/AutosaveZone/AutosaveZone.tscn",  # checkpoint_id, +Z — куда смотреть
    "exit": "res://entities/interactive/LevelExit/LevelExit.tscn",        # persistent_id, next_level_path
    "seal": "res://entities/interactive/SlamSeal/SlamSeal.tscn",
    "vabo": "res://entities/PickupItems/VaboPickup/VaboPickup.tscn",
    "platform": "res://levels/components/MovingPlatform/MovingPlatform.tscn",
    "arena": "res://levels/components/BattleArena/BattleArena.tscn",
    "runt": "res://entities/enemies/enemy_gogo_runt.tscn",
    "gogo": "res://entities/enemies/enemy.tscn",
    "armored": "res://entities/enemies/garden/enemy_armored_gogolaec.tscn",
    "bubulaec": "res://entities/enemies/garden/enemy_bubulaec.tscn",
    "vyukolaec": "res://entities/enemies/garden/enemy_vyukolaec.tscn",
    "shmyakalaec": "res://entities/enemies/garden/enemy_shmyakalaec.tscn",
    "blower": "res://entities/enemies/windhive/enemy_blower.tscn",
    "acorn": "res://entities/enemies/windhive/enemy_acorn.tscn",
    # Ловушки (entities/traps/, docs/design/TRAPS.md)
    **{k: f"res://entities/traps/{v}/{v}.tscn" for k, v in {
        "spikes": "SpikePlate", "swing": "SwingLog", "crusher": "Crusher", "jet": "FireJet", "spinner": "SpinBar",
        "icicle": "Icicle", "pool": "HazardPool", "wind": "WindFan", "roller": "RollingBall", "icicles": "IcicleField", "roadball": "RoadBall", "shroom": "NoiseShroom"}.items()},
}


class Raw(str):
    pass


def _hex(c):
    return tuple(int(c[i:i + 2], 16) / 255 for i in (1, 3, 5))


def _color(c, a=1):
    return "Color(%s, %g)" % (", ".join("%.4g" % v for v in _hex(c)), a)


def _value(v):
    if isinstance(v, Raw): return str(v)
    if isinstance(v, bool): return str(v).lower()
    if isinstance(v, (int, float)): return "%r" % v
    if isinstance(v, (tuple, list)) and len(v) == 3: return "Vector3(%g, %g, %g)" % tuple(v)
    if v.startswith("#"): return _color(v)
    if v.startswith("&"): return '&"%s"' % v[1:]
    return '"%s"' % v


def transform(pos, yaw=0, scale=1):
    c, s = math.cos(math.radians(yaw)) * scale, math.sin(math.radians(yaw)) * scale
    return "Transform3D(%.6g, 0, %.6g, 0, %g, 0, %.6g, 0, %.6g, %g, %g, %g)" % (c, s, scale, -s, c, *pos)


class Level:
    def __init__(self, name, sky, sun, fog, ambient, script="res://levels/level_01.gd"):
        self.name, self.script, self.look = name, script, (sky, sun, fog, ambient)
        self.nodes, self.groups, self.ext, self.names, self.spawn = [], [], {}, set(), transform((0, 0.1, 0), 180)

    def _res(self, path, kind="PackedScene"):
        return self.ext.setdefault(path, (f"k{len(self.ext)}", kind))[0]

    def start(self, x, y, z, yaw=180):
        self.spawn = transform((x, y, z), yaw)

    def put(self, name, what, pos, yaw=0, scale=1, group="", **props):
        """what — имя из KIT или путь res://. scale только равномерный."""
        if group and group not in self.groups: self.groups.append(group)
        assert (group, name) not in self.names, f"имя занято: {group}/{name}"
        self.names.add((group, name))
        head = f'[node name="{name}" parent="{group or "."}" instance=ExtResource("{self._res(KIT.get(what, what))}")]'
        self.nodes.append("\n".join([head, "transform = " + transform(pos, yaw, scale)] + [f"{k} = {_value(v)}" for k, v in props.items()]) + "\n")

    def block(self, name, top, size, color="#b3adbf", yaw=0, form="box", walk=False, group=""):
        """top — середина верхней грани. form: box, cylinder (size.x — диаметр), ramp (вверх к -Z до top.y)."""
        extra = {} if form == "box" else {"form": form}
        if walk: extra["walk"] = True
        self.put(name, "block", top, yaw, 1, group, size=size, color=color, **extra)

    def node(self, text):
        """Сырой узел .tscn, если put не хватает."""
        self.nodes.append(text.strip("\n") + "\n")

    def save(self):
        base = open(os.path.join(ROOT, "levels/Level_01_Rings.tscn"), encoding="utf-8").read()
        tail = base[base.index('[node name="DebugOverlay"'):].rstrip() + "\n"
        subs = base[base.index('[sub_resource type="Resource" id="Resource_wnpoo"]'):]
        subs = subs[:re.search(r'\[sub_resource type="(CylinderShape3D|ProceduralSkyMaterial)"', subs).start()]
        used = set(re.findall(r'ExtResource\("([^"]+)"\)', tail + subs)) | {"r35"}
        kept = [l for l in base.split("\n") if l.startswith("[ext_resource") and re.search(r' id="([^"]+)"', l)[1] in used]
        cut = self._res("res://levels/components/Windhive/occlusion_cut.gd", "Script")
        (top, low), (sun, power), (fog, dense), (amb, amb_power) = self.look
        out = ["[gd_scene format=3]\n", f'[ext_resource type="Script" path="{self.script}" id="level"]', *kept]
        out += [f'[ext_resource type="{k}" path="{p}" id="{i}"]' for p, (i, k) in self.ext.items()]
        out += ["", subs.rstrip() + "\n", f'''[sub_resource type="ProceduralSkyMaterial" id="sky_paint"]
sky_top_color = {_color(top)}
sky_horizon_color = {_color(low)}
ground_bottom_color = {_color(top)}
ground_horizon_color = {_color(low)}

[sub_resource type="Sky" id="sky"]
sky_material = SubResource("sky_paint")

[sub_resource type="Environment" id="look"]
background_mode = 2
sky = SubResource("sky")
ambient_light_source = 2
ambient_light_color = {_color(amb)}
ambient_light_energy = {amb_power}
tonemap_mode = 2
fog_enabled = true
fog_light_color = {_color(fog)}
fog_density = {dense}
fog_sky_affect = 0.0

[node name="{self.name.split("/")[-1]}" type="Node3D" node_paths=PackedStringArray("player_start", "phantom_camera", "hud")]
script = ExtResource("level")
player_scene = ExtResource("r35")
player_start = NodePath("PlayerStart")
phantom_camera = NodePath("PhantomCamera3D")
hud = NodePath("PlayerHUD")

[node name="PlayerStart" type="Marker3D" parent="."]
transform = {self.spawn}

[node name="WorldEnvironment" type="WorldEnvironment" parent="."]
environment = SubResource("look")

[node name="Sun" type="DirectionalLight3D" parent="."]
transform = Transform3D(0.819152, -0.368687, 0.439385, 0, 0.766044, 0.642788, -0.573576, -0.526541, 0.627507, 0, 20, 0)
light_color = {_color(sun)}
light_energy = {power}
shadow_enabled = true
directional_shadow_max_distance = 80.0

[node name="OcclusionCut" type="Node" parent="."]
script = ExtResource("{cut}")
whole_level = true
''']
        out += [f'[node name="{g.split("/")[-1]}" type="Node3D" parent="{"/".join(g.split("/")[:-1]) or "."}"]\n' for g in self.groups]
        out += self.nodes + [tail]
        text = "\n".join(out)
        path = os.path.join(ROOT, "levels", self.name + ".tscn")
        mark = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".built", self.name.replace("/", "_"))
        if os.path.exists(path) and "--force" not in sys.argv:
            now = hashlib.md5(open(path, "rb").read()).hexdigest()
            if not os.path.exists(mark) or open(mark).read() != now:
                sys.exit(f"{path} правили руками — не трогаю")
        data = text.encode("utf-8")
        open(path, "wb").write(data)
        os.makedirs(os.path.dirname(mark), exist_ok=True)
        open(mark, "w").write(hashlib.md5(data).hexdigest())
        print(self.name, len(self.nodes), "узлов")
