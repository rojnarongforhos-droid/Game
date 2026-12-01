class_name BattlefieldRenderer
extends RefCounted


static func draw_world(bf: Node2D) -> void:
	var map_w: int = bf.MAP_W
	var map_h: int = bf.MAP_H
	var anim_t: float = bf.anim_time
	var local_t: int = bf.local_team

	# Compute camera frustum rect in world space to cull off-screen tiles & entities (85%+ speedup!)
	var vp_size: Vector2 = bf.get_viewport_rect().size
	var zoom_v: float = bf.cam.zoom.x if bf.cam != null else 1.0
	var half_ext: Vector2 = (vp_size * 0.5) / maxf(zoom_v, 0.25)
	var cam_center: Vector2 = bf.cam.position if bf.cam != null else Vector2(0, 800)
	var vis_rect := Rect2(cam_center - half_ext - Vector2(110, 110), half_ext * 2.0 + Vector2(220, 240))

	var g_tl: Vector2 = IsoUtils.screen_to_grid(vis_rect.position)
	var g_tr: Vector2 = IsoUtils.screen_to_grid(Vector2(vis_rect.end.x, vis_rect.position.y))
	var g_bl: Vector2 = IsoUtils.screen_to_grid(Vector2(vis_rect.position.x, vis_rect.end.y))
	var g_br: Vector2 = IsoUtils.screen_to_grid(vis_rect.end)

	var min_x: int = clampi(int(floor(minf(minf(g_tl.x, g_tr.x), minf(g_bl.x, g_br.x)))) - 2, 0, map_w - 1)
	var max_x: int = clampi(int(ceil(maxf(maxf(g_tl.x, g_tr.x), maxf(g_bl.x, g_br.x)))) + 2, 0, map_w - 1)
	var min_y: int = clampi(int(floor(minf(minf(g_tl.y, g_tr.y), minf(g_bl.y, g_br.y)))) - 2, 0, map_h - 1)
	var max_y: int = clampi(int(ceil(maxf(maxf(g_tl.y, g_tr.y), maxf(g_bl.y, g_br.y)))) + 2, 0, map_h - 1)

	# 1. Terrain itself is painted on the GPU by TerrainLayer (shader).
	#    Here we only place props (ore, rocks, trees) for the visible cells.
	var mdef: Dictionary = MapCatalog.get_map_def(bf.current_map_id)
	var rtex: Texture2D = IsoUtils.get_env_sprite(str(mdef["rock_sprite"]))
	var ttex: Texture2D = IsoUtils.get_env_sprite(str(mdef["tree_sprite"]))
	var tex_gold: Texture2D = IsoUtils.get_env_sprite("ore_gold")
	var tex_gem: Texture2D = IsoUtils.get_env_sprite("ore_gem")

	var prop_queue: Array = []

	for y in range(min_y, max_y + 1):
		var row_off: int = y * map_w
		for x in range(min_x, max_x + 1):
			var idx: int = row_off + x
			if bf.fog_grid[idx] == 0:
				continue
			var t_type: int = bf.terrain_grid[idx]
			var ore_amt: int = bf.ore_grid[idx]
			if t_type != 3 and t_type != 4 and ore_amt <= 0:
				continue
			var center: Vector2 = IsoUtils.grid_to_screen(Vector2(x + 0.5, y + 0.5))
			if not vis_rect.has_point(center):
				continue
			var h: int = _cell_hash(x, y)

			if t_type == 3 and rtex != null:
				prop_queue.append({"k": "rock", "pos": center, "depth": float(x + y) + 0.4, "h": h})
			elif t_type == 4 and ttex != null:
				prop_queue.append({"k": "tree", "pos": center, "depth": float(x + y) + 0.5, "h": h})

			if ore_amt > 0:
				# Flat ore clusters: size scales with richness, jittered so fields look organic
				var otex: Texture2D = tex_gem if bf.ore_type_grid[idx] == 2 else tex_gold
				if otex != null:
					var rich: float = clampf(float(ore_amt) / 650.0, 0.0, 1.0)
					var n_piles: int = 1 + int(rich > 0.6)
					for k in range(n_piles):
						var hk: int = _cell_hash(x * 3 + k, y * 5 - k)
						var jit := Vector2(float(hk % 17) - 8.0, float((hk / 17) % 9) - 4.0) * (1.0 if n_piles > 1 else 0.5)
						var sc: float = (0.5 + 0.32 * rich) * (0.85 + float(hk % 7) * 0.05)
						var ow: float = 54.0 * sc
						var oh: float = 36.0 * sc
						var p: Vector2 = center + jit
						_draw_tex_flip(bf, otex, Rect2(p + Vector2(-ow * 0.5, -oh * 0.7), Vector2(ow, oh)), (hk & 1) == 1)

	# 3. Collect Depth-Sorted Visible Entities
	var ent_vis := vis_rect.grow(140.0)
	var draw_list: Array = []
	for pr in prop_queue:
		draw_list.append({"kind": pr["k"], "depth": pr["depth"], "data": pr})

	for b in bf.buildings.values():
		var c: Vector2i = b["cell"]
		var sz: Vector2i = b["size"]
		var b_sp: Vector2 = IsoUtils.grid_to_screen(Vector2(c) + Vector2(sz) * 0.5)
		if not ent_vis.has_point(b_sp) or not bf.is_rect_explored(c, sz):
			continue
		var depth: float = float(c.x + c.y) + float(sz.x + sz.y) * 0.5
		draw_list.append({"kind": "b", "depth": depth, "data": b})

	var air_units: Array = []
	for u in bf.units.values():
		var gp: Vector2 = u["pos"]
		var u_sp: Vector2 = IsoUtils.grid_to_screen(gp)
		if not ent_vis.has_point(u_sp):
			continue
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
		elif item["kind"] == "tree":
			var td: Dictionary = item["data"]
			var th: int = int(td["h"])
			var tsc: float = 0.95 + float(th % 5) * 0.06
			var tw: float = 62.0 * tsc
			var tht: float = tw * float(ttex.get_height()) / float(ttex.get_width())
			var sway: float = sin(anim_t * 1.6 + float(th % 31)) * 1.2
			var tpos: Vector2 = td["pos"] + Vector2(float(th % 9) - 4.0, float((th / 9) % 5) - 2.0)
			if str(mdef["tree_sprite"]) != "tree_dead":   # tree_dead (Blender render) has its shadow baked in
				IsoUtils.draw_shadow(bf, tpos + Vector2(4, 6), tw * 0.30, tw * 0.12, 0.28)
			_draw_tex_flip(bf, ttex, Rect2(tpos + Vector2(-tw * 0.5 + sway, -tht + 12.0 * tsc), Vector2(tw, tht)), (th & 2) == 2)
		elif item["kind"] == "rock":
			var rd: Dictionary = item["data"]
			var rh: int = int(rd["h"])
			var rsc: float = 1.2 + float(rh % 4) * 0.08
			var rw: float = 72.0 * rsc
			var rht: float = 56.0 * rsc
			_draw_tex_flip(bf, rtex, Rect2(rd["pos"] + Vector2(-rw * 0.5, -rht * 0.68), Vector2(rw, rht)), (rh & 1) == 1)
		else:
			_draw_unit_entry(bf, item["data"], anim_t, false)

	for u in air_units:
		_draw_unit_entry(bf, u, anim_t, true)

	# 5. Projectiles, Beams & Floating Credit Popups
	for fx in bf.effects:
		_draw_fx(bf, fx)


