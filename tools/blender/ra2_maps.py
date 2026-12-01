# Red Horizon - 3D map dioramas for the main-menu map cards. Needs ra2_core.py + ra2_buildings.py.
# Input: tools/maps/map_<id>.json (dumped from the game by tools/dump_maps.gd).
from mathutils import Matrix as _Mx

MAP_DIR = globals().get("MAP_DIR", r"D:\All ITnut Project\Ra2Repo\maps")


def _col255(c, f=1.0):
    return (min(255, c[0] * 255 * f), min(255, c[1] * 255 * f), min(255, c[2] * 255 * f))


def _cube_into(bm, c, s, mi):
    m = _Mx.Translation(c) @ _Mx.Diagonal((s[0], s[1], s[2], 1.0))
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    for f in {f for v in res["verts"] for f in v.link_faces}:
        f.material_index = mi


def _cone_into(bm, c, r, h, mi, seg=7, r1=0.0):
    m = _Mx.Translation((c[0], c[1], c[2] + h / 2))
    res = bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r1, depth=h, matrix=m)
    for f in {f for v in res["verts"] for f in v.link_faces}:
        f.material_index = mi


def _ico_into(bm, c, s, mi):
    m = _Mx.Translation(c) @ _Mx.Diagonal((s[0], s[1], s[2], 1.0))
    res = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0, matrix=m)
    for f in {f for v in res["verts"] for f in v.link_faces}:
        f.material_index = mi


def build_map_diorama(m):
    import random
    rng = random.Random(m["id"] * 31 + 7)
    W, H = m["w"], m["h"]
    T, ORE, OT = m["terrain"], m["ore"], m["ore_type"]
    C = m["colors"]
    lava = m.get("lava", False)
    mats = [
        mat("m_ground_a", _col255(C["ground_a"]), 0.95, 0),
        mat("m_ground_b", _col255(C["ground_b"]), 0.95, 0),
        mat("m_accent", _col255(C["accent"]), 0.95, 0),
        mat("m_shore", _col255(C["shore"]), 0.95, 0),
        mat("m_bridge", _col255(C["bridge"]), 0.5, 0.6),
        mat("m_cliff", (110, 106, 100) if not lava else (50, 46, 46), 0.9, 0),
        mat("m_side", _col255(C["ground_a"], 0.55), 0.95, 0),
        mat("m_gold", (236, 186, 52), 0.3, 0.9),
        mat("m_gem", (176, 70, 230), 0.15, 0.2, 0.8, (190, 90, 255)),
        mat("m_leaf", (40, 92, 70) if m["tree"] == "tree_snow" else ((60, 52, 46) if lava else (34, 96, 44)), 0.85, 0),
        mat("m_trunk", (90, 66, 44), 0.9, 0),
        mat("m_rock", (200, 214, 226) if m["rock"] == "rock_ice" else
            ((190, 140, 88) if m["rock"] == "rock_desert" else ((56, 50, 50) if lava else (120, 118, 110))), 0.85, 0),
    ]
    bm = bmesh.new()
    for y in range(H):
        for x in range(W):
            t = T[y * W + x]
            cx, cy = x + 0.5, -(y + 0.5)
            if t == 1:
                continue
            if t == 2:
                _cube_into(bm, (cx, cy, -0.04), (1.0, 1.0, 0.08), 4)
                continue
            mi = {5: 2, 0: (0 if (x * 7 + y * 13) % 5 else 1)}.get(t, 0)
            if t == 5 and (lava or C["shore"] != C["accent"]):
                mi = 3 if lava or m["rock"] in ("rock_ice",) else 2
            _cube_into(bm, (cx, cy, -0.25), (1.0, 1.0, 0.5), mi)
            if t == 3:
                for k in range(3):
                    s = rng.uniform(0.22, 0.36)
                    _ico_into(bm, (cx + rng.uniform(-0.2, 0.2), cy + rng.uniform(-0.2, 0.2), s * 0.4), (s, s, s * 0.8), 11)
            elif t == 4:
                for k in range(2):
                    px, py = cx + rng.uniform(-0.25, 0.25), cy + rng.uniform(-0.25, 0.25)
                    _cone_into(bm, (px, py, 0), 0.05, 0.35, 10, seg=5, r1=0.04)
                    if m["tree"] == "tree_dead":
                        _cone_into(bm, (px, py, 0.3), 0.04, 0.5, 10, seg=5)
                    else:
                        _cone_into(bm, (px, py, 0.25), 0.32, 0.9, 9, seg=7)
            if ORE[y * W + x] > 0:
                gem = OT[y * W + x] == 2
                for k in range(2):
                    s = rng.uniform(0.12, 0.2)
                    _ico_into(bm, (cx + rng.uniform(-0.28, 0.28), cy + rng.uniform(-0.28, 0.28), s * 0.3),
                              (s, s, s * (1.4 if gem else 0.7)), 8 if gem else 7)
    me = bpy.data.meshes.new("terrain")
    bm.to_mesh(me)
    bm.free()
    for mt in mats:
        me.materials.append(mt)
    ob = bpy.data.objects.new("terrain", me)
    Ctx.sc.collection.objects.link(ob)
    # water / lava sheet under the whole map
    wcol = _col255(C["water"])
    wm = emat("m_lava", wcol, 3.0) if lava else mat("m_water", wcol, 0.08, 0.0)
    box("water", (W / 2, -H / 2, -0.12), (W, H, 0.04), wm, None, bev=0)
    # bases at the spawn points
    for ti, (sx, sy) in enumerate(m["spawns"]):
        set_team(ti + 1)
        tm = mat("m_team%d" % ti, TEAM[ti + 1], 0.45, 0.15)
        cx, cy = sx + 0.5, -(sy + 0.5)
        box(f"pad{ti}", (cx, cy, 0.05), (3.4, 3.4, 0.1), "concrete_d", None, bev=0.1)
        box(f"cy{ti}", (cx - 0.2, cy + 0.2, 0.45), (2.0, 2.0, 0.7), "cream", None, bev=0.04)
        box(f"cyt{ti}", (cx - 0.5, cy + 0.5, 1.0), (0.9, 0.9, 0.5), tm, None, bev=0.06)
        box(f"pw{ti}", (cx + 2.6, cy - 0.6, 0.45), (1.4, 1.4, 0.8), "brick", None, bev=0.04)
        box(f"ref{ti}", (cx - 0.6, cy - 2.8, 0.4), (1.6, 1.6, 0.7), tm, None, bev=0.04)


def iter_maps(ids=(0, 1, 2, 3)):
    out = os.path.join(OUT_ROOT, "maps")
    spec = {}
    for i in ids:
        with open(os.path.join(MAP_DIR, f"map_{i}.json")) as f:
            m = json.load(f)
        setup(shadow=False, samples=32)
        build_map_diorama(m)
        Wr = 880
        Hr = int(round(528 / SQUASH))
        k = (Wr * 0.98) / (m["w"] * 2 / math.sqrt(2) * 1.0)
        frame_camera(Wr, Hr, (m["w"] / 2, -m["h"] / 2, 0), Wr / 2, Hr / 2 + 8, k)
        render_to(os.path.join(out, f"map_{i}.png"))
        spec[f"map_{i}"] = [f"maps/map_{i}.png", [220, 132], 0.0]
        yield 1
    _merge_spec(out, spec)
