"""Знаки, перерисованные по листу glyph_sheet.png, увеличение скриншотов и вырезание фона.
  python edit.py glyphs <лист.png> <папка>
  python edit.py up <скрин.png> <out.png>
  python edit.py matte <in.png> <out.png>      (BiRefNet)
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import comfy_client as cc
from PIL import Image

LAYOUT = "Keep exactly the same six symbols, the same shapes, the same positions and the same 3x2 layout as in the reference image. "


def up(src, out):
    n = cc.upload(src)
    cc.run({"img": {"class_type": "LoadImage", "inputs": {"image": n}},
            "m": {"class_type": "UpscaleModelLoader", "inputs": {"model_name": "4x-UltraSharp.pth"}},
            "u": {"class_type": "ImageUpscaleWithModel", "inputs": {"upscale_model": ["m", 0], "image": ["img", 0]}},
            "save": {"class_type": "SaveImage", "inputs": {"images": ["u", 0], "filename_prefix": "x"}}}, out)
    Image.open(out).convert("RGB").resize((1920, 1080), Image.LANCZOS).save(out)


def night(src, out):
    """Ночной кадр полигона: старый HUD в углах дорисован, остальное не тронуто."""
    from PIL import ImageDraw, ImageFilter
    im = Image.open(src).convert("RGB").resize((1920, 1080), Image.LANCZOS).crop((0, 0, 1920, 1072))
    m = Image.new("L", im.size, 0); d = ImageDraw.Draw(m)
    for b in ((30, 85, 320, 290), (1560, 10, 1919, 270), (940, 910, 1919, 1071)):
        d.rectangle(b, fill=255)
    p = Path(out).parent; im.save(p / "n_base.png"); m.convert("RGB").save(p / "n_mask.png")
    cc.run(cc.graph("stylized toon game scene at deep blue night, dark stone wall maze on grass, dark indigo cloudy sky, continue the walls, the ground and the sky naturally, no interface, no icons, no text",
                    1920, 1072, 11, 8, base=cc.upload(p / "n_base.png"), mask=cc.upload(p / "n_mask.png")), p / "n_fill.png")
    im.paste(Image.open(p / "n_fill.png").convert("RGB").resize(im.size), mask=m.filter(ImageFilter.GaussianBlur(10)))
    im = im.resize((1920, 1080), Image.LANCZOS); im.save(p / "n_raw.png"); night_fix(src, out)


def night_fix(src, out):
    """Небо в углах — плавное заполнение от краёв, низ — темнее, под общий свет."""
    import numpy as np
    from PIL import ImageDraw, ImageFilter
    old = Image.open(src).convert("RGB").resize((1920, 1080), Image.LANCZOS)
    small = np.asarray(old.resize((480, 270), Image.BOX), float); m = np.zeros((270, 480), bool)
    m[20:74, 6:80] = 1; m[0:70, 388:480] = 1
    f = small.copy(); f[m] = small[~m][:480 * 40].mean(0)
    for _ in range(6000):
        q = np.pad(f, ((1, 1), (1, 1), (0, 0)), "edge")
        f[m] = ((q[:-2, 1:-1] + q[2:, 1:-1] + q[1:-1, :-2] + q[1:-1, 2:]) / 4)[m]
    sky = Image.fromarray(f.clip(0, 255).astype("uint8")).resize((1920, 1080), Image.BICUBIC)
    mk = Image.fromarray((m * 255).astype("uint8")).resize((1920, 1080)).filter(ImageFilter.GaussianBlur(5))
    raw = Image.open(Path(out).parent / "n_raw.png"); res = old.copy()
    lo = Image.new("L", res.size, 0); ImageDraw.Draw(lo).rectangle((940, 915, 1920, 1080), fill=255)
    res.paste(raw.point(lambda v: v * .62), mask=lo.filter(ImageFilter.GaussianBlur(14)))
    res.paste(sky, mask=mk); res.save(out)


def matte(src, out):
    n = cc.upload(src)
    tmp = Path(out).with_suffix(".mask.png")
    cc.run({"img": {"class_type": "LoadImage", "inputs": {"image": n}},
            "m": {"class_type": "LoadBackgroundRemovalModel", "inputs": {"bg_removal_name": "birefnet.safetensors"}},
            "r": {"class_type": "RemoveBackground", "inputs": {"bg_removal_model": ["m", 0], "image": ["img", 0]}},
            "i": {"class_type": "MaskToImage", "inputs": {"mask": ["r", 0]}},
            "save": {"class_type": "SaveImage", "inputs": {"images": ["i", 0], "filename_prefix": "x"}}}, tmp)
    im = Image.open(src).convert("RGB"); im.putalpha(Image.open(tmp).convert("L").resize(im.size)); im.save(out); tmp.unlink()


if __name__ == "__main__":
    k, a, b = sys.argv[1:4]
    if k == "glyphs":
        r = [cc.upload(a)]
        cc.run(cc.graph(LAYOUT + "Redraw every symbol as an expressive black sumi ink brush stroke calligraphy: strokes swell and taper, dry bristle texture at the ends, confident hand, "
                        "pure black ink on a pure flat white background, no text", 1536, 1024, 5, 6, r), Path(b) / "b_glyphs.png")
        cc.run(cc.graph(LAYOUT + "Turn every symbol into a chunky chamfered relief cast from pale polished brass, crisp facets, soft light from the top left, on a pure flat black background, no text",
                        1536, 1024, 5, 6, r), Path(b) / "c_glyphs.png")
    else:
        globals()[k](a, b)
