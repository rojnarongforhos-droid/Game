class_name IsoUtils
extends RefCounted

const TILE_W: float = 64.0
const TILE_H: float = 32.0
const HALF_W: float = 32.0
const HALF_H: float = 16.0

# Pre-rendered model sprites (assets/sprites/<id>_t1.png = blue, _t2.png = red)
static var _tex_cache: Dictionary = {}

# Building sprite width relative to the footprint diamond width
const BUILDING_SPRITE_SCALE: Dictionary = {
	"conyard": 1.04, "power": 1.0, "refinery": 0.98, "barracks": 1.0,
	"war_factory": 1.0, "radar": 1.0, "pillbox": 1.15, "prism_tower": 1.05
}
# Unit sprite on-screen width in pixels
const UNIT_SPRITE_WIDTH: Dictionary = {
	"gi": 22.0, "rocketeer": 25.0, "tank": 60.0, "prism_tank": 58.0,
	"miner": 62.0, "mcv": 76.0, "kirov": 112.0
}
# 3D-rendered unit sheets (tools/build_unit_models.py): 7 cols x 8 rows, rendered at 2x.
# Ground contact point (y pixel inside a cell, at 2x) so the model's feet/tracks sit exactly on the unit position.
const UNIT_SHEET_SCALE: float = 0.5
const UNIT_ANCHOR_Y: Dictionary = {
	"gi": 98.0, "conscript": 98.0, "rocketeer": 98.0, "sniper": 98.0, "seal": 98.0, "desolator": 98.0,
	"tank": 108.0, "tank_destroyer": 108.0, "prism_tank": 108.0, "tesla_tank": 108.0, "miner": 108.0,
	"mcv": 128.0, "kirov": 176.0, "black_eagle": 132.0
}
# Extra lift for aircraft on top of the altitude baked into their model
const AIR_EXTRA_LIFT: Dictionary = {"kirov": 22.0, "black_eagle": 33.0}
const UNIT_HP_OFFSET: Dictionary = {
	"gi": 30.0, "conscript": 30.0, "rocketeer": 30.0, "sniper": 30.0, "seal": 30.0, "desolator": 32.0,
	"tank": 30.0, "tank_destroyer": 26.0, "prism_tank": 40.0, "tesla_tank": 36.0, "miner": 30.0,
	"mcv": 38.0, "kirov": 92.0, "black_eagle": 72.0
}


static func air_altitude(u_type: String) -> float:
	return 48.0 if u_type == "kirov" else (56.0 if u_type == "black_eagle" else 0.0)


static func get_unit_sheet(id: String, team: int) -> Texture2D:
	var key := "sheet_%s_t%d" % [id, 2 if team == 2 else 1]
	if not _tex_cache.has(key):
		var path := "res://assets/sprites/sheets/%s_t%d.png" % [id, 2 if team == 2 else 1]
		_tex_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[key]


static func get_sprite(id: String, team: int) -> Texture2D:
	var key := "%s_t%d" % [id, 2 if team == 2 else 1]
	if not _tex_cache.has(key):
		var path := "res://assets/sprites/%s.png" % key
		_tex_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[key]


static func get_icon(id: String) -> Texture2D:
	var key := "icon_" + id
	if not _tex_cache.has(key):
		var path := "res://assets/icons/%s.png" % id
		_tex_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[key]


static func get_env_sprite(name: String) -> Texture2D:
	var key := "env_" + name
	if not _tex_cache.has(key):
		var path := "res://assets/sprites/%s.png" % name
		_tex_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[key]


static func draw_shadow(canvas: CanvasItem, center: Vector2, rx: float, ry: float, alpha: float = 0.35) -> void:
	var pts := PackedVector2Array()
	for i in range(18):
		var a: float = TAU * float(i) / 18.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	canvas.draw_colored_polygon(pts, Color(0, 0, 0, alpha))


static func _draw_sprite(canvas: CanvasItem, tex: Texture2D, bottom_center: Vector2, width: float, flip: bool) -> void:
	var h: float = width * float(tex.get_height()) / float(tex.get_width())
	if flip:
		canvas.draw_set_transform(bottom_center, 0.0, Vector2(-1, 1))
		canvas.draw_texture_rect(tex, Rect2(Vector2(-width * 0.5, -h), Vector2(width, h)), false)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		canvas.draw_texture_rect(tex, Rect2(bottom_center + Vector2(-width * 0.5, -h), Vector2(width, h)), false)


