"""Generate 8-direction x 7-frame sprite sheets (Idle, 4x Move/Walk, 2x Shoot/Action)
for all 7 units (Blue Team _t1 and Red Team _t2), update Cameo icons with CkSaturn font,
and export an Animation Showcase preview sheet + animated GIF."""
import math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

BRAIN = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/d728e3fb-55c7-439e-b51f-90642e8039a5"
GAME = "/home/antigravity/rojnarongforhos-droid/Game"
SPR = f"{GAME}/assets/sprites"
SHEETS = f"{SPR}/sheets"
ICO = f"{GAME}/assets/icons"
os.makedirs(SHEETS, exist_ok=True)

# 8 compass directions in screen space clockwise from East (0 deg):
# 0:E (0°), 1:SE (45°), 2:S (90°), 3:SW (135°), 4:W (180°), 5:NW (225°), 6:N (270°), 7:NE (315°)
DIR_NAMES = ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
DIR_ANGLES = [i * (math.pi / 4.0) for i in range(8)]


def bilinear_sample(img_arr: np.ndarray, sx: np.ndarray, sy: np.ndarray) -> np.ndarray:
    """Fast vectorized bilinear sampling of RGBA uint8 array."""
    h, w, _ = img_arr.shape
    valid = (sx >= 0) & (sx < w - 1) & (sy >= 0) & (sy < h - 1)
    sx_c = np.clip(sx, 0.0, w - 1.001)
    sy_c = np.clip(sy, 0.0, h - 1.001)
    x0 = sx_c.astype(np.int32)
    y0 = sy_c.astype(np.int32)
    fx = (sx_c - x0)[..., None]
    fy = (sy_c - y0)[..., None]

    c00 = img_arr[y0, x0].astype(np.float32)
    c10 = img_arr[y0, x0 + 1].astype(np.float32)
    c01 = img_arr[y0 + 1, x0].astype(np.float32)
    c11 = img_arr[y0 + 1, x0 + 1].astype(np.float32)

    top = c00 * (1.0 - fx) + c10 * fx
    bot = c01 * (1.0 - fx) + c11 * fx
    out = top * (1.0 - fy) + bot * fy
    out[~valid] = 0.0
    return np.clip(out, 0, 255).astype(np.uint8)


def fit_rgba(im: Image.Image, max_w: int, max_h: int) -> Image.Image:
    k = min(max_w / im.width, max_h / im.height)
    return im.resize((max(1, int(im.width * k)), max(1, int(im.height * k))), Image.LANCZOS)


# ---------------- 1. Infantry Sheet (GI & Rocketeer) ----------------

