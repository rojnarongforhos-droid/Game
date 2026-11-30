class_name AICommander
extends RefCounted

# Skirmish AI: builds a spaced-out base, keeps power positive, saturates refineries,
# reacts to raids on its base, counters the enemy's army mix, rebuilds its MCV and
# sends escalating attack waves that keep pushing to the next target.

var team: int = 2
var difficulty: int = 1 # 0 = Easy, 1 = Normal, 2 = Hard
var _think_timer: float = 1.5
var _wave_timer: float = 38.0
var _army_timer: float = 2.0
var _wave_count: int = 0
var _attack_ids: Array[int] = []
var _home := Vector2(41, 9)
var _unit_roll: int = 0


func setup(ai_team: int, diff: int) -> void:
	team = ai_team
	difficulty = clampi(diff, 0, 2)
	_think_timer = 1.2
	_army_timer = 2.0
	_wave_timer = [95.0, 70.0, 50.0][difficulty]
	_wave_count = 0
	_unit_roll = 0
	_pending_unit = ""
	_attack_ids.clear()
	_home = Vector2(41, 9) if team == 2 else Vector2(9, 41)


func _enemy_team() -> int:
	return 1 if team == 2 else 2


func update(delta: float, bf: Node) -> void:
	_think_timer -= delta
	_wave_timer -= delta
	_army_timer -= delta

	if _think_timer <= 0.0:
		_think_timer = [2.0, 1.2, 0.75][difficulty]
		_do_economy_and_build(bf)

	if _army_timer <= 0.0:
		_army_timer = [2.5, 1.6, 1.0][difficulty]
		_manage_army(bf)

	if _wave_timer <= 0.0:
		_wave_timer = [70.0, 50.0, 38.0][difficulty]
		_launch_attack_wave(bf)


# ---------------- Economy & Base ----------------

func _do_economy_and_build(bf: Node) -> void:
	var st: Dictionary = bf.team_state[team]

	# 1. Deploy MCV if we don't have a Construction Yard
	if not bf.team_has_building(team, "conyard"):
		for u in bf.units.values():
			if u["team"] == team and u["type"] == "mcv":
				var before: int = bf.buildings.size()
				bf.execute_command({"cmd": "deploy_mcv", "team": team, "unit_id": u["id"]})
				if bf.buildings.size() == before and u["path"].is_empty():
					# Blocked: drive to an open patch near home and retry
					var tries: int = int(u.get("ai_tries", 0)) + 1
					u["ai_tries"] = tries
					var off := Vector2(float((tries * 5) % 9) - 4.0, float((tries * 3) % 9) - 4.0)
					bf.execute_command({"cmd": "move_units", "team": team, "unit_ids": [u["id"]], "gx": _home.x + off.x, "gy": _home.y + off.y})
				break
		# Lost the ConYard: rebuild an MCV if a War Factory survives
		if bf.count_team_units(team, "mcv") == 0 and not st["unit_queue"].has("mcv") and bf.can_afford_and_unlock_unit(team, "mcv"):
			bf.execute_command({"cmd": "queue_unit", "team": team, "u_type": "mcv"})
		if not bf.team_has_building(team, "conyard"):
			_queue_units(bf, st)
			return

	for b in bf.buildings.values():
		if b["team"] == team and b["type"] == "conyard":
			_home = Vector2(b["cell"]) + Vector2(1.5, 1.5)
			break

	# Small income bonus on harder levels to keep pressure lively
	if difficulty == 2:
		bf.add_team_credits(team, 22)
	elif difficulty == 1:
		bf.add_team_credits(team, 8)

	# 2. If a structure finished building, place it
	if st["ready_building"] != "":
		var b_id: String = st["ready_building"]
		var spot: Vector2i = _find_ai_build_spot(bf, b_id)
		if spot.x >= 0:
			bf.execute_command({"cmd": "place_building", "team": team, "b_type": b_id, "gx": spot.x, "gy": spot.y})
		else:
			bf.execute_command({"cmd": "cancel_building", "team": team})
		return

	# 3. Queue next structure if not currently building one
	var saving: bool = false
	if st["building_prog_id"] == "":
		var desired_b: String = _choose_next_building(bf)
		if desired_b != "" and bf.can_afford_and_unlock_building(team, desired_b):
			bf.execute_command({"cmd": "start_building", "team": team, "b_type": desired_b})
		elif desired_b != "" and bf.is_building_unlocked(team, desired_b) and str(GameData.BUILDINGS[desired_b]["category"]) == "building":
			# Save up for key tech/economy structures instead of spamming cheap infantry
			saving = _combat_units(bf).size() >= [4, 5, 6][difficulty]

	if not saving:
		_queue_units(bf, st)


