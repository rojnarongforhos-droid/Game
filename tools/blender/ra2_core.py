# Red Horizon - Blender render core.
# Run inside Blender (5.x):  exec(open(r"<repo>/tools/blender/ra2_core.py").read())
# Builds low-poly models with bmesh and renders them with Cycles through an orthographic
# camera that reproduces the game's isometric projection exactly:
#   screen_x = (gx - gy) * 32, screen_y = (gx + gy) * 16 - z * 30   (1x, game grid coords)
# Game grid coords (gx, gy, z) map to Blender coords (gx, -gy, z) so the scene stays right-handed.
import bpy, bmesh, math, os, json, time
from mathutils import Vector, Matrix, Quaternion

OUT_ROOT = globals().get("OUT_ROOT", r"D:\All ITnut Project\Ra2Repo\renders")
SAMPLES = globals().get("SAMPLES", 12)
SS = 2                                    # supersampling factor (downsampled later)
K_U = 2 * 64 / math.sqrt(2)               # px (2x output) per world unit along screen-right axis
_VR = Vector((-32.0, 32.0, 60.0))
K_V = _VR.length                          # px (2x output) per world unit along screen-up axis
SQUASH = K_V / K_U                        # vertical resize applied after rendering
U = Vector((1, 1, 0)).normalized()        # screen right
V = _VR.normalized()                      # screen up
W = U.cross(V).normalized()               # towards the viewer
SUN = Vector((-0.62, 0.18, 0.76)).normalized()
CAM_ROT = Matrix((U, V, W)).transposed()  # columns = camera X, Y, Z
TEAM = {1: (52, 118, 226), 2: (206, 40, 36)}


def heading_for_row(row):
    phi = row * math.pi / 4
    sx, sy = math.cos(phi), math.sin(phi)
    gx = sx / 64.0 + sy / 32.0
    gy = sy / 32.0 - sx / 64.0
    return math.atan2(gy, gx)


def lin(c):
    def f(v):
        v = max(0.0, min(1.0, v / 255.0))
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    return (f(c[0]), f(c[1]), f(c[2]), 1.0)


# ------------------------------------------------------------------ materials
PAL = {
    "steel": ((116, 122, 124), 0.42, 0.55), "dsteel": ((70, 74, 78), 0.5, 0.45),
    "track": ((46, 46, 44), 0.85, 0.05), "trackl": ((96, 94, 88), 0.6, 0.35),
    "olive": ((104, 116, 88), 0.62, 0.1), "olive_d": ((78, 88, 64), 0.7, 0.05),
    "sov": ((122, 92, 76), 0.6, 0.1), "light": ((158, 168, 178), 0.4, 0.35),
    "cream": ((176, 172, 152), 0.6, 0.05), "yellow": ((222, 172, 52), 0.5, 0.1),
    "glass": ((40, 74, 108), 0.12, 0.4), "black": ((32, 34, 38), 0.7, 0.0),
    "skin": ((222, 178, 140), 0.7, 0.0), "gold": ((226, 186, 70), 0.32, 0.8),
    "rubber": ((28, 28, 28), 0.9, 0.0), "copper": ((196, 118, 58), 0.32, 0.85),
    "white": ((236, 236, 230), 0.5, 0.0), "concrete": ((150, 150, 144), 0.85, 0.0),
    "concrete_d": ((110, 112, 110), 0.9, 0.0), "roof": ((86, 92, 98), 0.7, 0.2),
    "brick": ((140, 84, 64), 0.85, 0.0), "wood": ((112, 76, 44), 0.85, 0.0),
    "red": ((190, 40, 34), 0.5, 0.0), "hazard": ((230, 190, 40), 0.55, 0.0),
    "sand": ((196, 164, 104), 0.9, 0.0), "mud": ((84, 70, 54), 0.95, 0.0),
}
MATS = {}


