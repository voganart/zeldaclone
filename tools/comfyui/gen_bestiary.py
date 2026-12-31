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

# Чудовища уровней 2 и 3
ITEMS |= {name: ("bestiary", size, 1, [REFS / f"{name}.jpg", REFS / f"{name}_front.jpg"], MONSTER + text) for name, size, text in (
    ("armored_gogolaec", (1024, 1152), "A stocky terracotta orange clay golem wearing armor made of dark teal flower pots: a flower pot upside down on the head with a small red toothy flower growing on top, two pots as shoulder pads and arm guards, angry yellow eyes, sharp teeth, short legs, full body. "),
    ("bubulaec", (1152, 1024), "A pink drop-shaped slime blob with a pointed red tip, sitting in its own dark red puddle, no arms and no legs, angry yellow eyes under red brows, a wide sly toothy grin, a lighter pink belly. "),
    ("shmyakalaec", (1024, 1024), "A chubby brown mud creature with a round belly, two big yellowish tusks, angry yellow eyes under a thick dark brow, short arms and legs, an orange flower pot strapped on its back, full body. "),
    ("vyukolaec", (1024, 1152), "An angry orange pumpkin with glowing eyes and green leaves on top, holding a brass horn trumpet as a mouth, sitting on top of a small stone column wrapped with green vines. "),
    ("zhuzhulaec", (1024, 1024), "A small round flying bee creature with yellow and dark purple body, pale blue wings, wearing a square wooden mask with a scary painted face with sharp teeth and red marks, two small antennae. "),
    ("acorn", (1024, 1024), "A living acorn warrior: orange nut body, a big green scaly acorn cap with a small leaf, angry yellow eyes, sharp toothy grin, thin arms holding two spiked brown chestnut fists, short legs, full body. "),
    ("blower", (1024, 1024), "A silly round coral orange bird with a tuft of orange feathers, two big round surprised crossed eyes, a huge round tube beak like a trumpet mouth, tiny white wings, thin short legs. "),
    ("flower_boss", (1152, 1088), "A giant monster flower boss: a closed dark indigo violet flower bud as a head with pointed petals, angry slanted eyes, a toothy grin, a pink crack on the forehead, dark thorny roots and vines spreading on the ground. "),
    ("queen_boss", (1152, 1024), "A giant queen bee boss: a round yellow and teal body with jointed orange and dark blue legs, pale blue wings, wearing a white carved ritual mask with orange eyes and red stripes and a crown of yellow, green and blue feathers. "),
)}

# Боссы и враги уровней 4–10: с утверждённых концептов (docs/design/sketches/bosses), а не со снимков модели
BOSSES = HERE.parents[1] / "docs/design/sketches/bosses"
CONCEPT = ("The character from the concept picture in image 2, same shape, same proportions, same pose, same colors, same face, but fully redrawn as an ink and watercolor drawing. "
           "Ignore the background of image 2 and do not draw the white sticker outline around the character. ")
ITEMS |= {name: ("bestiary", size, {"titan": 4, "frozen_keeper": 2, "old_mushroom": 2}.get(name, 1), [ref], CONCEPT + text) for name, size, ref, text in (
    ("titan", (1024, 1152), BOSSES / "titan_B.png", "A walking round iron furnace: a dark red ball-shaped riveted body with a big round grate door in the belly, bright orange and yellow fire behind the bars, a short chimney on top with one very small puff of grey smoke right above it, the whole puff fits in the picture with empty space above, angry orange eyes, heavy arms and fists of black cracked rock with glowing lava cracks, short legs, full body. "),
    ("frozen_keeper", (1024, 1152), BOSSES / "frozen_keeper_C.png", "An old hermit wrapped in pale teal and grey plaid blankets with a deep hood, a dark face with two pale glowing blue eyes, icicles hanging from the hood and the hem, holding a tall staff with a frosted lantern in one hand and a round shield made of an old wooden door with iron bands and ice in the other, full body. "),
    ("old_mushroom", (1024, 1152), BOSSES / "old_mushroom_A.png", "A giant sleepy old mushroom: a wide purple cap with cream spots and a few tiny red mushrooms growing on it, a thick cream stem as a face with a big nose, bushy brown eyebrows, a long brown root moustache, one eye closed and the other one half open and yellow, stubby root feet, full body. "),
    ("shadow_tiko", (1024, 1152), BOSSES / "shadow_tiko_C.png", "A boy made of faceted black crystal with thin violet edges and violet highlights on the facets, spiky black hair, two angry white eyes with dark pupils, no mouth, a bright scarlet red cape on the shoulders with its edge turning into orange flame, several sharp black crystal shards floating around him, ready to fight, full body. "),
    ("clockwork_golem", (1024, 1152), BOSSES / "golem_A.png", "A clumsy barrel-shaped clockwork robot of teal painted plates with brown rust spots and rivets, a square head with two round glowing orange eyes and a small grille mouth, big blocky fists, short legs, a big golden wind-up key sticking out of its back, full body. "),
    ("void_echo", (1024, 1024), BOSSES / "void_echo_2_B2.png", "A calm big round ball of turquoise and violet mist with one small warm golden light deep in the middle, surrounded by several thin broken grey stone rings crossing at different angles. No face, no eyes, not a planet. "),
    ("echo_shade", (1024, 1152), REFS / "echo_shade.jpg", "Only the big translucent pink boy in the middle, nothing else from the screenshot, no icons, no text. A stocky cartoon boy with a very big round head and short hair, a short shoulder cape, a belt, big mitten-like hands raised, a heavy hammer at his hip, everything painted only in translucent pale pink, magenta and lilac watercolor, dark plum ink contour, simple angry slanted eyes, full body with wide empty margins, both legs dissolve below the knees into soft pink mist. "),
)}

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