var _pending_unit: String = ""


func _queue_units(bf: Node, st: Dictionary) -> void:
	var max_q: int = [2, 3, 4][difficulty]
	if st["unit_queue"].size() >= max_q:
		return
	# Stick with the planned purchase until it is affordable (save up), unless it became impossible
	if _pending_unit == "" or not bf.is_unit_unlocked(team, _pending_unit):
		_pending_unit = _choose_next_unit(bf)
	if _pending_unit == "":
		return
	var army: int = _combat_units(bf).size()
	if bf.can_afford_and_unlock_unit(team, _pending_unit):
		bf.execute_command({"cmd": "queue_unit", "team": team, "u_type": _pending_unit})
		_pending_unit = ""
	elif army < [3, 4, 4][difficulty]:
		# Too few defenders to sit on cash: grab a cheap infantryman meanwhile
		var inf: String = bf.basic_infantry(team)
		if bf.can_afford_and_unlock_unit(team, inf):
			bf.execute_command({"cmd": "queue_unit", "team": team, "u_type": inf})


func _choose_next_building(bf: Node) -> String:
	var power_net: int = bf.get_team_power_net(team)
	var credits: int = int(bf.team_state[team]["credits"])
	var power_cnt: int = bf.count_team_buildings(team, "power")
	var ref_cnt: int = bf.count_team_buildings(team, "refinery")
	var bar_cnt: int = bf.count_team_buildings(team, "barracks")
	var wf_cnt: int = bf.count_team_buildings(team, "war_factory")
	var rad_cnt: int = bf.count_team_buildings(team, "radar")
	var pill_cnt: int = bf.count_team_buildings(team, "pillbox")
	var prism_cnt: int = bf.count_team_buildings(team, "prism_tower")
	var enemy_air: int = bf.count_team_units(_enemy_team(), "kirov")

	if power_cnt == 0 or power_net < 25:
		return "power"
	if ref_cnt == 0:
		return "refinery"
	if bar_cnt == 0:
		return "barracks"
	if wf_cnt == 0:
		return "war_factory"
	if ref_cnt < 2 and credits >= 1500:
		return "refinery"
	if pill_cnt < 1 + int(difficulty >= 1):
		return "pillbox"
	if rad_cnt == 0:
		return "radar"
	# Anticipate power for a Prism Tower (-60)
	if power_net < 70:
		return "power"
	if prism_cnt < (1 + difficulty) + mini(enemy_air, 2):
		return "prism_tower"
	if ref_cnt < 3 and difficulty == 2 and credits >= 2500:
		return "refinery"
	if pill_cnt < 2 + difficulty:
		return "pillbox"
	return ""


func _choose_next_unit(bf: Node) -> String:
	var miners: int = bf.count_team_units(team, "miner")
	var refs: int = bf.count_team_buildings(team, "refinery")
	var has_wf: bool = bf.team_has_building(team, "war_factory")
	if refs > 0 and has_wf and miners < mini(refs * 2, 4) and not bf.team_state[team]["unit_queue"].has("miner"):
		return "miner"

	var has_rad: bool = bf.team_has_building(team, "radar")
	var has_bar: bool = bf.team_has_building(team, "barracks")
	var credits: int = int(bf.team_state[team]["credits"])

	# Scout the enemy's army composition to pick counters
	var e_inf: int = 0
	var e_veh: int = 0
	var e_air: int = 0
	var my_aa: int = 0
	for u in bf.units.values():
		var arm: String = str(GameData.UNITS[u["type"]].get("armor", "vehicle"))
		if u["team"] == team:
			if u["type"] == "rocketeer":
				my_aa += 1
			continue
		if u["type"] in ["miner", "mcv"]:
			continue
		if arm == "infantry":
			e_inf += 1
		elif arm == "air":
			e_air += 1
		else:
			e_veh += 1

	_unit_roll += 1
	var r: int = _unit_roll % 10
	var inf: String = bf.basic_infantry(team)
	var special: String = str(GameData.COUNTRIES[bf.team_country(team)]["special"])
	var heavy: String = "kirov" if GameData.country_side(bf.team_country(team)) == "soviet" else "prism_tank"

	if has_bar and e_air > 0 and my_aa < e_air * 4:
		return "rocketeer"
	# Country special unit regularly when it is unlocked and affordable
	if r in [2, 6] and bf.is_unit_unlocked(team, special):
		return special
	if has_wf and has_rad:
		if heavy == "kirov" and difficulty >= 1 and r == 0:
			return "kirov"
		if heavy == "prism_tank" and (r == 1 or e_inf > e_veh + 3):
			return "prism_tank"
	if has_wf and (r in [3, 4, 5, 8] or (e_veh > e_inf and r == 7)):
		return "tank"
	if has_bar:
		if e_veh > e_inf + 2:
			return "rocketeer"
		return "rocketeer" if (r % 3 == 0) else inf
	if has_wf:
		return "tank"
	return ""


