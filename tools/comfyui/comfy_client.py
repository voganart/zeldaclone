"""Клиент локального ComfyUI: Flux 2 Klein 9B, текст и до 4 картинок-референсов.

Пример:
  python comfy_client.py "промпт" out.png --size 2048x1152 --seed 7 --ref a.png --ref b.png
  python comfy_client.py --jobs jobs.json      много картинок сразу, вшестеро быстрее: модели не перечитываются с диска
jobs.json — список {"prompt", "out", "size": "1024x1024", "seed": 1, "steps": 6, "ref": ["a.png"], "lora": 0}.
ComfyUI для этого запускать с --cache-lru 200.

workflow_*.json — готовые графы (API-формат): перетащить в окно ComfyUI. Их референсы лежат в src/ и в ComfyUI/input/zelda_ui/.
ui_kit.py, make_seamless.py, moss_patch.py запускать Python 3.12, на котором стоит ComfyUI (нужен scipy).
"""
import argparse, copy, json, sys, time, urllib.parse, urllib.request, uuid
from pathlib import Path

URL = "http://127.0.0.1:8188"
SUBFOLDER = "zelda_ui"


def _post(path, data, ctype="application/json"):
    req = urllib.request.Request(URL + path, data=data, headers={"Content-Type": ctype})
    try:
        return json.load(urllib.request.urlopen(req, timeout=60))
    except urllib.error.HTTPError as e:
        raise SystemExit(e.read().decode("utf8", "replace")[:3000])


def upload(path):
    path = Path(path)
    b = uuid.uuid4().hex
    head = "".join(
        f'--{b}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'
        for k, v in (("subfolder", SUBFOLDER), ("overwrite", "true"), ("type", "input"))
    )
    head += f'--{b}\r\nContent-Disposition: form-data; name="image"; filename="{path.name}"\r\nContent-Type: image/png\r\n\r\n'
    r = _post("/upload/image", head.encode() + path.read_bytes() + f"\r\n--{b}--\r\n".encode(),
              f"multipart/form-data; boundary={b}")
    return f"{r['subfolder']}/{r['name']}"


def graph(prompt, w, h, seed, steps=6, refs=(), lora=0.0, mask=None, base=None, upscale=False, prefix="zelda_ui/img"):
    """refs/base/mask — имена уже загруженных картинок. base+mask = дорисовка по белой маске."""
    g = {
        "unet": {"class_type": "UNETLoader", "inputs": {"unet_name": "flux-2-klein-9b-fp8.safetensors", "weight_dtype": "default"}},
        "clip": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen_3_8b_fp8mixed.safetensors", "type": "flux2", "device": "default"}},
        "vae": {"class_type": "VAELoader", "inputs": {"vae_name": "flux2-vae.safetensors"}},
        "pos": {"class_type": "CLIPTextEncode", "inputs": {"text": prompt, "clip": ["clip", 0]}},
        "neg": {"class_type": "ConditioningZeroOut", "inputs": {"conditioning": ["pos", 0]}},
    }
    model, pos, neg = ["unet", 0], ["pos", 0], ["neg", 0]
    if lora:
        g["lora"] = {"class_type": "LoraLoaderModelOnly", "inputs": {"model": model, "lora_name": "flux2klein9b_3DRender_Redmond.safetensors", "strength_model": lora}}
        model = ["lora", 0]
    for i, name in enumerate(refs):
        g[f"ref{i}"] = {"class_type": "LoadImage", "inputs": {"image": name}}
        g[f"enc{i}"] = {"class_type": "VAEEncode", "inputs": {"pixels": [f"ref{i}", 0], "vae": ["vae", 0]}}
        g[f"rp{i}"] = {"class_type": "ReferenceLatent", "inputs": {"conditioning": pos, "latent": [f"enc{i}", 0]}}
        g[f"rn{i}"] = {"class_type": "ReferenceLatent", "inputs": {"conditioning": neg, "latent": [f"enc{i}", 0]}}
        pos, neg = [f"rp{i}", 0], [f"rn{i}", 0]
    if base:
        g["base"] = {"class_type": "LoadImage", "inputs": {"image": base}}
        g["benc"] = {"class_type": "VAEEncode", "inputs": {"pixels": ["base", 0], "vae": ["vae", 0]}}
        g["mask"] = {"class_type": "LoadImageMask", "inputs": {"image": mask, "channel": "red"}}
        g["latent"] = {"class_type": "SetLatentNoiseMask", "inputs": {"samples": ["benc", 0], "mask": ["mask", 0]}}
    else:
        g["latent"] = {"class_type": "EmptyFlux2LatentImage", "inputs": {"width": w, "height": h, "batch_size": 1}}
    g.update({
        "noise": {"class_type": "RandomNoise", "inputs": {"noise_seed": seed}},
        "smp": {"class_type": "KSamplerSelect", "inputs": {"sampler_name": "euler"}},
        "sig": {"class_type": "Flux2Scheduler", "inputs": {"steps": steps, "width": w, "height": h}},
        "cfg": {"class_type": "CFGGuider", "inputs": {"model": model, "positive": pos, "negative": neg, "cfg": 1.0}},
        "run": {"class_type": "SamplerCustomAdvanced", "inputs": {"noise": ["noise", 0], "guider": ["cfg", 0], "sampler": ["smp", 0], "sigmas": ["sig", 0], "latent_image": ["latent", 0]}},
        "dec": {"class_type": "VAEDecode", "inputs": {"samples": ["run", 0], "vae": ["vae", 0]}},
    })
    out = ["dec", 0]
    if upscale:
        g["upm"] = {"class_type": "UpscaleModelLoader", "inputs": {"model_name": "4x-UltraSharp.pth"}}
        g["up"] = {"class_type": "ImageUpscaleWithModel", "inputs": {"upscale_model": ["upm", 0], "image": out}}
        out = ["up", 0]
    g["save"] = {"class_type": "SaveImage", "inputs": {"images": out, "filename_prefix": prefix}}
    return g


