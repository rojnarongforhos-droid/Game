# Red Horizon - unit models. Needs ra2_core.py executed first (same globals).
# Every builder returns a dict: root (empty), pose(col) callback, muzzle (empty or None).
# Forward is +X, model units = grid cells. cols: 0 idle, 1-4 move cycle, 5-6 firing.


def _tracks(root, length, off, h, z0=0.0, n=9, wheels=4):
    cleats = []
    for side in (-1, 1):
        y = side * off
        box(f"trk{side}", (0, y, z0 + h / 2), (length, 0.13, h), "track", root, bev=0.42)
        for i in range(wheels):
            x = -length / 2 + 0.11 + i * (length - 0.22) / (wheels - 1)
            cyl(f"whl{side}{i}", (x, y + side * 0.062, z0 + h * 0.45), (x, y + side * 0.072, z0 + h * 0.45),
                h * 0.3, "dsteel", root, seg=12)
        for i in range(n):
            c = box(f"cl{side}_{i}", (0, y, z0 + h - 0.002), (0.026, 0.11, 0.012), "trackl", root, bev=0.2)
            cleats.append(c)

    def anim(phase):
        sp = length * 0.86 / n
        for idx, c in enumerate(cleats):
            i = idx % n
            c.location.x = -length * 0.43 + ((i + phase / 4.0) % n) * sp + sp * 0.5
    anim(0)
    return anim


def _wheels(root, xs, off, r, z=None, tyre="rubber"):
    z = r if z is None else z
    ws = []
    for side in (-1, 1):
        for x in xs:
            w = cyl(f"tyre{side}{x}", (x, side * off, z), (x, side * (off + 0.07), z), r, tyre, root, seg=16)
            cyl(f"hub{side}{x}", (x, side * (off + 0.068), z), (x, side * (off + 0.076), z), r * 0.5, "dsteel", root, seg=10)
            ws.append(w)
    return ws


def _recoil(col, big=0.05):
    return -big if col == 5 else (-big * 0.4 if col == 6 else 0.0)


# ------------------------------------------------------------------ vehicles
def build_tank():
    root = empty("root")
    trk = _tracks(root, 0.88, 0.26, 0.15)
    box("hull", (0.0, 0, 0.18), (0.78, 0.40, 0.10), "olive", root, bev=0.15, taper=0.94)
    box("glacis", (0.36, 0, 0.19), (0.12, 0.40, 0.03), "olive", root, bev=0.2, rot=(0, 0.75, 0))
    box("deck", (-0.31, 0, 0.235), (0.16, 0.34, 0.02), "dsteel", root, bev=0.2)
    for i in range(4):
        box(f"grill{i}", (-0.37 + i * 0.04, 0, 0.248), (0.012, 0.28, 0.008), "black", root, bev=0)
    for side in (-1, 1):
        box(f"skirt{side}", (0.0, side * 0.21, 0.19), (0.68, 0.014, 0.06), "team", root, bev=0.15)
        cyl(f"exh{side}", (-0.4, side * 0.14, 0.2), (-0.44, side * 0.14, 0.2), 0.02, "black", root, seg=8)
    tur = empty("turret", (-0.04, 0, 0.24), root)
    box("tur", (-0.04, 0, 0.29), (0.36, 0.30, 0.11), "olive", tur, bev=0.2, taper=0.82)
    box("tur_mant", (0.13, 0, 0.29), (0.06, 0.16, 0.08), "olive_d", tur, bev=0.25)
    for side in (-1, 1):
        box(f"tstripe{side}", (-0.05, side * 0.148, 0.29), (0.26, 0.012, 0.05), "team", tur, bev=0.1)
    cyl("cupola", (-0.12, 0.06, 0.34), (-0.12, 0.06, 0.375), 0.04, "olive_d", tur, seg=12)
    cyl("aerial", (-0.18, -0.09, 0.34), (-0.2, -0.09, 0.56), 0.004, "black", tur, seg=4)
    gun = empty("gun", (0.14, 0, 0.29), tur)
    cyl("barrel", (0.14, 0, 0.29), (0.58, 0, 0.29), 0.024, "dsteel", gun, seg=12)
    cyl("brake", (0.52, 0, 0.29), (0.59, 0, 0.29), 0.034, "dsteel", gun, seg=12)
    mz = empty("muzzle", (0.62, 0, 0.29), gun)

    def pose(col):
        trk((col - 1) if 1 <= col <= 4 else 0)
        off(gun, _recoil(col, 0.06))
    return dict(root=root, pose=pose, muzzle=mz, flash_r=0.075)