# Уровни 2–9: тон по docs/design/STORY.md «Лор: находки»
ITEMS |= {name: ("finds", (1024, 1024), 1, [], THING + text) for name, text in (
    ("find_bottle_letter", "a corked green-blue glass bottle lying diagonally with a rolled paper letter inside, tied with a red thread. "),
    ("find_watering_can", "an old dented teal tin watering can with a long spout, a brass sprinkler rose and a curved handle. "),
    ("find_rubber_boot", "one single yellow rubber rain boot, standing, with a dark green sole and a little mud and water weed on it. "),
    ("find_feather_pen", "a big white goose feather quill pen with a blue tip and a sharpened nib stained with dark ink, lying diagonally. "),
    ("find_whistle", "a small brass pea whistle with a round chamber and a flat mouthpiece, on a short scarlet string with a ring. "),
    ("find_egg_cup", "a small blue ceramic egg cup on a foot with a white stripe, holding one speckled cream egg. "),
    ("find_broken_tongs", "old black iron blacksmith tongs with red wrapped handles, one jaw snapped off and lying next to them. "),
    ("find_amulet_mold", "a thick square clay casting mould block with a round hollow in the shape of an amulet with a diamond in the middle, a few drops of cold metal. "),
    ("find_burnt_glove", "one thick brown leather blacksmith glove with black scorched fingertips and a burn hole in the palm. "),
    ("find_mitten", "one single knitted scarlet red mitten with a white ribbed cuff and a blue stripe, a little snow on it. "),
    ("find_neighbour_book", "a worn closed dark green ledger notebook with a blank label, four tally marks crossed by one line drawn on the cover, a red bookmark ribbon. "),
    ("find_frozen_teapot", "a round blue enamel teapot covered with frost, a cap of ice on the lid and icicles hanging from the spout and the handle. "),
    ("find_mushroom_basket", "a small round wicker basket with a handle, holding three funny mushrooms with red, orange and purple spotted caps. "),
    ("find_firefly_jar", "a glass jar with a brass lid lying upright, several glowing yellow-green fireflies inside, soft warm glow. "),
    ("find_slipper", "one single soft pink house slipper with a white fluffy pompom, seen from the side. "),
    ("find_child_drawing", "a slightly crumpled sheet of paper pinned with a piece of tape, on it a very clumsy drawing made by a five year old child with thick wax crayons: simple stick figures with round heads, dot eyes and line arms, a big one with a red triangle dress on the right, a tiny blue one on the left, between them a turquoise diamond shape, a spiral yellow sun with stick rays, scribbled green grass, wobbly lines going outside the shapes. Not a realistic illustration. "),
    ("find_miner_lamp", "an old iron miner's lantern with a yellow glass, thin iron cage bars and a wire hanging handle, the flame is out. "),
    ("find_miner_diary", "a worn brown leather diary closed with a strap and a brass buckle, a small turquoise crystal lying on top of it. "),
    ("find_toy_horse", "a small wooden toy horse on a green board with four red wheels, red mane and tail, the paint is worn. "),
    ("find_newspaper", "a folded fresh newspaper with a black headline bar, a small blank picture square and columns of wavy ink scribbles instead of words. "),
    ("find_wall_clock", "an old round wooden wall clock with a white face, two black hands, hour dots instead of numbers and a small brass pendulum below. "),
    ("find_music_box", "a small open dark red wooden music box with a brass crank on the side, a tiny pink dancer figure and a brass cylinder inside. "),
    ("find_spring_key", "a big brass wind-up key with two round wing loops and a square socket at the end of the shaft, lying diagonally. "),
    ("find_glasses", "a pair of round brass spectacles with wooden temple arms, one lens has a tiny crack. "),
)}

