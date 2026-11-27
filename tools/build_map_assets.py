"""Generate 3D isometric environment props (pine tree, snow pine, desert palm, ice rock, desert rock)
and crisp preview thumbnail cards for the 3 selectable maps."""
import math, os
import numpy as np
from PIL import Image, ImageDraw

GAME = "/home/antigravity/rojnarongforhos-droid/Game"
SPR = f"{GAME}/assets/sprites"
MAPS = f"{GAME}/assets/maps"
os.makedirs(SPR, exist_ok=True)
os.makedirs(MAPS, exist_ok=True)


def make_pine_tree(snow: bool = False) -> Image.Image:
    W, H = 64, 84
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Soft ground shadow
    d.ellipse([10, 62, 54, 80], fill=(0, 0, 0, 95))
    # Trunk
    d.rectangle([28, 52, 36, 72], fill=(92, 60, 34, 255), outline=(48, 30, 16, 255))
    # 3 layered isometric foliage cones
    tiers = [(58, 24, 34), (44, 20, 28), (28, 15, 24)]
    for base_y, half_w, cone_h in tiers:
        top_y = base_y - cone_h
        if snow:
            c_l = (42, 88, 76, 255)
            c_r = (64, 122, 104, 255)
        else:
            c_l = (28, 86, 38, 255)
            c_r = (48, 128, 54, 255)
        d.polygon([(32 - half_w, base_y), (32, base_y + 6), (32, top_y)], fill=c_l)
        d.polygon([(32 + half_w, base_y), (32, base_y + 6), (32, top_y)], fill=c_r)
        if snow:
            sw = int(half_w * 0.68)
            sh = int(cone_h * 0.48)
            d.polygon([(32 - sw, top_y + sh), (32, top_y + sh + 4), (32, top_y)], fill=(225, 238, 250, 255))
            d.polygon([(32 + sw, top_y + sh), (32, top_y + sh + 4), (32, top_y)], fill=(245, 250, 255, 255))
    return img


def make_palm_tree() -> Image.Image:
    W, H = 72, 86
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([16, 66, 58, 82], fill=(0, 0, 0, 85))
    # Curved segmented trunk
    pts_l = [(32, 74), (30, 58), (33, 42), (38, 26)]
    for i in range(len(pts_l) - 1):
        d.line([pts_l[i], pts_l[i + 1]], fill=(138, 96, 52, 255), width=7)
        d.line([pts_l[i], pts_l[i + 1]], fill=(168, 122, 68, 255), width=3)
    cx, cy = 38, 25
    # Lush palm fronds
    fronds = [(-26, -6), (-22, 10), (-8, 16), (12, 15), (26, 6), (22, -10), (0, -14)]
    for fx, fy in fronds:
        mid = (cx + fx * 0.55, cy + fy * 0.35 - 5)
        tip = (cx + fx, cy + fy)
        d.polygon([
            (cx, cy),
            (mid[0] - 3, mid[1] - 3),
            tip,
            (mid[0] + 3, mid[1] + 4),
        ], fill=(54, 146, 48, 255), outline=(28, 84, 26, 255))
    d.ellipse([cx - 5, cy - 3, cx + 5, cy + 5], fill=(112, 72, 28, 255))
    return img


def make_tinted_rock(c_dark: tuple, c_mid: tuple, c_top: tuple) -> Image.Image:
    W, H = 72, 56
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([6, 26, 66, 52], fill=(0, 0, 0, 95))
    d.polygon([(10, 38), (36, 50), (36, 16), (16, 22)], fill=c_dark, outline=(36, 36, 40, 255))
    d.polygon([(62, 38), (36, 50), (36, 16), (56, 20)], fill=c_mid, outline=(36, 36, 40, 255))
    d.polygon([(16, 22), (36, 16), (56, 20), (38, 8), (24, 11)], fill=c_top, outline=(46, 46, 52, 255))
    d.polygon([(44, 42), (60, 44), (56, 26), (46, 28)], fill=c_mid, outline=(36, 36, 40, 255))
    return img


