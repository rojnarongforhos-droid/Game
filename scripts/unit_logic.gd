class_name UnitLogic
extends RefCounted

const MINER_CAPACITY: int = 450
const REPATH_INTERVAL: float = 0.6
const RETALIATE_WINDOW_MS: int = 2500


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
		var tgt: Dictionary = _find_nearest_enemy(bf, b["team"], b_center, rng, bool(b_def.get("anti_air", false)), str(b_def["weapon_fx"]))
		if not tgt.is_empty():
			b["cooldown"] = float(b_def["fire_rate"])
			var from_sp: Vector2 = IsoUtils.grid_to_screen(b_center) + Vector2(0, -34.0 if b["type"] == "prism_tower" else -14.0)
			_fire_weapon(bf, b["team"], from_sp, tgt, float(b_def["damage"]), 0.6, str(b_def["weapon_fx"]), {"kind": "b", "id": b["id"]})

	# 2. Update Units
	var dead_units: Array[int] = []
	var dead_buildings: Array[int] = []

	for b_hp in bf.buildings.values():
		var cur_bhp: float = float(b_hp["hp"])
		b_hp["vis_hp"] = lerpf(float(b_hp.get("vis_hp", cur_bhp)), cur_bhp, minf(1.0, delta * 5.5))

	# Snapshot who is dead at the start of the tick so every unit gets to act this frame
	# (otherwise whichever team sits earlier in the dictionary would always shoot first).
	for u in bf.units.values():
		if float(u["hp"]) <= 0.0:
			dead_units.append(int(u["id"]))
	for u in bf.units.values():
		if dead_units.has(int(u["id"])):
			continue
		var cur_uhp: float = float(u["hp"])
		u["vis_hp"] = lerpf(float(u.get("vis_hp", cur_uhp)), cur_uhp, minf(1.0, delta * 6.5))
		u["cooldown"] = maxf(0.0, float(u["cooldown"]) - delta)
		u["shoot_timer"] = maxf(0.0, float(u.get("shoot_timer", 0.0)) - delta)
		u["repath_t"] = maxf(0.0, float(u.get("repath_t", 0.0)) - delta)
		u["is_moving"] = false

		if u["type"] == "miner":
			_update_miner(bf, u, delta)
		else:
			_update_combat_unit(bf, u, delta)

		# Bleed off speed smoothly when not moving (smooth stop instead of a hard halt)
		if not bool(u["is_moving"]):
			u["speed_cur"] = maxf(0.0, float(u.get("speed_cur", 0.0)) - delta * 6.0)

		# Smooth angular turning toward target_heading (ease-out near the end)
		var turn_spd: float = _get_turn_speed(u["type"])
		var cur_h: float = float(u.get("heading", PI * 0.25))
		var tgt_h: float = float(u.get("target_heading", cur_h))
		var diff_h: float = wrapf(tgt_h - cur_h, -PI, PI)
		var max_step: float = turn_spd * delta * clampf(absf(diff_h) * 2.2 + 0.25, 0.25, 1.0)
		if absf(diff_h) <= max_step:
			cur_h = tgt_h
		else:
			cur_h += signf(diff_h) * max_step
		u["heading"] = fposmod(cur_h, TAU)
		u["facing"] = Vector2(cos(cur_h), sin(cur_h))

		# Advance walk / tread / propeller cycle proportional to actual speed
		if bool(u["is_moving"]) or u["type"] == "kirov":
			var fps: float = 9.5 if u["type"] in ["gi", "rocketeer"] else 8.0
			var spd_ratio: float = 1.0
			if u["type"] != "kirov":
				spd_ratio = clampf(float(u.get("speed_cur", 1.0)) / maxf(0.1, float(GameData.UNITS[u["type"]]["speed"])), 0.35, 1.0)
			u["walk_phase"] = float(u.get("walk_phase", 0.0)) + delta * fps * spd_ratio

	# Cleanup destroyed units/buildings
	for u in bf.units.values():
		if float(u["hp"]) <= 0.0 and not dead_units.has(int(u["id"])):
			dead_units.append(int(u["id"]))
	for uid in dead_units:
		if bf.units.has(uid):
			var du: Dictionary = bf.units[uid]
			var sp: Vector2 = IsoUtils.grid_to_screen(du["pos"])
			if bool(du["flying"]):
				sp += Vector2(0, -48.0)
				bf.spawn_explosion(sp, 46.0)
			else:
				bf.spawn_explosion(sp, 18.0 if du["type"] not in ["gi", "rocketeer"] else 9.0)
			if bf.is_pos_visible(du["pos"]):
				Sfx.play("explosion", -3.0)
			bf.selected_unit_ids.erase(uid)
			bf.units.erase(uid)

	for b in bf.buildings.values():
		if float(b["hp"]) <= 0.0:
			dead_buildings.append(int(b["id"]))
	for bid in dead_buildings:
		bf.destroy_building(bid)


