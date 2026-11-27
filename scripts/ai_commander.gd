class_name AICommander
extends RefCounted

var team: int = 2
var difficulty: int = 1 # 0 = Easy, 1 = Normal, 2 = Hard
var _think_timer: float = 1.5
var _wave_timer: float = 38.0
var _wave_count: int = 0


func setup(ai_team: int, diff: int) -> void:
	team = ai_team
	difficulty = clampi(diff, 0, 2)
	_think_timer = 1.2
	_wave_timer = [50.0, 36.0, 25.0][difficulty]
	_wave_count = 0


func update(delta: float, bf: Node) -> void:
	_think_timer -= delta
	_wave_timer -= delta

	if _think_timer <= 0.0:
		_think_timer = [2.2, 1.3, 0.8][difficulty]
		_do_economy_and_build(bf)

	if _wave_timer <= 0.0:
		_wave_timer = [42.0, 30.0, 22.0][difficulty]
		_launch_attack_wave(bf)


func _do_economy_and_build(bf: Node) -> void:
	# 1. Deploy MCV if we don't have a Construction Yard
	if not bf.team_has_building(team, "conyard"):
		for u in bf.units.values():
			if u["team"] == team and u["type"] == "mcv":
				bf.execute_command({
					"cmd": "deploy_mcv",
					"team": team,
					"unit_id": u["id"]
				})
				return
		return

	# Cheat trickle on Hard mode to keep pressure lively
	if difficulty == 2:
		bf.add_team_credits(team, 28)
	elif difficulty == 1:
		bf.add_team_credits(team, 10)

	var st: Dictionary = bf.team_state[team]

	# 2. If a structure finished building, place it around our ConYard
	if st["ready_building"] != "":
		var b_id: String = st["ready_building"]
		var spot: Vector2i = _find_ai_build_spot(bf, b_id)
		if spot.x >= 0:
			bf.execute_command({
				"cmd": "place_building",
				"team": team,
				"b_type": b_id,
				"gx": spot.x,
				"gy": spot.y
			})
		else:
			# Cancel if no spot found
			st["ready_building"] = ""
		return

	# 3. Queue next structure if not currently building one
	if st["building_prog_id"] == "":
		var desired_b: String = _choose_next_building(bf)
		if desired_b != "" and bf.can_afford_and_unlock_building(team, desired_b):
			bf.execute_command({
				"cmd": "start_building",
				"team": team,
				"b_type": desired_b
			})

	# 4. Queue units if queue is short
	if st["unit_queue"].size() < 3:
		var desired_u: String = _choose_next_unit(bf)
		if desired_u != "" and bf.can_afford_and_unlock_unit(team, desired_u):
			bf.execute_command({
				"cmd": "queue_unit",
				"team": team,
				"u_type": desired_u
			})


func _choose_next_building(bf: Node) -> String:
	var power_net: int = bf.get_team_power_net(team)
	var power_cnt: int = bf.count_team_buildings(team, "power")
	var ref_cnt: int = bf.count_team_buildings(team, "refinery")
	var bar_cnt: int = bf.count_team_buildings(team, "barracks")
	var wf_cnt: int = bf.count_team_buildings(team, "war_factory")
	var rad_cnt: int = bf.count_team_buildings(team, "radar")
	var pill_cnt: int = bf.count_team_buildings(team, "pillbox")
	var prism_cnt: int = bf.count_team_buildings(team, "prism_tower")

	if power_cnt == 0 or power_net < 20:
		return "power"
	if ref_cnt == 0:
		return "refinery"
	if bar_cnt == 0:
		return "barracks"
	if wf_cnt == 0:
		return "war_factory"
	if ref_cnt < 2 and bf.team_state[team]["credits"] >= 1500:
		return "refinery"
	if pill_cnt < 1:
		return "pillbox"
	if rad_cnt == 0:
		return "radar"
	if prism_cnt < (1 + difficulty):
		return "prism_tower"
	return ""


func _choose_next_unit(bf: Node) -> String:
	var miners: int = bf.count_team_units(team, "miner")
	var refs: int = bf.count_team_buildings(team, "refinery")
	if refs > 0 and miners < mini(refs + 1, 3) and bf.team_has_building(team, "war_factory"):
		return "miner"

	var has_rad: bool = bf.team_has_building(team, "radar")
	var has_wf: bool = bf.team_has_building(team, "war_factory")
	var has_bar: bool = bf.team_has_building(team, "barracks")
	var roll: int = (_wave_count + bf.units.size()) % 10

	if has_wf and has_rad:
		if difficulty >= 1 and roll == 0 and bf.team_state[team]["credits"] >= 2000:
			return "kirov"
		if roll in [1, 2, 3] and bf.team_state[team]["credits"] >= 1250:
			return "prism_tank"
	if has_wf and roll in [4, 5, 6, 7]:
		return "tank"
	if has_bar:
		return "rocketeer" if (roll % 2 == 0) else "gi"
	return ""


func _find_ai_build_spot(bf: Node, b_type: String) -> Vector2i:
	var b_def: Dictionary = GameData.BUILDINGS[b_type]
	var b_size: Vector2i = b_def["size"]
	var anchor := Vector2i(42, 10)
	for b in bf.buildings.values():
		if b["team"] == team and b["type"] == "conyard":
			anchor = b["cell"]
			break

	# Spiral search around base anchor
	for radius in range(3, 12):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if absi(dx) != radius and absi(dy) != radius:
					continue
				var cand := anchor + Vector2i(dx, dy)
				if bf.can_place_building(team, b_type, cand, b_size):
					return cand
	return Vector2i(-1, -1)


func _launch_attack_wave(bf: Node) -> void:
	var attackers: Array[int] = []
	var min_group: int = [3, 4, 5][difficulty]
	for u in bf.units.values():
		if u["team"] == team and u["type"] not in ["miner", "mcv"]:
			attackers.append(int(u["id"]))

	if attackers.size() < min_group:
		return

	_wave_count += 1
	var target_pos := Vector2(9, 41)
	var enemy_team: int = 1 if team == 2 else 2

	# Find high-value enemy building or unit
	for b in bf.buildings.values():
		if b["team"] == enemy_team:
			target_pos = Vector2(b["cell"]) + Vector2(b["size"]) * 0.5
			break

	bf.execute_command({
		"cmd": "attack_move",
		"team": team,
		"unit_ids": attackers,
		"gx": target_pos.x,
		"gy": target_pos.y
	})