static func grid_to_screen(cell: Vector2) -> Vector2:
	return Vector2((cell.x - cell.y) * HALF_W, (cell.x + cell.y) * HALF_H)


static func screen_to_grid(pos: Vector2) -> Vector2:
	var gx: float = (pos.x / HALF_W + pos.y / HALF_H) * 0.5
	var gy: float = (pos.y / HALF_H - pos.x / HALF_W) * 0.5
	return Vector2(gx, gy)


static func screen_to_cell(pos: Vector2) -> Vector2i:
	var g: Vector2 = screen_to_grid(pos)
	return Vector2i(int(floor(g.x)), int(floor(g.y)))


static func get_tile_diamond(center: Vector2, scale_x: float = 1.0, scale_y: float = 1.0) -> PackedVector2Array:
	var hw: float = HALF_W * scale_x
	var hh: float = HALF_H * scale_y
	return PackedVector2Array([
		center + Vector2(0, -hh),
		center + Vector2(hw, 0),
		center + Vector2(0, hh),
		center + Vector2(-hw, 0)
	])


static func get_footprint_diamond(origin_cell: Vector2i, size: Vector2i) -> PackedVector2Array:
	var p0: Vector2 = grid_to_screen(Vector2(origin_cell.x, origin_cell.y))
	var p1: Vector2 = grid_to_screen(Vector2(origin_cell.x + size.x, origin_cell.y))
	var p2: Vector2 = grid_to_screen(Vector2(origin_cell.x + size.x, origin_cell.y + size.y))
	var p3: Vector2 = grid_to_screen(Vector2(origin_cell.x, origin_cell.y + size.y))
	return PackedVector2Array([p0, p1, p2, p3])


static func draw_iso_box(canvas: CanvasItem, origin_cell: Vector2, size: Vector2, height: float, base_z: float, top_col: Color, left_col: Color, right_col: Color, outline: Color = Color(0, 0, 0, 0.35)) -> void:
	var z_shift := Vector2(0, -base_z)
	var h_shift := Vector2(0, -height)
	var b0: Vector2 = grid_to_screen(Vector2(origin_cell.x, origin_cell.y)) + z_shift
	var b1: Vector2 = grid_to_screen(Vector2(origin_cell.x + size.x, origin_cell.y)) + z_shift
	var b2: Vector2 = grid_to_screen(Vector2(origin_cell.x + size.x, origin_cell.y + size.y)) + z_shift
	var b3: Vector2 = grid_to_screen(Vector2(origin_cell.x, origin_cell.y + size.y)) + z_shift

	var t0: Vector2 = b0 + h_shift
	var t1: Vector2 = b1 + h_shift
	var t2: Vector2 = b2 + h_shift
	var t3: Vector2 = b3 + h_shift

	# Left face (t3 -> t2 -> b2 -> b3)
	var left_poly := PackedVector2Array([t3, t2, b2, b3])
	canvas.draw_colored_polygon(left_poly, left_col)

	# Right face (t2 -> t1 -> b1 -> b2)
	var right_poly := PackedVector2Array([t2, t1, b1, b2])
	canvas.draw_colored_polygon(right_poly, right_col)

	# Top face (t0 -> t1 -> t2 -> t3)
	var top_poly := PackedVector2Array([t0, t1, t2, t3])
	canvas.draw_colored_polygon(top_poly, top_col)

	if outline.a > 0.01:
		canvas.draw_polyline(PackedVector2Array([t0, t1, t2, t3, t0]), outline, 1.2)
		canvas.draw_line(t2, b2, outline, 1.2)
		canvas.draw_line(t1, b1, outline, 1.0)
		canvas.draw_line(t3, b3, outline, 1.0)


static func team_color(team: int) -> Color:
	if team == 1:
		return Color(0.18, 0.56, 0.98) # Allies Royal Blue
	elif team == 2:
		return Color(0.92, 0.20, 0.20) # Soviet Crimson Red
	return Color(0.75, 0.75, 0.75)


