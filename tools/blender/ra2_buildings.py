# Red Horizon - buildings, environment props and map dioramas. Needs ra2_core.py + ra2_units.py.
# Building footprint: x in [-sx/2, sx/2], y in [-sy/2, sy/2] (Blender coords, cell units).
# The camera looks from +x / -y, so fronts (doors, windows) face +x or -y.

BSCALE = 1.3          # sprite width / footprint diamond width  (IsoUtils.BUILDING_SPRITE_SCALE)
BPAD = 14             # sprite bottom = footprint south corner + BPAD screen px  (IsoUtils.BUILDING_SPRITE_PAD)


def slab(sx, sy, h=0.06, m="concrete_d", inset=0.06):
    box("slab", (0, 0, h / 2), (sx - inset * 2, sy - inset * 2, h), m, None, bev=0.3)


def hazard_strip(name, c, s, parent=None, n=6, axis=0):
    for i in range(n):
        f = (i + 0.5) / n - 0.5
        cc = list(c)
        cc[axis] += f * s[axis]
        ss = list(s)
        ss[axis] = s[axis] / n
        box(f"{name}{i}", cc, ss, "hazard" if i % 2 == 0 else "black", parent, bev=0)


def window_row(prefix, x0, x1, y, z, n, h=0.08, face="y", lit=False):
    m = emat("winlit", (255, 214, 120), 1.6) if lit else "glass"
    for i in range(n):
        t = (i + 0.5) / n
        if face == "y":
            box(f"{prefix}{i}", (x0 + (x1 - x0) * t, y, z), ((x1 - x0) / n * 0.62, 0.02, h), m, None, bev=0.1)
        else:
            box(f"{prefix}{i}", (y, x0 + (x1 - x0) * t, z), (0.02, (x1 - x0) / n * 0.62, h), m, None, bev=0.1)


def b_conyard():
    slab(3, 3)
    box("hall", (-0.1, 0.1, 0.36), (2.0, 2.0, 0.6), "cream", None, bev=0.04)
    box("roof", (-0.1, 0.1, 0.685), (2.06, 2.06, 0.05), "roof", None, bev=0.2)
    box("band_x", (0.912, 0.1, 0.52), (0.02, 1.9, 0.09), "team", None, bev=0)
    box("band_y", (-0.1, -0.912, 0.52), (1.9, 0.02, 0.09), "team", None, bev=0)
    box("door", (0.915, 0.35, 0.25), (0.03, 0.9, 0.42), "dsteel", None, bev=0.05)
    hazard_strip("dh", (0.935, 0.35, 0.05), (0.01, 0.9, 0.05), axis=1, n=8)
    window_row("wy", -0.95, 0.75, -0.915, 0.37, 6, face="y", lit=True)
    box("tower", (-0.55, 0.55, 0.95), (0.8, 0.8, 0.52), "team_d", None, bev=0.06, taper=0.9)
    box("tower_roof", (-0.55, 0.55, 1.23), (0.7, 0.7, 0.05), "roof", None, bev=0.2)
    window_row("tw", -0.85, -0.25, 0.17, 1.0, 4, face="y", lit=True)
    cyl("ant", (-0.75, 0.75, 1.25), (-0.75, 0.75, 1.75), 0.012, "dsteel", None, seg=6)
    sphere("ant_l", (-0.75, 0.75, 1.76), 0.025, emat("red_l", (255, 60, 40), 4.0), None, seg=8, rings=5)
    hemi("dome", (0.35, 0.65, 0.71), (0.32, 0.32, 0.18), "steel", None)
    # construction crane
    cyl("mast", (1.15, -1.15, 0.05), (1.15, -1.15, 1.45), 0.05, "hazard", None, seg=8)
    box("cab", (1.15, -1.15, 1.42), (0.16, 0.16, 0.12), "yellow", None, bev=0.2)
    cyl("boom", (1.25, -1.25, 1.5), (-0.2, 0.2, 1.55), 0.03, "hazard", None, seg=6)
    cyl("cable", (0.2, -0.2, 1.53), (0.2, -0.2, 1.0), 0.006, "black", None, seg=4)
    box("load", (0.2, -0.2, 0.96), (0.14, 0.14, 0.08), "olive", None, bev=0.2)
    for i, (x, y) in enumerate(((1.25, 0.7), (1.25, 1.1), (0.7, -1.3))):
        box(f"crate{i}", (x, y, 0.13), (0.18, 0.18, 0.14), "wood", None, bev=0.15)
    return 1.8


