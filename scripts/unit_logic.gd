class_name UnitLogic
extends RefCounted


static func update_entities(bf: Node2D, delta: float) -> void:
	# 1. Update Defense Buildings
	for b in bf.buildings.values():
		var b_def: Dictionary = GameData.BUILDINGS[b["type"]]
		var rng: float = float(b_def.get("attack_range", 0.0))
		if rng <= 0.0:
			continue
		if bool(b_def.get("needs_power", false)) and not bf.is_team_powered(b["team"]):
			continue

		b["cooldown"] = maxf(0.0, float(b["cooldown"]) - delta)
		if float(b["cooldown"]) > 0.0:
			continue

		var b_center: Vector2 = Vector2(b["cell"]) + Vector2(b["size"]) * 0.5
		var tgt: Dictionary = _find_nearest_enemy(bf, b["team"], b_center, rng, bool(b_def.get("anti_air", false)))
		if not tgt.is_empty():
			b["cooldown"] = float(b_def["fire_rate"])
			var from_sp: Vector2 = IsoUtils.grid_to_screen(b_center) + Vector2(0, -34.0 if b["type"] == "prism_tower" else -14.0)
			_fire_weapon(bf, b["team"], from_sp, tgt, float(b_def["damage"]), 0.6, str(b_def["weapon_fx"]))

	# 2. Update Units
	var dead_units: Array[int] = []
	var dead_buildings: Array[int] = []

	for b_hp in bf.buildings.values():
		var cur_bhp: float = float(b_hp["hp"])
		b_hp["vis_hp"] = lerpf(float(b_hp.get("vis_hp", cur_bhp)), cur_bhp, minf(1.0, delta * 5.5))

	for u in bf.units.values():
		if int(u["hp"]) <= 0:
			dead_units.append(int(u["id"]))
			continue
		var cur_uhp: float = float(u["hp"])
		u["vis_hp"] = lerpf(float(u.get("vis_hp", cur_uhp)), cur_uhp, minf(1.0, delta * 6.5))
		u["cooldown"] = maxf(0.0, float(u["cooldown"]) - delta)
		u["shoot_timer"] = maxf(0.0, float(u.get("shoot_timer", 0.0)) - delta)
		u["is_moving"] = false

		if u["type"] == "miner":
			_update_miner(bf, u, delta)
		else:
			_update_combat_unit(bf, u, delta)

		# Smooth angular turning toward target_heading
		var turn_spd: float = _get_turn_speed(u["type"])
		var cur_h: float = float(u.get("heading", PI * 0.25))
		var tgt_h: float = float(u.get("target_heading", cur_h))
		var diff_h: float = wrapf(tgt_h - cur_h, -PI, PI)
		var max_step: float = turn_spd * delta
		if absf(diff_h) <= max_step:
			cur_h = tgt_h
		else:
			cur_h += signf(diff_h) * max_step
		u["heading"] = fposmod(cur_h, TAU)
		u["facing"] = Vector2(cos(cur_h), sin(cur_h))

		# Advance walk / tread / propeller cycle
		if bool(u["is_moving"]) or u["type"] == "kirov":
			var fps: float = 9.5 if u["type"] in ["gi", "rocketeer"] else 8.0
			u["walk_phase"] = float(u.get("walk_phase", 0.0)) + delta * fps

	# Cleanup destroyed units/buildings
	for uid in dead_units:
		if bf.units.has(uid):
			var du: Dictionary = bf.units[uid]
			var sp: Vector2 = IsoUtils.grid_to_screen(du["pos"])
			bf.spawn_explosion(sp, 18.0)
			Sfx.play("explosion", -3.0)
			bf.selected_unit_ids.erase(uid)
			bf.units.erase(uid)

	for b in bf.buildings.values():
		if int(b["hp"]) <= 0:
			dead_buildings.append(int(b["id"]))
	for bid in dead_buildings:
		bf.destroy_building(bid)


