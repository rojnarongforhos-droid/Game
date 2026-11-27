class_name MinimapControl
extends Control

var bf: Battlefield = null
var _map_img: Image
var _map_tex: ImageTexture
var _refresh_timer: float = 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _gui_input(event: InputEvent) -> void:
	if bf == null or not bf.active:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_jump_to_mouse(event.position, false)
		accept_event()
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_jump_to_mouse(event.position, true)
		accept_event()


func _jump_to_mouse(local_pt: Vector2, instant: bool) -> void:
	var gx: float = clampf((local_pt.x / size.x) * float(bf.MAP_W), 0.0, float(bf.MAP_W - 1))
	var gy: float = clampf((local_pt.y / size.y) * float(bf.MAP_H), 0.0, float(bf.MAP_H - 1))
	bf.focus_camera_on_grid(Vector2(gx, gy), instant)


func _process(delta: float) -> void:
	if bf == null or not bf.active:
		return
	_refresh_timer -= delta
	if _refresh_timer <= 0.0:
		_refresh_timer = 0.16
		_rebuild_terrain_texture()
	queue_redraw()


func _rebuild_terrain_texture() -> void:
	var mw: int = bf.MAP_W
	var mh: int = bf.MAP_H
	if _map_img == null or _map_img.get_width() != mw:
		_map_img = Image.create(mw, mh, false, Image.FORMAT_RGBA8)

	var has_radar: bool = bf.team_has_building(bf.local_team, "radar") and bf.is_team_powered(bf.local_team)
	var mdef: Dictionary = MapCatalog.get_map_def(bf.current_map_id)
	var c_gnd: Color = mdef["ground_a"]
	var c_acc: Color = mdef["accent"]
	var c_wat: Color = mdef["water"]
	var c_brg: Color = mdef["bridge"]

	for y in range(mh):
		var row_off: int = y * mw
		for x in range(mw):
			var idx: int = row_off + x
			var fog: int = bf.fog_grid[idx]
			if fog == 0 and not has_radar:
				_map_img.set_pixel(x, y, Color(0.04, 0.06, 0.09, 1.0))
				continue
			var t: int = bf.terrain_grid[idx]
			var col: Color = c_gnd
			if t == 1:
				col = c_wat
			elif t == 2:
				col = c_brg
			elif t == 3:
				col = Color(0.36, 0.35, 0.34)
			elif t == 4:
				col = Color(0.14, 0.42, 0.18)
			elif t == 5:
				col = c_acc
			if bf.ore_grid[idx] > 0:
				col = Color(0.82, 0.28, 0.98) if bf.ore_type_grid[idx] == 2 else Color(0.95, 0.76, 0.16)
			if fog < 2 and not has_radar:
				col = col.darkened(0.45)
			_map_img.set_pixel(x, y, col)

	if _map_tex == null:
		_map_tex = ImageTexture.create_from_image(_map_img)
	else:
		_map_tex.update(_map_img)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.06, 0.09), true)

	if bf == null or not bf.active:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.26, 0.36, 0.48), false, 1.5)
		return

	if _map_tex == null:
		_rebuild_terrain_texture()
	draw_texture_rect(_map_tex, Rect2(Vector2.ZERO, size), false)

	var has_radar: bool = bf.team_has_building(bf.local_team, "radar") and bf.is_team_powered(bf.local_team)
	var cw: float = size.x / float(bf.MAP_W)
	var ch: float = size.y / float(bf.MAP_H)

	# Draw Buildings
	for b in bf.buildings.values():
		if b["team"] != bf.local_team and not has_radar and not bf.is_rect_explored(b["cell"], b["size"]):
			continue
		var bc: Color = IsoUtils.team_color(b["team"])
		var r := Rect2(Vector2(b["cell"].x * cw, b["cell"].y * ch), Vector2(maxf(3.5, b["size"].x * cw), maxf(3.5, b["size"].y * ch)))
		draw_rect(r, bc, true)

	# Draw Units
	for u in bf.units.values():
		if u["team"] != bf.local_team and not has_radar and not bf.is_pos_visible(u["pos"]):
			continue
		var uc: Color = IsoUtils.team_color(u["team"]).lightened(0.25)
		draw_rect(Rect2(Vector2(u["pos"].x * cw - 1.4, u["pos"].y * ch - 1.4), Vector2(3.0, 3.0)), uc, true)

	# Sweeping Radar scanline
	if has_radar:
		var scan_y: float = fmod(bf.anim_time * 52.0, size.y)
		draw_line(Vector2(0, scan_y), Vector2(size.x, scan_y), Color(0.28, 1.0, 0.62, 0.42), 1.5)

	# Smooth camera viewport box
	if bf.cam != null:
		var g_cam: Vector2 = IsoUtils.screen_to_grid(bf.cam.position)
		var cp := Vector2(clampf(g_cam.x * cw, 7.0, size.x - 7.0), clampf(g_cam.y * ch, 5.0, size.y - 5.0))
		draw_rect(Rect2(cp - Vector2(13, 8), Vector2(26, 16)), Color(1, 1, 1, 0.9), false, 1.3)

	draw_rect(Rect2(Vector2.ZERO, size), Color(0.32, 0.48, 0.66, 0.9), false, 1.5)