static func draw_top(bf: Node2D, cv: CanvasItem) -> void:
	var anim_t: float = bf.anim_time
	var local_t: int = bf.local_team
	# 2. Tactical Path Indicator for Selected Units
	for uid in bf.selected_unit_ids:
		if bf.units.has(uid):
			var su: Dictionary = bf.units[uid]
			var path: Array = su["path"]
			if not path.is_empty():
				var dest_sp: Vector2 = IsoUtils.grid_to_screen(path[path.size() - 1])
				var from_sp: Vector2 = IsoUtils.grid_to_screen(su["pos"])
				var line_c := Color(1.0, 0.35, 0.3, 0.28) if bool(su.get("attack_move", false)) else Color(0.3, 1.0, 0.55, 0.26)
				cv.draw_dashed_line(from_sp, dest_sp, line_c, 1.4, 7.0)

	# 4. Building Placement Ghost Hologram
	if bf.placing_building_type != "":
		var b_def: Dictionary = GameData.BUILDINGS[bf.placing_building_type]
		var sz: Vector2i = b_def["size"]
		var valid: bool = bf.can_place_building(local_t, bf.placing_building_type, bf.hover_cell, sz)
		var ghost_poly := IsoUtils.get_footprint_diamond(bf.hover_cell, sz)
		var pulse: float = 0.35 + 0.12 * sin(anim_t * 6.0)
		var g_col := Color(0.18, 0.98, 0.50, pulse) if valid else Color(0.98, 0.22, 0.22, pulse)
		cv.draw_colored_polygon(ghost_poly, g_col)
		cv.draw_polyline(PackedVector2Array([ghost_poly[0], ghost_poly[1], ghost_poly[2], ghost_poly[3], ghost_poly[0]]),
			g_col.lightened(0.4), 2.2)

	# 6. Drag-Selection Box
	if bf.is_dragging_box:
		var r := Rect2(bf.drag_start_world, bf.drag_curr_world - bf.drag_start_world).abs()
		cv.draw_rect(r, Color(0.25, 0.95, 0.60, 0.14), true)
		cv.draw_rect(r, Color(0.40, 1.0, 0.72, 0.92), false, 1.6)