def build_infantry_sheet(u_type: str, team: int) -> Image.Image:
    CW, CH = 96, 104
    src = Image.open(f"{SPR}/{u_type}_t{team}.png").convert("RGBA")
    base = fit_rgba(src, 56, 78)
    canvas_base = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
    bx = (CW - base.width) // 2
    by = CH - 12 - base.height
    canvas_base.alpha_composite(base, (bx, by))
    arr = np.asarray(canvas_base)

    sheet = Image.new("RGBA", (CW * 7, CH * 8), (0, 0, 0, 0))
    yy, xx = np.mgrid[0:CH, 0:CW].astype(np.float32)
    hip_y = by + base.height * 0.54
    mid_x = CW * 0.5

    # Direction traits: (flip_x, x_scale, pitch_shear, is_back)
    dir_cfg = [
        (False, 0.96, -0.08, False),  # 0: E
        (False, 1.00,  0.00, False),  # 1: SE (native)
        (False, 0.88,  0.10, False),  # 2: S
        (True,  1.00,  0.00, False),  # 3: SW
        (True,  0.96, -0.08, False),  # 4: W
        (True,  0.94, -0.15, True),   # 5: NW
        (False, 0.86, -0.18, True),   # 6: N
        (False, 0.94, -0.15, True),   # 7: NE
    ]

    for row, (flip, x_sc, shear_y, is_back) in enumerate(dir_cfg):
        for col in range(7):
            # Compute skeletal warp offsets in model local space (unflipped)
            lx = (CW - 1.0 - xx) if flip else xx.copy()
            ly = yy.copy()

            # Horizontal yaw foreshortening + slight vertical tilt for heading
            sx = (lx - mid_x) / x_sc + mid_x
            sy = ly - (lx - mid_x) * shear_y * 0.45

            leg_w = np.clip((sy - hip_y) / max(1.0, (CH - 12 - hip_y)), 0.0, 1.0)
            torso_w = 1.0 - leg_w
            is_left_leg = sx < mid_x

            if 1 <= col <= 4:
                # 4-frame marching stride
                phase = (col - 1) * (math.pi * 0.5)
                stride = math.sin(phase)  # 0, +1, 0, -1
                bob = abs(math.cos(phase)) * 2.4
                leg_sign = np.where(is_left_leg, 1.0, -1.0)
                leg_dx = stride * leg_sign * 5.2 * leg_w
                leg_lift = np.maximum(0.0, stride * leg_sign) * 4.5 * leg_w
                arm_sway = -stride * 1.8 * torso_w
                sx = sx - leg_dx - arm_sway
                sy = sy + bob * torso_w + leg_lift
            elif col in (5, 6):
                # Recoil brace
                rec = 4.6 if col == 5 else 2.0
                sx = sx + rec * torso_w
                sy = sy + (rec * 0.25) * torso_w

            frame_arr = bilinear_sample(arr, sx, sy)
            if is_back:
                # Subtle back-facing shading cue
                rgb = frame_arr[..., :3].astype(np.float32) * 0.86
                frame_arr[..., :3] = rgb.astype(np.uint8)

            frame = Image.fromarray(frame_arr, "RGBA")
            d = ImageDraw.Draw(frame)

            # Boot dust puffs on Walk frames 2 & 4
            if col in (2, 4):
                dust_x = mid_x + (-8 if col == 2 else 8)
                d.ellipse([dust_x - 6, CH - 15, dust_x + 6, CH - 8], fill=(175, 165, 138, 125))

            # Directional Muzzle Flash / Rocket Backblast on Shoot frames 5 & 6
            if col in (5, 6):
                ang = DIR_ANGLES[row]
                dir_v = (math.cos(ang), math.sin(ang) * 0.72)
                gun_origin = (mid_x + dir_v[0] * 19.0, by + base.height * (0.34 if u_type == "rocketeer" else 0.48) + dir_v[1] * 10.0)
                scale = 1.0 if col == 5 else 0.52
                if u_type == "gi":
                    _draw_muzzle_star(d, gun_origin, dir_v, 13.0 * scale, (255, 245, 140), (255, 155, 30))
                else:
                    _draw_muzzle_star(d, gun_origin, dir_v, 16.0 * scale, (255, 250, 180), (255, 95, 20))
                    # Rocket backblast cloud behind shoulder!
                    back_pt = (mid_x - dir_v[0] * 18.0, by + base.height * 0.34 - dir_v[1] * 8.0)
                    r_b = int(9 * scale)
                    d.ellipse([back_pt[0] - r_b, back_pt[1] - r_b, back_pt[0] + r_b, back_pt[1] + r_b], fill=(210, 210, 210, int(190 * scale)))

            sheet.alpha_composite(frame, (col * CW, row * CH))
    return sheet


# ---------------- 2. Ground Vehicle Sheet (Tank, Prism, Miner, MCV) ----------------