def b_power():
    slab(2, 2)
    box("hall", (-0.15, 0.1, 0.28), (1.3, 1.4, 0.44), "brick", None, bev=0.04)
    box("roof", (-0.15, 0.1, 0.52), (1.36, 1.46, 0.05), "roof", None, bev=0.2)
    box("band", (0.505, 0.1, 0.4), (0.02, 1.36, 0.07), "team", None, bev=0)
    window_row("w", -0.75, 0.45, -0.605, 0.3, 5, face="y", lit=True)
    for i, (x, y) in enumerate(((0.45, -0.45), (-0.35, 0.45))):
        cyl(f"stack{i}", (x, y, 0.05), (x, y, 1.15), 0.26, "concrete", None, seg=20, r1=0.19)
        cyl(f"sband{i}", (x, y, 0.85), (x, y, 0.95), 0.215, "team", None, seg=20, r1=0.21)
        cyl(f"lip{i}", (x, y, 1.13), (x, y, 1.18), 0.21, "dsteel", None, seg=20)
        sphere(f"core{i}", (x, y, 1.2), (0.13, 0.13, 0.06), emat("core", (255, 220, 90), 5.0), None, seg=16, rings=6)
    for i in range(3):
        cyl(f"pipe{i}", (0.65, -0.1 + i * 0.12, 0.12), (0.65, -0.1 + i * 0.12, 0.45), 0.035, "steel", None, seg=8)
    cyl("pipe_h", (0.65, -0.15, 0.45), (0.65, 0.3, 0.45), 0.035, "steel", None, seg=8)
    box("transformer", (0.6, 0.62, 0.15), (0.3, 0.3, 0.22), "dsteel", None, bev=0.1)
    for i in range(3):
        cyl(f"ins{i}", (0.52 + i * 0.08, 0.62, 0.26), (0.52 + i * 0.08, 0.62, 0.36), 0.018, "white", None, seg=8)
    return 1.35


def b_refinery():
    slab(3, 3)
    box("plant", (-0.45, 0.35, 0.4), (1.6, 1.8, 0.7), "cream", None, bev=0.04)
    box("roof", (-0.45, 0.35, 0.775), (1.66, 1.86, 0.05), "team_d", None, bev=0.2)
    box("band", (0.355, 0.35, 0.6), (0.02, 1.7, 0.08), "team", None, bev=0)
    window_row("w", -1.15, 0.25, -0.555, 0.48, 6, face="y", lit=True)
    for i, (x, y) in enumerate(((-0.9, 0.95), (-0.25, 0.95))):
        cyl(f"silo{i}", (x, y, 0.75), (x, y, 1.25), 0.27, "steel", None, seg=20)
        hemi(f"sdome{i}", (x, y, 1.25), (0.27, 0.27, 0.14), "steel", None)
        cyl(f"sband{i}", (x, y, 1.05), (x, y, 1.12), 0.275, "team", None, seg=20)
    cyl("chimney", (-1.15, -0.3, 0.75), (-1.15, -0.3, 1.4), 0.08, "brick", None, seg=12)
    # unloading pad + conveyor on the +x side (miner docks here)
    box("pad", (0.95, -0.35, 0.05), (0.9, 1.1, 0.06), "dsteel", None, bev=0.1)
    hazard_strip("ph", (0.95, -0.92, 0.085), (0.9, 0.02, 0.01), n=8)
    hazard_strip("ph2", (0.95, 0.22, 0.085), (0.9, 0.02, 0.01), n=8)
    box("hopper", (0.6, -0.35, 0.32), (0.4, 0.5, 0.3), "yellow", None, bev=0.1, taper=1.25)
    box("ore_in", (0.6, -0.35, 0.48), (0.34, 0.42, 0.02), "gold", None, bev=0.2)
    cyl("conv", (0.6, -0.35, 0.45), (-0.1, -0.35, 0.95), 0.06, "dsteel", None, seg=8)
    sphere("lamp", (1.35, -0.85, 0.12), 0.03, emat("pad_l", (90, 255, 140), 4.0), None, seg=8, rings=5)
    return 1.6


