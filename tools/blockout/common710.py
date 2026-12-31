"""Общее для уровней 7–10: залы со стенами, подписи, узлы со скриптами, проверка прыжков по краям площадок."""
import math
from blockout import Level, Raw, transform

DIR = "res://levels/components/Blockout/"
CUT = DIR + "common710/CutBlock.tscn"
PROMPT = "res://common/interaction/InteractionArea.tscn"


class Blockout(Level):
    def __init__(self, *a, **k):
        super().__init__(*a, **k)
        self.path, self.count = [], 0

    def floor(self, name, x, y, z, w, d, color, h=2.0, group="Floors", path=True, how="", form="box"):
        """Площадка на пути героя. how — чем сюда попадают, если не прыжком (lift, bridge)."""
        self.block(name, (x, y, z), (w, h, d), color, walk=True, group=group, form=form)
        if path: self.path.append((name, x, y, z, w, d, how))

    def cut(self, name, top, size, color, group="Walls", yaw=0, **props):
        """Стена, крыша, колонна: растворяется перед героем."""
        self.put(name, CUT, top, yaw, 1, group, size=size, color=color, **props)

    def wall(self, name, x0, z0, x1, z1, base, h, color, thick=1.0, group="Walls"):
        """Прямая стена от точки до точки вдоль оси."""
        self.cut(name, ((x0 + x1) / 2, base + h, (z0 + z1) / 2), (abs(x1 - x0) + thick, h + 0.5, abs(z1 - z0) + thick), color, group)

    def sign(self, name, text, pos, size=48, color="#ffffff", group="Signs"):
        if group not in self.groups: self.groups.append(group)
        r, g, b = (int(color[i:i + 2], 16) / 255 for i in (1, 3, 5))
        text = text.replace('"', '\\"')
        self.node(f'''[node name="{name}" type="Label3D" parent="{group}"]
transform = {transform(pos)}
pixel_size = 0.011
visibility_range_begin = 7.0
visibility_range_end = 40.0
billboard = 1
modulate = Color({r:.3g}, {g:.3g}, {b:.3g}, 1)
outline_size = 14
font_size = {size}
text = "{text}"
autowrap_mode = 2
width = 900.0''')

    def code(self, name, script, pos=(0, 0, 0), yaw=0, kind="Node3D", refs=None, group="", **props):
        """Узел со скриптом из levels/components/Blockout. refs — ссылки на узлы от корня уровня: путь или список путей."""
        if group and group not in self.groups: self.groups.append(group)
        up = "../" * (len(group.split("/")) + 1 if group else 1)
        link = lambda p: f'NodePath("{up}{p}")'
        rows = [f"{k} = " + ("[" + ", ".join(map(link, v)) + "]" if isinstance(v, list) else link(v)) for k, v in (refs or {}).items()]
        head = "" if not refs else " node_paths=PackedStringArray(%s)" % ", ".join(f'"{k}"' for k in refs)
        from blockout import _value
        place = [] if kind == "Node" else ["transform = " + transform(pos, yaw)]
        path = script if script.startswith("res://") else DIR + script
        self.node("\n".join([f'[node name="{name}" type="{kind}" parent="{group or "."}"{head}]', *place,
                             f'script = ExtResource("{self._res(path, "Script")}")', *rows, *[f"{k} = {_value(v)}" for k, v in props.items()]]))

    def mover(self, name, source, target, shift, event="&solved", time=1.4):
        self.code(name, "common710/mover.gd", kind="Node", refs={"source": source, "target": target}, event=event, shift=shift, time=time)

    def light(self, name, pos, color, energy=2.0, reach=10.0):
        r, g, b = (int(color[i:i + 2], 16) / 255 for i in (1, 3, 5))
        if "Lights" not in self.groups: self.groups.append("Lights")
        self.node(f'''[node name="{name}" type="OmniLight3D" parent="Lights"]
transform = {transform(pos)}
light_color = Color({r:.3g}, {g:.3g}, {b:.3g}, 1)
light_energy = {energy}
omni_range = {reach}''')

    def vabo(self, *points):
        for x, y, z in points:
            self.count += 1
            self.put(f"Vabo{self.count}", "vabo", (x, y + 0.6, z), group="Vabo")

    def crates(self, name, x, y, z, n=3):
        """Кучка ящиков: два рядом, третий сверху, четвёртый сбоку."""
        for i, (dx, dy, dz, yaw) in enumerate([(0, 0, 0, 8), (1.3, 0, 0.2, -12), (0.6, 1.1, 0.1, 25), (0.3, 0, 1.4, 40)][:n]):
            self.put(f"{name}{i + 1}", "crate", (x + dx, y + dy + 0.05, z + dz), yaw=yaw, group="Crates")

    def foe(self, name, what, x, y, z, yaw=0):
        self.put(name, what, (x, y + 0.2, z), yaw=yaw, group="Enemies")

    def arena(self, name, pos, waves, scenes, active, pid):
        res = lambda p: f'ExtResource("{self._res(p)}")'
        from blockout import KIT
        self.put(name, "arena", pos, yaw=22.5, enemy_scene_to_spawn=Raw(res(KIT[scenes[0]])),
                 portal_scene=Raw(res("res://entities/enemies/spawners/EnemyPortal.tscn")), waves=Raw(f"Array[int]({waves})"),
                 wave_enemy_scenes=Raw("Array[PackedScene]([%s])" % ", ".join(res(KIT[s]) for s in scenes)),
                 max_active_enemies=active, persistent_id=f"&{pid}")

    def check_path(self):
        """Соседние площадки: просвет между краями и подъём. Печатает и падает, если не допрыгнуть."""
        for a, b in zip(self.path, self.path[1:]):
            dx = max(0, abs(a[1] - b[1]) - (a[4] + b[4]) / 2)
            dz = max(0, abs(a[3] - b[3]) - (a[5] + b[5]) / 2)
            gap, up = math.hypot(dx, dz), b[2] - a[2]
            kind = b[6] or ("шаг" if gap < 0.01 and abs(up) < 0.05 else "прыжок" if gap <= 5 and up <= 1.4 else
                            "двойной" if gap <= 7.5 and up <= 3 else "рывок" if gap <= 11 and up <= 1 else "")
            print(f"  {a[0]:>12} -> {b[0]:<12} просвет {gap:5.1f} вверх {up:5.1f} {kind}")
            assert kind, f"{a[0]} -> {b[0]}: не допрыгнуть"

    def edge(self, name, hall, side, color, h=6.0, holes=(), step=6.0, thick=1.0, bumpy=True, drop=1.5):
        """Стена снаружи вдоль края зала. hall — (x, y, z, w, d), side — N (-Z), S, W, E; holes — просветы (от, до) по мировой оси."""
        x, y, z, w, d = hall
        along_x = side in "NS"
        lo, hi = (x - w / 2, x + w / 2) if along_x else (z - d / 2, z + d / 2)
        spans, a = [], lo
        for u, v in sorted(holes):
            if u > a: spans.append((a, u))
            a = max(a, v)
        if hi > a: spans.append((a, hi))
        i = 0
        for a, b in spans:
            n = max(1, round((b - a) / step))
            for k in range(n):
                u, v = a + (b - a) * k / n, a + (b - a) * (k + 1) / n
                up = h + ((i * 7 + ord(side)) % 4 * 0.5 if bumpy else 0)
                off = thick / 2
                at = {"N": ((u + v) / 2, z - d / 2 - off), "S": ((u + v) / 2, z + d / 2 + off), "W": (x - w / 2 - off, (u + v) / 2), "E": (x + w / 2 + off, (u + v) / 2)}[side]
                self.cut(f"{name}{side}{i}", (at[0], y + up, at[1]), (v - u, up + drop, thick) if along_x else (thick, up + drop, v - u), color)
                i += 1

    def foes(self, name, what, y, spots):
        for i, (x, z) in enumerate(spots): self.foe(f"{name}{i + 1}", what, x, y, z, yaw=i * 70)

    def grouped(self, *names):
        """Последний добавленный узел — в группы движка."""
        head, rest = self.nodes[-1].split("]\n", 1)
        self.nodes[-1] = f'{head} groups=[{", ".join(chr(34) + n + chr(34) for n in names)}]]\n{rest}'