def build_vehicle_sheet(u_type: str, team: int) -> Image.Image:
    CW, CH = 128, 108
    src = Image.open(f"{SPR}/{u_type}_t{team}.png").convert("RGBA")
    target_w = {"tank": 92, "prism_tank": 88, "miner": 92, "mcv": 102}[u_type]
    base = fit_rgba(src, target_w, 82)
    canvas_base = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
    bx = (CW - base.width) // 2
    by = (CH - base.height) // 2 + 4
    canvas_base.alpha_composite(base, (bx, by))
    arr = np.asarray(canvas_base)

    sheet = Image.new("RGBA", (CW * 7, CH * 8), (0, 0, 0, 0))
    yy, xx = np.mgrid[0:CH, 0:CW].astype(np.float32)
    cx, cy = CW * 0.5, CH * 0.54

    # Native model faces SE (~+26.5°). Map 8 compass rows using mirror + gentle iso shear/yaw:
    # (flip_x, rot_deg, x_scale, y_scale, shade)
    veh_dirs = [
        (False, -18.0, 1.00, 0.94, 1.00),  # 0: E
        (False,   0.0, 1.00, 1.00, 1.00),  # 1: SE (native)
        (False,  18.0, 0.90, 1.04, 0.98),  # 2: S
        (True,    0.0, 1.00, 1.00, 1.00),  # 3: SW
        (True,  -18.0, 1.00, 0.94, 1.00),  # 4: W
        (True,  -28.0, 0.96, 0.92, 0.91),  # 5: NW
        (False, -32.0, 0.88, 0.90, 0.89),  # 6: N
        (False, -28.0, 0.96, 0.92, 0.91),  # 7: NE
    ]

    for row, (flip, rot_deg, xs, ys, shade) in enumerate(veh_dirs):
        rad = math.radians(rot_deg)
        ca, sa = math.cos(rad), math.sin(rad)
        ang = DIR_ANGLES[row]
        dir_v = (math.cos(ang), math.sin(ang) * 0.6)

        for col in range(7):
            lx = (CW - 1.0 - xx) if flip else xx.copy()
            ly = yy.copy()

            # Suspension rumble & recoil
            rumble_y = 0.0
            recoil_x = 0.0
            if 1 <= col <= 4:
                rumble_y = -1.2 if (col % 2 == 1) else 0.8
            elif col == 5:
                recoil_x = 5.0 if u_type in ("tank", "prism_tank") else -2.5
                rumble_y = -1.8
            elif col == 6:
                recoil_x = 2.0 if u_type in ("tank", "prism_tank") else 1.5

            dx = (lx - cx) / xs + recoil_x
            dy = (ly - cy + rumble_y) / ys
            # Isometric-damped rotation so hull steers cleanly
            sx = cx + dx * ca + dy * sa * 0.75
            sy = cy - dx * sa * 0.42 + dy * ca

            # Animated tread / wheel ripple in lower 35% of vehicle during Move frames
            if 1 <= col <= 4:
                tread_band = (sy > cy + 6.0) & (sy < cy + base.height * 0.48)
                tread_jit = np.sin(sx * 0.65 + col * 1.6) * 1.15
                sx = np.where(tread_band, sx + tread_jit, sx)

            # Miner front scoop hydraulic dig motion on Col 5 & 6
            if u_type == "miner" and col in (5, 6):
                scoop_zone = sx < cx - 8.0
                lift = -6.0 if col == 5 else 2.5
                sy = np.where(scoop_zone, sy + lift * np.clip((cx - sx) / 36.0, 0.0, 1.0), sy)

            frame_arr = bilinear_sample(arr, sx, sy)
            if shade < 0.99:
                frame_arr[..., :3] = (frame_arr[..., :3].astype(np.float32) * shade).astype(np.uint8)

            frame = Image.fromarray(frame_arr, "RGBA")
            d = ImageDraw.Draw(frame)

            # Exhaust smoke & track dust on Move frames 1..4
            if 1 <= col <= 4:
                rear_x = cx - dir_v[0] * 30.0
                rear_y = cy - dir_v[1] * 22.0
                puff_r = 3 + col
                alpha_p = max(40, 155 - col * 26)
                d.ellipse([rear_x - puff_r, rear_y - 14 - col * 3 - puff_r, rear_x + puff_r, rear_y - 14 - col * 3 + puff_r],
                          fill=(185, 190, 198, alpha_p))
                d.ellipse([rear_x - 7, rear_y + 8, rear_x + 7, rear_y + 15],
                          fill=(162, 146, 112, 115))

            # Weapon Firing / Harvesting FX on Col 5 & 6
            if col in (5, 6):
                sc = 1.0 if col == 5 else 0.55
                if u_type == "tank":
                    tip = (cx + dir_v[0] * 40.0, cy - 4.0 + dir_v[1] * 26.0)
                    _draw_muzzle_star(d, tip, dir_v, 20.0 * sc, (255, 250, 180), (255, 110, 20))
                elif u_type == "prism_tank":
                    crystal = (cx + (4.0 if not flip else -4.0), cy - 22.0)
                    r1 = int(20 * sc)
                    r2 = int(11 * sc)
                    d.ellipse([crystal[0] - r1, crystal[1] - r1, crystal[0] + r1, crystal[1] + r1], fill=(70, 235, 255, int(135 * sc)))
                    d.ellipse([crystal[0] - r2, crystal[1] - r2, crystal[0] + r2, crystal[1] + r2], fill=(235, 255, 255, int(245 * sc)))
                elif u_type == "miner":
                    scoop_pt = (cx + dir_v[0] * 34.0, cy + 12.0 + dir_v[1] * 20.0)
                    _draw_muzzle_star(d, scoop_pt, dir_v, 11.0 * sc, (255, 235, 110), (218, 165, 32))

            sheet.alpha_composite(frame, (col * CW, row * CH))
    return sheet