def b_barracks():
    slab(2, 2)
    box("base", (-0.1, 0.1, 0.12), (1.5, 1.4, 0.16), "concrete", None, bev=0.1)
    # quonset hut along x
    cyl("hut", (-0.85, 0.1, 0.2), (0.65, 0.1, 0.2), 0.55, "olive", None, seg=24)
    box("cut", (-0.1, 0.1, -0.2), (1.6, 1.2, 0.6), "concrete_d", None, bev=0)   # hides lower half
    for i in range(5):
        x = -0.75 + i * 0.35
        cyl(f"rib{i}", (x - 0.02, 0.1, 0.2), (x + 0.02, 0.1, 0.2), 0.565, "olive_d", None, seg=24)
    box("front", (0.66, 0.1, 0.42), (0.03, 0.9, 0.44), "cream", None, bev=0.05)
    box("door", (0.685, 0.1, 0.33), (0.02, 0.32, 0.26), "dsteel", None, bev=0.1)
    box("sign", (0.69, 0.1, 0.6), (0.02, 0.5, 0.1), "team", None, bev=0.1)
    box("star", (0.705, 0.1, 0.6), (0.01, 0.08, 0.08), "white", None, bev=0, rot=(0.785, 0, 0))
    # sandbags
    for i in range(7):
        a = -0.9 + i * 0.3
        ico(f"sb{i}", (0.85, a * 0.55 + 0.1, 0.07), (0.07, 0.12, 0.05), "sand", None, sub=1, smooth=True)
    cyl("pole", (0.75, -0.75, 0.05), (0.75, -0.75, 1.0), 0.012, "steel", None, seg=6)
    box("flag", (0.75, -0.6, 0.9), (0.01, 0.3, 0.18), "team", None, bev=0)
    return 1.1


def b_war_factory():
    slab(3, 3)
    box("hall", (-0.2, 0.15, 0.45), (2.3, 2.3, 0.8), "cream", None, bev=0.03)
    for i in range(4):  # saw-tooth roof
        y = -0.85 + i * 0.58
        prism(f"saw{i}", [(-0.25, 0), (0.25, 0), (0.25, 0.22)], 0, 2.3, "roof", None,
              rot=(math.pi / 2, 0, -math.pi / 2), loc=(0.95, y, 0.85))
        box(f"sawglass{i}", (-0.2, y + 0.24, 0.95), (2.25, 0.01, 0.18), "glass", None, bev=0)
    box("band", (0.955, 0.15, 0.72), (0.02, 2.2, 0.1), "team", None, bev=0)
    box("band_y", (-0.2, -1.005, 0.72), (2.2, 0.02, 0.1), "team", None, bev=0)
    box("door", (0.96, 0.05, 0.33), (0.03, 1.3, 0.56), "dsteel", None, bev=0.05)
    for i in range(6):
        box(f"slat{i}", (0.98, 0.05, 0.1 + i * 0.09), (0.01, 1.28, 0.02), "steel", None, bev=0)
    hazard_strip("dh", (0.985, 0.05, 0.64), (0.01, 1.3, 0.05), axis=1, n=10)
    window_row("w", -1.2, 0.8, -1.01, 0.4, 7, face="y", lit=True)
    box("ramp", (1.3, 0.05, 0.03), (0.4, 1.3, 0.04), "dsteel", None, bev=0.1)
    cyl("chim", (-1.0, 1.0, 0.8), (-1.0, 1.0, 1.4), 0.09, "brick", None, seg=12)
    for x in (1.35, 1.35):
        pass
    sphere("l1", (1.35, -0.7, 0.08), 0.03, emat("pad_l", (255, 170, 40), 4.0), None, seg=8, rings=5)
    sphere("l2", (1.35, 0.8, 0.08), 0.03, MATS["pad_l"], None, seg=8, rings=5)
    return 1.45