def render_map_thumbnail(map_idx: int) -> Image.Image:
    """Render a crisp 220x132 isometric tactical map preview card."""
    W, H = 220, 132
    img = Image.new("RGBA", (W, H), (10, 15, 24, 255))
    d = ImageDraw.Draw(img)

    # Isometric diamond preview board
    cx, cy = W // 2, 14
    tw, th = 3.8, 1.9
    N = 26

    for y in range(N):
        for x in range(N):
            sx = cx + (x - y) * tw
            sy = cy + (x + y) * th
            poly = [(sx, sy), (sx + tw, sy + th), (sx, sy + th * 2), (sx - tw, sy + th)]

            if map_idx == 0:  # Emerald River
                col = (48, 96, 44) if (x + y) % 2 == 0 else (56, 108, 50)
                if abs(x - y) <= 2 and not (6 <= x <= 9 or 16 <= x <= 19):
                    col = (28, 98, 168)
                elif abs(x - y) <= 2:
                    col = (128, 120, 108)
            elif map_idx == 1:  # Arctic Permafrost
                col = (208, 224, 240) if (x + y) % 2 == 0 else (222, 236, 250)
                if (8 <= x <= 17 and abs(x + y - 25) <= 2) and not (11 <= x <= 14):
                    col = (44, 118, 156)
                elif 11 <= x <= 14 and abs(x + y - 25) <= 2:
                    col = (140, 152, 168)
            else:  # Scorched Desert Oasis
                col = (198, 156, 86) if (x + y) % 2 == 0 else (212, 168, 96)
                dist_c = math.hypot(x - 12.5, y - 12.5)
                if dist_c < 3.2:
                    col = (28, 132, 148)
                elif dist_c < 5.0:
                    col = (68, 134, 58)

            # Gold ore near spawns & purple gems in center
            if math.hypot(x - 5, y - 20) < 2.3 or math.hypot(x - 20, y - 5) < 2.3:
                col = (242, 196, 38)
            elif math.hypot(x - 12.5, y - 12.5) < 1.8 and map_idx != 2:
                col = (198, 68, 245)
            elif map_idx == 2 and 3.2 <= math.hypot(x - 12.5, y - 12.5) < 4.2:
                col = (198, 68, 245)

            d.polygon(poly, fill=col)

    # Spawn markers (Blue bottom-left, Red top-right)
    p1 = (cx + (4 - 21) * tw, cy + (4 + 21) * th)
    p2 = (cx + (21 - 4) * tw, cy + (21 + 4) * th)
    d.ellipse([p1[0] - 5, p1[1] - 5, p1[0] + 5, p1[1] + 5], fill=(45, 145, 255), outline=(255, 255, 255))
    d.ellipse([p2[0] - 5, p2[1] - 5, p2[0] + 5, p2[1] + 5], fill=(245, 55, 55), outline=(255, 255, 255))

    d.rectangle([0, 0, W - 1, H - 1], outline=(82, 118, 158, 255), width=2)
    return img


def main() -> None:
    make_pine_tree(False).save(f"{SPR}/tree_pine.png", optimize=True)
    make_pine_tree(True).save(f"{SPR}/tree_snow.png", optimize=True)
    make_palm_tree().save(f"{SPR}/tree_palm.png", optimize=True)
    make_tinted_rock((96, 116, 142, 255), (138, 164, 192, 255), (228, 242, 255, 255)).save(f"{SPR}/rock_ice.png", optimize=True)
    make_tinted_rock((132, 86, 48, 255), (174, 118, 68, 255), (216, 162, 102, 255)).save(f"{SPR}/rock_desert.png", optimize=True)

    for idx in range(3):
        render_map_thumbnail(idx).save(f"{MAPS}/map_{idx}.png", optimize=True)
    print("MAP_ASSETS_OK")


if __name__ == "__main__":
    main()