def build_tank_destroyer():
    root = empty("root")
    trk = _tracks(root, 0.94, 0.27, 0.14)
    box("hull", (-0.04, 0, 0.17), (0.80, 0.46, 0.08), "olive", root, bev=0.15)
    box("case", (-0.02, 0, 0.255), (0.62, 0.40, 0.11), "olive", root, bev=0.15, taper=0.78, shear=0.4)
    box("case_f", (0.3, 0, 0.23), (0.14, 0.42, 0.03), "olive_d", root, bev=0.2, rot=(0, 0.55, 0))
    for side in (-1, 1):
        box(f"stripe{side}", (-0.1, side * 0.2, 0.25), (0.36, 0.012, 0.05), "team", root, bev=0.1)
        box(f"tool{side}", (-0.25, side * 0.17, 0.32), (0.18, 0.03, 0.02), "wood", root, bev=0.1)
    cyl("hatch", (-0.18, 0, 0.31), (-0.18, 0, 0.33), 0.05, "olive_d", root, seg=12)
    gun = empty("gun", (0.24, 0, 0.25), root)
    cyl("mantlet", (0.2, 0, 0.25), (0.3, 0, 0.25), 0.05, "olive_d", gun, seg=12)
    cyl("barrel", (0.28, 0, 0.25), (0.84, 0, 0.25), 0.026, "dsteel", gun, seg=12)
    cyl("brake", (0.76, 0, 0.25), (0.85, 0, 0.25), 0.04, "dsteel", gun, seg=12)
    mz = empty("muzzle", (0.88, 0, 0.25), gun)

    def pose(col):
        trk((col - 1) if 1 <= col <= 4 else 0)
        off(gun, _recoil(col, 0.07))
    return dict(root=root, pose=pose, muzzle=mz, flash_r=0.085)


def build_prism_tank():
    root = empty("root")
    trk = _tracks(root, 0.84, 0.25, 0.14)
    box("hull", (0, 0, 0.18), (0.74, 0.40, 0.10), "light", root, bev=0.2, taper=0.88)
    box("nose", (0.33, 0, 0.16), (0.12, 0.38, 0.06), "light", root, bev=0.25, rot=(0, 0.5, 0))
    for side in (-1, 1):
        box(f"stripe{side}", (-0.02, side * 0.196, 0.18), (0.5, 0.012, 0.05), "team", root, bev=0.1)
    cyl("base", (0, 0, 0.23), (0, 0, 0.27), 0.13, "steel", root, seg=16)
    cyl("mast", (0, 0, 0.26), (0, 0, 0.36), 0.05, "light", root, seg=10)
    for i in range(3):
        a = i * 2 * math.pi / 3
        cyl(f"strut{i}", (math.cos(a) * 0.11, math.sin(a) * 0.11, 0.25), (math.cos(a) * 0.05, math.sin(a) * 0.05, 0.42),
            0.012, "team_d", root, seg=6)
    emat("crystal", (110, 236, 255), 2.0)
    bm = bmesh.new()
    top = bm.verts.new((0, 0, 0.62))
    bot = bm.verts.new((0, 0, 0.36))
    ring = [bm.verts.new((math.cos(a) * 0.1, math.sin(a) * 0.1, 0.47)) for a in [i * math.pi / 3 for i in range(6)]]
    for i in range(6):
        j = (i + 1) % 6
        bm.faces.new((top, ring[i], ring[j]))
        bm.faces.new((bot, ring[j], ring[i]))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    _mk("crystal", bm, MATS["crystal"], root)
    mz = empty("muzzle", (0, 0, 0.62), root)

    def pose(col):
        trk((col - 1) if 1 <= col <= 4 else 0)
        set_emit("crystal", 9.0 if col == 5 else (5.0 if col == 6 else 1.6))
    return dict(root=root, pose=pose, muzzle=mz, flash_r=0.07, flash_rgb=(150, 240, 255))