static func _get_turn_speed(u_type: String) -> float:
	match u_type:
		"gi", "rocketeer":
			return 11.5
		"tank", "prism_tank":
			return 5.4
		"miner":
			return 4.8
		"mcv":
			return 3.8
		"kirov":
			return 2.6
	return 6.0


static func _update_miner(bf: Node2D, u: Dictionary, delta: float) -> void:
	var state: String = u.get("miner_state", "idle")
	var pos: Vector2 = u["pos"]

	if state == "moving":
		if _step_along_path(bf, u, delta):
			u["miner_state"] = "idle"
		return

	if state == "idle":
		if int(u["cargo"]) >= 450:
			u["miner_state"] = "returning"
		else:
			var ore_cell: Vector2i = _find_nearest_ore(bf, pos)
			if ore_cell.x >= 0:
				u["ore_cell"] = ore_cell
				bf.assign_unit_path(u, Vector2(ore_cell) + Vector2(0.5, 0.5))
				u["miner_state"] = "to_ore"
		return

	if state == "to_ore":
		if _step_along_path(bf, u, delta):
			u["miner_state"] = "harvesting"
			u["mine_timer"] = 0.0
		return

	if state == "harvesting":
		var oc: Vector2i = u.get("ore_cell", Vector2i(-1, -1))
		if oc.x < 0 or pos.distance_to(Vector2(oc) + Vector2(0.5, 0.5)) > 1.8:
			u["miner_state"] = "idle"
			return
		var idx: int = oc.y * bf.MAP_W + oc.x
		if bf.ore_grid[idx] <= 0:
			u["miner_state"] = "idle"
			return
		# Face the ore patch and animate hydraulic scoop digging!
		var ore_sp: Vector2 = IsoUtils.grid_to_screen(Vector2(oc) + Vector2(0.5, 0.5)) - IsoUtils.grid_to_screen(pos)
		if ore_sp.length_squared() > 0.5:
			u["target_heading"] = ore_sp.angle()
		u["mine_timer"] = float(u.get("mine_timer", 0.0)) + delta
		if float(u["mine_timer"]) >= 0.45:
			u["mine_timer"] = 0.0
			u["shoot_timer"] = 0.30
			var take: int = mini(75, bf.ore_grid[idx])
			bf.ore_grid[idx] -= take
			var mult: int = 2 if bf.ore_type_grid[idx] == 2 else 1
			u["cargo"] = int(u["cargo"]) + take * mult
			if int(u["cargo"]) >= 450 or bf.ore_grid[idx] <= 0:
				u["miner_state"] = "returning"
				var ref_pos: Vector2 = _find_nearest_refinery_dock(bf, u["team"], pos)
				if ref_pos.x >= 0.0:
					bf.assign_unit_path(u, ref_pos)
		return

	if state == "returning":
		if u["path"].is_empty():
			var ref_pos2: Vector2 = _find_nearest_refinery_dock(bf, u["team"], pos)
			if ref_pos2.x < 0.0:
				return
			bf.assign_unit_path(u, ref_pos2)
		if _step_along_path(bf, u, delta):
			var gained: int = int(u["cargo"])
			if gained > 0:
				bf.add_team_credits(u["team"], gained)
				if u["team"] == bf.local_team:
					Sfx.play("cash", -2.0)
					bf.spawn_credit_popup(u["pos"], gained)
			u["cargo"] = 0
			u["miner_state"] = "idle"