# ---------------- 3. True 3D 8-Direction Kirov Airship Sheet ----------------

def build_kirov_sheet(team: int) -> Image.Image:
    CW, CH = 152, 124
    sheet = Image.new("RGBA", (CW * 7, CH * 8), (0, 0, 0, 0))
    yy, xx = np.mgrid[0:CH, 0:CW].astype(np.float32)

    base_col = np.array([38.0, 108.0, 215.0]) if team == 1 else np.array([198.0, 28.0, 28.0])
    gold = np.array([232.0, 188.0, 56.0])

    for row in range(8):
        # True 3D yaw angle in world XY, projected with 2:1 isometric tilt (elev = 30°)
        yaw = DIR_ANGLES[row]
        cyaw, syaw = math.cos(yaw), math.sin(yaw)

        for col in range(7):
            bob = math.sin(col * math.pi * 0.5) * 1.8 if 1 <= col <= 4 else (-2.8 if col == 5 else 0.0)
            cx, cy = CW * 0.5, CH * 0.46 + bob

            # Inverse isometric projection + 3D ellipsoid intersection (semi-axes a=54, b=23, c=23)
            # Screen: sx = x_3d, sy = y_3d * 0.5 - z_3d * 0.86
            dx = xx - cx
            dy = yy - cy

            # Approximate 3D blimp rotated by yaw in screen space:
            fx, fy = cyaw, syaw * 0.55
            flen = math.hypot(fx, fy)
            ux, uy = fx / flen, fy / flen
            vx, vy = -uy, ux

            # Foreshorten blimp major axis when pointing N or S!
            a_proj = 54.0 * flen + 23.0 * (1.0 - flen)
            b_proj = 23.5

            u = dx * ux + dy * uy
            v = dx * vx + dy * vy
            q = 1.0 - (u / a_proj) ** 2 - (v / b_proj) ** 2
            z = np.sqrt(np.maximum(q, 0.0)) * b_proj

            nx = -(u / (a_proj * a_proj)) * ux - (v / (b_proj * b_proj)) * vx
            ny = -(u / (a_proj * a_proj)) * uy - (v / (b_proj * b_proj)) * vy
            nz = np.maximum(z / (b_proj * b_proj), 1e-4)
            nl = np.sqrt(nx * nx + ny * ny + nz * nz)
            nx, ny, nz = nx / nl, ny / nl, nz / nl

            diff = np.clip(nx * (-0.35) + ny * (-0.55) + nz * 0.76, 0.0, 1.0)
            spec = np.power(np.clip(nz * 0.85 - ny * 0.4, 0.0, 1.0), 16.0)

            rib = (np.abs(np.sin((u / max(a_proj, 1.0)) * 9.5)) > 0.95)
            nose = u > a_proj * 0.78
            c_arr = np.where((rib | nose)[..., None], gold, base_col)

            # Shark grin near nose when visible from front/side
            if row not in (5, 6, 7):
                mouth = (u > a_proj * 0.38) & (u < a_proj * 0.76) & (v > 3.0) & (v < 15.0)
                teeth = ((u * 0.65).astype(np.int32) % 2 == 0) & (v < 8.5)
                c_arr = np.where((mouth & ~teeth)[..., None], np.array([24.0, 22.0, 26.0]), c_arr)
                c_arr = np.where((mouth & teeth)[..., None], np.array([246.0, 246.0, 240.0]), c_arr)

            rgb = np.clip(c_arr * (0.30 + 0.72 * diff)[..., None] + spec[..., None] * 90.0, 0, 255)

            frame = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
            d = ImageDraw.Draw(frame)

            # Tail fins at -u end
            tx, ty = cx - ux * (a_proj * 0.88), cy - uy * (a_proj * 0.88)
            fin_c = (40, 95, 190, 255) if team == 1 else (165, 26, 26, 255)
            d.polygon([(tx, ty), (tx - ux * 14 + vx * 16, ty - uy * 14 + vy * 16 - 8), (tx + ux * 10, ty + uy * 10 - 4)],
                      fill=fin_c, outline=(25, 25, 30, 255))
            d.polygon([(tx, ty), (tx - ux * 14 - vx * 16, ty - uy * 14 - vy * 16 + 8), (tx + ux * 10, ty + uy * 10 + 4)],
                      fill=fin_c, outline=(25, 25, 30, 255))

            # Gondola + Bomb bay underneath
            gx, gy = cx, cy + b_proj + 5.0
            d.rounded_rectangle([gx - 22, gy - 6, gx + 22, gy + 10], radius=5, fill=(68, 74, 82, 255), outline=(25, 26, 30, 255))
            for wx in (-12, -3, 6):
                d.rectangle([gx + wx, gy - 2, gx + wx + 5, gy + 3], fill=(255, 220, 95, 255))

            # Spinning twin propellers on Move/Idle frames
            prop_phase = col * 0.85
            for side in (-1, 1):
                px = cx + vx * side * 18.0 - ux * 8.0
                py = cy + b_proj + 2.0 + vy * side * 8.0
                d.ellipse([px - 5, py - 4, px + 5, py + 4], fill=(90, 95, 104, 255))
                blade_dx = math.cos(prop_phase) * 8.0
                blade_dy = math.sin(prop_phase) * 6.0
                d.line([(px - blade_dx, py - blade_dy), (px + blade_dx, py + blade_dy)], fill=(220, 230, 240, 215), width=2)

            # Bomb drop & glowing open bomb bay on Shoot frames 5 & 6!
            if col in (5, 6):
                drop_y = gy + (12 if col == 5 else 24)
                d.ellipse([gx - 10, gy + 5, gx + 10, gy + 14], fill=(255, 140, 30, 230))
                d.ellipse([gx - 5, drop_y - 6, gx + 5, drop_y + 6], fill=(45, 48, 52, 255), outline=(255, 200, 60, 255))

            hull_rgba = np.zeros((CH, CW, 4), dtype=np.uint8)
            hull_rgba[..., :3] = rgb.astype(np.uint8)
            hull_rgba[..., 3] = (np.clip(q * 16.0, 0.0, 1.0) * 255.0).astype(np.uint8)
            frame.alpha_composite(Image.fromarray(hull_rgba, "RGBA"))

            sheet.alpha_composite(frame, (col * CW, row * CH))
    return sheet