def build_tesla_tank():
    root = empty("root")
    trk = _tracks(root, 0.86, 0.27, 0.15)
    box("hull", (0, 0, 0.19), (0.78, 0.44, 0.10), "sov", root, bev=0.15, taper=0.9)
    box("glacis", (0.36, 0, 0.19), (0.12, 0.42, 0.03), "sov", root, bev=0.2, rot=(0, 0.7, 0))
    box("tur", (-0.02, 0, 0.29), (0.44, 0.34, 0.10), "team_d", root, bev=0.2, taper=0.78)
    box("tur_plate", (0.12, 0, 0.29), (0.1, 0.3, 0.06), "sov", root, bev=0.2)
    emat("tesla", (130, 205, 255), 2.0)
    for y in (-0.09, 0.09):
        cyl(f"rod{y}", (0.0, y, 0.32), (0.0, y, 0.5), 0.026, "dsteel", root, seg=10)
        for k, z in enumerate((0.38, 0.425, 0.47)):
            cyl(f"coil{y}{k}", (0.0, y, z), (0.0, y, z + 0.018), 0.058 - k * 0.009, "copper", root, seg=16)
        sphere(f"orb{y}", (0.0, y, 0.53), 0.045, MATS["tesla"], root, seg=12, rings=8)
    mz = empty("muzzle", (0.0, 0, 0.56), root)

    def pose(col):
        trk((col - 1) if 1 <= col <= 4 else 0)
        set_emit("tesla", 10.0 if col == 5 else (5.0 if col == 6 else 1.8))
    return dict(root=root, pose=pose, muzzle=mz, flash_r=0.08, flash_rgb=(160, 215, 255))


def build_miner():
    root = empty("root")
    body = empty("body", (0, 0, 0), root)
    _wheels(root, (-0.3, -0.05, 0.3), 0.19, 0.085)
    box("chassis", (-0.04, 0, 0.14), (0.86, 0.38, 0.06), "dsteel", body, bev=0.2)
    box("cab", (0.31, 0, 0.25), (0.22, 0.36, 0.17), "yellow", body, bev=0.15, taper=0.85)
    box("glass", (0.385, 0, 0.28), (0.05, 0.30, 0.07), "glass", body, bev=0.1, rot=(0, -0.35, 0))
    cyl("beacon", (0.3, 0, 0.335), (0.3, 0, 0.36), 0.02, emat("beacon", (255, 150, 40), 3.0), body, seg=8)
    box("hopper", (-0.14, 0, 0.26), (0.50, 0.42, 0.19), "yellow", body, bev=0.1, taper=1.08)
    box("ore", (-0.14, 0, 0.35), (0.42, 0.34, 0.02), "mud", body, bev=0.3)
    for side in (-1, 1):
        box(f"stripe{side}", (-0.14, side * 0.216, 0.26), (0.44, 0.012, 0.07), "team", body, bev=0.1)
    for i in range(3):
        box(f"rib{i}", (-0.32 + i * 0.18, 0, 0.26), (0.02, 0.43, 0.2), "hazard", body, bev=0.2)
    arm = empty("scoop", (0.42, 0, 0.14), body)
    box("scoop_arm", (0.46, 0, 0.12), (0.1, 0.3, 0.03), "dsteel", arm, bev=0.2)
    box("scoop_b", (0.53, 0, 0.07), (0.1, 0.40, 0.07), "steel", arm, bev=0.2, taper=1.2)

    def pose(col):
        off(body, dz=0.006 if col in (2, 4) else 0.0)
        arm.rotation_euler.y = 0.38 if col == 5 else (0.16 if col == 6 else 0.0)
    return dict(root=root, pose=pose, muzzle=None)