static func draw_building(canvas: CanvasItem, b_type: String, cell: Vector2i, size: Vector2i, team: int, anim_time: float, powered: bool = true) -> void:
	var tc: Color = team_color(team)
	var cx: float = float(cell.x)
	var cy: float = float(cell.y)
	var sx: float = float(size.x)
	var sy: float = float(size.y)

	# Concrete foundation slab
	var pad_poly := get_footprint_diamond(cell, size)
	canvas.draw_colored_polygon(pad_poly, Color(0.24, 0.26, 0.29))
	canvas.draw_polyline(PackedVector2Array([pad_poly[0], pad_poly[1], pad_poly[2], pad_poly[3], pad_poly[0]]), Color(0.12, 0.13, 0.15, 0.8), 1.5)

	var tex: Texture2D = get_sprite(b_type, team)
	if tex != null:
		var foot_w: float = pad_poly[1].x - pad_poly[3].x
		var w: float = foot_w * float(BUILDING_SPRITE_SCALE.get(b_type, 1.08))
		var bottom := Vector2((pad_poly[1].x + pad_poly[3].x) * 0.5, pad_poly[2].y + 3.0)
		var h: float = w * float(tex.get_height()) / float(tex.get_width())
		_draw_sprite(canvas, tex, bottom, w, false)
		if not powered:
			# Low-power warning lamp above the structure
			var blink: float = 0.5 + 0.5 * sin(anim_time * 8.0)
			canvas.draw_circle(bottom + Vector2(0, -h - 6.0), 5.0, Color(1.0, 0.2, 0.15, blink))
		elif b_type == "prism_tower":
			var apex: Vector2 = bottom + Vector2(0, -h * 0.9)
			canvas.draw_circle(apex, 7.0 + sin(anim_time * 6.0) * 2.0, Color(0.4, 0.95, 1.0, 0.35))
		return

	match b_type:
		"conyard":
			draw_iso_box(canvas, Vector2(cx + 0.15, cy + 0.15), Vector2(sx - 0.3, sy - 0.3), 24.0, 0.0,
				Color(0.55, 0.58, 0.64), Color(0.36, 0.39, 0.44), Color(0.45, 0.48, 0.54))
			# Command upper deck in team color
			draw_iso_box(canvas, Vector2(cx + 0.35, cy + 0.35), Vector2(1.3, 1.3), 18.0, 24.0,
				tc.lightened(0.2), tc.darkened(0.25), tc)
			# Construction crane boom
			var crane_base: Vector2 = grid_to_screen(Vector2(cx + 2.1, cy + 1.9)) + Vector2(0, -24.0)
			var crane_tip: Vector2 = crane_base + Vector2(18.0 + sin(anim_time * 1.5) * 4.0, -28.0)
			canvas.draw_line(crane_base, crane_tip, Color(0.95, 0.76, 0.15), 3.5)
			canvas.draw_line(crane_tip, crane_tip + Vector2(0, 14.0), Color(0.85, 0.85, 0.85), 1.5)
			canvas.draw_circle(crane_base + Vector2(-14, -20), 4.0, Color(0.2, 0.95, 0.5) if powered else Color(0.5, 0.1, 0.1))

		"power":
			draw_iso_box(canvas, Vector2(cx + 0.15, cy + 0.15), Vector2(sx - 0.3, sy - 0.3), 16.0, 0.0,
				Color(0.46, 0.50, 0.56), Color(0.30, 0.33, 0.38), Color(0.38, 0.42, 0.48))
			# Twin cooling plasma cores
			draw_iso_box(canvas, Vector2(cx + 0.25, cy + 0.25), Vector2(0.65, 0.65), 22.0, 16.0,
				tc.lightened(0.15), tc.darkened(0.3), tc)
			draw_iso_box(canvas, Vector2(cx + 1.1, cy + 1.1), Vector2(0.65, 0.65), 22.0, 16.0,
				tc.lightened(0.15), tc.darkened(0.3), tc)
			var glow: float = 0.65 + 0.35 * sin(anim_time * 4.0)
			var p1: Vector2 = grid_to_screen(Vector2(cx + 0.58, cy + 0.58)) + Vector2(0, -39.0)
			var p2: Vector2 = grid_to_screen(Vector2(cx + 1.42, cy + 1.42)) + Vector2(0, -39.0)
			canvas.draw_circle(p1, 6.5, Color(0.25, 0.95, 1.0, glow))
			canvas.draw_circle(p2, 6.5, Color(0.25, 0.95, 1.0, glow))

		"refinery":
			# Main smelter hall
			draw_iso_box(canvas, Vector2(cx + 0.15, cy + 0.15), Vector2(1.6, 2.5), 24.0, 0.0,
				Color(0.62, 0.52, 0.42), Color(0.42, 0.34, 0.28), Color(0.52, 0.43, 0.35))
			# Team roof stripe
			draw_iso_box(canvas, Vector2(cx + 0.3, cy + 0.4), Vector2(1.1, 1.1), 10.0, 24.0,
				tc.lightened(0.15), tc.darkened(0.25), tc)
			# Unloading dock bay (gold hazard pad)
			draw_iso_box(canvas, Vector2(cx + 1.8, cy + 0.6), Vector2(1.0, 1.6), 4.0, 0.0,
				Color(0.85, 0.68, 0.18), Color(0.55, 0.42, 0.10), Color(0.70, 0.55, 0.14))
			var furnace_pos: Vector2 = grid_to_screen(Vector2(cx + 1.75, cy + 1.4)) + Vector2(0, -10.0)
			canvas.draw_circle(furnace_pos, 5.5, Color(1.0, 0.52, 0.12, 0.85))

		"barracks":
			draw_iso_box(canvas, Vector2(cx + 0.18, cy + 0.18), Vector2(sx - 0.36, sy - 0.36), 18.0, 0.0,
				Color(0.48, 0.52, 0.46), Color(0.31, 0.35, 0.30), Color(0.40, 0.44, 0.38))
			draw_iso_box(canvas, Vector2(cx + 0.35, cy + 0.35), Vector2(sx - 0.7, sy - 0.7), 8.0, 18.0,
				tc.lightened(0.15), tc.darkened(0.25), tc)
			# Flagpole
			var pole_base: Vector2 = grid_to_screen(Vector2(cx + 1.0, cy + 1.0)) + Vector2(0, -26.0)
			canvas.draw_line(pole_base, pole_base + Vector2(0, -18), Color(0.9, 0.9, 0.9), 1.6)
			var wave: float = sin(anim_time * 5.0) * 2.5
			canvas.draw_colored_polygon(PackedVector2Array([
				pole_base + Vector2(0, -18),
				pole_base + Vector2(12, -15 + wave),
				pole_base + Vector2(0, -11)
			]), tc.lightened(0.25))

		"war_factory":
			draw_iso_box(canvas, Vector2(cx + 0.12, cy + 0.12), Vector2(sx - 0.24, sy - 0.24), 26.0, 0.0,
				Color(0.50, 0.54, 0.60), Color(0.32, 0.35, 0.40), Color(0.42, 0.45, 0.52))
			# Sawtooth roof bays in team color
			draw_iso_box(canvas, Vector2(cx + 0.25, cy + 0.3), Vector2(1.1, 2.2), 10.0, 26.0,
				tc.lightened(0.15), tc.darkened(0.25), tc)
			draw_iso_box(canvas, Vector2(cx + 1.55, cy + 0.3), Vector2(1.1, 2.2), 10.0, 26.0,
				tc.lightened(0.15), tc.darkened(0.25), tc)
			# Rollout bay door highlight
			var door_pos: Vector2 = grid_to_screen(Vector2(cx + 2.85, cy + 1.5)) + Vector2(0, -8.0)
			canvas.draw_circle(door_pos, 6.0, Color(0.15, 0.16, 0.18))

		"radar":
			draw_iso_box(canvas, Vector2(cx + 0.2, cy + 0.2), Vector2(sx - 0.4, sy - 0.4), 20.0, 0.0,
				Color(0.45, 0.50, 0.58), Color(0.28, 0.32, 0.38), Color(0.36, 0.40, 0.48))
			draw_iso_box(canvas, Vector2(cx + 0.55, cy + 0.55), Vector2(0.9, 0.9), 10.0, 20.0,
				tc.lightened(0.15), tc.darkened(0.25), tc)
			# Spinning radar dish
			var dish_center: Vector2 = grid_to_screen(Vector2(cx + 1.0, cy + 1.0)) + Vector2(0, -36.0)
			var ang: float = anim_time * (2.2 if powered else 0.0)
			var dir := Vector2(cos(ang), sin(ang) * 0.5)
			canvas.draw_circle(dish_center, 10.0, Color(0.78, 0.84, 0.92, 0.85))
			canvas.draw_arc(dish_center, 10.0, 0, TAU, 16, tc.lightened(0.3), 2.0)
			canvas.draw_line(dish_center, dish_center + dir * 11.0, Color(0.3, 1.0, 0.75) if powered else Color(0.5, 0.2, 0.2), 2.2)

		"pillbox":
			draw_iso_box(canvas, Vector2(cx + 0.18, cy + 0.18), Vector2(0.64, 0.64), 12.0, 0.0,
				Color(0.52, 0.54, 0.56), Color(0.32, 0.34, 0.36), Color(0.42, 0.44, 0.46))
			draw_iso_box(canvas, Vector2(cx + 0.28, cy + 0.28), Vector2(0.44, 0.44), 5.0, 12.0,
				tc.lightened(0.15), tc.darkened(0.25), tc)

		"prism_tower":
			draw_iso_box(canvas, Vector2(cx + 0.22, cy + 0.22), Vector2(0.56, 0.56), 10.0, 0.0,
				tc.lightened(0.1), tc.darkened(0.3), tc)
			# Tall spire
			draw_iso_box(canvas, Vector2(cx + 0.38, cy + 0.38), Vector2(0.24, 0.24), 30.0, 10.0,
				Color(0.82, 0.88, 0.95), Color(0.52, 0.58, 0.66), Color(0.68, 0.74, 0.82))
			var apex: Vector2 = grid_to_screen(Vector2(cx + 0.5, cy + 0.5)) + Vector2(0, -43.0)
			if powered:
				var pulse: float = 6.0 + sin(anim_time * 6.0) * 1.8
				canvas.draw_circle(apex, pulse + 3.0, Color(0.35, 0.9, 1.0, 0.32))
				canvas.draw_circle(apex, pulse, Color(0.75, 0.98, 1.0, 0.95))
			else:
				canvas.draw_circle(apex, 5.0, Color(0.25, 0.28, 0.32))
				# Low power bolt icon
				canvas.draw_circle(apex + Vector2(0, -12), 4.0, Color(1.0, 0.25, 0.2, 0.85))