func _find_ai_build_spot(bf: Node, b_type: String) -> Vector2i:
	var b_def: Dictionary = GameData.BUILDINGS[b_type]
	var b_size: Vector2i = b_def["size"]
	var anchor := Vector2i(int(_home.x) - 1, int(_home.y) - 1)
	var is_def: bool = str(b_def["category"]) == "defense"
	if is_def:
		# Push defenses out toward the enemy approach
		var enemy_home := Vector2(9, 41) if team == 2 else Vector2(41, 9)
		var dir: Vector2 = (enemy_home - _home).normalized()
		var dist: float = 5.0 + float(bf.count_team_buildings(team, b_type) % 3)
		var side: float = float((bf.count_team_buildings(team, "pillbox") + bf.count_team_buildings(team, "prism_tower")) % 3 - 1) * 3.0
		var spot: Vector2 = _home + dir * dist + Vector2(-dir.y, dir.x) * side
		anchor = Vector2i(int(spot.x), int(spot.y))

	for radius in range(0, 12):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if absi(dx) != radius and absi(dy) != radius:
					continue
				var cand := anchor + Vector2i(dx, dy)
				if bf.can_place_building(team, b_type, cand, b_size) and (is_def or _has_margin(bf, cand, b_size)):
					return cand
	return Vector2i(-1, -1)


# Leave a one-tile lane around structures so the AI never walls in its own units
func _has_margin(bf: Node, cell: Vector2i, sz: Vector2i) -> bool:
	for dy in range(-1, sz.y + 1):
		for dx in range(-1, sz.x + 1):
			if dx >= 0 and dy >= 0 and dx < sz.x and dy < sz.y:
				continue
			var c := cell + Vector2i(dx, dy)
			if not bf._is_valid_cell(c):
				continue
			var idx: int = c.y * bf.MAP_W + c.x
			if bf.occ_grid[idx] != -1 or bf.terrain_grid[idx] in [1, 3, 4]:
				return false
	return true


# ---------------- Army ----------------

func _combat_units(bf: Node) -> Array:
	var out: Array = []
	for u in bf.units.values():
		if u["team"] == team and u["type"] not in ["miner", "mcv"]:
			out.append(u)
	return out


