#!/usr/bin/env python3
"""Generate the environment prop sprites (rocks, trees, ore, gems) for all biomes.

Run:  python3 tools/build_env_sprites.py
Writes assets/sprites/{rock_cliff,rock_ice,rock_desert,tree_pine,tree_snow,tree_palm,ore_gold,ore_gem}.png

Sprites are drawn at 4x and downsampled for smooth anti-aliased edges. They have no baked
ground disc: soft shadows are drawn by the game and the terrain shader stains the ground.
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sprites")
SS = 4  # supersampling factor


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c[:3]) + ((c[3],) if len(c) > 3 else (255,))


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)


def canvas(w, h):
    return Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))


def finish(img, w, h, name):
    out = img.resize((w, h), Image.LANCZOS)
    out.save(os.path.join(OUT, name + ".png"))
    print("wrote", name, out.size)


def P(pts):
    return [(x * SS, y * SS) for x, y in pts]


# ---------------------------------------------------------------- rocks
def boulder(d, cx, cy, r, base, rng, snow=None, layered=False):
    """Faceted low-poly boulder: a ring of points around a peak, lit from the top-left."""
    n = rng.randint(6, 8)
    ring = []
    for i in range(n):
        a = math.pi * 2 * i / n + rng.uniform(-0.25, 0.25)
        rr = r * rng.uniform(0.82, 1.08)
        ring.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr * 0.55))
    peak = (cx + rng.uniform(-r * 0.15, r * 0.1), cy - r * rng.uniform(0.75, 1.0))
    light = (-0.6, -0.8)
    for i in range(n):
        p1, p2 = ring[i], ring[(i + 1) % n]
        mx, my = (p1[0] + p2[0]) / 2 - cx, (p1[1] + p2[1]) / 2 - cy
        ln = math.hypot(mx, my) or 1
        dot = (mx / ln) * light[0] + (my / ln) * light[1]
        lit = 0.9 + 0.32 * dot
        if my > 0:
            lit *= 0.9  # front faces slightly darker
        col = shade(base, lit)
        d.polygon(P([p1, p2, peak]), fill=col)
        if layered:
            # sandstone strata lines
            for k in (0.35, 0.6):
                a1 = (p1[0] + (peak[0] - p1[0]) * k, p1[1] + (peak[1] - p1[1]) * k)
                a2 = (p2[0] + (peak[0] - p2[0]) * k, p2[1] + (peak[1] - p2[1]) * k)
                d.line(P([a1, a2]), fill=shade(base, lit * 0.78), width=SS)
        if snow is not None and my < r * 0.2:
            k = 0.55
            a1 = (p1[0] + (peak[0] - p1[0]) * k, p1[1] + (peak[1] - p1[1]) * k)
            a2 = (p2[0] + (peak[0] - p2[0]) * k, p2[1] + (peak[1] - p2[1]) * k)
            d.polygon(P([a1, a2, peak]), fill=shade(snow, 0.9 + 0.15 * dot))
    # dark crevice outline
    d.line(P(ring + [ring[0]]), fill=shade(base, 0.45), width=SS)


def make_rock(name, base, seed, snow=None, layered=False):
    w, h = 144, 112
    img = canvas(w, h)
    d = ImageDraw.Draw(img)
    rng = random.Random(seed)
    # back to front so nearer boulders overlap
    specs = [(52, 62, 26), (92, 64, 24), (72, 78, 30), (40, 84, 16), (106, 86, 15)]
    for cx, cy, r in specs:
        boulder(d, cx + rng.uniform(-3, 3), cy, r, shade(base, rng.uniform(0.9, 1.08)), rng, snow, layered)
    finish(img, w, h, name)


# ---------------------------------------------------------------- trees
def make_pine(name, dark, light, snow=None, seed=1):
    w, h = 128, 168
    img = canvas(w, h)
    d = ImageDraw.Draw(img)
    rng = random.Random(seed)
    cx = 64
    trunk = (92, 62, 38, 255)
    d.rectangle(P([(cx - 5, 138), (cx + 5, 160)]), fill=shade(trunk, 0.8))
    d.rectangle(P([(cx - 5, 138), (cx, 160)]), fill=trunk)
    tiers = [(140, 50, 44), (112, 42, 40), (86, 33, 36), (62, 24, 32), (40, 15, 26)]
    for i, (base_y, half_w, th) in enumerate(tiers):
        top = base_y - th - 18
        jag = []
        steps = 9
        for k in range(steps + 1):
            t = k / steps
            x = cx - half_w + 2 * half_w * t
            y = base_y + (6 if k % 2 == 0 else 0) - abs(t - 0.5) * 10 + rng.uniform(-1.5, 1.5)
            jag.append((x, y))
        # left (lit) and right (shaded) halves
        mid = (cx, base_y + 4)
        d.polygon(P([(cx, top)] + jag), fill=light)
        right = [(cx, top), mid] + [p for p in jag if p[0] > cx + 0.5]
        d.polygon(P(right), fill=dark)
        if snow is not None:
            sw = half_w * 0.62
            d.polygon(P([(cx, top + 1), (cx - sw, top + th * 0.62), (cx - sw * 0.4, top + th * 0.5),
                         (cx, top + th * 0.68), (cx + sw * 0.5, top + th * 0.5), (cx + sw, top + th * 0.6)]),
                      fill=snow)
    finish(img, w, h, name)


def make_palm(name, seed=3):
    w, h = 144, 172
    img = canvas(w, h)
    d = ImageDraw.Draw(img)
    rng = random.Random(seed)
    # curved segmented trunk
    pts = []
    for i in range(15):
        t = i / 14
        x = 60 + math.sin(t * 2.2) * 18 * t
        y = 164 - t * 104
        pts.append((x, y))
    for i in range(len(pts) - 1):
        wdt = 9 - i * 0.3
        a, b = pts[i], pts[i + 1]
        col = (138, 98, 58, 255) if i % 2 == 0 else (118, 82, 48, 255)
        d.polygon(P([(a[0] - wdt, a[1]), (a[0] + wdt * 0.6, a[1]), (b[0] + wdt * 0.6, b[1]), (b[0] - wdt, b[1])]), fill=col)
        d.polygon(P([(a[0] + wdt * 0.2, a[1]), (a[0] + wdt * 0.6, a[1]), (b[0] + wdt * 0.6, b[1]), (b[0] + wdt * 0.2, b[1])]),
                  fill=shade(col, 0.75))
    crown = pts[-1]
    fronds = 9
    for k in range(fronds):
        ang = math.pi * 2 * k / fronds + rng.uniform(-0.15, 0.15)
        length = rng.uniform(40, 54)
        droop = 26
        base_col = (52, 138, 52, 255) if math.sin(ang) < 0.2 else (36, 104, 40, 255)
        spine = []
        for s in range(9):
            t = s / 8
            x = crown[0] + math.cos(ang) * length * t
            y = crown[1] + math.sin(ang) * length * 0.42 * t + droop * t * t - 4
            spine.append((x, y))
        for s in range(len(spine) - 1):
            a, b = spine[s], spine[s + 1]
            wd = 9 * (1 - s / 8) + 1.5
            nx, ny = -(b[1] - a[1]), b[0] - a[0]
            ln = math.hypot(nx, ny) or 1
            nx, ny = nx / ln * wd, ny / ln * wd
            d.polygon(P([(a[0] + nx, a[1] + ny), (b[0] + nx * 0.8, b[1] + ny * 0.8), b, a]), fill=base_col)
            d.polygon(P([(a[0] - nx, a[1] - ny), (b[0] - nx * 0.8, b[1] - ny * 0.8), b, a]), fill=shade(base_col, 0.78))
    for k in range(3):
        cx, cy = crown[0] + (k - 1) * 6, crown[1] + 4 + (k % 2) * 3
        d.ellipse(P([(cx - 5, cy - 5), (cx + 5, cy + 5)]), fill=(96, 64, 34, 255))
    finish(img, w, h, name)


# ---------------------------------------------------------------- ore & gems
def make_ore(name, seed=5):
    w, h = 128, 84
    img = canvas(w, h)
    d = ImageDraw.Draw(img)
    rng = random.Random(seed)
    spots = [(rng.uniform(22, 106), rng.uniform(30, 70)) for _ in range(24)]
    spots.sort(key=lambda p: p[1])
    for x, y in spots:
        s = rng.uniform(8, 14)
        top = (x, y - s * 0.9)
        l = (x - s, y - s * 0.25)
        r = (x + s, y - s * 0.25)
        b = (x, y + s * 0.45)
        d.polygon(P([top, l, b]), fill=(250, 214, 82, 255))
        d.polygon(P([top, r, b]), fill=(198, 148, 34, 255))
        d.polygon(P([top, (x - s * 0.45, y - s * 0.55), (x, y - s * 0.3)]), fill=(255, 244, 170, 255))
        d.line(P([l, b, r]), fill=(120, 82, 18, 255), width=SS)
    finish(img, w, h, name)


def make_gem(name, seed=7):
    w, h = 128, 84
    img = canvas(w, h)
    d = ImageDraw.Draw(img)
    rng = random.Random(seed)
    spots = [(rng.uniform(24, 104), rng.uniform(36, 72)) for _ in range(13)]
    spots.sort(key=lambda p: p[1])
    for x, y in spots:
        hgt = rng.uniform(20, 36)
        wd = rng.uniform(6, 10)
        lean = rng.uniform(-5, 5)
        tip = (x + lean, y - hgt)
        l = (x - wd, y - hgt * 0.25)
        r = (x + wd, y - hgt * 0.25)
        b = (x, y + 3)
        d.polygon(P([tip, l, b]), fill=(222, 120, 255, 255))
        d.polygon(P([tip, r, b]), fill=(150, 48, 196, 255))
        d.polygon(P([tip, (tip[0] - wd * 0.35, tip[1] + hgt * 0.35), (tip[0], tip[1] + hgt * 0.5)]), fill=(250, 210, 255, 255))
        d.line(P([tip, b]), fill=(255, 190, 255, 200), width=SS)
    finish(img, w, h, name)


if __name__ == "__main__":
    make_rock("rock_cliff", (128, 124, 116, 255), 11)
    make_rock("rock_ice", (132, 156, 182, 255), 12, snow=(240, 248, 255, 255))
    make_rock("rock_desert", (186, 124, 72, 255), 13, layered=True)
    make_pine("tree_pine", (24, 88, 40, 255), (44, 128, 58, 255), seed=1)
    make_pine("tree_snow", (34, 82, 72, 255), (56, 116, 98, 255), snow=(236, 244, 252, 255), seed=2)
    make_palm("tree_palm")
    make_ore("ore_gold")
    make_gem("ore_gem")
