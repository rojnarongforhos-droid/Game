class_name BattlefieldRenderer
extends RefCounted


static func draw_world(bf: Node2D) -> void:
	var map_w: int = bf.MAP_W
	var map_h: int = bf.MAP_H
	var anim_t: float = bf.anim_time
	var local_t: int = bf.local_team

	# 1. Draw Isometric Terrain & Ore/Gems + Unexplored/Explored Fog
	for y in range(map_h):
		for x in range(map_w):
			var idx: int = y * map_w + x
			var fog_state: int = bf.fog_grid[idx]
			var center: Vector2 = IsoUtils.grid_to_screen(Vector2(x + 0.5, y + 0.5))
			var poly: PackedVector2Array = IsoUtils.get_tile_diamond(center)

			if fog_state == 0:
				bf.draw_colored_polygon(poly, Color(0.03, 0.04, 0.06))
				continue

			var t_type: int = bf.terrain_grid[idx]
			var col: Color
			if t_type == 1: # Water
				var wave: float = 0.03 * sin(anim_t * 2.5 + float(x + y) * 0.7)
				col = Color(0.10, 0.34 + wave, 0.58 + wave)
			elif t_type == 2: # Bridge
				col = Color(0.46, 0.42, 0.36)
			elif t_type == 3: # Cliff / Rock
				col = Color(0.32, 0.30, 0.28)
			else: # Grass / Dirt checker
				var checker: float = 0.022 if ((x + y) % 2 == 0) else 0.0
				col = Color(0.21 + checker, 0.36 + checker, 0.19 + checker)

			if fog_state == 1:
				col = col.darkened(0.45)

			bf.draw_colored_polygon(poly, col)

			if t_type == 3:
				var rtex: Texture2D = IsoUtils.get_env_sprite("rock_cliff")
				var mod := Color(0.55, 0.55, 0.55) if fog_state == 1 else Color.WHITE
				if rtex != null:
					bf.draw_texture_rect(rtex, Rect2(center + Vector2(-32, -34), Vector2(64, 50)), false, mod)
				else:
					IsoUtils.draw_iso_box(bf, Vector2(x + 0.12, y + 0.12), Vector2(0.76, 0.76), 12.0, 0.0,
						col.lightened(0.14), col.darkened(0.22), col.darkened(0.1), Color(0, 0, 0, 0.25))

			# Ore & Gems
			var ore_amt: int = bf.ore_grid[idx]
			if ore_amt > 0:
				var is_gem: bool = (bf.ore_type_grid[idx] == 2)
				var otex: Texture2D = IsoUtils.get_env_sprite("ore_gem" if is_gem else "ore_gold")
				if otex != null:
					var rich_scale: float = clampf(0.65 + float(ore_amt) / 1100.0, 0.65, 1.08)
					var ow: float = 54.0 * rich_scale
					var oh: float = 36.0 * rich_scale
					var omod := Color(0.55, 0.55, 0.55) if fog_state == 1 else Color.WHITE
					bf.draw_texture_rect(otex, Rect2(center + Vector2(-ow * 0.5, -oh * 0.62), Vector2(ow, oh)), false, omod)
				else:
					var ore_col := Color(0.82, 0.25, 0.98) if is_gem else Color(0.96, 0.76, 0.14)
					if fog_state == 1:
						ore_col = ore_col.darkened(0.45)
					bf.draw_circle(center, 4.0, ore_col)

	# 2. Collect depth-sorted drawables (Buildings + Ground Units)
	var draw_list: Array = []
	for b in bf.buildings.values():
		var c: Vector2i = b["cell"]
		var sz: Vector2i = b["size"]
		if not bf.is_rect_explored(c, sz):
			continue
		var depth: float = float(c.x + c.y) + float(sz.x + sz.y) * 0.5
		draw_list.append({"kind": "b", "depth": depth, "data": b})

	var air_units: Array = []
	for u in bf.units.values():
		var gp: Vector2 = u["pos"]
		if u["team"] != local_t and not bf.is_pos_visible(gp):
			continue
		if u["flying"]:
			air_units.append(u)
		else:
			draw_list.append({"kind": "u", "depth": gp.x + gp.y, "data": u})

	draw_list.sort_custom(func(a, b): return a["depth"] < b["depth"])

	for item in draw_list:
		if item["kind"] == "b":
			_draw_building_entry(bf, item["data"], anim_t)
		else:
			_draw_unit_entry(bf, item["data"], anim_t, false)

	# 3. Draw Flying Units (Kirov Airships) above ground layer
	for u in air_units:
		_draw_unit_entry(bf, u, anim_t, true)

	# 4. Building Placement Ghost Hologram
	if bf.placing_building_type != "":
		var b_def: Dictionary = GameData.BUILDINGS[bf.placing_building_type]
		var sz: Vector2i = b_def["size"]
		var valid: bool = bf.can_place_building(local_t, bf.placing_building_type, bf.hover_cell, sz)
		var ghost_poly := IsoUtils.get_footprint_diamond(bf.hover_cell, sz)
		var g_col := Color(0.15, 0.95, 0.45, 0.42) if valid else Color(0.98, 0.20, 0.20, 0.45)
		bf.draw_colored_polygon(ghost_poly, g_col)
		bf.draw_polyline(PackedVector2Array([ghost_poly[0], ghost_poly[1], ghost_poly[2], ghost_poly[3], ghost_poly[0]]),
			g_col.lightened(0.35), 2.2)

	# 5. Projectiles & Laser/Explosion FX
	for fx in bf.effects:
		_draw_fx(bf, fx)

	# 6. Drag-Selection Box
	if bf.is_dragging_box:
		var r := Rect2(bf.drag_start_world, bf.drag_curr_world - bf.drag_start_world).abs()
		bf.draw_rect(r, Color(0.25, 0.95, 0.55, 0.16), true)
		bf.draw_rect(r, Color(0.35, 1.0, 0.65, 0.9), false, 1.5)