static func _update_combat_unit(bf: Node2D, u: Dictionary, delta: float) -> void:
	var u_def: Dictionary = GameData.UNITS[u["type"]]
	var rng: float = float(u_def["attack_range"])
	var anti_air: bool = bool(u_def["anti_air"])

	# Check explicit target first
	var explicit_tgt: Dictionary = _resolve_target_ref(bf, u.get("target_ref", {}))
	if not explicit_tgt.is_empty():
		var t_pos: Vector2 = explicit_tgt["pos"]
		var dist: float = u["pos"].distance_to(t_pos)
		if rng > 0.0 and dist <= rng:
			u["path"].clear()
			_aim_and_fire(bf, u, u_def, explicit_tgt)
			return
		elif u["path"].is_empty() or int(Time.get_ticks_msec() / 450) % 2 == 0 and u["path"][u["path"].size() - 1].distance_to(t_pos) > 1.5:
			bf.assign_unit_path(u, t_pos)
	else:
		u["target_ref"] = {}

	# Move along assigned path
	var moving: bool = not u["path"].is_empty()
	if moving:
		# Attack-move stops to engage enemies in range
		if bool(u.get("attack_move", false)) and rng > 0.0:
			var scan_tgt: Dictionary = _find_nearest_enemy(bf, u["team"], u["pos"], rng, anti_air)
			if not scan_tgt.is_empty():
				_aim_and_fire(bf, u, u_def, scan_tgt)
				return
		_step_along_path(bf, u, delta)
		return

	# Idle auto-guard
	if rng > 0.0:
		var near_tgt: Dictionary = _find_nearest_enemy(bf, u["team"], u["pos"], rng, anti_air)
		if not near_tgt.is_empty():
			_aim_and_fire(bf, u, u_def, near_tgt)
			return

	# Gentle separation when idle
	_apply_separation(bf, u, delta)


static func _aim_and_fire(bf: Node2D, u: Dictionary, u_def: Dictionary, tgt: Dictionary) -> void:
	var to_sp: Vector2 = IsoUtils.grid_to_screen(tgt["pos"])
	var from_sp: Vector2 = IsoUtils.grid_to_screen(u["pos"])
	var screen_dir: Vector2 = to_sp - from_sp
	if screen_dir.length_squared() > 1.0:
		u["target_heading"] = screen_dir.angle()
		# Wait until turned reasonably close toward enemy before firing!
		var ang_err: float = absf(wrapf(float(u["target_heading"]) - float(u.get("heading", 0.0)), -PI, PI))
		if ang_err > 0.52 and u["type"] != "kirov":
			return

	if float(u["cooldown"]) > 0.0:
		return
	u["cooldown"] = float(u_def["fire_rate"])
	u["shoot_timer"] = 0.32

	var muzzle: Vector2 = from_sp + (Vector2(0, -48.0) if bool(u["flying"]) else Vector2(0, -8.0) + u["facing"] * 12.0)
	_fire_weapon(bf, u["team"], muzzle, tgt, float(u_def["damage"]), float(u_def["splash"]), str(u_def["weapon_fx"]))


static func _fire_weapon(bf: Node2D, attacker_team: int, from_sp: Vector2, tgt: Dictionary, dmg: float, splash: float, fx_type: String) -> void:
	var tgt_sp: Vector2 = IsoUtils.grid_to_screen(tgt["pos"]) + (Vector2(0, -50.0) if bool(tgt.get("flying", false)) else Vector2(0, -8.0))

	if fx_type == "prism":
		bf.effects.append({"kind": "beam", "from": from_sp, "to": tgt_sp, "ttl": 0.28, "max_ttl": 0.28})
		_apply_damage_at(bf, attacker_team, tgt, dmg, splash)
		# Chain refractive beam to 1 nearby enemy!
		var chain_tgt: Dictionary = _find_chain_enemy(bf, attacker_team, tgt["pos"], 2.8, int(tgt["id"]))
		if not chain_tgt.is_empty():
			var c_sp: Vector2 = IsoUtils.grid_to_screen(chain_tgt["pos"]) + Vector2(0, -8.0)
			bf.effects.append({"kind": "beam", "from": tgt_sp, "to": c_sp, "ttl": 0.24, "max_ttl": 0.24})
			_apply_damage_at(bf, attacker_team, chain_tgt, dmg * 0.55, 0.0)
		if bf.is_pos_visible(tgt["pos"]):
			Sfx.play("prism", -3.0)
	elif fx_type == "mgun":
		bf.effects.append({"kind": "tracer", "from": from_sp, "to": tgt_sp, "ttl": 0.10, "max_ttl": 0.10})
		_apply_damage_at(bf, attacker_team, tgt, dmg, splash)
		if bf.is_pos_visible(tgt["pos"]):
			Sfx.play("mgun", -6.0)
	elif fx_type == "bomb":
		bf.effects.append({"kind": "shell", "from": from_sp, "to": tgt_sp, "ttl": 0.22, "max_ttl": 0.22})
		bf.spawn_explosion(tgt_sp, 26.0)
		_apply_damage_at(bf, attacker_team, tgt, dmg, splash)
		if bf.is_pos_visible(tgt["pos"]):
			Sfx.play("bomb", -1.0)
	else:
		bf.effects.append({"kind": "shell", "from": from_sp, "to": tgt_sp, "ttl": 0.14, "max_ttl": 0.14})
		bf.spawn_explosion(tgt_sp, 13.0)
		_apply_damage_at(bf, attacker_team, tgt, dmg, splash)
		if bf.is_pos_visible(tgt["pos"]):
			Sfx.play("rocket" if fx_type == "rocket" else "cannon", -4.0)


