"""Process generated model images into game sprites, team-color variants and cameo icons."""
import glob, os, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

BRAIN = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d728e3fb-55c7-439e-b51f-90642e8039a5"
GAME = "/home/antigravity/rojnarongforhos-droid/Game"
SPR = f"{GAME}/assets/sprites"
ICO = f"{GAME}/assets/icons"
os.makedirs(SPR, exist_ok=True)
os.makedirs(ICO, exist_ok=True)

BUILDINGS = ["conyard", "power", "refinery", "barracks", "war_factory", "radar", "pillbox", "prism_tower"]
UNITS = ["gi", "rocketeer", "miner", "tank", "prism_tank", "kirov", "mcv"]
NAMES = {
    "conyard": "Construction Yard", "power": "Power Plant", "refinery": "Ore Refinery",
    "barracks": "Barracks", "war_factory": "War Factory", "radar": "Radar Center",
    "pillbox": "Pillbox", "prism_tower": "Prism Tower", "gi": "GI Soldier",
    "rocketeer": "Rocketeer", "miner": "Ore Miner", "tank": "Battle Tank",
    "prism_tank": "Prism Tank", "kirov": "Kirov Airship", "mcv": "MCV",
}


def make_kirov() -> Image.Image:
    """Procedurally render a shaded Kirov airship on magenta (image quota fallback)."""
    S = 1024
    img = Image.new("RGB", (S, S), (255, 0, 255))
    d = ImageDraw.Draw(img)
    cx, cy, rx, ry = 512, 420, 380, 165
    # tail fins (behind hull, left side)
    d.polygon([(170, 420), (60, 250), (150, 260), (250, 380)], fill=(120, 18, 18), outline=(40, 10, 10))
    d.polygon([(170, 430), (60, 600), (150, 590), (250, 470)], fill=(105, 15, 15), outline=(40, 10, 10))
    # shaded hull: concentric ellipses from dark rim to bright highlight
    steps = 60
    for i in range(steps):
        t = i / (steps - 1)
        k = 1.0 - t * 0.92
        col = (int(95 + 160 * t), int(10 + 45 * t ** 2), int(10 + 40 * t ** 2))
        ox, oy = -60 * t, -55 * t
        d.ellipse([cx - rx * k + ox, cy - ry * k + oy, cx + rx * k + ox, cy + ry * k + oy], fill=col)
    # armour bands in gold
    for bx in (300, 420, 560, 700):
        h = ry * math.sqrt(max(0.0, 1 - ((bx - cx) / rx) ** 2))
        d.line([(bx, cy - h + 6), (bx + 18, cy + h - 6)], fill=(214, 168, 40), width=10)
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], outline=(60, 8, 8), width=6)
    # nose cap
    d.ellipse([835, 360, 905, 480], fill=(200, 160, 40), outline=(90, 60, 10), width=4)
    # star emblem
    sx, sy, R, r = 620, 380, 48, 20
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rad = R if i % 2 == 0 else r
        pts.append((sx + rad * math.cos(a), sy + rad * math.sin(a)))
    d.polygon(pts, fill=(255, 215, 60), outline=(120, 80, 0))
    # gondola + struts
    d.line([(430, 560), (450, 640)], fill=(60, 62, 66), width=10)
    d.line([(620, 560), (600, 640)], fill=(60, 62, 66), width=10)
    d.rounded_rectangle([380, 630, 680, 720], radius=30, fill=(78, 82, 90), outline=(30, 32, 36), width=5)
    for wx in range(410, 660, 45):
        d.rectangle([wx, 650, wx + 26, 672], fill=(255, 210, 90))
    d.rectangle([470, 700, 590, 728], fill=(40, 40, 44))  # bomb bay
    # engine pods + propellers
    for ex, ey in ((300, 560), (720, 560)):
        d.ellipse([ex - 50, ey - 26, ex + 50, ey + 26], fill=(70, 74, 80), outline=(25, 25, 28), width=4)
        d.ellipse([ex + 40, ey - 60, ex + 58, ey + 60], fill=(150, 150, 155))
    img = img.filter(ImageFilter.SMOOTH)
    return img


def latest_model(name: str) -> str:
    files = sorted(glob.glob(f"{BRAIN}/model_{name}_*.jpg"), key=os.path.getmtime)
    return files[-1] if files else ""


def key_magenta(img: Image.Image) -> Image.Image:
    a = np.asarray(img.convert("RGB")).astype(np.float32)
    R, G, B = a[..., 0], a[..., 1], a[..., 2]
    m = np.minimum(R, B) - G  # "magenta-ness": ~255 on background, ~0 on objects
    alpha = np.clip((215.0 - m) / 150.0, 0.0, 1.0)
    alpha[alpha < 0.06] = 0.0
    # un-mix background colour from semi-transparent edge pixels
    bg = np.array([255.0, 0.0, 255.0])
    safe = np.maximum(alpha, 1e-3)[..., None]
    rgb = (a - (1.0 - alpha)[..., None] * bg) / safe
    rgb = np.clip(rgb, 0, 255)
    # residual despill: no pixel should stay pink-tinted
    mn = np.minimum(rgb[..., 0], rgb[..., 2])
    spill = np.clip(mn - rgb[..., 1] - 70.0, 0, None)
    spill_mask = (rgb[..., 0] > 150) & (rgb[..., 2] > 150)
    rgb[..., 0] -= spill * spill_mask
    rgb[..., 2] -= spill * spill_mask
    out = np.dstack([rgb, alpha * 255.0]).astype(np.uint8)
    im = Image.fromarray(out, "RGBA")
    # 1px alpha erode to kill dark fringe
    al = im.getchannel("A").filter(ImageFilter.MinFilter(3))
    im.putalpha(al)
    return im.crop(im.getbbox())