def build_mcv():
    root = empty("root")
    _wheels(root, (-0.42, -0.2, 0.08, 0.38), 0.23, 0.09)
    box("chassis", (0, 0, 0.15), (1.08, 0.46, 0.06), "dsteel", root, bev=0.2)
    box("cab", (0.43, 0, 0.27), (0.22, 0.42, 0.19), "team_d", root, bev=0.15, taper=0.85)
    box("glass", (0.515, 0, 0.3), (0.05, 0.34, 0.08), "glass", root, bev=0.1, rot=(0, -0.35, 0))
    box("body", (-0.12, 0, 0.29), (0.72, 0.46, 0.22), "cream", root, bev=0.1, taper=0.94)
    for side in (-1, 1):
        box(f"stripe{side}", (-0.12, side * 0.232, 0.28), (0.62, 0.012, 0.06), "team", root, bev=0.1)
        for i in range(3):
            box(f"panel{side}{i}", (-0.34 + i * 0.22, side * 0.234, 0.34), (0.16, 0.01, 0.05), "concrete_d", root, bev=0.1)
    box("roofbox", (-0.2, 0, 0.42), (0.36, 0.3, 0.05), "concrete", root, bev=0.2)
    crane = empty("crane", (-0.3, 0.1, 0.45), root)
    box("crane_base", (-0.3, 0.1, 0.46), (0.09, 0.09, 0.05), "gold", crane, bev=0.2)
    cyl("crane_arm", (-0.3, 0.1, 0.47), (0.26, 0.1, 0.52), 0.022, "gold", crane, seg=8)
    cyl("dish_post", (0.12, -0.12, 0.44), (0.12, -0.12, 0.5), 0.01, "dsteel", root, seg=6)
    hemi("dish", (0.12, -0.12, 0.5), (0.05, 0.05, 0.02), "steel", root)
    emat("mcv_lamp", (90, 255, 140), 3.0)
    sphere("lamp", (0.2, 0.14, 0.45), 0.022, MATS["mcv_lamp"], root, seg=8, rings=6)

    def pose(col):
        set_emit("mcv_lamp", 4.0 if col % 2 == 0 else 0.4)
    return dict(root=root, pose=pose, muzzle=None)


