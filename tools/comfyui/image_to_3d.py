"""3D-форма из картинки: Hunyuan3D 2.1 в локальном ComfyUI (модель — models/checkpoints/hunyuan_3d_v2.1.safetensors).
  python tools/comfyui/image_to_3d.py картинка.png форма.glb [--seed 1] [--octree 256]
Картинка: один предмет целиком на белом фоне, лучше в три четверти. Выходит плотная сетка без развёртки и цвета."""
import argparse
import json
import time
import urllib.parse
import urllib.request

from comfy_client import URL, _post, upload

ap = argparse.ArgumentParser()
ap.add_argument("pairs", nargs="+", help="картинка форма [картинка форма ...]")
ap.add_argument("--seed", type=int, default=1)
ap.add_argument("--steps", type=int, default=30)
ap.add_argument("--octree", type=int, default=256)
a = ap.parse_args()
jobs = []
for image, out in zip(a.pairs[::2], a.pairs[1::2]):
    g = {
        "ckpt": {"class_type": "ImageOnlyCheckpointLoader", "inputs": {"ckpt_name": "hunyuan_3d_v2.1.safetensors"}},
        "img": {"class_type": "LoadImage", "inputs": {"image": upload(image)}},
        # фон и тень долой: из тени под предметом выходит подставка
        "bgm": {"class_type": "LoadBackgroundRemovalModel", "inputs": {"bg_removal_name": "birefnet.safetensors"}},
        "cut": {"class_type": "RemoveBackground", "inputs": {"image": ["img", 0], "bg_removal_model": ["bgm", 0]}},
        "white": {"class_type": "EmptyImage", "inputs": {"width": 1024, "height": 1024, "batch_size": 1, "color": 16777215}},
        "clean": {"class_type": "ImageCompositeMasked", "inputs": {"destination": ["white", 0], "source": ["img", 0], "x": 0, "y": 0, "resize_source": True, "mask": ["cut", 0]}},
        "shot": {"class_type": "PreviewImage", "inputs": {"images": ["clean", 0]}},
        "see": {"class_type": "CLIPVisionEncode", "inputs": {"clip_vision": ["ckpt", 1], "image": ["clean", 0], "crop": "center"}},
        "cond": {"class_type": "Hunyuan3Dv2Conditioning", "inputs": {"clip_vision_output": ["see", 0]}},
        "flow": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["ckpt", 0], "shift": 1.0}},
        "lat": {"class_type": "EmptyLatentHunyuan3Dv2", "inputs": {"resolution": 4096, "batch_size": 1}},
        "run": {"class_type": "KSampler", "inputs": {"model": ["flow", 0], "positive": ["cond", 0], "negative": ["cond", 1], "latent_image": ["lat", 0],
                                                      "seed": a.seed, "steps": a.steps, "cfg": 5.0, "sampler_name": "euler", "scheduler": "normal", "denoise": 1.0}},
        "vox": {"class_type": "VAEDecodeHunyuan3D", "inputs": {"samples": ["run", 0], "vae": ["ckpt", 2], "num_chunks": 8000, "octree_resolution": a.octree}},
        "mesh": {"class_type": "VoxelToMesh", "inputs": {"voxel": ["vox", 0], "algorithm": "surface net", "threshold": 0.6}},
        "save": {"class_type": "SaveGLB", "inputs": {"mesh": ["mesh", 0], "filename_prefix": "zelda_3d/shape"}},
    }
    jobs.append((_post("/prompt", json.dumps({"prompt": g}).encode())["prompt_id"], out))
for pid, out in jobs:
    t = time.time()
    while True:
        h = json.load(urllib.request.urlopen(f"{URL}/history/{pid}", timeout=30)).get(pid)
        if h:
            break
        time.sleep(1)
    if h["status"]["status_str"] != "success":
        raise SystemExit(json.dumps(h["status"], ensure_ascii=False)[:2000])
    for node, name in (("shot", out + ".png"), ("save", out)):
        f = next(iter(h["outputs"][node].values()))[0]
        q = urllib.parse.urlencode({k: f[k] for k in ("filename", "subfolder", "type")})
        open(name, "wb").write(urllib.request.urlopen(f"{URL}/view?{q}", timeout=60).read())
    print(out, "%.0fs" % (time.time() - t), flush=True)