def _new_mat(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    return m


def mat(key, rgb=None, rough=None, metal=None, emit=0.0, emit_rgb=None):
    if key in MATS and rgb is None:
        return MATS[key]
    if rgb is None:
        rgb, rough, metal = PAL[key]
    m = _new_mat("ra2_" + key)
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = lin(rgb)
    bsdf.inputs["Roughness"].default_value = 0.6 if rough is None else rough
    bsdf.inputs["Metallic"].default_value = 0.0 if metal is None else metal
    bsdf.inputs["Emission Color"].default_value = lin(emit_rgb or rgb)
    bsdf.inputs["Emission Strength"].default_value = emit
    m.diffuse_color = lin(rgb)
    MATS[key] = m
    return m


def emat(key, rgb, strength=4.0):
    return mat(key, rgb, 0.4, 0.0, strength, rgb)


def set_emit(key, strength):
    MATS[key].node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = strength


def set_team(t):
    r, g, b = TEAM[t]
    for key, f in (("team", 1.0), ("team_d", 0.68), ("team_l", 1.3)):
        c = (min(255, r * f), min(255, g * f), min(255, b * f))
        mat(key, c, 0.45, 0.15)


def M(m):
    return m if isinstance(m, bpy.types.Material) else mat(m)


# ------------------------------------------------------------------ scene
SCENE_NAME = "RA2R"


def get_scene():
    return bpy.data.scenes.get(SCENE_NAME) or bpy.data.scenes.new(SCENE_NAME)


def clear_scene(sc):
    for ob in list(sc.collection.all_objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.cameras, bpy.data.lights, bpy.data.curves):
        for d in list(coll):
            if d.users == 0:
                coll.remove(d)


class Ctx:
    sc = None
    cam = None
    flash = None


def setup(shadow=True, samples=None):
    sc = get_scene()
    Ctx.sc = sc
    clear_scene(sc)
    MATS.clear()
    sc.render.engine = "CYCLES"
    cy = sc.cycles
    cy.device = "CPU"
    cy.samples = samples or SAMPLES
    cy.use_adaptive_sampling = True
    cy.use_denoising = True
    try:
        cy.denoiser = "OPENIMAGEDENOISE"
    except Exception:
        pass
    cy.max_bounces = 4
    cy.diffuse_bounces = 2
    cy.glossy_bounces = 2
    cy.transmission_bounces = 2
    cy.transparent_max_bounces = 4
    sc.render.film_transparent = True
    sc.render.use_persistent_data = True
    sc.render.filter_size = 1.2
    sc.render.resolution_percentage = 100
    sc.render.pixel_aspect_x = 1
    sc.render.pixel_aspect_y = 1
    st = sc.render.image_settings
    st.file_format = "PNG"
    st.color_mode = "RGBA"
    st.color_depth = "8"
    st.compression = 30
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0.0
    sc.view_settings.gamma = 1.0
    # world: soft sky ambient
    w = bpy.data.worlds.get("RA2W") or bpy.data.worlds.new("RA2W")
    try:
        w.use_nodes = True
    except Exception:
        pass
    bg = w.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.86, 0.92, 1.0, 1.0)
    bg.inputs[1].default_value = 0.58
    sc.world = w
    # camera
    cd = bpy.data.cameras.new("ra2cam")
    cd.type = "ORTHO"
    cd.sensor_fit = "HORIZONTAL"
    cd.clip_start = 0.01
    cd.clip_end = 200
    cam = bpy.data.objects.new("ra2cam", cd)
    sc.collection.objects.link(cam)
    cam.matrix_world = CAM_ROT.to_4x4()
    sc.camera = cam
    Ctx.cam = cam
    # sun
    ld = bpy.data.lights.new("ra2sun", "SUN")
    ld.energy = 2.6
    ld.angle = math.radians(5)
    sun = bpy.data.objects.new("ra2sun", ld)
    sc.collection.objects.link(sun)
    sun.rotation_mode = "QUATERNION"
    sun.rotation_quaternion = SUN.to_track_quat("Z", "Y")
    if shadow:
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=30)
        ob = _mk("ra2_catcher", bm, "white", None)
        ob.is_shadow_catcher = True
    # muzzle flash billboard (hidden unless firing)
    bm = bmesh.new()
    pts = []
    for i in range(16):
        a = i * math.pi / 8
        r = 1.0 if i % 2 == 0 else 0.38
        pts.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, 0)))
    c = bm.verts.new((0, 0, 0))
    for i in range(16):
        bm.faces.new((c, pts[i], pts[(i + 1) % 16]))
    fl = _mk("ra2_flash", bm, emat("flash", (255, 210, 120), 12.0), None)
    for attr in ("visible_shadow", "visible_diffuse", "visible_glossy", "visible_transmission", "visible_volume_scatter"):
        try:
            setattr(fl, attr, False)
        except Exception:
            pass
    fl.hide_render = True
    Ctx.flash = fl
    return sc