def build_kirov():
    root = empty("root")
    body = empty("body", (0, 0, 0.75), root)
    sphere("hull", (0, 0, 0.75), (0.86, 0.32, 0.30), "team", body, seg=28, rings=16)
    for i, x in enumerate((-0.5, -0.2, 0.15, 0.45)):
        rx = math.sqrt(max(0.0, 1 - (x / 0.86) ** 2))
        cyl(f"band{i}", (x - 0.012, 0, 0.75), (x + 0.012, 0, 0.75), 0.315 * rx + 0.006, "gold", body, seg=28)
        # cylinder axis along x
    for side in (-1, 1):
        prism(f"fin{side}", [(-0.6, 0), (-0.98, 0), (-1.02, 0.34), (-0.82, 0.32)], -0.012, 0.024, "team_d", body,
              rot=(0, 0, 0), loc=(0, 0, 0.75)).scale.y = side
    prism("vfin", [(-0.6, 0), (-0.98, 0), (-1.02, 0.30), (-0.82, 0.28)], -0.012, 0.024, "team_d", body,
          rot=(math.pi / 2, 0, 0), loc=(0, 0, 0.75))
    box("gondola", (0.05, 0, 0.42), (0.44, 0.16, 0.10), "dsteel", body, bev=0.25, taper=0.85)
    box("gwin", (0.28, 0, 0.43), (0.03, 0.12, 0.04), emat("kwin", (255, 220, 110), 2.5), body, bev=0.1)
    box("grin", (0.82, 0, 0.67), (0.07, 0.22, 0.03), "white", body, bev=0.2)
    cyl("bomb", (-0.08, 0, 0.36), (0.08, 0, 0.36), 0.045, "black", body, seg=10)
    props = []
    for y in (-0.36, 0.36):
        cyl(f"pylon{y}", (-0.2, y * 0.6, 0.62), (-0.2, y, 0.62), 0.02, "dsteel", body, seg=8)
        cyl(f"nacelle{y}", (-0.1, y, 0.62), (-0.3, y, 0.62), 0.04, "dsteel", body, seg=10, r1=0.03)
        hub = empty(f"prop{y}", (-0.31, y, 0.62), body)
        for k in range(3):
            b = box(f"blade{y}{k}", (-0.31, y, 0.62 + 0.11), (0.012, 0.035, 0.22), "black", hub, bev=0.2)
        hub.rotation_mode = "XYZ"
        props.append(hub)

    def pose(col):
        for i, p in enumerate(props):
            p.rotation_euler.x = col * math.pi / 5 + i * 0.6
        off(body, dz=math.sin(col * math.pi / 3.5) * 0.012)
    return dict(root=root, pose=pose, muzzle=None)


def build_black_eagle():
    root = empty("root")
    z = 0.62
    body = empty("body", (0, 0, z), root)
    cyl("fuse", (-0.44, 0, z), (0.3, 0, z), 0.07, "dsteel", body, seg=16)
    cyl("nose", (0.3, 0, z), (0.56, 0, z), 0.07, "dsteel", body, seg=16, r1=0.008)
    sphere("canopy", (0.2, 0, z + 0.05), (0.13, 0.045, 0.045), "glass", body, seg=14, rings=8)
    prism("wing", [(0.16, 0), (-0.26, 0.5), (-0.37, 0.5), (-0.3, 0), (-0.37, -0.5), (-0.26, -0.5)], z - 0.02, 0.02,
          "steel", body, bev=0.004)
    for side in (-1, 1):
        prism(f"wmark{side}", [(-0.08, side * 0.2), (-0.23, side * 0.42), (-0.3, side * 0.42), (-0.21, side * 0.2)],
              z + 0.001, 0.004, "team", body)
        prism(f"tail{side}", [(-0.26, 0), (-0.45, 0), (-0.47, 0.17), (-0.37, 0.17)], -0.008, 0.016, "steel", body,
              rot=(math.pi / 2 - side * 0.35, 0, 0), loc=(0, side * 0.05, z))
        cyl(f"intake{side}", (0.05, side * 0.08, z - 0.02), (-0.15, side * 0.08, z - 0.02), 0.03, "dsteel", body, seg=10)
        cyl(f"msl{side}", (0.1, side * 0.3, z - 0.04), (-0.12, side * 0.3, z - 0.04), 0.014, "white", body, seg=8)
    emat("burner", (255, 170, 60), 6.0)
    flame = cyl("flame", (-0.44, 0, z), (-0.56, 0, z), 0.05, MATS["burner"], body, seg=12, r1=0.01)
    mz = empty("muzzle", (0.42, 0, z - 0.05), body)

    def pose(col):
        flame.scale = (1, 1, 1.0 + 0.35 * (col % 2))
        set_emit("burner", 6.0 + 3.0 * (col % 2))
    return dict(root=root, pose=pose, muzzle=mz, flash_r=0.06)


