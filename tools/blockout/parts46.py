"""Общее для раскладок уровней 4–6: острова с проверкой прыжков, подписи, узлы со скриптом, стайки, арена."""
from blockout import Level, Raw

PARTS = "res://levels/components/Blockout/"
# Вид прыжка: до какой пропасти и подъёма ставим, м
HOPS = {"single": (4.6, 1.3), "double": (7.0, 2.6), "dash": (11.0, 1.6)}


class Map(Level):
    def __init__(self, *args, dark="#4a4450", **kw):
        super().__init__(*args, **kw)
        self.rects, self.hops, self.count, self.dark = {}, [], {}, dark

    def island(self, name, x, y, z, w, d, color, thick=2.0, foot=True, form="box"):
        """Остров с навигацией; w, d — по X и Z. Снизу — тёмный «корень», чтобы не висела доска."""
        self.rects[name] = (x, y, z, w, d)
        self.block("Floor", (x, y, z), (w, thick, d), color, form=form, walk=True, group=name)
        if foot:
            self.block("Root", (x, y - thick, z), (w * 0.62, 5, d * 0.62), self.dark, form=form, group=name)
        return self.rects[name]

    def gap(self, a, b):
        (ax, ay, az, aw, ad), (bx, by, bz, bw, bd) = self.rects[a], self.rects[b]
        dx, dz = max(abs(ax - bx) - (aw + bw) / 2, 0), max(abs(az - bz) - (ad + bd) / 2, 0)
        return (dx * dx + dz * dz) ** 0.5, by - ay

    def hop(self, a, b, kind):
        far, up = self.gap(a, b)
        ok = far <= HOPS[kind][0] + 0.01 and up <= HOPS[kind][1] + 0.01
        self.hops.append(f"{a}>{b} {far:.1f} м, {up:+.1f} {kind}")
        assert ok, self.hops[-1]

    def id(self, base):
        self.count[base] = self.count.get(base, 0) + 1
        return f"{base}{self.count[base]}"

    def add(self, what, pos, yaw=0, group="", **props):
        return self.put(self.id(what.capitalize()), what, pos, yaw=yaw, group=group, **props)

    def scripted(self, name, kind, script, pos, yaw=0, group="", links=(), **props):
        """Узел без сцены: тип + скрипт из levels/components/Blockout/."""
        from blockout import _value, transform
        if group and group not in self.groups: self.groups.append(group)
        paths = f' node_paths=PackedStringArray({", ".join(chr(34) + l + chr(34) for l in links)})' if links else ""
        rows = [f'[node name="{name}" type="{kind}" parent="{group or "."}"{paths}]', "transform = " + transform(pos, yaw),
                f'script = ExtResource("{self._res(PARTS + script, "Script")}")']
        self.node("\n".join(rows + [f"{k} = {_value(v)}" for k, v in props.items()]))

    def note(self, text, pos, group="", size=60, color="#ffffff"):
        """Подпись на месте: здесь будет сцена."""
        from blockout import _color, transform
        self.node(f'''[node name="{self.id("Note")}" type="Label3D" parent="{group or "."}"]
transform = {transform(pos)}
billboard = 1
modulate = {_color(color)}
text = "{text}"
font_size = {size}
outline_size = 14
pixel_size = 0.009
autowrap_mode = 2
width = 760.0
visibility_range_begin = 5.0
visibility_range_end = 60.0''')

    def crates(self, spots, group):
        """Кучка ящиков: (x, y, z) или (x, y, z, поворот)."""
        for i, s in enumerate(spots):
            self.add("crate", s[:3], yaw=s[3] if len(s) > 3 else i * 17 % 40 - 15, group=group)

    def trail(self, points, group):
        for p in points: self.add("vabo", p, group=group)

    def foes(self, kind, spots, group):
        for i, p in enumerate(spots): self.add(kind, p, yaw=i * 70, group=group)

    def arena(self, name, pos, level_id, waves, scenes, group):
        scene = lambda path: f'ExtResource("{self._res(path)}")'
        self.put(name, "arena", pos, yaw=22.5, group=group, persistent_id=f"&{level_id}_arena",
                 enemy_scene_to_spawn=Raw(scene(scenes[0])), portal_scene=Raw(scene("res://entities/enemies/spawners/EnemyPortal.tscn")),
                 waves=Raw(f"Array[int]({waves})"), max_active_enemies=4,
                 wave_enemy_scenes=Raw("Array[PackedScene]([" + ", ".join(map(scene, scenes)) + "])"))

    def finish(self):
        print("\n".join(self.hops))
        self.save()