def frame_camera(width_px, height_px, anchor, ax, ay, k):
    """Render width_px x height_px (render pixels, k px per world unit horizontally);
    world point `anchor` lands at pixel (ax, ay) measured from the top-left."""
    sc = Ctx.sc
    sc.render.resolution_x = int(width_px)
    sc.render.resolution_y = int(height_px)
    Ctx.cam.data.ortho_scale = width_px / k
    a = Vector(anchor)
    centre = a + U * ((width_px / 2 - ax) / k) - V * ((height_px / 2 - ay) / k)
    m = CAM_ROT.to_4x4()
    m.translation = centre + W * 60
    Ctx.cam.matrix_world = m


def show_flash(world_pos, radius, rgb=None):
    fl = Ctx.flash
    if world_pos is None:
        fl.hide_render = True
        return
    if rgb is not None:
        bsdf = MATS["flash"].node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Emission Color"].default_value = lin(rgb)
        bsdf.inputs["Base Color"].default_value = lin(rgb)
    fl.hide_render = False
    m = CAM_ROT.to_4x4() @ Matrix.Diagonal((radius, radius, radius, 1))
    m.translation = Vector(world_pos) + W * 0.5
    fl.matrix_world = m


def render_to(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    Ctx.sc.render.filepath = path
    Ctx.sc.view_layers[0].update()
    bpy.ops.render.render(write_still=True, scene=Ctx.sc.name)


# ------------------------------------------------------------------ geometry helpers
def _link(ob, parent):
    Ctx.sc.collection.objects.link(ob)
    if parent is not None:
        ob.parent = parent
        ob.matrix_parent_inverse = parent.matrix_world.inverted()


def _mk(name, bm, m, parent, smooth=False, loc=(0, 0, 0)):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    if smooth is True:
        me.shade_smooth()
    elif smooth == "sides":
        for p in me.polygons:
            p.use_smooth = abs(p.normal.z) < 0.85
    me.materials.append(M(m))
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    _link(ob, parent)
    return ob


def empty(name, loc=(0, 0, 0), parent=None):
    ob = bpy.data.objects.new(name, None)
    ob.location = loc
    ob["rest"] = list(loc)
    _link(ob, parent)
    Ctx.sc.view_layers[0].update()
    return ob


def _bevel(bm, amount):
    if amount <= 0:
        return
    try:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=amount, offset_type="OFFSET", segments=1,
                        profile=0.5, affect="EDGES", clamp_overlap=True)
    except TypeError:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=amount, segments=1, profile=0.5,
                        vertex_only=False, clamp_overlap=True)


