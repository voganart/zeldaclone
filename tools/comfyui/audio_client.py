"""Звук и музыка в локальном ComfyUI: Stable Audio 3 small (sfx и music).

  python audio_client.py sfx "wooden crate smashed" out.wav --seconds 2 --seed 1
  python audio_client.py music "gentle flute, guitar" out.wav --seconds 32 --ref theme.wav --denoise 0.7

--ref: перепев готовой записи. Меньше denoise — ближе к оригиналу.
"""
import argparse, json, time, urllib.parse, urllib.request, uuid
from pathlib import Path

from comfy_client import URL, _post

NEGATIVE = "low quality, distorted, clipping, noise, hiss, vocals, singing, speech"


def upload(path):
    path, b = Path(path), uuid.uuid4().hex
    head = "".join(f'--{b}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n' for k, v in (("overwrite", "true"), ("type", "input")))
    head += f'--{b}\r\nContent-Disposition: form-data; name="image"; filename="zelda_{path.name}"\r\nContent-Type: audio/wav\r\n\r\n'
    return _post("/upload/image", head.encode() + path.read_bytes() + f"\r\n--{b}--\r\n".encode(), f"multipart/form-data; boundary={b}")["name"]


def graph(kind, prompt, seconds, seed, ref=None, denoise=1.0, steps=8, cfg=1.0, sampler="lcm"):
    g = {
        "ckpt": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": f"stable_audio_3_small_{kind}.safetensors"}},
        "clip": {"class_type": "CLIPLoader", "inputs": {"clip_name": "t5gemma_b_b_ul2.safetensors", "type": "stable_audio", "device": "default"}},
        "pos": {"class_type": "CLIPTextEncode", "inputs": {"text": prompt, "clip": ["clip", 0]}},
        "neg": {"class_type": "CLIPTextEncode", "inputs": {"text": NEGATIVE, "clip": ["clip", 0]}},
        "cond": {"class_type": "ConditioningStableAudio", "inputs": {"positive": ["pos", 0], "negative": ["neg", 0], "seconds_start": 0.0, "seconds_total": seconds}},
        "latent": {"class_type": "EmptyLatentAudio", "inputs": {"seconds": seconds, "batch_size": 1}},
        "ks": {"class_type": "KSampler", "inputs": {"model": ["ckpt", 0], "positive": ["cond", 0], "negative": ["cond", 1], "latent_image": ["latent", 0],
               "seed": seed, "steps": steps, "cfg": cfg, "sampler_name": sampler, "scheduler": "simple", "denoise": denoise}},
        "dec": {"class_type": "VAEDecodeAudio", "inputs": {"samples": ["ks", 0], "vae": ["ckpt", 2]}},
        "save": {"class_type": "SaveAudio", "inputs": {"audio": ["dec", 0], "filename_prefix": "zelda_audio/a"}},
    }
    if ref:
        g["load"] = {"class_type": "LoadAudio", "inputs": {"audio": ref}}
        g["latent"] = {"class_type": "VAEEncodeAudio", "inputs": {"audio": ["load", 0], "vae": ["ckpt", 2]}}
    return g


def run(g, out):
    pid = _post("/prompt", json.dumps({"prompt": g}).encode())["prompt_id"]
    while True:
        h = json.load(urllib.request.urlopen(f"{URL}/history/{pid}"))
        if pid in h:
            break
        time.sleep(0.5)
    if h[pid]["status"]["status_str"] != "success":
        raise SystemExit(json.dumps(h[pid]["status"])[:2000])
    a = h[pid]["outputs"]["save"]["audio"][0]
    data = urllib.request.urlopen(f"{URL}/view?" + urllib.parse.urlencode({k: a[k] for k in ("filename", "subfolder", "type")})).read()
    Path(out).write_bytes(data)


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("kind", choices=("sfx", "music")); p.add_argument("prompt"); p.add_argument("out")
    p.add_argument("--seconds", type=float, default=4); p.add_argument("--seed", type=int, default=1)
    p.add_argument("--ref"); p.add_argument("--denoise", type=float, default=1.0)
    p.add_argument("--steps", type=int, default=8); p.add_argument("--cfg", type=float, default=1.0); p.add_argument("--sampler", default="lcm")
    a = p.parse_args()
    run(graph(a.kind, a.prompt, a.seconds, a.seed, upload(a.ref) if a.ref else None, a.denoise, a.steps, a.cfg, a.sampler), a.out)
