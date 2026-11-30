#!/usr/bin/env python3
"""Render every unit as a real low-poly 3D model from the game's isometric camera.

Run:  python3 tools/build_unit_models.py            (all units)
      python3 tools/build_unit_models.py tank gi    (only some)

For each unit and team this writes
  assets/sprites/sheets/<unit>_t<team>.png   7 columns x 8 rows
        rows = 8 screen headings (E, SE, S, SW, W, NW, N, NE)
        cols = 0 idle, 1-4 move/walk cycle, 5-6 firing (muzzle flash + recoil)
  assets/icons/<unit>.png                    160x120 sidebar cameo

Why 3D: every frame uses the same camera, the same sun direction as the buildings
and a soft shadow cast on the ground plane, so units sit *on* the map instead of floating.
The sheets are rendered at 2x and drawn at half size by the game (see IsoUtils.draw_unit).
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SHEETS = os.path.join(ROOT, "assets", "sprites", "sheets")
ICONS = os.path.join(ROOT, "assets", "icons")
FONT = os.path.join(ROOT, "assets", "fonts", "CkSaturnDemo.ttf")
os.makedirs(SHEETS, exist_ok=True)

SS = 2            # supersampling on top of the 2x output
PX_X = 64.0       # screen px (at 2x) per grid unit along (x - y)
PX_Y = 32.0       # screen px (at 2x) per grid unit along (x + y)
PX_Z = 60.0       # screen px (at 2x) per unit of height
VIEW = np.array([1.0, 1.0, PX_Y * 2 / PX_Z])
VIEW = VIEW / np.linalg.norm(VIEW)
SUN = np.array([-0.62, -0.18, 0.76])
SUN = SUN / np.linalg.norm(SUN)

TEAM = {1: (52, 118, 226), 2: (206, 40, 36)}

# ---------------------------------------------------------------- geometry
class Mesh:
    def __init__(self):
        self.tris = []   # (p0, p1, p2, rgb, emissive)

    def add(self, other):
        self.tris.extend(other.tris)
        return self

    def tri(self, a, b, c, col, emit=0.0):
        self.tris.append((np.array(a, float), np.array(b, float), np.array(c, float), col, emit))

    def quad(self, a, b, c, d, col, emit=0.0):
        self.tri(a, b, c, col, emit)
        self.tri(a, c, d, col, emit)

    def transformed(self, fn):
        m = Mesh()
        for a, b, c, col, e in self.tris:
            m.tris.append((fn(a), fn(b), fn(c), col, e))
        return m


def rot_z(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def rot_y(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rot_x(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def xf(mesh, R=None, t=(0, 0, 0), pivot=(0, 0, 0)):
    R = np.eye(3) if R is None else R
    pv = np.array(pivot, float)
    tv = np.array(t, float)
    return mesh.transformed(lambda p: R @ (p - pv) + pv + tv)


def box(c, s, col, emit=0.0, taper=1.0):
    """Axis aligned box centred at c with size s. taper<1 shrinks the top face (sloped armour)."""
    m = Mesh()
    cx, cy, cz = c
    hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
    tx, ty = hx * taper, hy * taper
    b = [(cx - hx, cy - hy, cz - hz), (cx + hx, cy - hy, cz - hz), (cx + hx, cy + hy, cz - hz), (cx - hx, cy + hy, cz - hz)]
    t = [(cx - tx, cy - ty, cz + hz), (cx + tx, cy - ty, cz + hz), (cx + tx, cy + ty, cz + hz), (cx - tx, cy + ty, cz + hz)]
    m.quad(t[0], t[1], t[2], t[3], col, emit)
    m.quad(b[3], b[2], b[1], b[0], col, emit)
    m.quad(b[0], b[1], t[1], t[0], col, emit)
    m.quad(b[1], b[2], t[2], t[1], col, emit)
    m.quad(b[2], b[3], t[3], t[2], col, emit)
    m.quad(b[3], b[0], t[0], t[3], col, emit)
    return m


def wedge(c, s, col, front_drop=0.6):
    """Box whose top slopes down toward +x (glacis plate / casemate)."""
    m = Mesh()
    cx, cy, cz = c
    hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
    zf = cz - hz + s[2] * (1 - front_drop)
    b = [(cx - hx, cy - hy, cz - hz), (cx + hx, cy - hy, cz - hz), (cx + hx, cy + hy, cz - hz), (cx - hx, cy + hy, cz - hz)]
    t = [(cx - hx, cy - hy, cz + hz), (cx + hx, cy - hy, zf), (cx + hx, cy + hy, zf), (cx - hx, cy + hy, cz + hz)]
    m.quad(t[0], t[1], t[2], t[3], col)
    m.quad(b[3], b[2], b[1], b[0], col)
    m.quad(b[0], b[1], t[1], t[0], col)
    m.quad(b[1], b[2], t[2], t[1], col)
    m.quad(b[2], b[3], t[3], t[2], col)
    m.quad(b[3], b[0], t[0], t[3], col)
    return m


def cyl(p0, p1, r, col, seg=10, emit=0.0, r1=None, caps=True):
    m = Mesh()
    p0 = np.array(p0, float)
    p1 = np.array(p1, float)
    r1 = r if r1 is None else r1
    ax = p1 - p0
    ax /= np.linalg.norm(ax)
    tmp = np.array([0, 0, 1.0]) if abs(ax[2]) < 0.9 else np.array([1.0, 0, 0])
    u = np.cross(ax, tmp)
    u /= np.linalg.norm(u)
    v = np.cross(ax, u)
    ring0, ring1 = [], []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        d = u * math.cos(a) + v * math.sin(a)
        ring0.append(p0 + d * r)
        ring1.append(p1 + d * r1)
    for i in range(seg):
        j = (i + 1) % seg
        m.quad(ring0[i], ring0[j], ring1[j], ring1[i], col, emit)
        if caps:
            m.tri(p1, ring1[i], ring1[j], col, emit)
            m.tri(p0, ring0[j], ring0[i], col, emit)
    return m


def ellipsoid(c, r, col, seg=12, rings=8, emit=0.0, band=None):
    """band: optional fn(lat_index, lon_index) -> colour override (for stripes)."""
    m = Mesh()
    c = np.array(c, float)
    pts = []
    for i in range(rings + 1):
        th = math.pi * i / rings
        row = []
        for j in range(seg):
            ph = 2 * math.pi * j / seg
            row.append(c + np.array([r[0] * math.cos(th), r[1] * math.sin(th) * math.cos(ph), r[2] * math.sin(th) * math.sin(ph)]))
        pts.append(row)
    for i in range(rings):
        for j in range(seg):
            k = (j + 1) % seg
            cc = band(i, j) if band else col
            m.quad(pts[i][j], pts[i + 1][j], pts[i + 1][k], pts[i][k], cc, emit)
    return m


def sphere(c, r, col, seg=8, emit=0.0):
    return ellipsoid(c, (r, r, r), col, seg, max(4, seg // 2 + 1), emit)


def flat_poly(pts, z, thick, col):
    """Extruded flat polygon (wings, fins) with given thickness."""
    m = Mesh()
    top = [(x, y, z + thick / 2) for x, y in pts]
    bot = [(x, y, z - thick / 2) for x, y in pts]
    for i in range(1, len(pts) - 1):
        m.tri(top[0], top[i], top[i + 1], col)
        m.tri(bot[0], bot[i + 1], bot[i], col)
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        m.quad(bot[i], bot[j], top[j], top[i], col)
    return m


# ---------------------------------------------------------------- rasterizer
def project(p, ox, oy, scale):
    return ((p[0] - p[1]) * PX_X * scale + ox, (p[0] + p[1]) * PX_Y * scale - p[2] * PX_Z * scale + oy)


def raster(mesh, W, H, ox, oy, scale, shadow=True):
    """Return RGBA float image (H, W, 4) with soft cast shadow underneath."""
    col = np.zeros((H, W, 3), np.float32)
    alpha = np.zeros((H, W), np.float32)
    zbuf = np.full((H, W), -1e9, np.float32)
    shadow_mask = np.zeros((H, W), np.float32)

    def fill(p2, depth3, rgb, target_shadow=False):
        xs = np.array([p2[0][0], p2[1][0], p2[2][0]])
        ys = np.array([p2[0][1], p2[1][1], p2[2][1]])
        x0, x1 = max(int(math.floor(xs.min())), 0), min(int(math.ceil(xs.max())), W - 1)
        y0, y1 = max(int(math.floor(ys.min())), 0), min(int(math.ceil(ys.max())), H - 1)
        if x1 < x0 or y1 < y0:
            return
        yy, xx = np.mgrid[y0:y1 + 1, x0:x1 + 1].astype(np.float32)
        xx += 0.5
        yy += 0.5
        (ax, ay), (bx, by), (cx, cy) = p2
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-6:
            return
        w0 = ((by - cy) * (xx - cx) + (cx - bx) * (yy - cy)) / den
        w1 = ((cy - ay) * (xx - cx) + (ax - cx) * (yy - cy)) / den
        w2 = 1 - w0 - w1
        inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if not inside.any():
            return
        if target_shadow:
            shadow_mask[y0:y1 + 1, x0:x1 + 1][inside] = 1.0
            return
        d = w0 * depth3[0] + w1 * depth3[1] + w2 * depth3[2]
        zb = zbuf[y0:y1 + 1, x0:x1 + 1]
        upd = inside & (d > zb)
        zb[upd] = d[upd]
        col[y0:y1 + 1, x0:x1 + 1][upd] = rgb
        alpha[y0:y1 + 1, x0:x1 + 1][upd] = 1.0

    for a, b, c, rgb, emit in mesh.tris:
        n = np.cross(b - a, c - a)
        ln = np.linalg.norm(n)
        if ln < 1e-9:
            continue
        n /= ln
        if np.dot(n, VIEW) < 0:
            n = -n  # meshes are not guaranteed to be consistently wound; light the visible side
        diff = max(0.0, float(np.dot(n, SUN)))
        up = max(0.0, n[2])
        lit = 0.42 + 0.62 * diff + 0.12 * up
        base = np.array(rgb, np.float32)
        shaded = base * lit
        if emit > 0:
            shaded = shaded * (1 - emit) + base * 1.15 * emit
        fill([project(p, ox, oy, scale) for p in (a, b, c)], [float(np.dot(p, VIEW)) for p in (a, b, c)], np.clip(shaded, 0, 255))
        if shadow:
            sp = []
            for p in (a, b, c):
                k = p[2] / SUN[2]
                q = p - SUN * k
                q[2] = 0.0
                sp.append(project(q, ox, oy, scale))
            fill(sp, None, None, target_shadow=True)

    img = np.zeros((H, W, 4), np.float32)
    if shadow:
        sh = Image.fromarray((shadow_mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3 * SS))
        sh = np.asarray(sh).astype(np.float32) / 255.0 * 0.42
        img[..., 3] = sh
    # dark outline 1px (output scale) around the silhouette: reads well on any terrain
    m = Image.fromarray((alpha * 255).astype(np.uint8))
    dil = np.asarray(m.filter(ImageFilter.MaxFilter(2 * SS + 1))).astype(np.float32) / 255.0
    rim = np.clip(dil - alpha, 0, 1) * 0.55
    a_out = rim + img[..., 3] * (1 - rim)
    img[..., :3] = 0
    img[..., 3] = a_out
    # composite model over shadow/rim
    final_a = alpha + img[..., 3] * (1 - alpha)
    rgb = col * alpha[..., None] + (np.array([14, 16, 18], np.float32) * (rim * (1 - alpha))[..., None])
    safe = np.where(final_a > 1e-5, final_a, 1.0)
    out = np.zeros((H, W, 4), np.float32)
    out[..., :3] = rgb / safe[..., None]
    out[..., 3] = final_a * 255
    return out


def to_image(arr):
    im = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")
    return im.resize((im.width // SS, im.height // SS), Image.LANCZOS)


# ---------------------------------------------------------------- palette helpers
def tc(team, f=1.0):
    r, g, b = TEAM[team]
    return (min(255, r * f), min(255, g * f), min(255, b * f))


STEEL = (116, 122, 124)
DSTEEL = (70, 74, 78)
TRACK = (62, 62, 60)
TRACK_L = (92, 90, 84)
OLIVE = (98, 110, 82)
SKIN = (222, 178, 140)
BLACK = (34, 36, 40)
GOLD = (226, 186, 70)


# ---------------------------------------------------------------- vehicle parts
def tracks(length, width_off, height, phase, z0=0.0, seg=8):
    m = Mesh()
    for side in (-1, 1):
        y = side * width_off
        m.add(box((0, y, z0 + height / 2), (length, 0.13, height), TRACK, taper=1.0))
        # tread links animated by phase
        for i in range(seg):
            t = ((i + phase * 0.25) % seg) / seg
            x = -length / 2 + t * length
            m.add(box((x, y + side * 0.066, z0 + height * 0.55), (length / seg * 0.45, 0.006, height * 0.8), TRACK_L))
        # road wheels
        for i in range(4):
            x = -length / 2 + length * (i + 0.5) / 4
            m.add(cyl((x, y + side * 0.068, z0 + height * 0.45), (x, y + side * 0.075, z0 + height * 0.45), height * 0.36, (90, 92, 92), seg=8))
    return m


def wheels(xs, y_off, r, z=None, phase=0.0):
    m = Mesh()
    z = r if z is None else z
    for x in xs:
        for side in (-1, 1):
            y = side * y_off
            m.add(cyl((x, y - side * 0.04, z), (x, y + side * 0.04, z), r, TRACK, seg=10))
            m.add(cyl((x, y + side * 0.041, z), (x, y + side * 0.046, z), r * 0.55, (120, 120, 116), seg=8))
    return m


def model_tank(team, frame, phase):
    m = Mesh()
    m.add(tracks(0.86, 0.26, 0.14, phase))
    m.add(box((0.0, 0, 0.17), (0.78, 0.40, 0.10), OLIVE, taper=0.92))
    m.add(wedge((0.33, 0, 0.17), (0.14, 0.40, 0.10), OLIVE, 0.7))
    m.add(box((-0.33, 0, 0.21), (0.12, 0.36, 0.04), DSTEEL))           # engine deck
    for side in (-1, 1):
        m.add(box((0.0, side * 0.205, 0.17), (0.66, 0.012, 0.05), tc(team, 0.85)))   # team side skirts
    rec = -0.05 if frame == 5 else (-0.02 if frame == 6 else 0.0)
    tur = Mesh()
    tur.add(box((-0.04, 0, 0.28), (0.34, 0.30, 0.11), OLIVE, taper=0.86))
    tur.add(box((-0.05, 0.155, 0.28), (0.26, 0.012, 0.06), tc(team)))   # team stripes
    tur.add(box((-0.05, -0.155, 0.28), (0.26, 0.012, 0.06), tc(team)))
    tur.add(box((-0.18, 0, 0.345), (0.08, 0.10, 0.03), DSTEEL))         # hatch
    tur.add(cyl((0.12 + rec, 0, 0.29), (0.56 + rec, 0, 0.29), 0.024, DSTEEL, seg=8))
    tur.add(cyl((0.50 + rec, 0, 0.29), (0.56 + rec, 0, 0.29), 0.034, DSTEEL, seg=8))
    m.add(tur)
    return m, (0.6 + rec, 0, 0.29)


def model_tank_destroyer(team, frame, phase):
    m = Mesh()
    m.add(tracks(0.92, 0.27, 0.13, phase))
    m.add(box((-0.06, 0, 0.16), (0.74, 0.44, 0.08), (104, 104, 88)))
    m.add(wedge((0.02, 0, 0.25), (0.62, 0.40, 0.12), (104, 104, 88), 0.55))   # low casemate
    m.add(box((-0.1, 0.205, 0.24), (0.36, 0.012, 0.05), tc(team)))
    m.add(box((-0.1, -0.205, 0.24), (0.36, 0.012, 0.05), tc(team)))
    rec = -0.06 if frame == 5 else (-0.025 if frame == 6 else 0.0)
    m.add(cyl((0.28 + rec, 0, 0.25), (0.82 + rec, 0, 0.25), 0.026, DSTEEL, seg=8))
    m.add(cyl((0.74 + rec, 0, 0.25), (0.82 + rec, 0, 0.25), 0.04, DSTEEL, seg=8))   # muzzle brake
    return m, (0.86 + rec, 0, 0.25)


def model_prism_tank(team, frame, phase):
    m = Mesh()
    m.add(tracks(0.82, 0.25, 0.13, phase))
    m.add(box((0, 0, 0.17), (0.72, 0.38, 0.09), (150, 160, 170), taper=0.9))
    m.add(box((-0.02, 0.19, 0.18), (0.5, 0.012, 0.05), tc(team)))
    m.add(box((-0.02, -0.19, 0.18), (0.5, 0.012, 0.05), tc(team)))
    m.add(cyl((0, 0, 0.21), (0, 0, 0.34), 0.07, (170, 178, 188), seg=8))
    glow = 0.9 if frame in (5, 6) else 0.55
    # crystal (octahedron-ish)
    top, bot = np.array([0, 0, 0.56]), np.array([0, 0, 0.34])
    ring = [np.array([math.cos(a) * 0.09, math.sin(a) * 0.09, 0.44]) for a in np.linspace(0, 2 * math.pi, 7)[:-1]]
    for i in range(6):
        j = (i + 1) % 6
        m.tri(top, ring[i], ring[j], (110, 236, 255), glow)
        m.tri(bot, ring[j], ring[i], (60, 180, 230), glow)
    return m, (0, 0, 0.56)


def model_tesla_tank(team, frame, phase):
    m = Mesh()
    m.add(tracks(0.84, 0.27, 0.14, phase))
    m.add(box((0, 0, 0.18), (0.76, 0.44, 0.10), (96, 72, 64), taper=0.9))
    m.add(box((0, 0, 0.27), (0.42, 0.34, 0.09), tc(team, 0.8), taper=0.8))
    glow = 1.0 if frame in (5, 6) else 0.5
    for y in (-0.09, 0.09):
        m.add(cyl((0.02, y, 0.31), (0.02, y, 0.47), 0.03, (60, 62, 70), seg=8))
        for k, z in enumerate((0.36, 0.41, 0.46)):
            m.add(cyl((0.02, y, z), (0.02, y, z + 0.015), 0.055 - k * 0.008, (196, 120, 60), seg=10))
        m.add(sphere((0.02, y, 0.5), 0.045, (120, 200, 255), seg=8, emit=glow))
    return m, (0.02, 0, 0.52)


def model_miner(team, frame, phase):
    m = Mesh()
    m.add(wheels((-0.3, -0.05, 0.3), 0.22, 0.085))
    m.add(box((-0.05, 0, 0.13), (0.86, 0.40, 0.06), DSTEEL))
    m.add(box((0.30, 0, 0.23), (0.22, 0.36, 0.16), (214, 168, 52), taper=0.85))          # cab
    m.add(box((0.37, 0, 0.27), (0.04, 0.30, 0.07), (70, 110, 140)))                     # windscreen
    m.add(box((-0.14, 0, 0.25), (0.50, 0.42, 0.18), (196, 152, 48), taper=0.9))          # hopper
    m.add(box((-0.14, 0.212, 0.25), (0.44, 0.01, 0.07), tc(team)))
    m.add(box((-0.14, -0.212, 0.25), (0.44, 0.01, 0.07), tc(team)))
    dig = 0.35 if frame == 5 else (0.15 if frame == 6 else 0.0)
    scoop = box((0.52, 0, 0.08), (0.12, 0.40, 0.06), (150, 150, 146))
    m.add(xf(scoop, rot_y(dig), pivot=(0.44, 0, 0.14)))
    return m, None


def model_mcv(team, frame, phase):
    m = Mesh()
    m.add(wheels((-0.42, -0.18, 0.06, 0.38), 0.26, 0.09))
    m.add(box((0, 0, 0.14), (1.06, 0.48, 0.06), DSTEEL))
    m.add(box((0.42, 0, 0.26), (0.22, 0.42, 0.18), tc(team, 0.85), taper=0.85))
    m.add(box((0.50, 0, 0.30), (0.04, 0.34, 0.08), (70, 110, 140)))
    m.add(box((-0.12, 0, 0.27), (0.70, 0.46, 0.20), (172, 168, 150), taper=0.92))
    m.add(box((-0.12, 0.233, 0.27), (0.6, 0.01, 0.06), tc(team)))
    m.add(box((-0.12, -0.233, 0.27), (0.6, 0.01, 0.06), tc(team)))
    m.add(cyl((-0.3, 0.1, 0.37), (0.25, 0.1, 0.48), 0.025, GOLD, seg=6))   # folded crane
    m.add(box((-0.3, 0.1, 0.39), (0.08, 0.08, 0.06), GOLD))
    m.add(sphere((0.2, -0.12, 0.40), 0.035, (90, 255, 140), seg=6, emit=0.6 if phase % 2 == 0 else 0.2))
    return m, None


def model_kirov(team, frame, phase):
    m = Mesh()
    L = 0.85

    def band(i, j):
        return GOLD if i in (2, 4, 6) else tc(team)
    m.add(ellipsoid((0, 0, 0.75), (L, 0.32, 0.30), tc(team), seg=14, rings=10, band=band))
    m.add(box((0.05, 0, 0.42), (0.42, 0.16, 0.10), DSTEEL))                      # gondola
    m.add(box((0.27, 0, 0.42), (0.04, 0.12, 0.05), (220, 200, 80), emit=0.4))
    for side in (-1, 1):
        m.add(flat_poly([(-0.62, 0), (-0.95, 0), (-0.98, side * 0.32), (-0.80, side * 0.30)], 0.75, 0.02, tc(team, 0.7)))
    m.add(xf(flat_poly([(-0.62, 0), (-0.95, 0), (-0.98, 0.28), (-0.80, 0.26)], 0, 0.02, tc(team, 0.7)), rot_x(math.pi / 2), t=(0, 0, 0.75)))
    # nose grin
    m.add(box((0.80, 0, 0.66), (0.06, 0.20, 0.03), (240, 240, 236)))
    # propellers
    ang = phase * math.pi / 4
    for y in (-0.36, 0.36):
        m.add(cyl((-0.2, y * 0.75, 0.62), (-0.2, y, 0.62), 0.02, DSTEEL, seg=6))
        blade = box((-0.26, y, 0.62), (0.01, 0.02, 0.22), (60, 60, 64))
        m.add(xf(blade, rot_x(ang), pivot=(-0.26, y, 0.62)))
    return m, (0.05, 0, 0.36)


def model_black_eagle(team, frame, phase):
    m = Mesh()
    z = 0.62
    m.add(cyl((-0.42, 0, z), (0.30, 0, z), 0.07, (76, 80, 88), seg=10))
    m.add(cyl((0.30, 0, z), (0.52, 0, z), 0.07, (76, 80, 88), seg=10, r1=0.01))
    m.add(ellipsoid((0.20, 0, z + 0.05), (0.12, 0.04, 0.04), (80, 150, 200), seg=8, rings=5, emit=0.3))
    m.add(flat_poly([(0.15, 0), (-0.25, 0.48), (-0.36, 0.48), (-0.28, 0), (-0.36, -0.48), (-0.25, -0.48)], z - 0.02, 0.02, (96, 100, 108)))
    m.add(flat_poly([(-0.06, 0.2), (-0.22, 0.42), (-0.28, 0.42), (-0.2, 0.2)], z - 0.01, 0.025, tc(team)))
    m.add(flat_poly([(-0.06, -0.2), (-0.22, -0.42), (-0.28, -0.42), (-0.2, -0.2)], z - 0.01, 0.025, tc(team)))
    for y in (-0.08, 0.08):
        m.add(xf(flat_poly([(-0.26, 0), (-0.44, 0), (-0.46, 0.16), (-0.36, 0.16)], 0, 0.015, (90, 94, 102)), rot_x(math.pi / 2 - y * 2), t=(0, y, z)))
    flame = 0.08 + 0.04 * (phase % 2)
    m.add(cyl((-0.42, 0, z), (-0.42 - flame, 0, z), 0.05, (255, 170, 60), seg=8, r1=0.01, emit=1.0))
    return m, (0.4, 0, z - 0.05)


# ---------------------------------------------------------------- infantry
INF = {
    # uniform, helmet/hat, pants, extra
    "gi":        dict(body=(86, 104, 64), hat=(78, 96, 58), legs=(70, 84, 54), weapon="rifle"),
    "conscript": dict(body=(120, 88, 58), hat=(70, 56, 44), legs=(86, 66, 46), weapon="rifle", ushanka=True),
    "rocketeer": dict(body=(92, 102, 110), hat=(200, 200, 196), legs=(70, 78, 86), weapon="launcher"),
    "sniper":    dict(body=(66, 82, 48), hat=(56, 70, 40), legs=(58, 70, 42), weapon="long", ghillie=True),
    "seal":      dict(body=(36, 40, 46), hat=(30, 34, 40), legs=(30, 34, 40), weapon="smg", beret=True),
    "desolator": dict(body=(168, 170, 62), hat=(150, 152, 56), legs=(120, 122, 50), weapon="rad", mask=True),
}


def model_infantry(kind, team, frame, phase):
    s = INF[kind]
    m = Mesh()
    h = 1.0  # overall scale tweak
    walking = 1 <= frame <= 4
    swing = [0.55, 0.0, -0.55, 0.0][phase % 4] if walking else 0.0
    lift = [0.0, 1.0, 0.0, -1.0][phase % 4] if walking else 0.0
    firing = frame in (5, 6)
    bob = abs(math.sin(phase * math.pi / 2)) * 0.012 if walking else 0.0
    hip = 0.30 + bob

    # legs pivot at hip
    for side, sgn in ((-1, 1), (1, -1)):
        leg = box((0, side * 0.045, hip - 0.15), (0.07, 0.065, 0.30), s["legs"])
        leg.add(box((0.02, side * 0.045, hip - 0.29), (0.10, 0.07, 0.04), BLACK))     # boots
        up = 0.05 if lift * sgn > 0 else 0.0                                           # swing leg lifts on passing frames
        m.add(xf(leg, rot_y(sgn * swing - (0.35 if up else 0.0)), t=(0, 0, up), pivot=(0, 0, hip)))
    # torso
    torso = box((0, 0, hip + 0.13), (0.11, 0.16, 0.26), s["body"], taper=0.92)
    torso.add(box((0, 0.084, hip + 0.19), (0.08, 0.014, 0.07), tc(team)))          # shoulder patches
    torso.add(box((0, -0.084, hip + 0.19), (0.08, 0.014, 0.07), tc(team)))
    if kind != "desolator":
        torso.add(box((-0.085, 0, hip + 0.15), (0.06, 0.12, 0.13), tc(team, 0.8)))   # team-coloured backpack
    if s.get("ghillie"):
        for k in range(6):
            a = k * 1.05
            torso.add(box((math.cos(a) * 0.05, math.sin(a) * 0.07, hip + 0.06 + (k % 3) * 0.07), (0.05, 0.05, 0.05), (74 + k * 6, 92, 50)))
    if kind == "desolator":
        torso.add(cyl((-0.10, 0, hip + 0.04), (-0.10, 0, hip + 0.30), 0.06, (80, 84, 60), seg=8))   # rad tank
        torso.add(sphere((-0.10, 0, hip + 0.31), 0.05, (120, 255, 90), seg=6, emit=0.7))
    m.add(torso)
    # head
    m.add(sphere((0.01, 0, hip + 0.33), 0.055, SKIN, seg=8))
    if s.get("ushanka"):
        m.add(box((0, 0, hip + 0.375), (0.13, 0.15, 0.06), s["hat"]))
        m.add(box((-0.01, 0.075, hip + 0.33), (0.08, 0.02, 0.07), s["hat"]))
        m.add(box((-0.01, -0.075, hip + 0.33), (0.08, 0.02, 0.07), s["hat"]))
    elif s.get("beret"):
        m.add(box((-0.005, 0, hip + 0.38), (0.1, 0.11, 0.025), s["hat"]))
    elif s.get("mask"):
        m.add(sphere((0.01, 0, hip + 0.34), 0.068, s["hat"], seg=8))
        m.add(box((0.06, 0, hip + 0.33), (0.02, 0.07, 0.035), (60, 220, 90), emit=0.5))
    else:
        m.add(ellipsoid((0.0, 0, hip + 0.365), (0.075, 0.075, 0.04), s["hat"], seg=8, rings=4))
    # arms + weapon (arms forward when firing / carrying)
    arm_a = -0.85 if firing or s["weapon"] in ("rifle", "smg", "long", "rad") else 0.0
    for side in (-1, 1):
        sw = 0.0 if arm_a else (swing * 0.8 * (-1 if side > 0 else 1))
        arm = box((0, side * 0.1, hip + 0.12), (0.05, 0.05, 0.2), s["body"])
        m.add(xf(arm, rot_y(arm_a + sw), pivot=(0, side * 0.1, hip + 0.22)))
    wz = hip + 0.18 if arm_a else hip + 0.15
    w = s["weapon"]
    muzzle = None
    if w in ("rifle", "smg"):
        ln = 0.26 if w == "rifle" else 0.18
        m.add(box((0.10 + ln / 2, 0.03, wz), (ln, 0.025, 0.035), (40, 40, 42)))
        muzzle = (0.12 + ln, 0.03, wz)
    elif w == "long":
        m.add(box((0.24, 0.03, wz + 0.01), (0.40, 0.02, 0.03), (40, 40, 42)))
        m.add(box((0.10, 0.03, wz + 0.04), (0.08, 0.02, 0.025), (30, 30, 30)))
        muzzle = (0.45, 0.03, wz + 0.01)
    elif w == "launcher":
        m.add(cyl((-0.14, -0.07, hip + 0.27), (0.24, -0.07, hip + 0.27), 0.035, (112, 118, 92), seg=8))
        muzzle = (0.26, -0.07, hip + 0.27)
    elif w == "rad":
        m.add(cyl((0.04, 0.04, wz), (0.32, 0.04, wz), 0.03, (80, 84, 60), seg=8))
        m.add(cyl((0.28, 0.04, wz), (0.34, 0.04, wz), 0.04, (120, 255, 90), seg=8, emit=0.8))
        muzzle = (0.36, 0.04, wz)
    return xf(m, np.eye(3) * h), muzzle


# ---------------------------------------------------------------- unit table
# name: (builder, cell_w, cell_h (output px at 2x), ground anchor y in cell, scale, flash colour)
UNITS = {
    "gi":             (lambda t, f, p: model_infantry("gi", t, f, p), 96, 112, 98, 1.15, (255, 220, 120)),
    "conscript":      (lambda t, f, p: model_infantry("conscript", t, f, p), 96, 112, 98, 1.15, (255, 220, 120)),
    "rocketeer":      (lambda t, f, p: model_infantry("rocketeer", t, f, p), 96, 112, 98, 1.15, (255, 170, 80)),
    "sniper":         (lambda t, f, p: model_infantry("sniper", t, f, p), 96, 112, 98, 1.15, (255, 240, 180)),
    "seal":           (lambda t, f, p: model_infantry("seal", t, f, p), 96, 112, 98, 1.15, (255, 220, 120)),
    "desolator":      (lambda t, f, p: model_infantry("desolator", t, f, p), 96, 112, 98, 1.15, (140, 255, 90)),
    "tank":           (model_tank, 192, 160, 108, 1.28, (255, 200, 90)),
    "tank_destroyer": (model_tank_destroyer, 192, 160, 108, 1.28, (255, 200, 90)),
    "prism_tank":     (model_prism_tank, 192, 160, 108, 1.28, (150, 240, 255)),
    "tesla_tank":     (model_tesla_tank, 192, 160, 108, 1.28, (150, 210, 255)),
    "miner":          (model_miner, 192, 160, 108, 1.28, None),
    "mcv":            (model_mcv, 240, 192, 128, 1.22, None),
    "kirov":          (model_kirov, 288, 224, 176, 1.15, None),
    "black_eagle":    (model_black_eagle, 208, 176, 132, 1.25, (255, 200, 110)),
}
AIR = {"kirov", "black_eagle"}


def heading_for_row(row):
    phi = row * math.pi / 4  # screen angle
    sx, sy = math.cos(phi), math.sin(phi)
    gx = sx / PX_X + sy / PX_Y
    gy = sy / PX_Y - sx / PX_X
    return math.atan2(gy, gx)


def draw_flash(im, x, y, colour, big):
    d = ImageDraw.Draw(im)
    r = 11 if big else 6
    for k in range(8):
        a = k * math.pi / 4
        rr = r * (1.0 if k % 2 == 0 else 0.5)
        d.polygon([(x, y), (x + math.cos(a - 0.3) * rr * 0.4, y + math.sin(a - 0.3) * rr * 0.4),
                   (x + math.cos(a) * rr, y + math.sin(a) * rr),
                   (x + math.cos(a + 0.3) * rr * 0.4, y + math.sin(a + 0.3) * rr * 0.4)], fill=colour + (230,))
    d.ellipse([x - r * 0.45, y - r * 0.45, x + r * 0.45, y + r * 0.45], fill=(255, 255, 230, 255))


def render_frame(name, team, row, col, scale_mul=1.0):
    builder, cw, ch, ay, sc, flash = UNITS[name]
    phase = (col - 1) if 1 <= col <= 4 else 0
    if name in ("kirov", "black_eagle"):
        phase = col
    mesh, muzzle = builder(team, col, phase)
    a = heading_for_row(row)
    R = rot_z(a)
    mesh = xf(mesh, R)
    W, H = cw * SS, ch * SS
    ox, oy = W / 2, ay * SS
    arr = raster(mesh, W, H, ox, oy, sc * SS * scale_mul, shadow=name not in AIR)
    im = to_image(arr)
    if flash and col in (5, 6) and muzzle is not None:
        mp = R @ np.array(muzzle, float)
        x, y = project(mp, cw / 2, ay, sc * scale_mul)
        draw_flash(im, x, y, flash, col == 5)
    return im


def build_sheet(name, team):
    _, cw, ch, _, _, _ = UNITS[name]
    sheet = Image.new("RGBA", (cw * 7, ch * 8), (0, 0, 0, 0))
    for row in range(8):
        for col in range(7):
            sheet.alpha_composite(render_frame(name, team, row, col), (col * cw, row * ch))
    sheet.save(os.path.join(SHEETS, f"{name}_t{team}.png"), optimize=True)
    return sheet


LABELS = {
    "gi": "GI", "conscript": "Conscript", "rocketeer": "Rocketeer", "sniper": "Sniper",
    "seal": "Navy SEAL", "desolator": "Desolator", "tank": "Battle Tank", "tank_destroyer": "Tank Destroyer",
    "prism_tank": "Prism Tank", "tesla_tank": "Tesla Tank", "miner": "Ore Miner", "mcv": "MCV",
    "kirov": "Kirov Airship", "black_eagle": "Black Eagle",
}


def build_icon(name):
    _, cw, ch, ay, _, _ = UNITS[name]
    zoom = 2.4 if name in INF else (1.25 if name not in ("kirov", "mcv") else 0.8)
    # render the SE-facing idle model at icon zoom on a larger canvas
    builder = UNITS[name][0]
    mesh, _ = builder(1, 0, 0)
    mesh = xf(mesh, rot_z(heading_for_row(1)))
    W, H = 160 * SS * 2, 120 * SS * 2
    gy = 0.84 if name not in AIR else 1.15
    arr = raster(mesh, W, H, W / 2, H * gy, SS * 2 * zoom, shadow=name not in AIR)
    model = to_image(arr).resize((160, 120), Image.LANCZOS)
    bg = Image.new("RGBA", (160, 120), (18, 28, 44, 255))
    d = ImageDraw.Draw(bg)
    for x in range(0, 160, 16):
        d.line([(x, 0), (x, 120)], fill=(34, 50, 74, 255))
    for y in range(0, 120, 16):
        d.line([(0, y), (160, y)], fill=(34, 50, 74, 255))
    bg.alpha_composite(model)
    d = ImageDraw.Draw(bg)
    d.rectangle([0, 96, 160, 120], fill=(8, 12, 18, 220))
    try:
        font = ImageFont.truetype(FONT, 15)
    except OSError:
        font = ImageFont.load_default()
    label = LABELS.get(name, name)
    tw = d.textlength(label, font=font)
    d.text(((160 - tw) / 2, 99), label, font=font, fill=(240, 200, 90, 255))
    d.rectangle([0, 0, 159, 119], outline=(60, 84, 116, 255))
    bg.save(os.path.join(ICONS, f"{name}.png"))


if __name__ == "__main__":
    names = sys.argv[1:] or list(UNITS.keys())
    for n in names:
        for t in (1, 2):
            build_sheet(n, t)
        build_icon(n)
        print("rendered", n)