static func _get_turn_speed(u_type: String) -> float:
	match u_type:
		"gi", "rocketeer":
			return 12.0
		"tank", "prism_tank":
			return 4.6
		"miner":
			return 3.9
		"mcv":
			return 3.0
		"kirov":
			return 1.9
	return 6.0


static func _get_accel(u_type: String) -> float:
	match u_type:
		"gi", "rocketeer":
			return 14.0
		"kirov":
			return 1.4
		"mcv", "miner":
			return 3.2
	return 4.5


# ---------------- Miner (Harvester) ----------------

static func _update_miner(bf: Node2D, u: Dictionary, delta: float) -> void:
	var state: String = u.get("miner_state", "idle")
	var pos: Vector2 = u["pos"]

	if state == "moving":
		if _step_along_path(bf, u, delta):
			u["miner_state"] = "idle"
		return

	if state == "idle":
		u["idle_t"] = float(u.get("idle_t", 0.0)) - delta
		if float(u["idle_t"]) > 0.0:
			return
		u["idle_t"] = 0.8
		if int(u["cargo"]) >= MINER_CAPACITY:
			_begin_return(bf, u)
		else:
			var ore_cell: Vector2i = _find_nearest_ore(bf, u)
			if ore_cell.x >= 0:
				u["ore_cell"] = ore_cell
				bf.assign_unit_path(u, Vector2(ore_cell) + Vector2(0.5, 0.5))
				u["miner_state"] = "to_ore"
			elif int(u["cargo"]) > 0:
				_begin_return(bf, u)
		return

	if state == "to_ore":
		var oc0: Vector2i = u.get("ore_cell", Vector2i(-1, -1))
		if oc0.x >= 0 and bf.ore_grid[oc0.y * bf.MAP_W + oc0.x] <= 0:
			u["miner_state"] = "idle"
			u["idle_t"] = 0.0
			return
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
			u["idle_t"] = 0.0
			return
		# Face the ore patch and animate hydraulic scoop digging!
		var ore_sp: Vector2 = IsoUtils.grid_to_screen(Vector2(oc) + Vector2(0.5, 0.5)) - IsoUtils.grid_to_screen(pos)
		if ore_sp.length_squared() > 0.5:
			u["target_heading"] = ore_sp.angle()
		u["mine_timer"] = float(u.get("mine_timer", 0.0)) + delta
		if float(u["mine_timer"]) >= 0.45:
			u["mine_timer"] = 0.0
			u["shoot_timer"] = 0.30
			var take: int = mini(mini(75, bf.ore_grid[idx]), MINER_CAPACITY - int(u["cargo"]))
			bf.ore_grid[idx] -= take
			bf.mark_ore_dirty()
			# Gems are worth double: a full gem load = $900, gold = $450
			var mult: int = 2 if bf.ore_type_grid[idx] == 2 else 1
			u["cargo"] = int(u["cargo"]) + take
			u["cargo_value"] = int(u.get("cargo_value", 0)) + take * mult
			if int(u["cargo"]) >= MINER_CAPACITY:
				_begin_return(bf, u)
			elif bf.ore_grid[idx] <= 0:
				u["miner_state"] = "idle"
				u["idle_t"] = 0.0
		return

	if state == "returning":
		var dock_id: int = int(u.get("dock_id", -1))
		if not bf.buildings.has(dock_id):
			# Refinery destroyed or sold: find another one
			if not _begin_return(bf, u):
				u["miner_state"] = "idle"
				u["idle_t"] = 2.0
			return
		if u["path"].is_empty() and u["pos"].distance_to(u.get("dock_pos", u["pos"])) > 0.6:
			bf.assign_unit_path(u, u["dock_pos"])
		if _step_along_path(bf, u, delta):
			var gained: int = int(u.get("cargo_value", 0))
			if gained > 0:
				bf.add_team_credits(u["team"], gained)
				if u["team"] == bf.local_team:
					Sfx.play("cash", -2.0)
					bf.spawn_credit_popup(u["pos"], gained)
			u["cargo"] = 0
			u["cargo_value"] = 0
			u["miner_state"] = "idle"
			u["idle_t"] = 0.0


