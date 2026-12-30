"""Рисунки дневника тушью и акварелью в стиле Хранителя Памяти: Вабита и бестиарий.

Новое чудовище — одна строка в ITEMS и снимок модели на светлом фоне в src/bestiary/.
  py -3.12 gen_bestiary.py try piranha --seeds 1 2 3 4   варианты и лист tmp_bestiary/piranha.png
  py -3.12 gen_bestiary.py bake piranha                выбранный seed -> прозрачный PNG в assets/ui/
Нужны запущенный ComfyUI и Python 3.12 (scipy). bake берёт готовый вариант из tmp_bestiary, если он там есть.
"""
import argparse
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageOps

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE / "ui_variants")]
import comfy_client as cc  # noqa: E402

ASSETS = HERE.parents[1] / "assets/ui"
REFS = HERE / "src/bestiary"
RAW = Path(tempfile.gettempdir()) / "tmp_bestiary"
PAPER = np.array([0.985, 0.965, 0.915])  # тон страницы: белое внутри рисунка не светится на бумаге
HEIGHT = 700

STYLE = ("Redraw it exactly in the drawing style of image 1: bold black ink brush contour of varying width, thin ink lines and small hatching for folds, "
         "flat transparent watercolor washes with visible pigment blooms and wet edges, muted storybook colors, a few unpainted white highlights. "
         "Take only the drawing style from image 1, not its character, hood, beard, wooden frame or crystals. "
         "Hand-drawn 2D illustration, not a 3D render. Isolated in the center on a pure flat white background, wide empty white margins on every side, no shadow on the ground, no text, no letters, no frame")
MONSTER = "The creature from the 3D game screenshot in image 2 (image 3 shows the same creature from another side), same shape, same proportions, same colors, same face. "

# id: (папка, размер, seed, референсы кроме стиля, описание)
ITEMS = {
    "vabita": ("diary", (1024, 1152), 6, [ASSETS / "diary/tiko.png"],
               "Waist-up portrait of a very short hunched kind old grandmother of the boy from image 2, the same storybook world: a very big round potato nose, "
               "eyes closed into happy upward smiling arcs, rosy wrinkled cheeks, a wide joyful laughing smile, no eyelashes, grey hair gathered in a round bun on top of the head with one thin wooden hairpin, "
               "head tilted to the side, stooped rounded back, a grey-blue knitted shawl with a fringe wrapped around her, over it a bright scarlet red cape on her shoulders, a round green stone brooch on the chest, hands folded together in front. "),
    # Вабита-воспоминание: так она выглядит в игре. Рисунок vabita — для сцен из прошлого, где она живая
    "vabita_ghost": ("diary", (1024, 1152), 3, [ASSETS / "diary/vabita.png"],
                     "The same grandmother from image 2, same pose, same face, same round potato nose, same laughing smile, same bun with a hairpin, same cape and brooch, but now she is a kind translucent ghost, a memory made of light: "
                     "everything, skin, hair and clothes, is painted only in pale icy blue, cyan and soft blue watercolor, the ink contour is dark navy blue instead of black, soft cyan glow along the edges, "
                     "only the round brooch stays bright green, the bottom of the cape and the dress dissolves into light blue mist and small floating sparks. No red, no grey, no skin color. "),
    "gogo_runt": ("bestiary", (1152, 1024), 1, [REFS / "gogo_runt.jpg", REFS / "gogo_runt_calm.jpg"],
                  MONSTER + "A round brown mud slime without arms or legs: only one single yellow eye with a black pupil under one thick dark angry eyebrow, a gigantic wide open mouth with five blunt yellow teeth and a red tongue. "),
    "gogolaec": ("bestiary", (1024, 1152), 5, [REFS / "gogolaec.jpg", REFS / "gogolaec_front.jpg"],
                 MONSTER + "A big clumsy golem made of wet dark brown mud, not a human and not a naked man: the body is one smooth lump of dripping mud with small pebbles, twigs and mud drips on it, without skin, muscles, nipples or navel, "
                 "a tall head without a mouth, two small dark eyes under heavy dark mud eyebrows, dark basalt stones growing from the shoulders, back and belly, huge heavy mud forearms ending in round fingerless fists, short thick legs, full body. "),
    "night_spirit": ("bestiary", (1024, 1152), 1, [REFS / "night_spirit.jpg", REFS / "night_spirit_front.jpg"],
                     MONSTER + "A hooded night ghost, almost black indigo body with a violet edge, two slanted glowing red eyes, no mouth, small pointed sleeves without hands, the ragged hem dissolves into ink smoke, floating. "),
    "piranha": ("bestiary", (1152, 1024), 6, [REFS / "piranha.jpg"],
                "The creature from the 3D game screenshot in image 2, same shape, same proportions, same colors, same face. "
                "A chubby round piranha fish leaping out of the water, seen strictly from the side, facing left: blue back, teal side, orange-red belly, red dorsal fin, red side fin and red forked tail, one angry yellow eye with a round black pupil under a heavy blue brow, "
                "a huge open lower jaw full of sharp white teeth, a few water drops around. "),
    "ancient_guardian": ("bestiary", (1152, 1088), 1, [REFS / "ancient_guardian.jpg", REFS / "ancient_guardian_front.jpg"],
                         MONSTER + "A giant ancient golem guardian of brown clay and dark mossy stone plates, stone plates on the shoulders and head, small glowing yellow eyes under a heavy stone brow, a glowing golden crack in the middle of the chest, enormous fists hanging to the ground, short legs, full body. "),
}

