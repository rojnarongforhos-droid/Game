#!/usr/bin/env python3
"""Turn raw Blender renders (tools/blender/*.py) into the game's sprite files.

  python3 postprocess.py <renders_dir> <out_dir> units [name ...]
  python3 postprocess.py <renders_dir> <out_dir> buildings|props|maps

Raw renders are made at 2x supersampling with a uniform orthographic scale; here they are
squashed vertically to the game's 2:1 isometric ratio, downsampled, given a dark 1px rim
(reads well on any terrain) and packed into the layouts IsoUtils expects.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = next((p for p in (os.path.join(HERE, "..", "..", "assets", "fonts", "Loma-Bold.otf"),
                         os.path.join(HERE, "Loma-Bold.otf")) if os.path.exists(p)), "Loma-Bold.otf")

# name: (cell_w, cell_h) in output px - must match ra2_units.UNITS
UNITS = {
    "gi": (96, 112), "conscript": (96, 112), "rocketeer": (96, 112), "sniper": (96, 112),
    "seal": (96, 112), "desolator": (96, 112), "tank": (192, 160), "tank_destroyer": (192, 160),
    "prism_tank": (192, 160), "tesla_tank": (192, 160), "miner": (192, 160), "mcv": (240, 192),
    "kirov": (288, 224), "black_eagle": (208, 176),
}
LABELS = {
    "gi": "GI", "conscript": "Conscript", "rocketeer": "Rocketeer", "sniper": "Sniper",
    "seal": "Navy SEAL", "desolator": "Desolator", "tank": "Battle Tank", "tank_destroyer": "Tank Destroyer",
    "prism_tank": "Prism Tank", "tesla_tank": "Tesla Tank", "miner": "Ore Miner", "mcv": "MCV",
    "kirov": "Kirov Airship", "black_eagle": "Black Eagle", "conyard": "Construction Yard",
    "power": "Power Plant", "refinery": "Ore Refinery", "barracks": "Barracks", "war_factory": "War Factory",
    "radar": "Radar Center", "pillbox": "Pillbox", "prism_tower": "Prism Tower",
}


def finish(im, size, rim=0.55, shadow_k=0.78):
    """Resize raw render to `size`, soften baked shadow and add a dark rim around the model."""
    im = im.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")
    a = np.asarray(im).astype(np.float32)
    alpha = a[..., 3] / 255.0
    model = np.clip((alpha - 0.72) / 0.2, 0, 1)            # solid model pixels
    shadow = alpha * (1 - model) * shadow_k                  # shadow catcher pixels (black)
    m_img = Image.fromarray((model * 255).astype(np.uint8))
    dil = np.asarray(m_img.filter(ImageFilter.MaxFilter(3))).astype(np.float32) / 255.0
    rim_a = np.clip(dil - model, 0, 1) * rim
    under_a = rim_a + shadow * (1 - rim_a)
    under_rgb = np.where(under_a[..., None] > 0, (np.array([14, 16, 18], np.float32) * rim_a[..., None]) /
                         np.maximum(under_a[..., None], 1e-5), 0)
    # composite model (straight colour where alpha high) over rim/shadow
    rgb_m = a[..., :3]
    fa = alpha * model + under_a * (1 - alpha * model)
    model_a = alpha * model
    rgb = (rgb_m * model_a[..., None] + under_rgb * (under_a * (1 - model_a))[..., None]) / np.maximum(fa[..., None], 1e-5)
    out = np.dstack([np.clip(rgb, 0, 255), np.clip(fa * 255, 0, 255)]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def cameo(model_im, label):
    bg = Image.new("RGBA", (160, 120), (18, 28, 44, 255))
    d = ImageDraw.Draw(bg)
    for x in range(0, 160, 16):
        d.line([(x, 0), (x, 120)], fill=(34, 50, 74, 255))
    for y in range(0, 120, 16):
        d.line([(0, y), (160, y)], fill=(34, 50, 74, 255))
    bg.alpha_composite(model_im)
    d = ImageDraw.Draw(bg)
    d.rectangle([0, 96, 160, 120], fill=(8, 12, 18, 220))
    try:
        font = ImageFont.truetype(FONT, 14)
    except OSError:
        font = ImageFont.load_default()
    tw = d.textlength(label, font=font)
    d.text(((160 - tw) / 2, 99), label, font=font, fill=(240, 200, 90, 255))
    d.rectangle([0, 0, 159, 119], outline=(60, 84, 116, 255))
    return bg


def do_units(src, out, names):
    os.makedirs(os.path.join(out, "sprites", "sheets"), exist_ok=True)
    os.makedirs(os.path.join(out, "icons"), exist_ok=True)
    for n in names:
        cw, ch = UNITS[n]
        d = os.path.join(src, "units", n)
        for t in (1, 2):
            sheet = Image.new("RGBA", (cw * 7, ch * 8), (0, 0, 0, 0))
            for row in range(8):
                for col in range(7):
                    p = os.path.join(d, f"t{t}_r{row}_c{col}.png")
                    sheet.alpha_composite(finish(Image.open(p), (cw, ch)), (col * cw, row * ch))
            sheet.save(os.path.join(out, "sprites", "sheets", f"{n}_t{t}.png"), optimize=True)
        ip = os.path.join(d, "icon.png")
        if os.path.exists(ip):
            cameo(finish(Image.open(ip), (160, 120)), LABELS[n]).save(os.path.join(out, "icons", f"{n}.png"))
        print("unit", n)


# buildings / props: raw render name -> (output file, output size)
def do_flat(src, out, sub, spec):
    for raw, (dst, size, rim) in spec.items():
        p = os.path.join(src, sub, raw + ".png")
        if not os.path.exists(p):
            continue
        im = finish(Image.open(p), size, rim=rim)
        if sub == "maps":
            bg = Image.new("RGBA", size, (13, 18, 26, 255))
            bg.alpha_composite(im)
            ImageDraw.Draw(bg).rectangle([0, 0, size[0] - 1, size[1] - 1], outline=(60, 84, 116, 255))
            im = bg
        os.makedirs(os.path.dirname(os.path.join(out, dst)), exist_ok=True)
        im.save(os.path.join(out, dst), optimize=True)
        print(sub, dst)


if __name__ == "__main__":
    src, out, what = sys.argv[1], sys.argv[2], sys.argv[3]
    if what == "units":
        do_units(src, out, sys.argv[4:] or list(UNITS))
    else:
        import json
        spec = json.load(open(os.path.join(src, what, "spec.json")))
        do_flat(src, out, what, {k: (v[0], tuple(v[1]), v[2]) for k, v in spec.items()})
        if what == "buildings":
            for b in ("conyard", "power", "refinery", "barracks", "war_factory", "radar", "pillbox", "prism_tower"):
                p = os.path.join(src, what, f"{b}_icon.png")
                if os.path.exists(p):
                    cameo(finish(Image.open(p), (160, 120)), LABELS[b]).save(os.path.join(out, "icons", f"{b}.png"))


def relabel(path, label):
    """Redraw only the label strip of an existing cameo."""
    im = Image.open(path).convert("RGBA")
    d = ImageDraw.Draw(im)
    d.rectangle([1, 96, 158, 118], fill=(8, 12, 18, 255))
    try:
        font = ImageFont.truetype(FONT, 14)
    except OSError:
        font = ImageFont.load_default()
    tw = d.textlength(label, font=font)
    d.text(((160 - tw) / 2, 98), label, font=font, fill=(240, 200, 90, 255))
    im.save(path)