static func _begin_return(bf: Node2D, u: Dictionary) -> bool:
	var best_d: float = 999999.0
	var best_id: int = -1
	var best_p := Vector2(-1, -1)
	for b in bf.buildings.values():
		if b["team"] == u["team"] and b["type"] == "refinery":
			var dock: Vector2 = bf.find_free_spawn_near(b["cell"], b["size"])
			var d: float = u["pos"].distance_squared_to(dock)
			if d < best_d:
				best_d = d
				best_id = int(b["id"])
				best_p = dock
	if best_id == -1:
		return false
	u["dock_id"] = best_id
	u["dock_pos"] = best_p
	u["miner_state"] = "returning"
	bf.assign_unit_path(u, best_p)
	return true


# ---------------- Combat ----------------

static func _update_combat_unit(bf: Node2D, u: Dictionary, delta: float) -> void:
	var u_def: Dictionary = GameData.UNITS[u["type"]]
	var rng: float = float(u_def["attack_range"])
	var anti_air: bool = bool(u_def["anti_air"])
	var fx: String = str(u_def["weapon_fx"])

	# Check explicit target first
	var explicit_tgt: Dictionary = _resolve_target_ref(bf, u.get("target_ref", {}))
	if not explicit_tgt.is_empty() and not _can_hit(fx, anti_air, explicit_tgt):
		explicit_tgt = {}
	if not explicit_tgt.is_empty():
		var t_pos: Vector2 = explicit_tgt["pos"]
		var dist: float = u["pos"].distance_to(t_pos) - float(explicit_tgt.get("radius", 0.0))
		if rng > 0.0 and dist <= rng:
			u["path"].clear()
			_aim_and_fire(bf, u, u_def, explicit_tgt)
			return
		# Chase: re-plan path at a throttled rate (not every frame)
		if u["path"].is_empty() or (float(u["repath_t"]) <= 0.0 and Vector2(u["path"][u["path"].size() - 1]).distance_to(t_pos) > 1.5):
			u["repath_t"] = REPATH_INTERVAL
			bf.assign_unit_path(u, t_pos)
	else:
		u["target_ref"] = {}

	# Move along assigned path
	var moving: bool = not u["path"].is_empty()
	if moving:
		# Attack-move stops to engage enemies in range
		if bool(u.get("attack_move", false)) and rng > 0.0:
			var scan_tgt: Dictionary = _find_nearest_enemy(bf, u["team"], u["pos"], rng, anti_air, fx)
			if not scan_tgt.is_empty():
				_aim_and_fire(bf, u, u_def, scan_tgt)
				return
		_step_along_path(bf, u, delta)
		return

	# Idle auto-guard
	if rng > 0.0:
		var near_tgt: Dictionary = _find_nearest_enemy(bf, u["team"], u["pos"], rng, anti_air, fx)
		if not near_tgt.is_empty():
			_aim_and_fire(bf, u, u_def, near_tgt)
			return
		# Retaliate against an attacker that is shooting us from out of range
		var hit_by: Dictionary = u.get("hit_by", {})
		if not hit_by.is_empty() and Time.get_ticks_msec() - int(u.get("hit_ms", 0)) < RETALIATE_WINDOW_MS:
			var atk: Dictionary = _resolve_target_ref(bf, hit_by)
			if not atk.is_empty() and _can_hit(fx, anti_air, atk) and u["pos"].distance_to(atk["pos"]) <= float(u_def["sight"]) + 3.0:
				u["target_ref"] = hit_by.duplicate()
				u["hit_by"] = {}
				return

	# Gentle separation when idle
	_apply_separation(bf, u, delta)


static func _can_hit(fx: String, anti_air: bool, tgt: Dictionary) -> bool:
	if bool(tgt.get("flying", false)):
		return anti_air
	if fx == "none":
		return false
	return true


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
	_fire_weapon(bf, u["team"], muzzle, tgt, float(u_def["damage"]), float(u_def["splash"]), str(u_def["weapon_fx"]), {"kind": "u", "id": u["id"]})


