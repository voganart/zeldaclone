"""Собирает макеты.   python build.py [A|B|C|overview ...]"""
import importlib, sys, tempfile
from pathlib import Path
from PIL import Image
from common import OUT
from shot import shot


def render(html, name, *size):
    h = Path(tempfile.gettempdir()) / f"zui_{name}.html"
    h.write_text(html, encoding="utf8"); shot(h, OUT / f"{name}.png", *size); h.unlink()
    Image.open(OUT / f"{name}.png").convert("RGB").save(OUT / f"{name}.png", optimize=True)
    print(name)


for v in sys.argv[1:] or ["A", "B", "C", "overview"]:
    if v == "overview":
        importlib.import_module("overview").build(render); continue
    m = importlib.import_module("variant_" + v.lower())
    render(m.hud(), f"{v}_hud"); render(m.hud(True), f"{v}_hud_night"); render(m.menu(), f"{v}_menu")