static func _draw_tex_flip(cv: CanvasItem, tex: Texture2D, r: Rect2, flip: bool) -> void:
	if flip:
		var cx: float = r.position.x + r.size.x * 0.5
		cv.draw_set_transform(Vector2(cx, 0.0), 0.0, Vector2(-1.0, 1.0))
		cv.draw_texture_rect(tex, Rect2(Vector2(-r.size.x * 0.5, r.position.y), r.size), false)
		cv.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		cv.draw_texture_rect(tex, r, false)


static func _cell_hash(x: int, y: int) -> int:
	return absi((x * 73856093) ^ (y * 19349663) ^ 0x5bd1e995) % 100003


static func _draw_building_entry(bf: Node2D, b: Dictionary, anim_t: float) -> void:
	var c: Vector2i = b["cell"]
	var sz: Vector2i = b["size"]
	var powered: bool = bf.is_team_powered(b["team"])
	IsoUtils.draw_building(bf, b["type"], c, sz, b["team"], anim_t, powered)

	var top_pt: Vector2 = IsoUtils.grid_to_screen(Vector2(c.x + sz.x * 0.5, c.y + sz.y * 0.5)) + Vector2(0, -52.0)
	if b["id"] == bf.selected_building_id:
		var poly := IsoUtils.get_footprint_diamond(c, sz)
		bf.draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]]), Color(0.35, 1.0, 0.58), 2.2)

	var ratio: float = clampf(float(b["hp"]) / float(b["max_hp"]), 0.0, 1.0)
	var vis_r: float = clampf(float(b.get("vis_hp", b["hp"])) / float(b["max_hp"]), 0.0, 1.0)
	if ratio < 0.99 or b["id"] == bf.selected_building_id:
		_draw_hp_bar(bf, top_pt, 42.0, ratio, vis_r)


static func _draw_unit_entry(bf: Node2D, u: Dictionary, anim_t: float, is_air: bool) -> void:
	var sp: Vector2 = IsoUtils.grid_to_screen(u["pos"])
	var shoot_t: float = float(u.get("shoot_timer", 0.0))
	# Smooth visual recoil slide when firing
	var recoil_off := Vector2.ZERO
	if shoot_t > 0.0 and u["type"] not in ["miner", "kirov"]:
		recoil_off = -u["facing"] * sin((shoot_t / 0.32) * PI) * 3.2

	var sel: bool = bf.selected_unit_ids.has(u["id"])
	if sel:
		var ring_pos: Vector2 = sp + (Vector2(0, -IsoUtils.air_altitude(u["type"])) if is_air else Vector2(0, 2.0))
		# Isometric elliptical selection ring
		bf.draw_set_transform(ring_pos, 0.0, Vector2(1.0, 0.55))
		bf.draw_arc(Vector2.ZERO, 18.0, 0, TAU, 24, Color(0.28, 1.0, 0.55, 0.92), 2.4)
		bf.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var cargo_r: float = float(u.get("cargo", 0)) / 450.0
	IsoUtils.draw_unit(
		bf, u["type"], sp + recoil_off, u["facing"], u["team"], cargo_r, anim_t,
		float(u.get("heading", PI * 0.25)),
		float(u.get("walk_phase", 0.0)),
		shoot_t,
		bool(u.get("is_moving", false))
	)

	var ratio: float = clampf(float(u["hp"]) / float(u["max_hp"]), 0.0, 1.0)
	var vis_r: float = clampf(float(u.get("vis_hp", u["hp"])) / float(u["max_hp"]), 0.0, 1.0)
	if ratio < 0.99 or sel:
		var top_off: float = float(IsoUtils.UNIT_HP_OFFSET.get(u["type"], 34.0))
		var hp_pos: Vector2 = sp + Vector2(0, -top_off - 4.0)
		_draw_hp_bar(bf, hp_pos, 26.0, ratio, vis_r)


