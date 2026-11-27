"""Ray-shaded 3D isometric renderer for Kirov Airship (with classic shark grin!)
plus isometric Gold Ore, Purple Gems, and Craggy Rock sprites."""
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

BRAIN = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d728e3fb-55c7-439e-b51f-90642e8039a5"
GAME = "/home/antigravity/rojnarongforhos-droid/Game"
SPR = f"{GAME}/assets/sprites"
ICO = f"{GAME}/assets/icons"


def render_3d_kirov(team: int) -> Image.Image:
    """Ray-cast a 3D isometric Kirov blimp oriented SE (+X/+Y screen right-down)."""
    W, H = 260, 190
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    # Isometric axis facing right-down (2:1 slope: dx=2, dy=1 -> angle ~26.565 deg)
    ang = math.atan2(0.46, 1.0)
    ca, sa = math.cos(ang), math.sin(ang)
    cx, cy = 132.0, 82.0
    u = (xx - cx) * ca + (yy - cy) * sa      # along blimp length (-back .. +nose)
    v = -(xx - cx) * sa + (yy - cy) * ca     # across hull / vertical

    rx, ry = 104.0, 44.0
    q = 1.0 - (u / rx) ** 2 - (v / ry) ** 2
    hit = q > 0.0
    z = np.sqrt(np.maximum(q, 0.0)) * ry

    # Surface normal in screen space
    nx = -(u / (rx * rx)) * ca + (v / (ry * ry)) * sa
    ny = -(u / (rx * rx)) * sa - (v / (ry * ry)) * ca
    nz = np.maximum(z / (ry * ry), 1e-4)
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny, nz = nx / nlen, ny / nlen, nz / nlen

    # Directional sunlight from top-left-front + ambient + rim
    lx, ly, lz = -0.35, -0.55, 0.76
    diff = np.clip(nx * lx + ny * ly + nz * lz, 0.0, 1.0)
    spec = np.power(np.clip(nz * 0.85 - ny * 0.4, 0.0, 1.0), 18.0)

    if team == 1:
        base = np.array([38.0, 108.0, 215.0])
    else:
        base = np.array([198.0, 28.0, 28.0])

    # Metallic gold ribs along hull
    rib = (np.abs(np.sin(u * 0.13)) > 0.965) | (np.abs(v) < 2.2)
    nose_cone = u > 82.0
    gold = np.array([232.0, 188.0, 56.0])

    col = np.where((rib | nose_cone)[..., None], gold, base)

    # Classic RA2 Shark Mouth decal near nose!
    mouth_zone = (u > 44.0) & (u < 84.0) & (v > 6.0) & (v < 28.0)
    teeth = ((u * 0.45).astype(np.int32) % 2 == 0) & (v < 15.0)
    col = np.where((mouth_zone & ~teeth)[..., None], np.array([25.0, 22.0, 26.0]), col)
    col = np.where((mouth_zone & teeth)[..., None], np.array([245.0, 245.0, 240.0]), col)

    # Angry eye above shark mouth
    eye = ((u - 66.0) ** 2 + (v + 4.0) ** 2) < 30.0
    pupil = ((u - 68.0) ** 2 + (v + 3.5) ** 2) < 9.0
    col = np.where(eye[..., None], np.array([250.0, 230.0, 70.0]), col)
    col = np.where(pupil[..., None], np.array([20.0, 20.0, 20.0]), col)

    shade = 0.30 + 0.72 * diff
    rgb = np.clip(col * shade[..., None] + spec[..., None] * 95.0, 0, 255)

    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # Tail fins behind hull (top-left of blimp)
    fin_dark = (25, 65, 140, 255) if team == 1 else (130, 18, 18, 255)
    fin_hi = (55, 125, 225, 255) if team == 1 else (210, 42, 42, 255)
    d.polygon([(46, 48), (12, 12), (56, 20), (74, 46)], fill=fin_hi, outline=(25, 25, 30, 255))
    d.polygon([(36, 58), (6, 84), (44, 88), (64, 68)], fill=fin_dark, outline=(25, 25, 30, 255))
    d.polygon([(42, 40), (16, 44), (36, 62)], fill=(220, 180, 50, 255))

    # Armored bomb-bay gondola underneath
    d.polygon([(92, 108), (168, 136), (158, 158), (84, 130)], fill=(68, 74, 82, 255), outline=(24, 26, 30, 255))
    for i in range(4):
        wx = 98 + i * 15
        wy = 118 + i * 6
        d.polygon([(wx, wy), (wx + 9, wy + 3), (wx + 8, wy + 9), (wx - 1, wy + 6)], fill=(255, 220, 95, 255))
    # Twin engine pods
    for ox, oy in [(72, 102), (146, 134)]:
        d.ellipse([ox - 14, oy - 8, ox + 14, oy + 8], fill=(85, 90, 98, 255), outline=(25, 28, 32, 255))
        d.ellipse([ox + 10, oy - 15, ox + 16, oy + 15], fill=(185, 195, 205, 190))

    # Composite ray-shaded hull on top of back fins/gondola struts
    hull_rgba = np.zeros((H, W, 4), dtype=np.uint8)
    hull_rgba[..., :3] = rgb.astype(np.uint8)
    # Soften anti-aliased edge
    edge = np.clip(q * 18.0, 0.0, 1.0)
    hull_rgba[..., 3] = (edge * 255.0).astype(np.uint8)
    hull_img = Image.fromarray(hull_rgba, "RGBA")
    img.alpha_composite(hull_img)

    bbox = img.getbbox()
    return img.crop(bbox) if bbox else img