static func _fire_weapon(bf: Node2D, attacker_team: int, from_sp: Vector2, tgt: Dictionary, dmg: float, splash: float, fx_type: String, attacker: Dictionary = {}) -> void:
	var tgt_sp: Vector2 = IsoUtils.grid_to_screen(tgt["pos"]) + (Vector2(0, -50.0) if bool(tgt.get("flying", false)) else Vector2(0, -8.0))
	var seen: bool = bf.is_pos_visible(tgt["pos"])

	if fx_type == "prism":
		bf.effects.append({"kind": "beam", "from": from_sp, "to": tgt_sp, "ttl": 0.28, "max_ttl": 0.28})
		_apply_damage_at(bf, attacker_team, tgt, dmg, splash, fx_type, attacker)
		# Chain refractive beam to 1 nearby enemy!
		var chain_tgt: Dictionary = _find_chain_enemy(bf, attacker_team, tgt["pos"], 2.8, int(tgt["id"]))
		if not chain_tgt.is_empty():
			var c_sp: Vector2 = IsoUtils.grid_to_screen(chain_tgt["pos"]) + Vector2(0, -8.0)
			bf.effects.append({"kind": "beam", "from": tgt_sp, "to": c_sp, "ttl": 0.24, "max_ttl": 0.24})
			_apply_damage_at(bf, attacker_team, chain_tgt, dmg * 0.55, 0.0, fx_type, attacker)
		if seen:
			Sfx.play("prism", -3.0)
	elif fx_type == "tesla":
		bf.effects.append({"kind": "arc", "from": from_sp, "to": tgt_sp, "ttl": 0.22, "max_ttl": 0.22, "seed": randi() % 1000})
		bf.spawn_explosion(tgt_sp, 9.0)
		_apply_damage_at(bf, attacker_team, tgt, dmg, splash, fx_type, attacker)
		if seen:
			Sfx.play("tesla", -4.0)
	elif fx_type == "rad":
		bf.effects.append({"kind": "radbeam", "from": from_sp, "to": tgt_sp, "ttl": 0.32, "max_ttl": 0.32})
		bf.effects.append({"kind": "radpool", "pos": tgt_sp + Vector2(0, 8), "radius": splash * 30.0, "ttl": 1.1, "max_ttl": 1.1})
		_apply_damage_at(bf, attacker_team, tgt, dmg, splash, fx_type, attacker)
		if seen:
			Sfx.play("rad", -5.0)
	elif fx_type == "sniper":
		bf.effects.append({"kind": "tracer", "from": from_sp, "to": tgt_sp, "ttl": 0.08, "max_ttl": 0.08})
		_apply_damage_at(bf, attacker_team, tgt, dmg, splash, fx_type, attacker)
		if seen:
			Sfx.play("sniper", -3.0)
	elif fx_type == "mgun" or fx_type == "seal":
		bf.effects.append({"kind": "tracer", "from": from_sp, "to": tgt_sp, "ttl": 0.10, "max_ttl": 0.10})
		_apply_damage_at(bf, attacker_team, tgt, dmg, splash, fx_type, attacker)
		if seen:
			Sfx.play("mgun", -6.0)
	elif fx_type == "bomb":
		bf.effects.append({"kind": "shell", "from": from_sp, "to": tgt_sp, "ttl": 0.22, "max_ttl": 0.22})
		bf.spawn_explosion(tgt_sp, 26.0)
		_apply_damage_at(bf, attacker_team, tgt, dmg, splash, fx_type, attacker)
		if seen:
			Sfx.play("bomb", -1.0)
	else:
		bf.effects.append({"kind": "shell", "from": from_sp, "to": tgt_sp, "ttl": 0.14, "max_ttl": 0.14})
		bf.spawn_explosion(tgt_sp, 13.0)
		_apply_damage_at(bf, attacker_team, tgt, dmg, splash, fx_type, attacker)
		if seen:
			Sfx.play("rocket" if fx_type == "rocket" else "cannon", -4.0)


static func _unit_armor(u: Dictionary) -> String:
	return str(GameData.UNITS[u["type"]].get("armor", "vehicle"))


static func _hurt_unit(bf: Node2D, u: Dictionary, amount: float, attacker: Dictionary) -> void:
	if bool(bf.team_state[int(u["team"])].get("god_mode", false)):
		return
	u["hp"] = float(u["hp"]) - amount
	if not attacker.is_empty():
		u["hit_by"] = attacker
		u["hit_ms"] = Time.get_ticks_msec()


static func _hurt_building(bf: Node2D, b: Dictionary, amount: float, attacker: Dictionary) -> void:
	if bool(bf.team_state[int(b["team"])].get("god_mode", false)):
		return
	b["hp"] = float(b["hp"]) - amount
	b["hit_ms"] = Time.get_ticks_msec()
	if not attacker.is_empty():
		b["hit_by"] = attacker