def box(name, c, s, m, parent=None, bev=0.12, taper=1.0, taper_y=None, rot=None, shear=0.0):
    """Box centred at c (world/model coords) with size s. taper scales the top face."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    ty = taper if taper_y is None else taper_y
    for v in bm.verts:
        x, y, z = v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]
        if v.co.z > 0:
            x *= taper
            y *= ty
            x += shear * s[2]
        v.co = (x, y, z)
    _bevel(bm, bev * min(s))
    ob = _mk(name, bm, m, None, loc=c)
    if rot:
        ob.rotation_euler = rot
    _reparent(ob, parent)
    return ob


def _reparent(ob, parent):
    if parent is not None:
        Ctx.sc.view_layers[0].update()
        ob.parent = parent
        ob.matrix_parent_inverse = parent.matrix_world.inverted()


def cyl(name, p0, p1, r, m, parent=None, seg=14, r1=None, smooth=True, bev=0.0):
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    L = d.length
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r,
                          radius2=(r if r1 is None else r1), depth=L)
    if bev:
        _bevel(bm, bev)
    ob = _mk(name, bm, m, None, smooth="sides" if smooth else False, loc=(p0 + p1) / 2)
    ob.rotation_mode = "QUATERNION"
    ob.rotation_quaternion = d.to_track_quat("Z", "Y")
    _reparent(ob, parent)
    return ob


def sphere(name, c, r, m, parent=None, seg=16, rings=10, smooth=True):
    rr = (r, r, r) if isinstance(r, (int, float)) else r
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    for v in bm.verts:
        v.co = (v.co.x * rr[0], v.co.y * rr[1], v.co.z * rr[2])
    ob = _mk(name, bm, m, None, smooth=smooth, loc=c)
    _reparent(ob, parent)
    return ob


def hemi(name, c, r, m, parent=None, seg=16):
    rr = (r, r, r) if isinstance(r, (int, float)) else r
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=10, radius=1.0)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.01], context="VERTS")
    edge = [e for e in bm.edges if e.is_boundary]
    if edge:
        bmesh.ops.holes_fill(bm, edges=edge)
    for v in bm.verts:
        v.co = (v.co.x * rr[0], v.co.y * rr[1], v.co.z * rr[2])
    ob = _mk(name, bm, m, None, smooth=True, loc=c)
    _reparent(ob, parent)
    return ob


def prism(name, pts, z, thick, m, parent=None, rot=None, loc=(0, 0, 0), bev=0.0):
    """Extrude a 2D polygon (x, y) from z to z + thick."""
    bm = bmesh.new()
    vs = [bm.verts.new((x, y, z)) for x, y in pts]
    f = bm.faces.new(vs)
    bmesh.ops.recalc_face_normals(bm, faces=[f])
    res = bmesh.ops.extrude_face_region(bm, geom=[f])
    top = [e for e in res["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=top, vec=(0, 0, thick))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if bev:
        _bevel(bm, bev)
    ob = _mk(name, bm, m, None, loc=loc)
    if rot:
        ob.rotation_euler = rot
    _reparent(ob, parent)
    return ob


def ico(name, c, r, m, parent=None, sub=1, smooth=False):
    rr = (r, r, r) if isinstance(r, (int, float)) else r
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    for v in bm.verts:
        v.co = (v.co.x * rr[0], v.co.y * rr[1], v.co.z * rr[2])
    ob = _mk(name, bm, m, None, smooth=smooth, loc=c)
    _reparent(ob, parent)
    return ob


def off(ob, dx=0.0, dy=0.0, dz=0.0):
    """Move an animated pivot relative to its rest position."""
    r = ob["rest"]
    ob.location = (r[0] + dx, r[1] + dy, r[2] + dz)


def world_pos(ob):
    Ctx.sc.view_layers[0].update()
    return ob.matrix_world.translation.copy()


# ------------------------------------------------------------------ background job queue
# Long batches run from a Blender timer (one frame per tick) so the UI / MCP bridge never blocks.
def start_job(gen_factories, status_path):
    ns = bpy.app.driver_namespace
    state = {"queue": list(gen_factories), "gen": None, "done": [], "frames": 0, "t0": time.time(),
             "error": None, "status": status_path, "current": None}
    ns["ra2_job"] = state

    def write():
        with open(status_path, "w") as f:
            json.dump({k: state[k] for k in ("done", "frames", "error", "current")} |
                      {"elapsed": round(time.time() - state["t0"]), "left": len(state["queue"]),
                       "running": ns.get("ra2_job") is state}, f)

    def tick():
        if ns.get("ra2_job") is not state:
            return None
        try:
            if state["gen"] is None:
                if not state["queue"]:
                    ns.pop("ra2_job", None)
                    write()
                    return None
                label, fac = state["queue"].pop(0)
                state["current"] = label
                state["gen"] = fac()
            next(state["gen"])
            state["frames"] += 1
            if state["frames"] % 10 == 0:
                write()
        except StopIteration:
            state["done"].append(state["current"])
            state["gen"] = None
            write()
        except Exception as e:
            import traceback
            state["error"] = traceback.format_exc()[-1500:]
            ns.pop("ra2_job", None)
            write()
            return None
        return 0.01

    bpy.app.timers.register(tick, first_interval=0.1)
    write()