def b_radar():
    slab(2, 2)
    box("hut", (-0.2, 0.15, 0.25), (1.1, 1.1, 0.4), "cream", None, bev=0.05)
    box("roof", (-0.2, 0.15, 0.47), (1.16, 1.16, 0.05), "roof", None, bev=0.2)
    box("band", (0.355, 0.15, 0.38), (0.02, 1.05, 0.07), "team", None, bev=0)
    window_row("w", -0.65, 0.25, -0.405, 0.28, 4, face="y", lit=True)
    # lattice mast
    for i, (dx, dy) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        cyl(f"leg{i}", (0.45 + dx * 0.2, -0.45 + dy * 0.2, 0.05), (0.45 + dx * 0.06, -0.45 + dy * 0.06, 1.15),
            0.018, "dsteel", None, seg=6)
    for k, z in enumerate((0.35, 0.7, 1.0)):
        f = 0.2 - (z - 0.05) / 1.1 * 0.14
        for j, (a, b) in enumerate((((-1, -1), (1, 1)), ((1, -1), (-1, 1)))):
            cyl(f"x{k}{j}", (0.45 + a[0] * f, -0.45 + a[1] * f, z), (0.45 + b[0] * f, -0.45 + b[1] * f, z + 0.12),
                0.01, "dsteel", None, seg=4)
    dish = empty("dish", (0.45, -0.45, 1.25))
    sph = hemi("dishm", (0.45, -0.45, 1.25), (0.42, 0.42, 0.14), "steel", dish)
    sph.rotation_euler = (math.pi * 0.62, 0, 0.6)
    cyl("feed", (0.45, -0.45, 1.2), (0.62, -0.62, 1.4), 0.012, "dsteel", dish, seg=6)
    sphere("feedl", (0.62, -0.62, 1.4), 0.03, emat("red_l", (255, 60, 40), 4.0), dish, seg=8, rings=5)
    box("panel", (-0.4, 0.55, 0.53), (0.3, 0.3, 0.06), "team", None, bev=0.2)
    return 1.75


def b_pillbox():
    slab(1, 1, inset=0.04)
    cyl("bunker", (0, 0, 0.06), (0, 0, 0.36), 0.42, "concrete", None, seg=8, r1=0.33, smooth=False)
    cyl("cap", (0, 0, 0.36), (0, 0, 0.42), 0.33, "concrete_d", None, seg=8, r1=0.28, smooth=False)
    cyl("band", (0, 0, 0.3), (0, 0, 0.34), 0.355, "team", None, seg=8, r1=0.34, smooth=False)
    box("slit", (0.27, -0.27, 0.27), (0.03, 0.26, 0.04), "black", None, bev=0, rot=(0, 0, -0.785))
    cyl("mg", (0.24, -0.24, 0.27), (0.42, -0.42, 0.27), 0.016, "dsteel", None, seg=6)
    for i in range(10):
        a = i * 2 * math.pi / 10 + 0.3
        ico(f"sb{i}", (math.cos(a) * 0.43, math.sin(a) * 0.43, 0.05), (0.08, 0.08, 0.045), "sand", None, sub=1, smooth=True)
    return 0.55


def b_prism_tower():
    slab(1, 1, inset=0.04)
    cyl("base", (0, 0, 0.05), (0, 0, 0.25), 0.4, "light", None, seg=6, r1=0.34, smooth=False)
    cyl("shaft", (0, 0, 0.25), (0, 0, 1.7), 0.2, "light", None, seg=6, r1=0.11, smooth=False)
    for i in range(3):
        a = i * 2 * math.pi / 3 + 0.3
        prism(f"fin{i}", [(0, 0), (0.24, 0), (0.06, 1.3)], -0.015, 0.03, "team_d", None,
              rot=(math.pi / 2, 0, a), loc=(math.cos(a) * 0.14, math.sin(a) * 0.14, 0.25))
    cyl("band", (0, 0, 1.2), (0, 0, 1.3), 0.15, "team", None, seg=6, r1=0.14, smooth=False)
    cyl("collar", (0, 0, 1.68), (0, 0, 1.78), 0.2, "steel", None, seg=6, smooth=False)
    emat("crystal", (110, 236, 255), 3.0)
    bm = bmesh.new()
    top = bm.verts.new((0, 0, 2.3))
    bot = bm.verts.new((0, 0, 1.75))
    ring = [bm.verts.new((math.cos(a) * 0.17, math.sin(a) * 0.17, 1.98)) for a in [i * math.pi / 3 for i in range(6)]]
    for i in range(6):
        j = (i + 1) % 6
        bm.faces.new((top, ring[i], ring[j]))
        bm.faces.new((bot, ring[j], ring[i]))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    _mk("crystal", bm, MATS["crystal"], None)
    return 2.35