def run(g, out, keep=False, timeout=900):
    """keep=False — результат через temp ComfyUI, папка output не засоряется."""
    g = copy.deepcopy(g)
    if not keep:
        g["save"] = {"class_type": "PreviewImage", "inputs": {"images": g["save"]["inputs"]["images"]}}
    pid = _post("/prompt", json.dumps({"prompt": g, "client_id": "zelda-ui"}).encode())["prompt_id"]
    t = time.time()
    while time.time() - t < timeout:
        h = json.load(urllib.request.urlopen(f"{URL}/history/{pid}", timeout=30))
        if pid in h:
            st = h[pid]["status"]
            if st["status_str"] != "success":
                raise SystemExit(json.dumps(st["messages"][-1], ensure_ascii=False)[:2000])
            im = h[pid]["outputs"]["save"]["images"][0]
            q = urllib.parse.urlencode({k: im[k] for k in ("filename", "subfolder", "type")})
            Path(out).write_bytes(urllib.request.urlopen(f"{URL}/view?{q}", timeout=60).read())
            print(out, f"{time.time() - t:.0f}s", flush=True)
            return out
        time.sleep(1)
    raise SystemExit("timeout " + pid)


def run_jobs(jobs):
    """Сначала все тексты одним заходом (ответы остаются в кэше), потом рисование подряд."""
    warm = {"clip": graph("", 64, 64, 1)["clip"]}
    for i, text in enumerate(dict.fromkeys(j["prompt"] for j in jobs)):
        warm[f"pos{i}"] = {"class_type": "CLIPTextEncode", "inputs": {"text": text, "clip": ["clip", 0]}}
        warm[f"see{i}"] = {"class_type": "PreviewAny", "inputs": {"source": [f"pos{i}", 0]}}
    pid = _post("/prompt", json.dumps({"prompt": warm, "client_id": "zelda-ui"}).encode())["prompt_id"]
    while pid not in json.load(urllib.request.urlopen(f"{URL}/history/{pid}", timeout=30)):
        time.sleep(1)
    names = {r: upload(r) for r in dict.fromkeys(r for j in jobs for r in j.get("ref", []))}
    for j in jobs:
        w, h = map(int, j.get("size", "1024x1024").split("x"))
        run(graph(j["prompt"], w, h, j.get("seed", 1), j.get("steps", 6), [names[r] for r in j.get("ref", [])], j.get("lora", 0.0)), j["out"], timeout=1800)


if __name__ == "__main__":
    if sys.argv[1:2] == ["--jobs"]:
        run_jobs(json.loads(Path(sys.argv[2]).read_text(encoding="utf8")))
        raise SystemExit
    a = argparse.ArgumentParser()
    a.add_argument("prompt"); a.add_argument("out")
    a.add_argument("--size", default="1024x1024"); a.add_argument("--seed", type=int, default=1)
    a.add_argument("--steps", type=int, default=6); a.add_argument("--ref", action="append", default=[])
    a.add_argument("--lora", type=float, default=0.0); a.add_argument("--upscale", action="store_true")
    a.add_argument("--base"); a.add_argument("--mask"); a.add_argument("--json", help="сохранить граф и не запускать")
    a.add_argument("-n", type=int, default=1, help="сколько вариантов (seed, seed+1, ...)")
    o = a.parse_args()
    w, h = map(int, o.size.split("x"))
    refs = [upload(r) for r in o.ref]
    base, mask = (upload(o.base), upload(o.mask)) if o.base else (None, None)
    for i in range(o.n):
        g = graph(o.prompt, w, h, o.seed + i, o.steps, refs, o.lora, mask, base, o.upscale)
        if o.json:
            Path(o.json).write_text(json.dumps(g, indent=2, ensure_ascii=False), encoding="utf8"); break
        p = Path(o.out)
        run(g, p if o.n == 1 else p.with_name(f"{p.stem}_{o.seed + i}{p.suffix}"))