static func draw_unit(canvas: CanvasItem, u_type: String, screen_pos: Vector2, facing: Vector2, team: int, cargo_ratio: float, anim_time: float, heading: float = 0.785, walk_phase: float = 0.0, shoot_timer: float = 0.0, is_moving: bool = false) -> void:
	var tc: Color = team_color(team)
	var dir: Vector2 = facing.normalized() if facing.length_squared() > 0.001 else Vector2(1, 0.5).normalized()

	var sheet: Texture2D = get_unit_sheet(u_type, team)
	if sheet != null:
		var fw: float = float(sheet.get_width()) / 7.0
		var fh: float = float(sheet.get_height()) / 8.0
		var norm_ang: float = fposmod(heading, TAU)
		var dir_row: int = int(round(norm_ang / (PI * 0.25))) % 8
		var col: int = 0
		if shoot_timer > 0.0:
			col = 5 if shoot_timer > 0.16 else 6
		elif is_moving or u_type in ["kirov", "black_eagle"]:
			col = 1 + (int(walk_phase) % 4)
		var src_rect := Rect2(float(col) * fw, float(dir_row) * fh, fw, fh)
		var dw: float = fw * UNIT_SHEET_SCALE
		var dh: float = fh * UNIT_SHEET_SCALE
		var ay: float = float(UNIT_ANCHOR_Y.get(u_type, fh * 0.7)) * UNIT_SHEET_SCALE
		var anchor: Vector2 = screen_pos
		if AIR_EXTRA_LIFT.has(u_type):
			# Aircraft: soft shadow on the ground, model floating above with a gentle bob
			var alt: float = air_altitude(u_type)
			draw_shadow(canvas, screen_pos + Vector2(0, 3), dw * 0.26, dw * 0.09, 0.28)
			anchor = screen_pos + Vector2(0, -float(AIR_EXTRA_LIFT[u_type]) + sin(anim_time * 2.4) * 2.5 * (alt / 48.0))
		canvas.draw_texture_rect_region(sheet, Rect2(anchor + Vector2(-dw * 0.5, -ay), Vector2(dw, dh)), src_rect)
		if u_type == "miner" and cargo_ratio > 0.05:
			canvas.draw_rect(Rect2(screen_pos + Vector2(-12, 9), Vector2(24.0 * clampf(cargo_ratio, 0.0, 1.0), 3)), Color(1.0, 0.84, 0.15))
		return

	var utex: Texture2D = get_sprite(u_type, team)
	if utex != null:
		var w: float = float(UNIT_SPRITE_WIDTH.get(u_type, 40.0))
		var flip: bool = dir.x < 0.0
		if u_type == "kirov":
			draw_shadow(canvas, screen_pos + Vector2(0, 4), w * 0.38, w * 0.14, 0.3)
			var air := screen_pos + Vector2(0, -34.0 + sin(anim_time * 2.4) * 2.5)
			_draw_sprite(canvas, utex, air, w, flip)
		else:
			draw_shadow(canvas, screen_pos + Vector2(0, 3), w * 0.42, w * 0.16, 0.38)
			_draw_sprite(canvas, utex, screen_pos + Vector2(0, 6), w, flip)
			if u_type == "miner" and cargo_ratio > 0.05:
				canvas.draw_rect(Rect2(screen_pos + Vector2(-12, 9), Vector2(24.0 * clampf(cargo_ratio, 0.0, 1.0), 3)), Color(1.0, 0.84, 0.15))
		return

	match u_type:
		"gi":
			canvas.draw_circle(screen_pos + Vector2(0, 3), 5.0, Color(0, 0, 0, 0.35))
			canvas.draw_circle(screen_pos + Vector2(0, -4), 5.0, tc)
			canvas.draw_circle(screen_pos + Vector2(0, -10), 3.4, Color(0.92, 0.80, 0.68))
			canvas.draw_arc(screen_pos + Vector2(0, -11), 3.8, PI, TAU, 8, tc.darkened(0.25), 2.5)
			canvas.draw_line(screen_pos + Vector2(0, -5), screen_pos + Vector2(0, -5) + dir * 9.0, Color(0.2, 0.22, 0.25), 2.2)

		"rocketeer":
			canvas.draw_circle(screen_pos + Vector2(0, 3), 5.5, Color(0, 0, 0, 0.35))
			canvas.draw_circle(screen_pos + Vector2(0, -4), 5.4, tc.darkened(0.1))
			canvas.draw_circle(screen_pos + Vector2(0, -10), 3.5, Color(0.95, 0.85, 0.35))
			# Shoulder bazooka tube
			canvas.draw_line(screen_pos + Vector2(0, -8) - dir * 4.0, screen_pos + Vector2(0, -8) + dir * 11.0, Color(0.75, 0.78, 0.82), 3.0)

		"tank":
			canvas.draw_circle(screen_pos + Vector2(0, 3), 12.0, Color(0, 0, 0, 0.38))
			_draw_vehicle_hull(canvas, screen_pos, dir, Vector2(15, 10), tc, Color(0.25, 0.27, 0.30))
			canvas.draw_circle(screen_pos + Vector2(0, -6), 6.2, tc.lightened(0.18))
			canvas.draw_line(screen_pos + Vector2(0, -6), screen_pos + Vector2(0, -6) + dir * 16.0, Color(0.78, 0.82, 0.86), 3.0)

		"prism_tank":
			canvas.draw_circle(screen_pos + Vector2(0, 3), 12.5, Color(0, 0, 0, 0.38))
			_draw_vehicle_hull(canvas, screen_pos, dir, Vector2(15, 10), tc.lightened(0.1), Color(0.32, 0.38, 0.46))
			var emitter: Vector2 = screen_pos + Vector2(0, -11)
			canvas.draw_line(screen_pos + Vector2(0, -4), emitter, Color(0.75, 0.85, 0.95), 3.0)
			canvas.draw_circle(emitter, 5.5, Color(0.35, 0.95, 1.0, 0.9))
			canvas.draw_circle(emitter, 2.8, Color(1, 1, 1))

		"miner":
			canvas.draw_circle(screen_pos + Vector2(0, 3), 13.5, Color(0, 0, 0, 0.4))
			_draw_vehicle_hull(canvas, screen_pos, dir, Vector2(16, 11), Color(0.88, 0.68, 0.16), tc)
			# Front scoop
			var scoop: Vector2 = screen_pos + Vector2(0, -3) + dir * 13.0
			var perp := Vector2(-dir.y, dir.x)
			canvas.draw_line(scoop - perp * 7.0, scoop + perp * 7.0, Color(0.65, 0.68, 0.72), 3.5)
			if cargo_ratio > 0.05:
				canvas.draw_circle(screen_pos + Vector2(0, -7), 4.5 * clampf(cargo_ratio, 0.3, 1.0), Color(1.0, 0.84, 0.15))

		"mcv":
			canvas.draw_circle(screen_pos + Vector2(0, 4), 16.5, Color(0, 0, 0, 0.45))
			_draw_vehicle_hull(canvas, screen_pos, dir, Vector2(20, 13), tc, Color(0.88, 0.72, 0.18))
			canvas.draw_circle(screen_pos + Vector2(0, -9), 7.5, tc.lightened(0.22))
			var pulse: float = 0.5 + 0.5 * sin(anim_time * 5.0)
			canvas.draw_circle(screen_pos + Vector2(0, -13), 3.2, Color(0.3, 1.0, 0.5, pulse))

		"kirov":
			# Ground shadow directly on terrain
			canvas.draw_circle(screen_pos + Vector2(0, 4), 16.0, Color(0, 0, 0, 0.32))
			var air_pos: Vector2 = screen_pos + Vector2(0, -54.0 + sin(anim_time * 2.4) * 2.5)
			# Tail fins
			var back: Vector2 = air_pos - dir * 20.0
			var perp := Vector2(-dir.y, dir.x)
			canvas.draw_line(back - perp * 10.0, back + perp * 10.0, tc.darkened(0.25), 4.0)
			# Gondola underneath
			canvas.draw_circle(air_pos + Vector2(0, 10), 6.0, Color(0.28, 0.30, 0.34))
			# Giant airship hull
			var hull_pts := PackedVector2Array()
			for i in range(16):
				var a: float = (TAU * float(i)) / 16.0
				var local := Vector2(cos(a) * 24.0, sin(a) * 12.0)
				var rot := dir * local.x + perp * (local.y * 0.65) + Vector2(0, local.y * 0.55)
				hull_pts.append(air_pos + rot)
			canvas.draw_colored_polygon(hull_pts, tc)
			canvas.draw_polyline(hull_pts, Color(0.98, 0.82, 0.22, 0.85), 2.0)
			# Nose emblem highlight
			canvas.draw_circle(air_pos + dir * 13.0 + Vector2(0, -2), 4.0, Color(1.0, 0.90, 0.30))


static func _draw_vehicle_hull(canvas: CanvasItem, center: Vector2, dir: Vector2, half_extents: Vector2, body_col: Color, accent_col: Color) -> void:
	var perp := Vector2(-dir.y, dir.x) * 0.62
	var fwd := dir * half_extents.x
	var side := perp * half_extents.y
	var base_c := center + Vector2(0, -2)
	var top_c := center + Vector2(0, -6)

	var b_pts := PackedVector2Array([
		base_c + fwd + side,
		base_c + fwd - side,
		base_c - fwd - side,
		base_c - fwd + side
	])
	canvas.draw_colored_polygon(b_pts, accent_col.darkened(0.25))

	var t_pts := PackedVector2Array([
		top_c + fwd + side,
		top_c + fwd - side,
		top_c - fwd - side,
		top_c - fwd + side
	])
	canvas.draw_colored_polygon(t_pts, body_col)
	canvas.draw_polyline(PackedVector2Array([t_pts[0], t_pts[1], t_pts[2], t_pts[3], t_pts[0]]), Color(0, 0, 0, 0.45), 1.3)
