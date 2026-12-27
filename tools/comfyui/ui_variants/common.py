"""Общее для трёх макетов: пути, шрифты, часы суток."""
from math import cos, sin, radians
from pathlib import Path

HERE = Path(__file__).resolve().parent
SRC = HERE / "src"
OUT = HERE.parents[2] / "docs/design/ui_variants"
FONTS = {  # локальные файлы; в игру — OFL-аналоги, см. README в ответе
    "Montserrat": ("E:/Clawbuster/SlotFX_Tool/samples/repos/power-train/source/assets/fonts/Montserrat-Regular.ttf", "400"),
    "Montserrat ": ("E:/Clawbuster/SlotFX_Tool/samples/repos/power-train/source/assets/fonts/Montserrat-Bold.ttf", "700"),
    "Caveat": ("D:/AI/ComfyUI/custom_nodes/ComfyUI_Comfyroll_CustomNodes/fonts/Caveat-VariableFont_wght.ttf", "400 700"),
    "Pal": ("C:/Windows/Fonts/pala.ttf", "400"),
    "Pal ": ("C:/Windows/Fonts/palab.ttf", "700"),
}
# Часы как в ui/day_clock/day_clock.gd: кольцо крутится под стрелкой сверху, ночь 19:00–5:00.
NIGHT, DAWN = 19.0, 5.0
STATE = {  # время, подпись, секунды — как на полигоне
    False: (10.13, "До ночи", "2:13"),
    True: (19.2, "До рассвета", "2:27"),
}


def src(name):
    return (SRC / name).as_uri()


def rot(hour, night):
    """Час -> градусы от стрелки (верх) по часовой."""
    return (hour - STATE[night][0]) * 15


def pt(cx, cy, r, a):
    a = radians(a - 90)
    return cx + r * cos(a), cy + r * sin(a)


def arc(cx, cy, r, a0, a1):
    x0, y0 = pt(cx, cy, r, a0); x1, y1 = pt(cx, cy, r, a1)
    return f"M{x0:.2f} {y0:.2f}A{r} {r} 0 {int((a1 - a0) % 360 > 180)} 1 {x1:.2f} {y1:.2f}"


def sector(cx, cy, r, a0, a1):
    return arc(cx, cy, r, a0, a1) + f"L{cx} {cy}Z"


def page(css, body):
    ff = "".join(f"@font-face{{font-family:'{k.strip()}';font-weight:{w};src:url('file:///{p}')}}" for k, (p, w) in FONTS.items())
    return (f"<!DOCTYPE html><meta charset=utf8><style>{ff}*{{box-sizing:border-box;margin:0;padding:0}}"
            f"html,body{{width:1920px;height:1080px;overflow:hidden;position:relative}}.abs{{position:absolute}}"
            f".bg{{position:absolute;inset:0;width:1920px;height:1080px}}img{{display:block}}{css}</style>{body}")