def _draw_muzzle_star(d: ImageDraw.ImageDraw, center: tuple, dir_v: tuple, size: float, core_c: tuple, outer_c: tuple) -> None:
    cx, cy = center
    dx, dy = dir_v
    px, py = -dy, dx
    pts_outer = [
        (cx + dx * size * 1.45, cy + dy * size * 1.45),
        (cx + dx * size * 0.35 + px * size * 0.55, cy + dy * size * 0.35 + py * size * 0.55),
        (cx + px * size * 0.9, cy + py * size * 0.9),
        (cx - dx * size * 0.15 + px * size * 0.25, cy - dy * size * 0.15 + py * size * 0.25),
        (cx - dx * size * 0.3, cy - dy * size * 0.3),
        (cx - dx * size * 0.15 - px * size * 0.25, cy - dy * size * 0.15 - py * size * 0.25),
        (cx - px * size * 0.9, cy - py * size * 0.9),
        (cx + dx * size * 0.35 - px * size * 0.55, cy + dy * size * 0.35 - py * size * 0.55),
    ]
    d.polygon(pts_outer, fill=outer_c + (235,))
    r = max(2.0, size * 0.36)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=core_c + (255,))


def _draw_cksaturn_text(d: ImageDraw.ImageDraw, xy: tuple, text: str, size: int, fill: tuple, center_w: float = 0.0) -> None:
    f_main = ImageFont.truetype(f"{GAME}/assets/fonts/CkSaturnDemo.ttf", size)
    f_fb = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", max(10, size - 2))
    missing = {"G", "y", "ก", "ย"}
    total_w = sum(d.textlength(ch, font=(f_fb if ch in missing else f_main)) for ch in text)
    x = xy[0] + (center_w - total_w) * 0.5 if center_w > 0 else xy[0]
    y = xy[1]
    for ch in text:
        use_fb = ch in missing
        fn = f_fb if use_fb else f_main
        dy = 1 if use_fb else 0
        d.text((x, y + dy), ch, font=fn, fill=fill)
        if not use_fb:
            d.text((x + 0.45, y), ch, font=fn, fill=fill)
        x += d.textlength(ch, font=fn)