static func _draw_hp_bar(bf: Node2D, center: Vector2, width: float, ratio: float, trail_ratio: float) -> void:
	var tl := center - Vector2(width * 0.5, 3.0)
	bf.draw_rect(Rect2(tl, Vector2(width, 5.5)), Color(0.05, 0.06, 0.09, 0.88), true)
	if trail_ratio > ratio + 0.01:
		bf.draw_rect(Rect2(tl + Vector2(1, 1), Vector2((width - 2.0) * trail_ratio, 3.5)), Color(1.0, 0.92, 0.45, 0.85), true)
	var col := Color(0.22, 0.96, 0.42) if ratio > 0.5 else (Color(0.98, 0.80, 0.18) if ratio > 0.25 else Color(0.96, 0.22, 0.22))
	bf.draw_rect(Rect2(tl + Vector2(1, 1), Vector2((width - 2.0) * ratio, 3.5)), col, true)


static func _draw_fx(bf: Node2D, fx: Dictionary) -> void:
	var t_ratio: float = clampf(fx["ttl"] / fx["max_ttl"], 0.0, 1.0)
	match fx["kind"]:
		"beam":
			bf.draw_line(fx["from"], fx["to"], Color(0.25, 0.92, 1.0, t_ratio * 0.55), 6.5)
			bf.draw_line(fx["from"], fx["to"], Color(0.95, 1.0, 1.0, t_ratio), 2.5)
		"arc":
			# Tesla lightning: jagged bolt that flickers every frame
			var a0: Vector2 = fx["from"]
			var a1: Vector2 = fx["to"]
			var segs: int = 7
			var pts := PackedVector2Array([a0])
			var nrm: Vector2 = (a1 - a0).orthogonal().normalized()
			for k in range(1, segs):
				var tt: float = float(k) / float(segs)
				pts.append(a0.lerp(a1, tt) + nrm * randf_range(-9.0, 9.0))
			pts.append(a1)
			bf.draw_polyline(pts, Color(0.35, 0.65, 1.0, t_ratio * 0.6), 6.0)
			bf.draw_polyline(pts, Color(0.92, 0.97, 1.0, t_ratio), 2.0)
			bf.draw_circle(a1, 7.0 * t_ratio, Color(0.6, 0.85, 1.0, t_ratio * 0.7))
		"radbeam":
			bf.draw_line(fx["from"], fx["to"], Color(0.35, 1.0, 0.25, t_ratio * 0.45), 7.0)
			bf.draw_line(fx["from"], fx["to"], Color(0.85, 1.0, 0.6, t_ratio), 2.2)
		"radpool":
			bf.draw_set_transform(fx["pos"], 0.0, Vector2(1.0, 0.5))
			bf.draw_circle(Vector2.ZERO, float(fx["radius"]), Color(0.35, 1.0, 0.2, t_ratio * 0.28))
			bf.draw_arc(Vector2.ZERO, float(fx["radius"]), 0, TAU, 24, Color(0.6, 1.0, 0.3, t_ratio * 0.5), 1.5)
			bf.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"tracer":
			var p: Vector2 = fx["from"].lerp(fx["to"], 1.0 - t_ratio)
			bf.draw_line(p, p + (fx["to"] - fx["from"]).normalized() * 12.0, Color(1.0, 0.94, 0.42, t_ratio), 2.2)
		"shell":
			var p2: Vector2 = fx["from"].lerp(fx["to"], 1.0 - t_ratio)
			var tail: Vector2 = fx["from"].lerp(fx["to"], maxf(0.0, 0.88 - t_ratio))
			bf.draw_line(tail, p2, Color(1.0, 0.72, 0.28, 0.65), 2.5)
			bf.draw_circle(p2, 3.8, Color(1.0, 0.88, 0.45))
		"explosion":
			var rad: float = fx["radius"] * (1.2 - t_ratio * 0.65)
			bf.draw_circle(fx["pos"], rad, Color(1.0, 0.45, 0.12, t_ratio * 0.75))
			bf.draw_circle(fx["pos"], rad * 0.55, Color(1.0, 0.95, 0.68, t_ratio))
			bf.draw_arc(fx["pos"], rad * 1.15, 0, TAU, 20, Color(1.0, 0.82, 0.35, t_ratio * 0.55), 1.8)
		"ring":
			var r2: float = 22.0 * (1.0 - t_ratio * 0.65)
			bf.draw_set_transform(fx["pos"], 0.0, Vector2(1.0, 0.55))
			bf.draw_arc(Vector2.ZERO, r2, 0, TAU, 20, fx["color"] * Color(1, 1, 1, t_ratio), 2.2)
			bf.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"popup":
			var fnt: Font = ThemeDB.fallback_font
			var rise: Vector2 = fx["pos"] + Vector2(-20, -28.0 * (1.0 - t_ratio))
			bf.draw_string(fnt, rise, str(fx["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.90, 0.25, t_ratio))