# Устройство прищепки модель без образца путает: src/bestiary/find_clothespin.png — снимок нашей 3D-модели
ITEMS["find_clothespin"] = ("finds", (1024, 1024), 2, [REFS / "find_clothespin.png"], THING +
                            "the spring clothespin from image 2, exactly the same shape, the same angle and the same construction: two flat wooden halves, jaws closed at the top right, handles spread apart at the bottom left, one round notch between the jaws, "
                            "one small steel coil spring in the middle with a wire arm wrapped over each half. The wood is painted warm shiny gold with honey yellow and orange watercolor shades, the gold paint is worn to bare light wood at the corners and handle ends, the wire is dark steel grey. ")

# Заводной ключ без образца выходит дверным: снимок нашей 3D-модели, как у прищепки
ITEMS["find_spring_key"] = ("finds", (1024, 1024), 1, [REFS / "find_spring_key.png"], THING +
                            "the wind-up key of a clockwork toy from image 2, exactly the same shape and the same angle: two big brass round loops side by side like butterfly wings, a short round brass shaft and a small dark iron square socket at the end. No teeth, not a door key. ")

# Уровни (common/data/levels.gd): один островок-виньетка с самым узнаваемым местом
PLACE = ("One small floating island as a storybook vignette, seen from the front and slightly above, compact clear silhouette, the whole island fits in the picture. "
         "Colors and buildings as in the 3D game screenshot in image 2, but only one island and no interface, no characters. ")
ITEMS |= {name: ("levels", (1152, 1024), seed, [HERE / f"src/levels/{name}.jpg"], PLACE + text) for name, seed, text in (
    ("level_01", 2, "Ruins at dawn: a tall broken archway and low crumbling walls of big white stone blocks overgrown with ivy, lush round green trees, grass with small flowers, rough brown rock below. "),
    ("level_02", 2, "Sunken gardens: a big round turquoise iron glass greenhouse dome with a pointed spire, one crimson round tree, one yellow bush, a stone pillar, teal water around the shore with pink lotus flowers and round lily pads. "),
    ("level_03", 2, "Nest of winds: one gigantic pale white twisted tree on a small round green island, round woven nest platforms sit on its branches on several levels, bright red-orange leaves, a big nest on the very top, hanging rope ladders. "),
)}

# Уровни 4–10: снимков ещё нет, только описание (docs/design/BIOMES.md), без спойлеров
FAR_PLACE = ("One small floating island as a storybook vignette, seen from the front and slightly above, compact clear silhouette, the whole island fits in the picture, "
             "rough rock below. Only one island, no people, no characters. ")
ITEMS |= {name: ("levels", (1152, 1024), 2, [], FAR_PLACE + text) for name, text in (
    ("level_04", "Ash forge: a dark basalt island with a squat stone forge with a tall smoking chimney, a big anvil and hammer, glowing orange lava streams falling from the edge, grey ash. "),
    ("level_05", "Frozen spires: a snowy island with tall sharp blue ice spires and a half buried little stone gate, long icicles hanging from the rock below, blowing snow. "),
    ("level_06", "Mushroom forest: a damp mossy island covered with huge purple, orange and teal mushrooms with spotted caps, curly roots, tiny glowing fireflies. "),
    ("level_07", "Crystal caves: a rocky island with a dark cave mouth, big turquoise and violet crystal clusters, an old wooden mine cart on short rails and a pickaxe. "),
    ("level_08", "Ghost town: a pale grey-blue island with a few crooked empty houses with dark windows and open doors, an empty swing, a hanging shop sign, a thin mist. "),
    ("level_09", "Clockwork graveyard: a rusty island piled with broken old machines, huge gears, coiled springs, detached mechanical arms and steam pipes. "),
    ("level_10", "The core: a dark stone island holding one gigantic ancient heart-shaped machine of bronze rings and gears with a soft turquoise light inside, broken stone arches around. "),
)}

# Значки ударов с воздуха: по одному на оружие, из них же кружки на экране (tools/gen_air_icons.py)
SIGN = "One bold simple game icon, very clear readable silhouette, few details, strictly vertical composition, strong movement straight down. "
ITEMS |= {name: ("shop", (1024, 1024), seed, [], SIGN + text) for name, seed, text in (
    ("air_fists", 2, "A big clenched brown fist punching straight down from above, knuckles at the bottom hitting the ground, the short wrist at the top; at the bottom the ground bursts into large sharp grey stone shards flying out to both sides, orange glowing cracks. "),
    ("air_sword", 2, "An old short steel sword plunging straight down, the blade points down and its tip is stuck in the ground, the handle with a simple cross guard and one turquoise crystal in the pommel at the top; a sharp turquoise star-shaped flash and a few stone shards at the tip. "),
    ("air_yarn", 2, "One big round ball of turquoise wool yarn hitting the ground, six thick loose turquoise threads shoot out from it to the left and right in wide arcs, each thread ends in a small loop, short speed lines above the ball. "),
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