def update_cameo_icons_with_cksaturn() -> None:
    from process_sprites import BUILDINGS, UNITS, NAMES
    for name in BUILDINGS + UNITS:
        spr = Image.open(f"{SPR}/{name}_t1.png").convert("RGBA")
        W, H = 160, 120
        bg = Image.new("RGBA", (W, H))
        d = ImageDraw.Draw(bg)
        for y in range(H):
            t = y / H
            d.line([(0, y), (W, y)], fill=(int(26 + 28 * t), int(42 + 34 * t), int(68 + 38 * t), 255))
        for x in range(0, W, 16):
            d.line([(x, 0), (x, H)], fill=(255, 255, 255, 14))
        for y in range(0, H, 16):
            d.line([(0, y), (W, y)], fill=(255, 255, 255, 14))
        s = fit_rgba(spr, W - 14, H - 30)
        bg.alpha_composite(s, ((W - s.width) // 2, (H - 22 - s.height) // 2 + 2))
        d = ImageDraw.Draw(bg)
        d.rectangle([0, H - 23, W, H], fill=(10, 14, 22, 232))
        _draw_cksaturn_text(d, (0, H - 20), NAMES[name], 14, (255, 224, 96, 255), center_w=W)
        d.rectangle([0, 0, W - 1, H - 1], outline=(214, 168, 40, 255), width=3)
        bg.save(f"{ICO}/{name}.png", optimize=True)


def build_showcase_sheet_and_gif(sheets_t1: dict) -> None:
    """Create a static Animation Strip Chart + an Animated GIF showing Walk, Turn, and Shoot!"""
    units_order = ["gi", "rocketeer", "tank", "prism_tank", "miner", "kirov", "mcv"]
    labels = ["GI Soldier", "Rocketeer", "Battle Tank", "Prism Tank", "Ore Miner", "Kirov Airship", "MCV"]
    col_headers = ["Idle", "Move 1", "Move 2", "Move 3", "Move 4", "Shoot 1!", "Shoot 2", "Turn N", "Turn W"]

    cell_w, cell_h = 112, 102
    left_pad, top_pad = 150, 48
    W = left_pad + len(col_headers) * cell_w + 16
    H = top_pad + len(units_order) * cell_h + 16
    chart = Image.new("RGBA", (W, H), (18, 24, 34, 255))
    d = ImageDraw.Draw(chart)

    for ci, htxt in enumerate(col_headers):
        hx = left_pad + ci * cell_w
        col_c = (255, 130, 95, 255) if "Shoot" in htxt else ((120, 235, 255, 255) if "Turn" in htxt else (255, 224, 100, 255))
        _draw_cksaturn_text(d, (hx, 14), htxt, 17, col_c, center_w=cell_w)

    for ri, u in enumerate(units_order):
        ry = top_pad + ri * cell_h
        _draw_cksaturn_text(d, (14, ry + 38), labels[ri], 17, (235, 242, 255, 255))
        sh = sheets_t1[u]
        fw, fh = sh.width // 7, sh.height // 8
        picks = [(1, 0), (1, 1), (1, 2), (1, 3), (1, 4), (1, 5), (1, 6), (6, 1), (4, 1)]
        for ci, (r_idx, c_idx) in enumerate(picks):
            cx0 = left_pad + ci * cell_w
            d.rectangle([cx0 + 2, ry + 2, cx0 + cell_w - 3, ry + cell_h - 3], fill=(28, 42, 30, 255), outline=(65, 88, 70, 255))
            crop = sh.crop((c_idx * fw, r_idx * fh, (c_idx + 1) * fw, (r_idx + 1) * fh))
            crop = fit_rgba(crop, cell_w - 10, cell_h - 10)
            chart.alpha_composite(crop, (cx0 + (cell_w - crop.width) // 2, ry + (cell_h - crop.height) // 2))

    chart.save(f"{BRAIN}/unit_animations_chart.png")

    gif_frames = []
    seq = [
        (1, 1, "WALK / MOVE"), (1, 2, "WALK / MOVE"), (1, 3, "WALK / MOVE"), (1, 4, "WALK / MOVE"),
        (2, 1, "TURN (8-DIR)"), (3, 2, "TURN (8-DIR)"), (4, 3, "TURN (8-DIR)"), (5, 4, "TURN (8-DIR)"),
        (6, 1, "TURN (8-DIR)"), (7, 2, "TURN (8-DIR)"), (0, 3, "TURN (8-DIR)"), (1, 0, "AIM TARGET"),
        (1, 5, "FIRE / SHOOT!"), (1, 6, "RECOIL"), (1, 5, "FIRE / SHOOT!"), (1, 6, "RECOIL"),
    ]
    GW = len(units_order) * 124 + 20
    GH = 176
    for r_idx, c_idx, stage_lbl in seq:
        fr = Image.new("RGBA", (GW, GH), (22, 34, 24, 255))
        fd = ImageDraw.Draw(fr)
        _draw_cksaturn_text(fd, (16, 8), f"LIVE ANIMATION PREVIEW  -  [{stage_lbl}]", 18, (255, 225, 95, 255))
        for ui, u in enumerate(units_order):
            sh = sheets_t1[u]
            fw, fh = sh.width // 7, sh.height // 8
            ux = 10 + ui * 124
            fd.rectangle([ux + 2, 36, ux + 120, 148], fill=(32, 48, 32, 255), outline=(76, 108, 76, 255))
            crop = sh.crop((c_idx * fw, r_idx * fh, (c_idx + 1) * fw, (r_idx + 1) * fh))
            crop = fit_rgba(crop, 108, 102)
            fr.alpha_composite(crop, (ux + (122 - crop.width) // 2, 38 + (108 - crop.height) // 2))
            _draw_cksaturn_text(fd, (ux + 2, 152), labels[ui], 13, (215, 232, 250, 255), center_w=118)
        gif_frames.append(fr.convert("RGB"))

    gif_frames[0].save(
        f"{BRAIN}/unit_animations_preview.gif",
        save_all=True,
        append_images=gif_frames[1:],
        duration=130,
        loop=0,
    )


def main() -> None:
    import sys
    sys.path.insert(0, f"{GAME}/tools")
    update_cameo_icons_with_cksaturn()

    sheets_t1 = {}
    for u in ("gi", "rocketeer"):
        for t in (1, 2):
            sh = build_infantry_sheet(u, t)
            sh.save(f"{SHEETS}/{u}_t{t}.png", optimize=True)
            if t == 1:
                sheets_t1[u] = sh
        print("Built infantry sheet:", u)

    for u in ("tank", "prism_tank", "miner", "mcv"):
        for t in (1, 2):
            sh = build_vehicle_sheet(u, t)
            sh.save(f"{SHEETS}/{u}_t{t}.png", optimize=True)
            if t == 1:
                sheets_t1[u] = sh
        print("Built vehicle sheet:", u)

    for t in (1, 2):
        sh = build_kirov_sheet(t)
        sh.save(f"{SHEETS}/kirov_t{t}.png", optimize=True)
        if t == 1:
            sheets_t1["kirov"] = sh
    print("Built 3D 8-dir Kirov sheet")

    build_showcase_sheet_and_gif(sheets_t1)
    print("ALL_SHEETS_AND_GIF_OK")


if __name__ == "__main__":
    main()