BUILDINGS = {
    # name: (builder, footprint)
    "conyard": (b_conyard, (3, 3)), "power": (b_power, (2, 2)), "refinery": (b_refinery, (3, 3)),
    "barracks": (b_barracks, (2, 2)), "war_factory": (b_war_factory, (3, 3)), "radar": (b_radar, (2, 2)),
    "pillbox": (b_pillbox, (1, 1)), "prism_tower": (b_prism_tower, (1, 1)),
}


def building_size(sx, sy, zmax):
    """Final sprite size (2x px) for a footprint and model height."""
    foot = (sx + sy) * 32
    wf = int(round(2 * foot * BSCALE))
    hf = int(math.ceil(2 * ((sx + sy) * 16 + zmax * 30 + BPAD + 6)))
    return wf, hf


def iter_building(name):
    builder, (sx, sy) = BUILDINGS[name]
    out = os.path.join(OUT_ROOT, "buildings")
    spec = {}
    for t in (1, 2):
        setup(shadow=True, samples=24)
        set_team(t)
        zmax = builder()
        wf, hf = building_size(sx, sy, zmax)
        k = K_U * SS
        Wr, Hr = wf * SS, int(round(hf * SS / SQUASH))
        south = (sx / 2, -sy / 2, 0)
        frame_camera(Wr, Hr, south, Wr / 2, (hf - 2 * BPAD) * SS / SQUASH, k)
        render_to(os.path.join(out, f"{name}_t{t}.png"))
        spec[f"{name}_t{t}"] = [f"sprites/{name}_t{t}.png", [wf, hf], 0.5]
        yield 1
    # sidebar cameo (team 1 colours)
    setup(shadow=True, samples=24)
    set_team(1)
    zmax = builder()
    foot_px = (sx + sy) * 64
    hpx = (sx + sy) * 32 + zmax * 60
    zoom = min(250.0 / foot_px, 190.0 / hpx)
    k = K_U * zoom
    Wi, Hi = 320, int(round(240 / SQUASH))
    frame_camera(Wi, Hi, (sx / 2, -sy / 2, 0), Wi / 2, (186 - 0 * zoom) / SQUASH, k)
    render_to(os.path.join(out, f"{name}_icon.png"))
    _merge_spec(out, spec)
    yield 1


def _merge_spec(out, spec):
    p = os.path.join(out, "spec.json")
    cur = {}
    if os.path.exists(p):
        with open(p) as f:
            cur = json.load(f)
    cur.update(spec)
    with open(p, "w") as f:
        json.dump(cur, f, indent=1)


# ------------------------------------------------------------------ environment props
def _rng(seed):
    import random
    return random.Random(seed)


def p_pine(snow=False):
    cyl("trunk", (0, 0, 0), (0, 0, 0.5), 0.06, "wood", None, seg=8, r1=0.045)
    leaf = mat("leaf_s" if snow else "leaf", (40, 92, 70) if snow else (34, 96, 44), 0.85, 0)
    for i, (z, r, h) in enumerate(((0.3, 0.46, 0.65), (0.62, 0.36, 0.55), (0.9, 0.26, 0.5))):
        cyl(f"cone{i}", (0, 0, z), (0, 0, z + h), r, leaf, None, seg=9, r1=0.0, smooth=False)
        if snow:
            cyl(f"snow{i}", (0, 0, z + h * 0.45), (0, 0, z + h + 0.01), r * 0.6, "white", None, seg=9, r1=0.0, smooth=False)
    return 1.45


