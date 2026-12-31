"""Иконка молота для дневника: рендер модели на том же круге, что у остальных способностей.
Запуск: python tools/gen_hammer_icon.py (Blender вызывает сам)"""
import math
import os
import subprocess
import sys
import tempfile

BLENDER = "C:/Program Files/Blender Foundation/Blender 4.5/blender.exe"
MODEL = "assets/models/characters/hammer/Hammer.glb"
PALETTE = "assets/_master/MasterTexture_v2.png"
D = "assets/ui/diary/"
N, K = 216, 4


def render(out):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(MODEL))
    ob = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    ob.rotation_mode = "XYZ"
    ob.rotation_euler = (math.radians(12), math.radians(42), math.radians(-14))
    for m in ob.data.materials:
        m.use_nodes = True
        tree = m.node_tree
        tree.nodes.clear()
        end, glow = tree.nodes.new("ShaderNodeOutputMaterial"), tree.nodes.new("ShaderNodeEmission")
        tree.links.new(glow.outputs[0], end.inputs[0])
        if "Crystal" in m.name:
            glow.inputs[0].default_value = (0.12, 0.75, 1.0, 1)
            continue
        paint = tree.nodes.new("ShaderNodeTexImage")
        paint.image = bpy.data.images.load(os.path.abspath(PALETTE))
        shade, lit = tree.nodes.new("ShaderNodeBsdfDiffuse"), tree.nodes.new("ShaderNodeShaderToRGB")
        ramp, mix = tree.nodes.new("ShaderNodeValToRGB"), tree.nodes.new("ShaderNodeMixRGB")
        ramp.color_ramp.interpolation = "CONSTANT"
        ramp.color_ramp.elements[0].color = (0.42, 0.42, 0.5, 1)
        ramp.color_ramp.elements[1].position, ramp.color_ramp.elements[1].color = 0.35, (1, 1, 1, 1)
        mix.blend_type, mix.inputs[0].default_value = "MULTIPLY", 1.0
        tree.links.new(shade.outputs[0], lit.inputs[0])
        tree.links.new(lit.outputs[0], ramp.inputs[0])
        tree.links.new(paint.outputs[0], mix.inputs[1])
        tree.links.new(ramp.outputs[0], mix.inputs[2])
        tree.links.new(mix.outputs[0], glow.inputs[0])
    scene = bpy.context.scene
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy, sun.rotation_euler = 3.0, (math.radians(50), math.radians(-25), 0)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 1.42
    cam.rotation_euler = (math.radians(90), 0, 0)
    scene.collection.objects.link(sun)
    scene.collection.objects.link(cam)
    bpy.context.view_layer.update()
    points = [ob.matrix_world @ v.co for v in ob.data.vertices]
    middle = [(min(p[i] for p in points) + max(p[i] for p in points)) / 2 for i in range(3)]
    cam.location = (middle[0], -6, middle[2])
    scene.camera = cam
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = scene.render.resolution_y = 152 * K
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)


def compose(raw):
    import numpy as np
    from PIL import Image, ImageFilter
    # Круг берём у двойного прыжка: светлый знак закрашиваем цветом круга
    card = np.asarray(Image.open(D + "double_jump.png").convert("RGBA")).astype(float)
    bright = card[..., :3].max(-1) > 82
    grow = np.asarray(Image.fromarray(bright).convert("L").filter(ImageFilter.MaxFilter(9))) > 0
    inside = np.hypot(*(np.mgrid[:N, :N] - N / 2)) < 78
    fill = grow & inside
    card[fill] = np.median(card[inside & ~grow], axis=0)
    soft = np.asarray(Image.fromarray(card.astype("uint8")).filter(ImageFilter.GaussianBlur(3)))
    card[fill] = soft[fill]
    out = Image.fromarray(card.astype("uint8")).resize((N * K, N * K), Image.LANCZOS)
    pic = Image.open(raw).convert("RGBA")
    layer = Image.new("RGBA", out.size)
    layer.paste(pic, ((out.width - pic.width) // 2, (out.height - pic.height) // 2))
    rim = layer.getchannel("A").filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.GaussianBlur(1.5))
    out.paste((226, 218, 202, 255), mask=rim)
    out.alpha_composite(layer)
    out.resize((N, N), Image.LANCZOS).save(D + "hammer.png")


if "--render" in sys.argv:
    render(sys.argv[-1])
else:
    raw = os.path.join(tempfile.gettempdir(), "hammer_icon.png")
    subprocess.run([BLENDER, "-b", "--factory-startup", "-P", __file__, "--", "--render", raw], check=True, stdout=subprocess.DEVNULL)
    compose(raw)
    os.remove(raw)