# ------------------------------------------------------------------ infantry
INF = {
    "gi":        dict(body=(86, 104, 64), hat=(78, 96, 58), legs=(70, 84, 54), weapon="rifle"),
    "conscript": dict(body=(124, 90, 58), hat=(70, 56, 44), legs=(86, 66, 46), weapon="rifle", ushanka=True),
    "rocketeer": dict(body=(92, 102, 110), hat=(200, 200, 196), legs=(70, 78, 86), weapon="launcher"),
    "sniper":    dict(body=(66, 82, 48), hat=(56, 70, 40), legs=(58, 70, 42), weapon="long", ghillie=True),
    "seal":      dict(body=(36, 40, 46), hat=(30, 34, 40), legs=(30, 34, 40), weapon="smg", beret=True),
    "desolator": dict(body=(168, 170, 62), hat=(150, 152, 56), legs=(120, 122, 50), weapon="rad", mask=True),
}


def build_infantry(kind):
    s = INF[kind]
    mat("i_body", s["body"], 0.8, 0.0)
    mat("i_hat", s["hat"], 0.6, 0.1)
    mat("i_legs", s["legs"], 0.85, 0.0)
    root = empty("root")
    hip_z = 0.30
    body = empty("body", (0, 0, hip_z), root)
    legs = []
    for side in (-1, 1):
        lp = empty(f"leg{side}", (0, side * 0.045, hip_z), body)
        box(f"thigh{side}", (0, side * 0.045, 0.16), (0.075, 0.068, 0.29), "i_legs", lp, bev=0.25)
        box(f"boot{side}", (0.02, side * 0.045, 0.022), (0.115, 0.075, 0.045), "black", lp, bev=0.25)
        legs.append(lp)
    box("torso", (0, 0, 0.43), (0.12, 0.17, 0.27), "i_body", body, bev=0.25, taper=0.9)
    box("belt", (0, 0, 0.31), (0.125, 0.172, 0.03), "black", body, bev=0.2)
    for side in (-1, 1):
        box(f"patch{side}", (0, side * 0.088, 0.5), (0.08, 0.014, 0.06), "team", body, bev=0.1)
    if kind != "desolator":
        box("pack", (-0.09, 0, 0.45), (0.065, 0.13, 0.14), "team_d", body, bev=0.25)
    if s.get("ghillie"):
        for k in range(7):
            a = k * 0.9
            ico(f"gh{k}", (math.cos(a) * 0.05, math.sin(a) * 0.075, 0.36 + (k % 3) * 0.07), 0.035,
                mat(f"gh{k%3}", (70 + k * 6, 92, 48), 0.95, 0), body)
    if kind == "desolator":
        cyl("radtank", (-0.11, 0, 0.34), (-0.11, 0, 0.6), 0.06, "olive_d", body, seg=12)
        sphere("radglow", (-0.11, 0, 0.61), 0.05, emat("rad", (120, 255, 90), 3.0), body, seg=10, rings=6)
    sphere("head", (0.01, 0, 0.63), 0.055, "skin", body, seg=14, rings=8)
    if s.get("ushanka"):
        box("hat", (0, 0, 0.675), (0.13, 0.15, 0.06), "i_hat", body, bev=0.3)
        for side in (-1, 1):
            box(f"flap{side}", (-0.01, side * 0.075, 0.63), (0.08, 0.02, 0.07), "i_hat", body, bev=0.2)
        box("star", (0.066, 0, 0.68), (0.005, 0.03, 0.03), "red", body, bev=0)
    elif s.get("beret"):
        box("beret", (-0.005, 0.01, 0.68), (0.11, 0.115, 0.028), "i_hat", body, bev=0.4, rot=(0.25, 0, 0))
    elif s.get("mask"):
        sphere("mask", (0.01, 0, 0.64), 0.068, "i_hat", body, seg=14, rings=8)
        box("visor", (0.062, 0, 0.635), (0.02, 0.075, 0.035), emat("visor", (60, 220, 90), 2.0), body, bev=0.2)
    else:
        hemi("helmet", (0.0, 0, 0.645), (0.078, 0.078, 0.06), "i_hat", body)
    arms = []
    for side in (-1, 1):
        ap = empty(f"arm{side}", (0, side * 0.105, 0.54), body)
        box(f"arm{side}m", (0, side * 0.105, 0.44), (0.052, 0.052, 0.21), "i_body", ap, bev=0.25)
        sphere(f"hand{side}", (0, side * 0.105, 0.33), 0.025, "skin", ap, seg=8, rings=5)
        arms.append(ap)
    w = s["weapon"]
    wp = empty("weapon", (0.05, 0, 0.44), body)
    mz = None
    if w in ("rifle", "smg"):
        ln = 0.27 if w == "rifle" else 0.19
        box("gun", (0.06 + ln / 2, -0.03, 0.44), (ln, 0.024, 0.036), "black", wp, bev=0.15)
        box("stock", (0.06, -0.03, 0.43), (0.06, 0.022, 0.05), "wood" if w == "rifle" else "black", wp, bev=0.2)
        if w == "rifle":
            box("mag", (0.16, -0.03, 0.41), (0.025, 0.02, 0.05), "black", wp, bev=0.1)
        mz = empty("muzzle", (0.08 + ln, -0.03, 0.44), wp)
    elif w == "long":
        box("gun", (0.24, -0.03, 0.45), (0.42, 0.02, 0.03), "black", wp, bev=0.15)
        cyl("scope", (0.14, -0.03, 0.48), (0.24, -0.03, 0.48), 0.012, "black", wp, seg=8)
        mz = empty("muzzle", (0.46, -0.03, 0.45), wp)
    elif w == "launcher":
        cyl("tube", (-0.14, -0.075, 0.57), (0.25, -0.075, 0.57), 0.036, mat("tube", (112, 118, 92), 0.6, 0.2), wp, seg=12)
        cyl("tip", (0.25, -0.075, 0.57), (0.3, -0.075, 0.57), 0.026, "red", wp, seg=10, r1=0.01)
        mz = empty("muzzle", (0.3, -0.075, 0.57), wp)
    elif w == "rad":
        cyl("radgun", (0.04, -0.04, 0.44), (0.32, -0.04, 0.44), 0.03, "olive_d", wp, seg=10)
        cyl("radtip", (0.28, -0.04, 0.44), (0.35, -0.04, 0.44), 0.04, MATS["rad"], wp, seg=10)
        mz = empty("muzzle", (0.37, -0.04, 0.44), wp)
    carry = w in ("rifle", "smg", "long", "rad", "launcher")

    def pose(col):
        walking = 1 <= col <= 4
        phase = col - 1
        swing = [0.7, 0.0, -0.7, 0.0][phase % 4] if walking else 0.0
        lift = [0.0, 1.0, 0.0, -1.0][phase % 4] if walking else 0.0
        off(body, dz=0.012 if walking and phase % 2 == 1 else 0.0)
        for lp, sgn in zip(legs, (1, -1)):
            up = lift * sgn > 0
            lp.rotation_euler.y = sgn * swing + (-0.35 if up else 0.0)
            off(lp, dz=0.03 if up else 0.0)
        for ap, sgn in zip(arms, (1, -1)):
            if carry or col >= 5:
                ap.rotation_euler.y = -1.05
            else:
                ap.rotation_euler.y = -swing * 0.8 * sgn
        off(wp, -0.02 if col == 5 else 0.0)
        if col >= 5:
            body.rotation_euler.y = 0.05
        else:
            body.rotation_euler.y = 0.08 if walking else 0.0
    return dict(root=root, pose=pose, muzzle=mz, flash_r=0.045)