def p_palm():
    rng = _rng(3)
    pts = [(0, 0, 0)]
    for i in range(1, 7):
        t = i / 6
        pts.append((0.18 * t * t, -0.05 * t, 1.05 * t))
    for i in range(6):
        cyl(f"tr{i}", pts[i], pts[i + 1], 0.06 - i * 0.004, mat("palmwood", (128, 100, 66), 0.9, 0), None, seg=8)
    top = Vector(pts[-1])
    leaf = mat("palmleaf", (52, 128, 50), 0.8, 0)
    for k in range(8):
        a = k * math.pi / 4 + rng.uniform(-0.2, 0.2)
        ob = prism(f"frond{k}", [(0, -0.05), (0.32, -0.09), (0.62, 0), (0.32, 0.09), (0, 0.05)], 0, 0.012, leaf, None,
                   loc=top)
        ob.rotation_euler = (0, 0.45 + rng.uniform(0, 0.25), a)
    sphere("coco", top + Vector((0.02, 0, -0.05)), 0.07, "wood", None, seg=10, rings=6)
    return 1.3


def p_dead_tree():
    rng = _rng(11)
    wood = mat("deadwood", (70, 58, 50), 0.95, 0)
    cyl("trunk", (0, 0, 0), (0.03, 0, 0.95), 0.07, wood, None, seg=8, r1=0.035)

    def branch(p, d, L, r, depth):
        e = Vector(p) + Vector(d).normalized() * L
        cyl(f"br{depth}{rng.random()}", p, e, r, wood, None, seg=6, r1=r * 0.6)
        if depth < 2:
            for _ in range(2):
                nd = Vector(d) + Vector((rng.uniform(-0.7, 0.7), rng.uniform(-0.7, 0.7), rng.uniform(0.1, 0.6)))
                branch(e, nd, L * 0.65, r * 0.6, depth + 1)
    for a in (0.3, 2.4, 4.3):
        branch((0.02, 0, 0.55 + a * 0.06), (math.cos(a), math.sin(a), 0.9), 0.35, 0.03, 0)
    return 1.3


def _rock_cluster(m, seed, n=6, spread=0.32, size=0.22, flat=0.7, lava=False):
    rng = _rng(seed)
    for i in range(n):
        a = rng.uniform(0, 2 * math.pi)
        d = rng.uniform(0, spread) if i else 0
        s = size * rng.uniform(0.6, 1.2) * (1.35 if i == 0 else 1)
        ob = ico(f"rock{i}", (math.cos(a) * d, math.sin(a) * d, s * flat * 0.55), (s, s * rng.uniform(0.7, 1.1), s * flat),
                 m, None, sub=1)
        ob.rotation_euler = (rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), rng.uniform(0, 6))
    if lava:
        for i in range(5):
            a = rng.uniform(0, 6.28)
            d = rng.uniform(0.1, 0.4)
            box(f"crack{i}", (math.cos(a) * d, math.sin(a) * d, 0.012), (0.18, 0.025, 0.02),
                emat("lava", (255, 110, 30), 6.0), None, bev=0, rot=(0, 0, rng.uniform(0, 3)))


def p_rock(kind):
    if kind == "cliff":
        _rock_cluster(mat("granite", (118, 116, 108), 0.9, 0), 5, n=7, size=0.24, flat=0.8)
        for i in range(4):
            ico(f"moss{i}", (0.25 - i * 0.15, -0.3 + i * 0.1, 0.02), (0.08, 0.06, 0.03), mat("moss", (64, 100, 48), 1, 0), None)
    elif kind == "desert":
        m = mat("sandstone", (190, 140, 88), 0.9, 0)
        box("mesa1", (0, 0, 0.2), (0.62, 0.55, 0.4), m, None, bev=0.12, taper=0.8)
        box("mesa2", (0.05, 0.05, 0.47), (0.4, 0.36, 0.16), mat("sandstone2", (172, 120, 74), 0.9, 0), None, bev=0.2, taper=0.8)
        _rock_cluster(m, 8, n=4, spread=0.42, size=0.12, flat=0.7)
    elif kind == "ice":
        m = mat("ice", (176, 214, 236), 0.15, 0.1)
        rng = _rng(4)
        for i in range(7):
            a = rng.uniform(0, 6.28)
            d = rng.uniform(0, 0.3) if i else 0
            h = rng.uniform(0.3, 0.65) * (1.3 if i == 0 else 1)
            ob = cyl(f"shard{i}", (math.cos(a) * d, math.sin(a) * d, 0), (math.cos(a) * d * 1.3, math.sin(a) * d * 1.3, h),
                     rng.uniform(0.08, 0.14), m, None, seg=5, r1=0.01, smooth=False)
        _rock_cluster(mat("snowrock", (220, 230, 240), 0.8, 0), 4, n=3, size=0.16, spread=0.35)
    elif kind == "basalt":
        _rock_cluster(mat("basalt", (52, 48, 50), 0.85, 0), 9, n=7, size=0.24, flat=0.75, lava=True)
    return 0.8