func _manage_army(bf: Node) -> void:
	var enemy_t: int = _enemy_team()

	# Clean up dead attackers
	for i in range(_attack_ids.size() - 1, -1, -1):
		if not bf.units.has(_attack_ids[i]):
			_attack_ids.remove_at(i)

	# 1. Base defense: any enemy near our structures pulls in the home guard
	var threat := Vector2(-1, -1)
	var threat_d: float = 999.0
	for e in bf.units.values():
		if e["team"] != enemy_t or e["type"] in ["miner", "mcv"]:
			continue
		for b in bf.buildings.values():
			if b["team"] != team:
				continue
			var bc: Vector2 = Vector2(b["cell"]) + Vector2(b["size"]) * 0.5
			var d: float = bc.distance_to(e["pos"])
			if d < 9.0 and d < threat_d:
				threat_d = d
				threat = e["pos"]
	if threat.x >= 0.0:
		var defenders: Array[int] = []
		for u in _combat_units(bf):
			if _attack_ids.has(int(u["id"])):
				continue
			if not _can_engage(u, threat, bf):
				continue
			if u["path"].is_empty() and u.get("target_ref", {}).is_empty():
				defenders.append(int(u["id"]))
		if not defenders.is_empty():
			bf.execute_command({"cmd": "attack_move", "team": team, "unit_ids": defenders, "gx": threat.x, "gy": threat.y})

	# 2. Idle home units gather at a rally point in front of the base
	var enemy_home := Vector2(9, 41) if team == 2 else Vector2(41, 9)
	var rally: Vector2 = _home + (enemy_home - _home).normalized() * 6.0
	var to_rally: Array[int] = []
	for u in _combat_units(bf):
		if _attack_ids.has(int(u["id"])):
			continue
		if u["path"].is_empty() and u.get("target_ref", {}).is_empty() and u["pos"].distance_to(rally) > 5.0 and threat.x < 0.0:
			to_rally.append(int(u["id"]))
	if not to_rally.is_empty():
		bf.execute_command({"cmd": "move_units", "team": team, "unit_ids": to_rally, "gx": rally.x, "gy": rally.y})

	# 3. Attack group: when they arrive / kill their target, push on to the next one
	var idle_attackers: Array[int] = []
	var centroid := Vector2.ZERO
	for uid in _attack_ids:
		var u: Dictionary = bf.units[uid]
		centroid += u["pos"]
		if u["path"].is_empty() and u.get("target_ref", {}).is_empty():
			idle_attackers.append(uid)
	if not _attack_ids.is_empty():
		centroid /= float(_attack_ids.size())
	if not idle_attackers.is_empty():
		var tgt: Vector2 = _pick_attack_target(bf, centroid)
		if tgt.x >= 0.0:
			bf.execute_command({"cmd": "attack_move", "team": team, "unit_ids": idle_attackers, "gx": tgt.x, "gy": tgt.y})

	# 4. Retreat badly damaged attackers on Hard (preserve army value)
	if difficulty == 2:
		var retreat: Array[int] = []
		for uid in _attack_ids:
			var u2: Dictionary = bf.units[uid]
			if float(u2["hp"]) < float(u2["max_hp"]) * 0.25 and u2["type"] in ["tank", "prism_tank", "kirov"]:
				retreat.append(uid)
		for uid in retreat:
			_attack_ids.erase(uid)
		if not retreat.is_empty():
			bf.execute_command({"cmd": "move_units", "team": team, "unit_ids": retreat, "gx": _home.x, "gy": _home.y})


func _can_engage(u: Dictionary, _pos: Vector2, _bf: Node) -> bool:
	return float(GameData.UNITS[u["type"]]["attack_range"]) > 0.0


func _pick_attack_target(bf: Node, from: Vector2) -> Vector2:
	var enemy_t: int = _enemy_team()
	var best := Vector2(-1, -1)
	var best_score: float = 1e9
	# Priority structures: economy & production first on harder levels
	var prio: Dictionary = {"refinery": 0.65, "power": 0.75, "war_factory": 0.8, "conyard": 0.85}
	for b in bf.buildings.values():
		if b["team"] != enemy_t:
			continue
		var bc: Vector2 = Vector2(b["cell"]) + Vector2(b["size"]) * 0.5
		var w: float = float(prio.get(b["type"], 1.0)) if difficulty >= 1 else 1.0
		var score: float = from.distance_to(bc) * w
		if score < best_score:
			best_score = score
			best = bc
	if best.x >= 0.0:
		return best
	for u in bf.units.values():
		if u["team"] == enemy_t:
			var d: float = from.distance_to(u["pos"])
			if d < best_score:
				best_score = d
				best = u["pos"]
	return best


func _launch_attack_wave(bf: Node) -> void:
	var pool: Array[int] = []
	for u in _combat_units(bf):
		if not _attack_ids.has(int(u["id"])):
			pool.append(int(u["id"]))

	var min_group: int = [4, 5, 6][difficulty] + mini(_wave_count, 6)
	if pool.size() < min_group:
		return

	# Keep a small home guard
	var keep: int = [1, 2, 2][difficulty]
	var send: Array[int] = []
	for i in range(pool.size()):
		if i >= keep:
			send.append(pool[i])
	if send.is_empty():
		return

	_wave_count += 1
	for uid in send:
		_attack_ids.append(uid)

	var target_pos: Vector2 = _pick_attack_target(bf, _home)
	if target_pos.x < 0.0:
		return
	bf.execute_command({"cmd": "attack_move", "team": team, "unit_ids": send, "gx": target_pos.x, "gy": target_pos.y})