# Находки (common/data/finds.gd): вещи людей и Вабиты, рисунок без референса
THING = "One single object alone, large, centered, nothing else in the picture: "
ITEMS |= {name: ("finds", (1024, 1024), seed, [], THING + text) for name, seed, text in (
    ("find_key", 1, "a big old bronze door key with a round ring handle, a simple bit with two teeth, and a short scrap of red string tied to the ring. "),
    ("find_spoon", 1, "an old carved wooden soup spoon, its handle is bent sideways in a silly angle, a small chip on the edge, a few scratched marks on the handle. "),
    ("find_todo", 1, "a crumpled sheet of old yellowish paper with curled corners, with five hand-drawn small square checkboxes in a column and short wavy ink scribble lines instead of words next to them, two boxes are ticked. "),
    ("find_hairpin", 1, "one long thin wooden hairpin, a pointed stick carved from light wood with a small round scarlet bead on its blunt end, lying diagonally. "),
    ("find_rolling_pin", 1, "one wooden kitchen rolling pin with two round handles, dusted with white flour, a small burnt mark on the side, lying diagonally. "),
    ("find_yarn", 1, "one round ball of scarlet red wool yarn with a loose thread curling away from it. "),
)}


def on_white(path):
    """Прозрачный рисунок -> на белом, как его ждёт модель."""
    im = Image.open(path).convert("RGBA")
    page = Image.new("RGBA", im.size, "white")
    page.alpha_composite(im)
    out = RAW / f"ref_{Path(path).stem}.png"
    page.convert("RGB").save(out)
    return cc.upload(out)


def draw(name, seed):
    out = RAW / f"{name}_{seed}.png"
    _, (w, h), _, refs, text = ITEMS[name]
    images = [on_white(ASSETS / "shop/keeper.png")] + [on_white(r) for r in refs]
    cc.run(cc.graph(text + STYLE, w, h, seed, 8, images), out)
    return out


def cut(im):
    """Белый фон снаружи -> прозрачность, внутри контура бумага остаётся: силуэт сплошной, белого ореола нет."""
    from scipy import ndimage as nd
    f = np.asarray(im.convert("RGB"), float) / 255
    paint = np.clip((1 - f.min(-1) - 0.05) / 0.95, 0, 1)
    labels, count = nd.label(paint < 0.12)
    edge = np.unique(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]))
    # Просвет под рукой: большое пятно совсем чистой бумаги. Зубы и блики мельче или подкрашены
    index = np.arange(1, count + 1)
    gaps = index[(nd.sum(labels > 0, labels, index) > paint.size * 0.003) & (nd.mean(paint, labels, index) < 0.005)]
    inside = ~np.isin(labels, np.union1d(edge[edge > 0], gaps))
    # Пылинки и отдельные крошки меньше 0,02% листа выбрасываем
    parts, n = nd.label(nd.binary_dilation(inside, iterations=2))
    sizes = nd.sum(inside, parts, range(1, n + 1))
    inside &= np.isin(parts, 1 + np.where(sizes > inside.size * 0.0002)[0])
    solid = nd.gaussian_filter(nd.binary_erosion(inside, iterations=2).astype(float), 1.0)
    alpha = np.where(nd.binary_dilation(inside, iterations=2), np.maximum(solid, paint), 0)
    paint_only = np.clip((f - (1 - paint[..., None])) / np.maximum(paint[..., None], 0.02), 0, 1)
    color = paint_only * (1 - solid[..., None]) + f * PAPER * solid[..., None]
    rgba = Image.fromarray((np.dstack([color, alpha]) * 255).round().astype("uint8"), "RGBA")
    rgba = rgba.crop(rgba.getchannel("A").point(lambda v: 255 * (v > 12)).getbbox())
    return ImageOps.expand(rgba, 18)  # поле: шейдеру кляксы есть куда расплыться


def bake(name, seed):
    raw = RAW / f"{name}_{seed}.png"
    im = cut(Image.open(raw if raw.exists() else draw(name, seed)))
    im.thumbnail((HEIGHT * 1.15, HEIGHT), Image.LANCZOS)
    out = ASSETS / ITEMS[name][0] / f"{name}.png"
    out.parent.mkdir(exist_ok=True)
    im.save(out, optimize=True)
    print(out, im.size)


if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("mode", choices=("try", "bake"))
    a.add_argument("names", nargs="*", default=list(ITEMS))
    a.add_argument("--seeds", type=int, nargs="+")
    o = a.parse_args()
    RAW.mkdir(exist_ok=True)
    for item in o.names:
        if o.mode == "bake":
            bake(item, o.seeds[0] if o.seeds else ITEMS[item][2])
            continue
        seeds = o.seeds or [1, 2, 3, 4]
        sheet = Image.new("RGB", (480 * len(seeds), 520), "white")
        for i, s in enumerate(seeds):
            im = Image.open(draw(item, s)).convert("RGB")
            im.thumbnail((480, 520))
            sheet.paste(im, (480 * i, 0))
            ImageDraw.Draw(sheet).text((480 * i + 8, 4), str(s), fill="red")
        sheet.save(RAW / f"{item}.png")
        print(RAW / f"{item}.png")