# ------------------------------------------------------------------ table + render loop
# name: (builder, cell_w, cell_h (2x px), ground anchor y (2x px), scale, flash rgb, air)
UNITS = {
    "gi":             (lambda: build_infantry("gi"), 96, 112, 98, 1.15, (255, 220, 120), False),
    "conscript":      (lambda: build_infantry("conscript"), 96, 112, 98, 1.15, (255, 220, 120), False),
    "rocketeer":      (lambda: build_infantry("rocketeer"), 96, 112, 98, 1.15, (255, 170, 80), False),
    "sniper":         (lambda: build_infantry("sniper"), 96, 112, 98, 1.15, (255, 240, 180), False),
    "seal":           (lambda: build_infantry("seal"), 96, 112, 98, 1.15, (255, 220, 120), False),
    "desolator":      (lambda: build_infantry("desolator"), 96, 112, 98, 1.15, (140, 255, 90), False),
    "tank":           (build_tank, 192, 160, 108, 1.28, (255, 200, 90), False),
    "tank_destroyer": (build_tank_destroyer, 192, 160, 108, 1.28, (255, 200, 90), False),
    "prism_tank":     (build_prism_tank, 192, 160, 108, 1.28, (150, 240, 255), False),
    "tesla_tank":     (build_tesla_tank, 192, 160, 108, 1.28, (150, 210, 255), False),
    "miner":          (build_miner, 192, 160, 108, 1.28, None, False),
    "mcv":            (build_mcv, 240, 192, 128, 1.22, None, False),
    "kirov":          (build_kirov, 288, 224, 176, 1.15, None, True),
    "black_eagle":    (build_black_eagle, 208, 176, 132, 1.25, (255, 200, 110), True),
}


