class_name MinimapControl
extends Control

var bf: Battlefield = null


func _gui_input(event: InputEvent) -> void:
	if bf == null or not bf.active:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_jump_to_mouse(event.position)
		accept_event()
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_jump_to_mouse(event.position)
		accept_event()


func _jump_to_mouse(local_pt: Vector2) -> void:
	var gx: float = clampf((local_pt.x / size.x) * float( bf.MAP_W ), 0.0, float(bf.MAP_W - 1))
	var gy: float = clampf((local_pt.y / size.y) * float( bf.MAP_H ), 0.0, float(bf.MAP_H - 1))
	bf.focus_camera_on_grid(Vector2(gx, gy))


func _process(_delta: float) -> void:
	if bf != null and bf.active:
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.06, 0.08), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.28, 0.36, 0.45), false, 1.5)

	if bf == null or not bf.active:
		return

	var has_radar: bool = bf.team_has_building(bf.local_team, "radar") and bf.is_team_powered(bf.local_team)
	var cw: float = size.x / float(bf.MAP_W)
	var ch: float = size.y / float(bf.MAP_H)

	for y in range(bf.MAP_H):
		for x in range(bf.MAP_W):
			var idx: int = y * bf.MAP_W + x
			var fog: int = bf.fog_grid[idx]
			if fog == 0 and not has_radar:
				continue
			var t: int = bf.terrain_grid[idx]
			var col := Color(0.16, 0.30, 0.16)
			if t == 1:
				col = Color(0.10, 0.32, 0.56)
			elif t == 2:
				col = Color(0.48, 0.44, 0.38)
			elif t == 3:
				col = Color(0.32, 0.30, 0.28)
			elif bf.ore_grid[idx] > 0:
				col = Color(0.78, 0.24, 0.95) if bf.ore_type_grid[idx] == 2 else Color(0.92, 0.72, 0.14)
			if fog < 2 and not has_radar:
				col = col.darkened(0.45)
			draw_rect(Rect2(Vector2(x * cw, y * ch), Vector2(cw + 0.6, ch + 0.6)), col, true)

	# Draw Buildings
	for b in bf.buildings.values():
		if b["team"] != bf.local_team and not has_radar and not bf.is_rect_explored(b["cell"], b["size"]):
			continue
		var bc: Color = IsoUtils.team_color(b["team"])
		var r := Rect2(Vector2(b["cell"].x * cw, b["cell"].y * ch), Vector2(maxi(3, int(b["size"].x * cw)), maxi(3, int(b["size"].y * ch))))
		draw_rect(r, bc, true)

	# Draw Units
	for u in bf.units.values():
		if u["team"] != bf.local_team and not has_radar and not bf.is_pos_visible(u["pos"]):
			continue
		var uc: Color = IsoUtils.team_color(u["team"]).lightened(0.2)
		draw_rect(Rect2(Vector2(u["pos"].x * cw - 1.2, u["pos"].y * ch - 1.2), Vector2(2.8, 2.8)), uc, true)

	# Radar sweep line when Radar Dome is active
	if has_radar:
		var scan_y: float = fmod(bf.anim_time * 48.0, size.y)
		draw_line(Vector2(0, scan_y), Vector2(size.x, scan_y), Color(0.25, 1.0, 0.55, 0.38), 1.5)

	# Camera crossbox
	if bf.cam != null:
		var g_cam: Vector2 = IsoUtils.screen_to_grid(bf.cam.position)
		var cp := Vector2(clampf(g_cam.x * cw, 6.0, size.x - 6.0), clampf(g_cam.y * ch, 6.0, size.y - 6.0))
		draw_rect(Rect2(cp - Vector2(12, 8), Vector2(24, 16)), Color(1, 1, 1, 0.85), false, 1.2)