def p_ore(gem=False):
    rng = _rng(21 if gem else 22)
    if gem:
        m = mat("gem", (176, 70, 230), 0.1, 0.2, 0.6, (190, 90, 255))
    else:
        m = mat("goldore", (236, 186, 52), 0.3, 0.9)
    base = mat("oredirt", (96, 78, 52), 1, 0)
    for i in range(5):
        a = rng.uniform(0, 6.28)
        ico(f"dirt{i}", (math.cos(a) * 0.2, math.sin(a) * 0.15, 0.0), (0.2, 0.16, 0.05), base, None, sub=1, smooth=True)
    for i in range(11 if gem else 14):
        a = rng.uniform(0, 6.28)
        d = rng.uniform(0, 0.36)
        p = (math.cos(a) * d, math.sin(a) * d * 0.85, 0.02)
        if gem:
            h = rng.uniform(0.12, 0.3)
            tip = (p[0] + rng.uniform(-0.06, 0.06), p[1] + rng.uniform(-0.06, 0.06), h)
            cyl(f"g{i}", p, tip, rng.uniform(0.04, 0.07), m, None, seg=5, r1=0.0, smooth=False)
        else:
            s = rng.uniform(0.05, 0.1)
            ob = ico(f"n{i}", (p[0], p[1], s * 0.6), (s, s * 0.9, s * 0.8), m, None, sub=1)
            ob.rotation_euler = (rng.uniform(0, 3), rng.uniform(0, 3), 0)
    return 0.3


# name: (builder, final w, final h, anchor x, anchor y, img px per screen px)
PROPS = {
    "tree_pine":   (lambda: p_pine(False), 128, 168, 64, 143, 128 / 62),
    "tree_snow":   (lambda: p_pine(True), 128, 168, 64, 143, 128 / 62),
    "tree_palm":   (p_palm, 144, 172, 72, 148, 144 / 62 * 0.9),
    "tree_dead":   (p_dead_tree, 128, 168, 64, 143, 128 / 62),
    "rock_cliff":  (lambda: p_rock("cliff"), 144, 112, 72, 76, 2.0),
    "rock_desert": (lambda: p_rock("desert"), 144, 112, 72, 76, 2.0),
    "rock_ice":    (lambda: p_rock("ice"), 144, 112, 72, 76, 2.0),
    "rock_basalt": (lambda: p_rock("basalt"), 144, 112, 72, 76, 2.0),
    "ore_gold":    (lambda: p_ore(False), 128, 84, 64, 59, 128 / 54),
    "ore_gem":     (lambda: p_ore(True), 128, 84, 64, 59, 128 / 54),
}


def iter_props(names=None):
    out = os.path.join(OUT_ROOT, "props")
    spec = {}
    for name in (names or PROPS):
        builder, wf, hf, ax, ay, ips = PROPS[name]
        setup(shadow=True, samples=24)
        builder()
        k = 45.2548 * ips * SS
        Wr, Hr = wf * SS, int(round(hf * SS / SQUASH))
        frame_camera(Wr, Hr, (0, 0, 0), ax * SS, ay * SS / SQUASH, k)
        render_to(os.path.join(out, f"{name}.png"))
        spec[name] = [f"sprites/{name}.png", [wf, hf], 0.4 if name.startswith("ore") else 0.5]
        yield 1
    _merge_spec(out, spec)


def start_static(buildings=True, props=True):
    jobs = []
    if buildings:
        jobs += [(b, (lambda b=b: iter_building(b))) for b in BUILDINGS]
    if props:
        jobs.append(("props", lambda: iter_props()))
    start_job(jobs, os.path.join(OUT_ROOT, "status_static.json"))