static func _draw_building_entry(bf: Node2D, b: Dictionary, anim_t: float) -> void:
	var c: Vector2i = b["cell"]
	var sz: Vector2i = b["size"]
	var powered: bool = bf.is_team_powered(b["team"])
	IsoUtils.draw_building(bf, b["type"], c, sz, b["team"], anim_t, powered)

	var top_pt: Vector2 = IsoUtils.grid_to_screen(Vector2(c.x + sz.x * 0.5, c.y + sz.y * 0.5)) + Vector2(0, -44.0)
	if b["id"] == bf.selected_building_id:
		var poly := IsoUtils.get_footprint_diamond(c, sz)
		bf.draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), Color(0.3, 1.0, 0.5), 2.0)

	var ratio: float = clampf(float(b["hp"]) / float(b["max_hp"]), 0.0, 1.0)
	if ratio < 0.99 or b["id"] == bf.selected_building_id:
		_draw_hp_bar(bf, top_pt, 38.0, ratio)


static func _draw_unit_entry(bf: Node2D, u: Dictionary, anim_t: float, is_air: bool) -> void:
	var sp: Vector2 = IsoUtils.grid_to_screen(u["pos"])
	var sel: bool = bf.selected_unit_ids.has(u["id"])
	if sel:
		var ring_pos: Vector2 = sp + (Vector2(0, -54.0) if is_air else Vector2(0, 0))
		bf.draw_arc(ring_pos, 15.0, 0, TAU, 20, Color(0.25, 1.0, 0.45, 0.95), 2.0)

	var cargo_r: float = float(u.get("cargo", 0)) / 450.0
	IsoUtils.draw_unit(
		bf, u["type"], sp, u["facing"], u["team"], cargo_r, anim_t,
		float(u.get("heading", PI * 0.25)),
		float(u.get("walk_phase", 0.0)),
		float(u.get("shoot_timer", 0.0)),
		bool(u.get("is_moving", false))
	)

	var ratio: float = clampf(float(u["hp"]) / float(u["max_hp"]), 0.0, 1.0)
	if ratio < 0.99 or sel:
		var top_off: float = 22.0
		var tex: Texture2D = IsoUtils.get_sprite(u["type"], u["team"])
		if tex != null:
			var w: float = float(IsoUtils.UNIT_SPRITE_WIDTH.get(u["type"], 40.0))
			top_off = w * float(tex.get_height()) / float(tex.get_width()) + (34.0 if is_air else -2.0)
		var hp_pos: Vector2 = sp + Vector2(0, -top_off - 4.0)
		_draw_hp_bar(bf, hp_pos, 24.0, ratio)


static func _draw_hp_bar(bf: Node2D, center: Vector2, width: float, ratio: float) -> void:
	var tl := center - Vector2(width * 0.5, 3.0)
	bf.draw_rect(Rect2(tl, Vector2(width, 5.0)), Color(0.08, 0.08, 0.1, 0.85), true)
	var col := Color(0.2, 0.95, 0.35) if ratio > 0.5 else (Color(0.98, 0.78, 0.15) if ratio > 0.25 else Color(0.95, 0.2, 0.2))
	bf.draw_rect(Rect2(tl + Vector2(1, 1), Vector2((width - 2.0) * ratio, 3.0)), col, true)


static func _draw_fx(bf: Node2D, fx: Dictionary) -> void:
	var t_ratio: float = clampf(fx["ttl"] / fx["max_ttl"], 0.0, 1.0)
	match fx["kind"]:
		"beam":
			bf.draw_line(fx["from"], fx["to"], Color(0.25, 0.92, 1.0, t_ratio * 0.55), 6.0)
			bf.draw_line(fx["from"], fx["to"], Color(0.92, 1.0, 1.0, t_ratio), 2.4)
		"tracer":
			var p: Vector2 = fx["from"].lerp(fx["to"], 1.0 - t_ratio)
			bf.draw_line(p, p + (fx["to"] - fx["from"]).normalized() * 10.0, Color(1.0, 0.92, 0.35, t_ratio), 2.0)
		"shell":
			var p2: Vector2 = fx["from"].lerp(fx["to"], 1.0 - t_ratio)
			bf.draw_circle(p2, 3.5, Color(1.0, 0.65, 0.2))
		"explosion":
			var rad: float = fx["radius"] * (1.15 - t_ratio * 0.65)
			bf.draw_circle(fx["pos"], rad, Color(1.0, 0.45, 0.12, t_ratio * 0.75))
			bf.draw_circle(fx["pos"], rad * 0.55, Color(1.0, 0.95, 0.65, t_ratio))
		"ring":
			var r2: float = 18.0 * t_ratio
			bf.draw_arc(fx["pos"], r2, 0, TAU, 16, fx["color"] * Color(1, 1, 1, t_ratio), 2.0)