def render_unit(name, teams=(1, 2), rows=range(8), cols=range(7), icon=True):
    for _ in iter_unit(name, teams, rows, cols, icon):
        pass
    return {"unit": name}


def iter_unit(name, teams=(1, 2), rows=range(8), cols=range(7), icon=True):
    builder, cw, ch, ay, scl, flash_rgb, air = UNITS[name]
    setup(shadow=not air)
    set_team(1)
    model = builder()
    root = model["root"]
    root.scale = (scl, scl, scl)
    k = K_U * SS
    Wr, Hr = cw * SS, int(round(ch * SS / SQUASH))
    out = os.path.join(OUT_ROOT, "units", name)
    t0 = time.time()
    n = 0
    for t in teams:
        set_team(t)
        frame_camera(Wr, Hr, (0, 0, 0), Wr / 2, ay * SS / SQUASH, k)
        for row in rows:
            root.rotation_euler.z = -heading_for_row(row)
            for col in cols:
                model["pose"](col)
                if col in (5, 6) and model.get("muzzle") is not None and flash_rgb:
                    r = model.get("flash_r", 0.06) * scl * (1.0 if col == 5 else 0.6)
                    show_flash(world_pos(model["muzzle"]), r, model.get("flash_rgb", flash_rgb))
                else:
                    show_flash(None, 0)
                render_to(os.path.join(out, f"t{t}_r{row}_c{col}.png"))
                n += 1
                yield n
    if icon:
        # sidebar cameo: SE-facing idle model, zoomed, team 1, on a 160x120 (x2) canvas
        set_team(1)
        model["pose"](0)
        show_flash(None, 0)
        root.rotation_euler.z = -heading_for_row(1)
        zoom = 1.75 if name in INF else (0.8 if name in ("kirov", "mcv") else 1.25)
        gy = 1.15 if air else 0.84
        Wi, Hi = 320, int(round(240 / SQUASH))
        frame_camera(Wi, Hi, (0, 0, 0), Wi / 2, 240 * gy / SQUASH, K_U * zoom * 2 / scl)
        render_to(os.path.join(out, "icon.png"))
        yield n


def start_units(names):
    start_job([(n, (lambda n=n: iter_unit(n))) for n in names], os.path.join(OUT_ROOT, "status.json"))