def to_blue(im: Image.Image) -> Image.Image:
    """Recolour red team-colour pixels to Allied blue."""
    rgba = np.asarray(im).copy()
    hsv = np.asarray(im.convert("RGB").convert("HSV")).astype(np.int32)
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    mask = ((h <= 12) | (h >= 240)) & (s > 120) & (v > 60)
    new = hsv.copy()
    new[..., 0] = np.where(mask, 150, h)  # 150/255*360 ≈ 212°
    rgb = np.asarray(Image.fromarray(new.astype(np.uint8), "HSV").convert("RGB"))
    rgba[..., :3] = np.where(mask[..., None], rgb, rgba[..., :3])
    return Image.fromarray(rgba, "RGBA")


def fit(im: Image.Image, max_w: int, max_h: int) -> Image.Image:
    k = min(max_w / im.width, max_h / im.height)
    return im.resize((max(1, int(im.width * k)), max(1, int(im.height * k))), Image.LANCZOS)


def cameo(sprite: Image.Image, name: str) -> Image.Image:
    W, H = 160, 120
    bg = Image.new("RGBA", (W, H))
    d = ImageDraw.Draw(bg)
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=(int(28 + 30 * t), int(44 + 36 * t), int(70 + 40 * t), 255))
    # subtle grid
    for x in range(0, W, 16):
        d.line([(x, 0), (x, H)], fill=(255, 255, 255, 14))
    for y in range(0, H, 16):
        d.line([(0, y), (W, y)], fill=(255, 255, 255, 14))
    spr = fit(sprite, W - 14, H - 30)
    bg.alpha_composite(spr, ((W - spr.width) // 2, (H - 22 - spr.height) // 2 + 2))
    # name banner
    d = ImageDraw.Draw(bg)
    d.rectangle([0, H - 22, W, H], fill=(10, 14, 20, 225))
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 13)
    except OSError:
        font = ImageFont.load_default()
    tw = d.textlength(name, font=font)
    d.text(((W - tw) / 2, H - 19), name, font=font, fill=(255, 220, 90, 255))
    # bevel frame
    d.rectangle([0, 0, W - 1, H - 1], outline=(214, 168, 40, 255), width=3)
    d.rectangle([3, 3, W - 4, H - 4], outline=(0, 0, 0, 160), width=1)
    return bg


def main() -> None:
    sheet_items = []
    for name in BUILDINGS + UNITS:
        if name == "kirov" and not latest_model("kirov"):
            src = make_kirov()
            src.save(f"{BRAIN}/model_kirov_procedural.png")
        else:
            src = Image.open(latest_model(name))
        red = key_magenta(src)
        is_b = name in BUILDINGS
        red = fit(red, 360 if is_b else 200, 400 if is_b else 200)
        blue = to_blue(red)
        red.save(f"{SPR}/{name}_t2.png", optimize=True)
        blue.save(f"{SPR}/{name}_t1.png", optimize=True)
        cameo(blue, NAMES[name]).save(f"{ICO}/{name}.png", optimize=True)
        sheet_items.append((name, blue, red))
        print("ok", name, red.size)

    # Contact sheets for preview
    cell_w, cell_h = 300, 260
    cols = 5
    rows = math.ceil(len(sheet_items) / cols)
    sheet = Image.new("RGBA", (cols * cell_w, rows * cell_h), (34, 52, 30, 255))
    d = ImageDraw.Draw(sheet)
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 16)
    for i, (name, blue, red) in enumerate(sheet_items):
        x, y = (i % cols) * cell_w, (i // cols) * cell_h
        d.rectangle([x + 2, y + 2, x + cell_w - 3, y + cell_h - 3], outline=(80, 110, 70, 255))
        b = fit(blue, 140, 190)
        r = fit(red, 140, 190)
        sheet.alpha_composite(b, (x + 8, y + 210 - b.height))
        sheet.alpha_composite(r, (x + cell_w - 8 - r.width, y + 210 - r.height))
        tw = d.textlength(NAMES[name], font=font)
        d.text((x + (cell_w - tw) / 2, y + 225), NAMES[name], font=font, fill=(255, 225, 120, 255))
    sheet.save(f"{BRAIN}/models_sheet.png")

    icons = [Image.open(f"{ICO}/{n}.png") for n, _, _ in sheet_items]
    isheet = Image.new("RGBA", (cols * 170, rows * 130), (14, 18, 26, 255))
    for i, ic in enumerate(icons):
        isheet.alpha_composite(ic, ((i % cols) * 170 + 5, (i // cols) * 130 + 5))
    isheet.save(f"{BRAIN}/icons_sheet.png")


if __name__ == "__main__":
    main()