static func _apply_damage_at(bf: Node2D, attacker_team: int, primary: Dictionary, dmg: float, splash: float) -> void:
	if primary["kind"] == "u" and bf.units.has(primary["id"]):
		var tu: int = int(bf.units[primary["id"]]["team"])
		if not bool(bf.team_state[tu].get("god_mode", false)):
			bf.units[primary["id"]]["hp"] -= dmg
	elif primary["kind"] == "b" and bf.buildings.has(primary["id"]):
		var tb: int = int(bf.buildings[primary["id"]]["team"])
		if not bool(bf.team_state[tb].get("god_mode", false)):
			bf.buildings[primary["id"]]["hp"] -= dmg

	if splash > 0.2:
		var center: Vector2 = primary["pos"]
		for u in bf.units.values():
			if u["team"] != attacker_team and u["id"] != primary["id"] and not bool(u["flying"]):
				if not bool(bf.team_state[int(u["team"])].get("god_mode", false)) and u["pos"].distance_to(center) <= splash:
					u["hp"] -= dmg * 0.45


static func _step_along_path(bf: Node2D, u: Dictionary, delta: float) -> bool:
	var path: Array = u["path"]
	if path.is_empty():
		return true
	var next_pt: Vector2 = path[0]
	var diff: Vector2 = next_pt - u["pos"]
	var dist: float = diff.length()
	var base_spd: float = float(GameData.UNITS[u["type"]]["speed"])

	if dist < 0.05:
		u["pos"] = next_pt
		path.pop_front()
		return path.is_empty()

	var move_dir: Vector2 = diff / dist
	var sp_dir: Vector2 = IsoUtils.grid_to_screen(u["pos"] + move_dir) - IsoUtils.grid_to_screen(u["pos"])
	if sp_dir.length_squared() > 0.001:
		u["target_heading"] = sp_dir.angle()

	# Vehicles slow down slightly while making sharp turns so steering feels realistic!
	var ang_err: float = absf(wrapf(float(u["target_heading"]) - float(u.get("heading", 0.0)), -PI, PI))
	var turn_mult: float = 0.35 if (ang_err > 0.85 and u["type"] not in ["gi", "rocketeer"]) else 1.0
	var step_d: float = base_spd * turn_mult * delta
	u["is_moving"] = true

	if dist <= step_d:
		u["pos"] = next_pt
		path.pop_front()
		return path.is_empty()
	else:
		u["pos"] += move_dir * step_d
		_apply_separation(bf, u, delta * 0.5)
		return false