def render_crystal_patch(is_gem: bool) -> Image.Image:
    """Render isometric 3D crystal/ore cluster sprite (64x40)."""
    W, H = 64, 42
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(77 if is_gem else 42)
    # Subtle dirt/mineral bed
    d.ellipse([8, 14, 56, 38], fill=(58, 38, 68, 135) if is_gem else (78, 62, 24, 135))

    for _ in range(11):
        px = int(rng.integers(14, 50))
        py = int(rng.integers(16, 33))
        h = int(rng.integers(7, 14)) if is_gem else int(rng.integers(5, 10))
        w = int(rng.integers(4, 7))
        if is_gem:
            c_left = (155, 38, 215, 255)
            c_right = (225, 95, 255, 255)
            c_top = (250, 195, 255, 255)
        else:
            c_left = (182, 132, 18, 255)
            c_right = (242, 196, 42, 255)
            c_top = (255, 238, 130, 255)
        d.polygon([(px - w, py), (px, py + 3), (px, py - h), (px - w + 1, py - h + 3)], fill=c_left)
        d.polygon([(px + w, py), (px, py + 3), (px, py - h), (px + w - 1, py - h + 3)], fill=c_right)
        d.polygon([(px, py - h - 2), (px + w - 1, py - h + 2), (px, py - h + 4), (px - w + 1, py - h + 2)], fill=c_top)
    return img


def render_rock_boulder() -> Image.Image:
    """Render isometric craggy rock formation sprite (72x56)."""
    W, H = 72, 56
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([6, 26, 66, 52], fill=(0, 0, 0, 95))
    # Main faceted boulder
    d.polygon([(10, 38), (36, 50), (36, 16), (16, 22)], fill=(86, 82, 76, 255), outline=(42, 40, 38, 255))
    d.polygon([(62, 38), (36, 50), (36, 16), (56, 20)], fill=(116, 110, 102, 255), outline=(42, 40, 38, 255))
    d.polygon([(16, 22), (36, 16), (56, 20), (38, 8), (24, 11)], fill=(148, 142, 132, 255), outline=(52, 50, 46, 255))
    # Secondary rock spire
    d.polygon([(44, 42), (60, 44), (56, 26), (46, 28)], fill=(98, 94, 88, 255), outline=(42, 40, 38, 255))
    return img


def main() -> None:
    import sys
    sys.path.insert(0, f"{GAME}/tools")
    from process_sprites import cameo

    k_blue = render_3d_kirov(1)
    k_red = render_3d_kirov(2)
    k_blue.save(f"{SPR}/kirov_t1.png", optimize=True)
    k_red.save(f"{SPR}/kirov_t2.png", optimize=True)
    cameo(k_blue, "Kirov Airship").save(f"{ICO}/kirov.png", optimize=True)

    render_crystal_patch(False).save(f"{SPR}/ore_gold.png", optimize=True)
    render_crystal_patch(True).save(f"{SPR}/ore_gem.png", optimize=True)
    render_rock_boulder().save(f"{SPR}/rock_cliff.png", optimize=True)
    print("Rendered 3D Kirov + Ore/Gem/Rock sprites successfully!")


if __name__ == "__main__":
    main()
