"""Генерация исходников для макетов UI (локальный ComfyUI, Flux 2 Klein).
  python gen.py <папка> [имя ...]   — без имён генерирует всё; имя@seed — другой seed
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import comfy_client as cc

INK = ("loose sumi ink brush drawing with transparent watercolor washes, visible pigment blooms and dry brush edges, hand painted "
       "by a skilled children's book illustrator, isolated in the center on a pure flat white background, no shadow, no text, no letters, no frame")
OBJ = ("stylized hand-painted 3D game prop, chunky simple low-poly forms with crisp chamfered facets, aged brass with verdigris patina "
       "and pale ivory stone, soft studio light from the top left, matte, isolated in the center on a pure flat black background, "
       "straight front view, no text, no letters")

P = {
 # B — тушь и акварель
 "b_heart": ("1024x1024", "A single simple heart shape, warm vermilion red watercolor with one loose dark indigo ink brush contour, " + INK),
 "b_crystal": ("1024x1024", "A single tall diamond shaped memory crystal, cyan and turquoise watercolor, a few dark indigo ink brush lines for the facets, " + INK),
 "b_moves": ("1536x1024", "Four small separate ink brush figures of the same little boy with a short dark hair bun and a red scarf, arranged in a clean 2x2 grid with wide white gaps: "
             "top left - the boy curled into a tight ball doing a forward roll; top right - the boy leaping high with both arms up; bottom left - the boy dashing horizontally through the air to the right with streaking lines behind; "
             "bottom right - the boy diving straight down with fist first and impact lines below. Bold simple silhouettes, " + INK),
 "b_weapons": ("1536x1024", "Two separate objects side by side with a wide white gap: a short simple wooden-hilted sword pointing up diagonally, and a heavy stone mace with a rounded stone head, " + INK),
 "b_sunmoon": ("1536x1024", "Two separate round emblems side by side with a wide white gap: a friendly golden ochre sun disc with short brush rays, and a deep indigo crescent moon, " + INK),
 "b_paper": ("1920x1080", "Top-down scan of an open blank handmade sketchbook spread, two empty warm cream watercolor paper pages, soft center fold, gently deckled worn page edges, faint paper grain, "
             "a few very faint pale turquoise watercolor stains in the far corners, evenly lit, completely blank pages, no text, no drawings, surrounded by pure flat black background"),
 "b_merchant": ("1024x1280", "A tall mysterious hooded merchant in long layered ragged robes, his face fully hidden by a mask assembled from broken machine scraps and gears, holding a small glowing cyan diamond crystal in his long hand, "
                "calm and enigmatic, full body, " + INK),
 "b_goods": ("1536x1024", "Six separate small objects in a clean 3x2 grid with wide white gaps: top row - a red heart in a glass jar, a clenched leather glove fist, a coiled feather with blue wind swirl; "
             "bottom row - a heavy stone mace, a glowing orange cracked stone, three crossed short sword strokes, " + INK),
 "b_stroke": ("1536x640", "One single long horizontal dry brush stroke of dark indigo black sumi ink, thick, opaque in the middle, ragged dry bristle ends, on a pure flat white background, nothing else"),
 "b_blot": ("1024x1024", "One single round solid blot of dark indigo black sumi ink, almost a full circle painted in one swirl of a wide brush, opaque, slightly ragged dry edges, on a pure flat white background, nothing else"),
 "b_vabo": ("1024x1024", "A single flat rhombus kite shape like the diamond suit of playing cards, taller than wide, divided into four triangular facets, pale cyan and turquoise watercolor, a few loose dark indigo ink brush lines, " + INK),
 "b_sun": ("1024x1024", "A plain golden ochre sun disc without a face, eight short tapered brush rays around it, " + INK),
 "b_mace": ("1024x1024", "A medieval war club: a long straight wooden handle wrapped in leather with a big round grey stone ball bound with rope at its upper end, placed diagonally pointing to the top right, " + INK),
 "b_stone": ("1024x1024", "A single faceted dark basalt stone with glowing orange-red cracks and one thin orange shockwave ring around it, " + INK),
 "b_trader": ("1024x1280", "Storybook character: a very tall kind but enigmatic wandering trader, a long pointed hood and layered patchwork cloak in muted teal, ochre and grey, face hidden behind a round friendly mask pieced together from brass gears and driftwood, "
              "a huge backpack hung with lanterns and trinkets, offering a small glowing cyan rhombus crystal on an open palm, full body, simple rounded shapes, " + INK),
 # C — механизм
 "c_amulet": ("1024x1024", "A round ancient guardian amulet the size of a pocket astrolabe: a wide thick outer ring of aged brass with small notches, a thin inner ring of pale ivory stone, a large empty perfectly circular flat dark slate recess in the middle, "
              "perfectly symmetrical and perfectly circular, " + OBJ),
 "c_socket": ("1024x1024", "A small round socket: one simple thin aged brass ring around an empty flat dark slate disc, perfectly circular, " + OBJ),
 "c_dial": ("1024x1024", "A flat round enamel sky disc seen straight from the front: the upper half is a warm pale day sky with a simple golden sun, the lower half is a deep indigo night sky with a silver crescent moon and a few tiny stars, "
            "smooth transition of sunset orange at both sides, simple bold inlaid enamel shapes with thin brass lines, perfectly circular, isolated on a pure flat black background, no text"),
 "c_heart": ("1024x1024", "A single bright luminous scarlet red glass heart gem glowing softly from inside, clean saturated color, six large simple flat facets, in a thin polished brass setting, " + OBJ),
 "c_crystal": ("1024x1024", "A single flat rhombus kite shaped gem like the diamond suit of playing cards, taller than wide, clean bright glowing translucent cyan glass, exactly four large flat triangular facets, no metal, no rust, stylized low-poly game item, isolated in the center on a pure flat black background, straight front view, no text"),
 "c_sword": ("1024x1024", "A single short adventurer sword with a pale steel blade and a brass guard, placed diagonally pointing to the top right, " + OBJ),
 "c_mechanism": ("1280x1280", "A large flat round ancient stone wheel lying flat and photographed exactly from above, orthographic top view without any perspective: pale ivory stone blocks form a wide ring, a thin aged brass band is inlaid in it, "
                 "eight shallow flat round dark slate discs with thin brass rims are inlaid flush in the ring at exactly equal spacing, eight thin straight brass spokes, one big flat empty dark slate disc in the center, small patches of green moss on the stone, "
                 "perfect radial symmetry, " + OBJ),
 "c_slate": ("1920x1080", "Seamless flat wall of very dark blue-green slate stone, extremely subtle low contrast hand painted texture, faint engraved thin concentric circle lines, evenly lit, no objects, no text"),
 "c_merchant": ("1024x1280", "A tall mysterious merchant in long layered ragged dark teal robes and a deep hood, face fully hidden by a mask assembled from broken brass machine scraps, long fingers holding a small glowing cyan diamond crystal, "
                "stylized hand-painted low-poly 3D game character, chunky simple shapes, waist up, soft warm rim light, isolated on a pure flat black background, no text"),
 # A — чистый воздух
 "a_crystal": ("1024x1280", "One big tall diamond shaped crystal floating in the air, clean flat shaded low-poly facets in pale cyan, white and turquoise, inside the translucent crystal a tiny floating island with a small cottage and one tree is visible like a memory, "
               "a few tiny crystal shards floating around it, minimal elegant, isolated on a pure flat black background, no text"),
}

if __name__ == "__main__":
    out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
    for a in sys.argv[2:] or P:
        n, _, s = a.partition("@")
        size, prompt = P[n]
        w, h = (int(v) // 16 * 16 for v in size.split("x"))
        cc.run(cc.graph(prompt, w, h, int(s or 7), 6), out / f"{n}{'_' + s if s else ''}.png")