static func _apply_separation(bf: Node2D, u: Dictionary, delta: float) -> void:
	var push := Vector2.ZERO
	for other in bf.units.values():
		if other["id"] == u["id"] or other["flying"] != u["flying"]:
			continue
		var d: Vector2 = u["pos"] - other["pos"]
		var len_sq: float = d.length_squared()
		if len_sq > 0.0001 and len_sq < 0.38:
			push += d.normalized() * (0.62 - sqrt(len_sq))
	if push.length_squared() > 0.0001:
		var cand: Vector2 = u["pos"] + push * delta * 2.2
		if bool(u["flying"]) or bf.is_walkable_pos(cand):
			u["pos"] = cand


static func _find_nearest_enemy(bf: Node2D, my_team: int, from_pos: Vector2, max_range: float, can_hit_air: bool) -> Dictionary:
	var best_d: float = max_range
	var best: Dictionary = {}
	for u in bf.units.values():
		if u["team"] == my_team or int(u["hp"]) <= 0:
			continue
		if bool(u["flying"]) and not can_hit_air:
			continue
		var d: float = from_pos.distance_to(u["pos"])
		if d <= best_d:
			best_d = d
			best = {"kind": "u", "id": u["id"], "pos": u["pos"], "flying": u["flying"]}

	if not best.is_empty():
		return best

	for b in bf.buildings.values():
		if b["team"] == my_team or int(b["hp"]) <= 0:
			continue
		var b_pos: Vector2 = Vector2(b["cell"]) + Vector2(b["size"]) * 0.5
		var d2: float = from_pos.distance_to(b_pos) - float(maxi(b["size"].x, b["size"].y)) * 0.45
		if d2 <= best_d:
			best_d = d2
			best = {"kind": "b", "id": b["id"], "pos": b_pos, "flying": false}
	return best


static func _find_chain_enemy(bf: Node2D, my_team: int, center: Vector2, radius: float, skip_id: int) -> Dictionary:
	for u in bf.units.values():
		if u["team"] != my_team and u["id"] != skip_id and not bool(u["flying"]) and int(u["hp"]) > 0:
			if center.distance_to(u["pos"]) <= radius:
				return {"kind": "u", "id": u["id"], "pos": u["pos"], "flying": false}
	return {}


static func _resolve_target_ref(bf: Node2D, ref: Dictionary) -> Dictionary:
	if ref.is_empty():
		return {}
	if ref["kind"] == "u" and bf.units.has(ref["id"]):
		var u: Dictionary = bf.units[ref["id"]]
		if int(u["hp"]) > 0:
			return {"kind": "u", "id": u["id"], "pos": u["pos"], "flying": u["flying"]}
	elif ref["kind"] == "b" and bf.buildings.has(ref["id"]):
		var b: Dictionary = bf.buildings[ref["id"]]
		if int(b["hp"]) > 0:
			return {"kind": "b", "id": b["id"], "pos": Vector2(b["cell"]) + Vector2(b["size"]) * 0.5, "flying": false}
	return {}


static func _find_nearest_ore(bf: Node2D, from_pos: Vector2) -> Vector2i:
	var best_d: float = 999999.0
	var best_c := Vector2i(-1, -1)
	for y in range(bf.MAP_H):
		for x in range(bf.MAP_W):
			var idx: int = y * bf.MAP_W + x
			if bf.ore_grid[idx] > 0:
				var d: float = from_pos.distance_squared_to(Vector2(x + 0.5, y + 0.5))
				if d < best_d:
					best_d = d
					best_c = Vector2i(x, y)
	return best_c


static func _find_nearest_refinery_dock(bf: Node2D, team: int, from_pos: Vector2) -> Vector2:
	var best_d: float = 999999.0
	var best_p := Vector2(-1, -1)
	for b in bf.buildings.values():
		if b["team"] == team and b["type"] == "refinery":
			var dock: Vector2 = bf.find_free_spawn_near(b["cell"], b["size"])
			var d: float = from_pos.distance_squared_to(dock)
			if d < best_d:
				best_d = d
				best_p = dock
	return best_p
