"""Полигон ловушек: дорожка вдоль -Z, все десять подряд. Правила — docs/design/TRAPS.md."""
from blockout import Level, Raw

L = Level("test_level/TrapTest", sky=("#4f8fd8", "#cfe4f6"), sun=("#fff0d4", 1.0), fog=("#b8d4ee", 0.002),
          ambient=("#b8c4e8", 0.6), script="res://levels/test_level/trap_test.gd")
L.start(0, 0.1, 3, yaw=180)
L.block("Floor", (0, 0, -57), (14, 1.5, 128), "#8d97b0", walk=True, group="Track")


def sign(name, text, x, y, z):
    L.node(f'''[node name="{name}" type="Label3D" parent="Signs"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {x}, {y}, {z})
billboard = 1
no_depth_test = true
fixed_size = false
pixel_size = 0.012
text = "{text}"
outline_size = 14''')


L.groups += ["Signs"]
def trap(name, what, z, title, x=0, yaw=0, **props):
    L.put(name, what, (x, 0, z), yaw=yaw, group="Traps", **props)
    sign(name + "Sign", title, x, 3.0, z + 2.0)


trap("Spikes", "spikes", -8, "Шипы")
trap("SpikesStep", "spikes", -13, "Шипы от шага", on_step=True)
trap("Swing", "swing", -20, "Бревно")
trap("Crusher", "crusher", -28, "Пресс")
trap("Jet", "jet", -37, "Огненная струя", x=3.5, yaw=90, length=6.0)
trap("Spinner", "spinner", -49, "Балка: прыжок", length=5.0)
trap("Icicle", "icicle", -60, "Сосулька")
trap("Pool", "pool", -70, "Лава", size=Raw("Vector2(6, 6)"))
trap("Wind", "wind", -77, "Вентилятор", size=(4, 4, 8))
trap("Roller", "roller", -92, "Шар", path=12.0)
trap("Shroom", "shroom", -112, "Гриб-чихун", radius=12.0)

L.groups += ["Foes"]
for i, (x, z) in enumerate([(-4, -28), (4, -30), (-3, -118), (3, -119)]):
    L.put(f"Runt{i + 1}", "runt", (x, 0.1, z), group="Foes")
L.save()