static func _apply_damage_at(bf: Node2D, attacker_team: int, primary: Dictionary, dmg: float, splash: float, fx: String, attacker: Dictionary = {}) -> void:
	if primary["kind"] == "u" and bf.units.has(primary["id"]):
		var tu: Dictionary = bf.units[primary["id"]]
		_hurt_unit(bf, tu, dmg * GameData.weapon_mult(fx, _unit_armor(tu)), attacker)
	elif primary["kind"] == "b" and bf.buildings.has(primary["id"]):
		_hurt_building(bf, bf.buildings[primary["id"]], dmg * GameData.weapon_mult(fx, "building"), attacker)

	if splash > 0.2:
		var center: Vector2 = primary["pos"]
		for u in bf.units.values():
			if u["team"] != attacker_team and u["id"] != primary["id"] and not bool(u["flying"]):
				if u["pos"].distance_to(center) <= splash:
					_hurt_unit(bf, u, dmg * 0.45 * GameData.weapon_mult(fx, _unit_armor(u)), {})
		# Heavy ordnance (Kirov bombs) also wrecks neighbouring structures
		if fx == "bomb":
			for b in bf.buildings.values():
				if b["team"] != attacker_team and b["id"] != primary["id"]:
					var bc: Vector2 = Vector2(b["cell"]) + Vector2(b["size"]) * 0.5
					if bc.distance_to(center) <= splash + float(maxi(b["size"].x, b["size"].y)) * 0.5:
						_hurt_building(bf, b, dmg * 0.4 * GameData.weapon_mult(fx, "building"), {})


# ---------------- Movement ----------------

static func _step_along_path(bf: Node2D, u: Dictionary, delta: float) -> bool:
	var path: Array = u["path"]
	if path.is_empty():
		return true
	var base_spd: float = float(GameData.UNITS[u["type"]]["speed"])
	var is_inf: bool = u["type"] in ["gi", "rocketeer"]

	# Steering: look at next waypoint, slow down for sharp turns (vehicles turn on the move)
	var next_pt: Vector2 = path[0]
	var diff: Vector2 = next_pt - u["pos"]
	if diff.length_squared() > 0.0001:
		var sp_dir: Vector2 = IsoUtils.grid_to_screen(u["pos"] + diff.normalized()) - IsoUtils.grid_to_screen(u["pos"])
		if sp_dir.length_squared() > 0.001:
			u["target_heading"] = sp_dir.angle()

	var ang_err: float = absf(wrapf(float(u["target_heading"]) - float(u.get("heading", 0.0)), -PI, PI))
	var turn_mult: float = 1.0
	if not is_inf and u["type"] != "kirov":
		turn_mult = clampf(cos(ang_err) * 0.85 + 0.15, 0.12, 1.0)

	# Smooth acceleration & arrival braking
	var remaining: float = diff.length()
	for i in range(1, path.size()):
		remaining += Vector2(path[i]).distance_to(path[i - 1])
		if remaining > 3.0:
			break
	var brake: float = 1.0 if is_inf else clampf(remaining / 0.9 + 0.25, 0.25, 1.0)
	var target_spd: float = base_spd * turn_mult * brake
	var cur_spd: float = float(u.get("speed_cur", 0.0))
	cur_spd = move_toward(cur_spd, target_spd, _get_accel(u["type"]) * delta)
	u["speed_cur"] = cur_spd
	u["is_moving"] = true

	# Consume the step distance across waypoints so motion never stutters at corners
	var step_d: float = maxf(cur_spd, 0.08) * delta
	while step_d > 0.0 and not path.is_empty():
		var wp: Vector2 = path[0]
		var to_wp: Vector2 = wp - u["pos"]
		var d: float = to_wp.length()
		if d <= step_d:
			u["pos"] = wp
			step_d -= d
			path.pop_front()
		else:
			u["pos"] += to_wp / d * step_d
			step_d = 0.0

	if path.is_empty():
		return true
	_apply_separation(bf, u, delta * 0.5)
	return false


static func _apply_separation(bf: Node2D, u: Dictionary, delta: float) -> void:
	var push := Vector2.ZERO
	var p: Vector2 = u["pos"]
	var fly: bool = bool(u["flying"])
	var rad: float = 0.62 if not fly else 1.4
	for other in bf.units.values():
		if other["id"] == u["id"] or bool(other["flying"]) != fly:
			continue
		var d: Vector2 = p - other["pos"]
		var len_sq: float = d.length_squared()
		if len_sq < rad * rad:
			if len_sq < 0.0001:
				# Deterministic nudge for perfectly overlapping units
				d = Vector2(cos(float(u["id"]) * 2.39), sin(float(u["id"]) * 2.39)) * 0.01
				len_sq = 0.0001
			push += d / sqrt(len_sq) * (rad - sqrt(len_sq))
	if push.length_squared() > 0.0001:
		var cand: Vector2 = p + push.limit_length(1.0) * delta * 2.4
		if fly or bf.is_walkable_pos(cand):
			u["pos"] = cand


static func _find_nearest_enemy(bf: Node2D, my_team: int, from_pos: Vector2, max_range: float, can_hit_air: bool, fx: String = "") -> Dictionary:
	var best_score: float = 999999.0
	var best: Dictionary = {}
	for u in bf.units.values():
		if u["team"] == my_team or float(u["hp"]) <= 0.0:
			continue
		if bool(u["flying"]) and not can_hit_air:
			continue
		var d: float = from_pos.distance_to(u["pos"])
		if d <= max_range:
			# Prefer targets our weapon is effective against, then the closest
			var eff: float = GameData.weapon_mult(fx, _unit_armor(u)) if fx != "" else 1.0
			var score: float = d - eff * 3.0
			if score < best_score:
				best_score = score
				best = {"kind": "u", "id": u["id"], "pos": u["pos"], "flying": u["flying"]}

	if not best.is_empty():
		return best

	var best_d: float = max_range
	for b in bf.buildings.values():
		if b["team"] == my_team or float(b["hp"]) <= 0.0:
			continue
		var b_pos: Vector2 = Vector2(b["cell"]) + Vector2(b["size"]) * 0.5
		var rad: float = float(maxi(b["size"].x, b["size"].y)) * 0.45
		var d2: float = from_pos.distance_to(b_pos) - rad
		if d2 <= best_d:
			best_d = d2
			best = {"kind": "b", "id": b["id"], "pos": b_pos, "flying": false, "radius": rad}
	return best


static func _find_chain_enemy(bf: Node2D, my_team: int, center: Vector2, radius: float, skip_id: int) -> Dictionary:
	for u in bf.units.values():
		if u["team"] != my_team and u["id"] != skip_id and not bool(u["flying"]) and float(u["hp"]) > 0.0:
			if center.distance_to(u["pos"]) <= radius:
				return {"kind": "u", "id": u["id"], "pos": u["pos"], "flying": false}
	return {}


static func _resolve_target_ref(bf: Node2D, ref: Dictionary) -> Dictionary:
	if ref.is_empty():
		return {}
	if ref["kind"] == "u" and bf.units.has(ref["id"]):
		var u: Dictionary = bf.units[ref["id"]]
		if float(u["hp"]) > 0.0:
			return {"kind": "u", "id": u["id"], "pos": u["pos"], "flying": u["flying"]}
	elif ref["kind"] == "b" and bf.buildings.has(ref["id"]):
		var b: Dictionary = bf.buildings[ref["id"]]
		if float(b["hp"]) > 0.0:
			var rad: float = float(maxi(b["size"].x, b["size"].y)) * 0.45
			return {"kind": "b", "id": b["id"], "pos": Vector2(b["cell"]) + Vector2(b["size"]) * 0.5, "flying": false, "radius": rad}
	return {}


static func _find_nearest_ore(bf: Node2D, miner: Dictionary) -> Vector2i:
	# Avoid cells other miners already claimed so harvesters spread across the field
	var claimed: Dictionary = {}
	for other in bf.units.values():
		if other["id"] != miner["id"] and other["type"] == "miner" and other.get("miner_state", "") in ["to_ore", "harvesting"]:
			claimed[other.get("ore_cell", Vector2i(-1, -1))] = true
	var from_pos: Vector2 = miner["pos"]
	var best_d: float = 999999.0
	var best_c := Vector2i(-1, -1)
	for y in range(bf.MAP_H):
		for x in range(bf.MAP_W):
			var idx: int = y * bf.MAP_W + x
			if bf.ore_grid[idx] > 0:
				var c := Vector2i(x, y)
				var d: float = from_pos.distance_squared_to(Vector2(x + 0.5, y + 0.5))
				if claimed.has(c):
					d += 30.0
				if bf.ore_type_grid[idx] == 2:
					d *= 0.8
				if d < best_d:
					best_d = d
					best_c = c
	return best_c
