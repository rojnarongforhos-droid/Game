class_name Battlefield
extends Node2D

signal hud_notice(message: String, col: Color)
signal match_ended(victory: bool)
signal roster_changed

const MAP_W: int = 50
const MAP_H: int = 50
const SIDEBAR_WIDTH: float = 264.0

var active: bool = false
var is_multiplayer: bool = false
var local_team: int = 1
var current_map_id: int = 0
var anim_time: float = 0.0

var terrain_grid := PackedInt32Array() # 0=ground, 1=water, 2=bridge, 3=rock, 4=tree, 5=accent
var ore_grid := PackedInt32Array()
var ore_type_grid := PackedInt32Array() # 1=gold, 2=purple gems
var fog_grid := PackedInt32Array() # 0=unexplored, 1=explored, 2=visible
var occ_grid := PackedInt32Array() # -1 or building_id

var astar := AStarGrid2D.new()
var buildings: Dictionary = {}
var units: Dictionary = {}
var effects: Array = []
var team_state: Dictionary = {}

var _next_id: int = 1
var _fog_timer: float = 0.0
var _regrow_timer: float = 0.0
var _win_check_timer: float = 2.0
var _game_over_emitted: bool = false
var _last_click_msec: int = 0
var _last_clicked_unit: int = -1
var _ore_dirty: bool = true
var _ore_tex_timer: float = 0.0
var ore_origin := PackedInt32Array()
var _sim_tick: int = 0

var terrain_layer: TerrainLayer = null
var fog_layer: FogLayer = null
var top_layer: TopLayer = null

var ai_commander := AICommander.new()

# Player UI / Interaction state
var selected_unit_ids: Array[int] = []
var selected_building_id: int = -1
var placing_building_type: String = ""
var sell_mode: bool = false
var hover_cell := Vector2i(25, 25)

var is_dragging_box: bool = false
var drag_start_screen := Vector2.ZERO
var drag_start_world := Vector2.ZERO
var drag_curr_world := Vector2.ZERO
var _pan_dragging: bool = false
var _cam_target_pos := Vector2(0, 800)
var _cam_target_zoom: float = 0.98

@onready var cam: Camera2D = $Camera2D


func _ready() -> void:
	NetManager.remote_command_received.connect(_on_remote_command)
	terrain_layer = TerrainLayer.new()
	terrain_layer.show_behind_parent = true
	add_child(terrain_layer)
	fog_layer = FogLayer.new()
	add_child(fog_layer)
	top_layer = TopLayer.new()
	top_layer.bf = self
	add_child(top_layer)


func mark_ore_dirty() -> void:
	_ore_dirty = true


func start_battle(seed_val: int, my_team: int, mp_mode: bool, ai_diff: int = 1, start_credits: int = 5000, map_id: int = 0, my_country: String = "usa", enemy_country: String = "") -> void:
	local_team = my_team
	is_multiplayer = mp_mode
	current_map_id = clampi(map_id, 0, MapCatalog.MAPS.size() - 1)
	active = true
	_game_over_emitted = false
	_next_id = 1
	buildings.clear()
	units.clear()
	effects.clear()
	selected_unit_ids.clear()
	selected_building_id = -1
	placing_building_type = ""
	sell_mode = false

	if not GameData.COUNTRIES.has(my_country):
		my_country = "usa"
	if enemy_country == "" or not GameData.COUNTRIES.has(enemy_country):
		# Skirmish AI picks a different nation, deterministically from the match seed
		var pool: Array = GameData.COUNTRY_ORDER.filter(func(c): return c != my_country)
		enemy_country = str(pool[absi(seed_val) % pool.size()])
	for t in [1, 2]:
		team_state[t] = {
			"country": my_country if t == my_team else enemy_country,
			"credits": start_credits,
			"power_gen": 0,
			"power_use": 0,
			"building_prog_id": "",
			"building_prog_t": 0.0,
			"ready_building": "",
			"unit_queue": [],
			"unit_prog_t": 0.0,
			"inf_power": false,
			"fast_build": false,
			"reveal_map": false,
			"god_mode": false
		}

	_generate_map(seed_val)
	ore_origin = ore_grid.duplicate()
	_sim_tick = 0
	_spawn_starting_forces()
	_update_fog_of_war()
	if terrain_layer != null:
		terrain_layer.setup(self)
		fog_layer.setup(self)
	_ore_dirty = false

	if not is_multiplayer:
		var enemy_t: int = 2 if local_team == 1 else 1
		ai_commander.setup(enemy_t, ai_diff)

	var home_cell := Vector2(9, 41) if local_team == 1 else Vector2(41, 9)
	focus_camera_on_grid(home_cell, true)
	var m_name: String = str(MapCatalog.get_map_def(current_map_id)["name_th"])
	var my_c: Dictionary = GameData.COUNTRIES[my_country]
	var en_c: Dictionary = GameData.COUNTRIES[str(team_state[2 if local_team == 1 else 1]["country"])]
	if is_multiplayer:
		issue_player_command({"cmd": "set_country", "country": my_country})
	roster_changed.emit()
	hud_notice.emit("%s • สังกัด: %s  vs  %s • กด [D] กางฐานแม่!" % [m_name, my_c["name_th"], en_c["name_th"] if not is_multiplayer else "ศัตรู"], Color(0.4, 0.95, 1.0))


func _generate_map(seed_val: int) -> void:
	var total: int = MAP_W * MAP_H
	terrain_grid.resize(total)
	ore_grid.resize(total)
	ore_type_grid.resize(total)
	fog_grid.resize(total)
	occ_grid.resize(total)
	terrain_grid.fill(0)
	ore_grid.fill(0)
	ore_type_grid.fill(0)
	fog_grid.fill(0)
	occ_grid.fill(-1)

	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, MAP_W, MAP_H)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()

	MapCatalog.build_map(self, current_map_id, seed_val)


func _set_terrain(x: int, y: int, t: int) -> void:
	if x < 0 or y < 0 or x >= MAP_W or y >= MAP_H:
		return
	terrain_grid[y * MAP_W + x] = t
	astar.set_point_solid(Vector2i(x, y), t in [1, 3, 4])


func _paint_ore_patch(center: Vector2i, rad: int, amount: int, o_type: int) -> void:
	for dy in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			if dx * dx + dy * dy > rad * rad + 1:
				continue
			var cx: int = center.x + dx
			var cy: int = center.y + dy
			if cx >= 1 and cy >= 1 and cx < MAP_W - 1 and cy < MAP_H - 1:
				var idx: int = cy * MAP_W + cx
				if terrain_grid[idx] in [0, 5]:
					ore_grid[idx] = amount
					ore_type_grid[idx] = o_type


func _regrow_ore() -> void:
	# Ore fields slowly regrow toward their original richness and creep back into mined-out cells
	_sim_tick += 1
	var changed: bool = false
	for y in range(1, MAP_H - 1):
		for x in range(1, MAP_W - 1):
			var idx: int = y * MAP_W + x
			var origin: int = ore_origin[idx]
			if origin <= 0:
				continue
			var cur: int = ore_grid[idx]
			if cur > 0:
				if cur < origin:
					ore_grid[idx] = mini(origin, cur + 30)
					changed = true
			else:
				# Reseed from a rich neighbour (deterministic pseudo-random for lockstep multiplayer)
				var h: int = absi((x * 73856093) ^ (y * 19349663) ^ (_sim_tick * 83492791)) % 100
				if h < 18:
					for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						if ore_grid[(y + nb.y) * MAP_W + x + nb.x] > 160 and occ_grid[idx] == -1:
							ore_grid[idx] = 60
							changed = true
							break
	if changed:
		_ore_dirty = true


func _spawn_starting_forces() -> void:
	# Team 1 (Bottom-Left)
	var inf1: String = basic_infantry(1)
	var inf2: String = basic_infantry(2)
	var mcv1 := spawn_unit("mcv", 1, Vector2(9.5, 40.5))
	spawn_unit("tank", 1, Vector2(12.5, 39.5))
	spawn_unit(inf1, 1, Vector2(11.5, 42.5))
	spawn_unit(inf1, 1, Vector2(12.2, 41.6))
	spawn_unit("rocketeer", 1, Vector2(8.5, 38.5))

	# Team 2 (Top-Right)
	var mcv2 := spawn_unit("mcv", 2, Vector2(40.5, 9.5))
	spawn_unit("tank", 2, Vector2(37.5, 10.5))
	spawn_unit(inf2, 2, Vector2(38.5, 7.5))
	spawn_unit(inf2, 2, Vector2(37.8, 8.4))
	spawn_unit("rocketeer", 2, Vector2(41.5, 11.5))

	if local_team == 1:
		selected_unit_ids = [mcv1]
	else:
		selected_unit_ids = [mcv2]


func _process(delta: float) -> void:
	if not active:
		return

	anim_time += delta
	_handle_camera_keys(delta)
	_update_production(1, delta)
	_update_production(2, delta)
	UnitLogic.update_entities(self, delta)
	_update_fx(delta)

	if not is_multiplayer:
		ai_commander.update(delta, self)

	_fog_timer += delta
	if _fog_timer >= 0.2:
		_fog_timer = 0.0
		_update_fog_of_war()

	_regrow_timer += delta
	if _regrow_timer >= 5.0:
		_regrow_timer = 0.0
		_regrow_ore()

	_ore_tex_timer -= delta
	if _ore_dirty and _ore_tex_timer <= 0.0 and terrain_layer != null:
		_ore_tex_timer = 0.4
		_ore_dirty = false
		terrain_layer.refresh_ore(self)
	if fog_layer != null:
		fog_layer.tick(self, delta)
	if top_layer != null:
		top_layer.queue_redraw()

	_win_check_timer -= delta
	if _win_check_timer <= 0.0 and not _game_over_emitted:
		_win_check_timer = 1.5
		_check_victory_state()

	queue_redraw()


func _draw() -> void:
	if active:
		BattlefieldRenderer.draw_world(self)


func _update_fx(delta: float) -> void:
	for i in range(effects.size() - 1, -1, -1):
		effects[i]["ttl"] -= delta
		if effects[i]["ttl"] <= 0.0:
			effects.remove_at(i)


func spawn_explosion(screen_pos: Vector2, radius: float) -> void:
	effects.append({"kind": "explosion", "pos": screen_pos, "radius": radius, "ttl": 0.32, "max_ttl": 0.32})


func spawn_credit_popup(grid_pos: Vector2, amount: int) -> void:
	var sp: Vector2 = IsoUtils.grid_to_screen(grid_pos) + Vector2(0, -28.0)
	effects.append({"kind": "popup", "pos": sp, "text": "+$%d" % amount, "ttl": 1.15, "max_ttl": 1.15})


func _update_production(team: int, delta: float) -> void:
	var st: Dictionary = team_state[team]
	var speed_mult: float = 28.0 if bool(st.get("fast_build", false)) else (1.0 if is_team_powered(team) else 0.45)

	# Building construction progress
	if st["building_prog_id"] != "" and st["ready_building"] == "":
		if not team_has_building(team, "conyard"):
			st["credits"] = int(st["credits"]) + int(GameData.BUILDINGS[st["building_prog_id"]]["cost"])
			st["building_prog_id"] = ""
			st["building_prog_t"] = 0.0
		else:
			var b_def: Dictionary = GameData.BUILDINGS[st["building_prog_id"]]
			st["building_prog_t"] += delta * speed_mult
			if st["building_prog_t"] >= float(b_def["build_time"]):
				st["ready_building"] = st["building_prog_id"]
				st["building_prog_id"] = ""
				st["building_prog_t"] = 0.0
				if team == local_team:
					Sfx.play("ready")
					hud_notice.emit("สร้าง %s เสร็จแล้ว! คลิกเลือกแล้วนำไปวางบนพื้นที่สีเขียว" % b_def["name_th"], Color(0.3, 1.0, 0.55))

	# Unit queue progress
	var uq: Array = st["unit_queue"]
	if not uq.is_empty():
		var u_id: String = uq[0]
		var u_def: Dictionary = GameData.UNITS[u_id]
		var prod_b: String = u_def["producer"]
		if not team_has_building(team, prod_b):
			# Producer lost: refund everything that was queued for it
			for q_id in uq:
				st["credits"] = int(st["credits"]) + int(GameData.UNITS[q_id]["cost"])
			uq.clear()
			st["unit_prog_t"] = 0.0
			return
		st["unit_prog_t"] += delta * speed_mult
		if st["unit_prog_t"] >= float(u_def["build_time"]):
			st["unit_prog_t"] = 0.0
			uq.pop_front()
			var sp_pos: Vector2 = _find_producer_exit(team, prod_b)
			spawn_unit(u_id, team, sp_pos)
			if u_id == "kirov":
				Sfx.play("kirov", 2.0)
				hud_notice.emit("คำเตือน: บอลลูน Kirov เข้าสู่สนามรบแล้ว! (Kirov Reporting!)", Color(1.0, 0.45, 0.25))
			elif team == local_team:
				Sfx.play("ready", -3.0)


func issue_player_command(cmd: Dictionary) -> void:
	cmd["team"] = local_team
	execute_command(cmd)
	NetManager.send_game_command(cmd)


func _on_remote_command(cmd: Dictionary) -> void:
	execute_command(cmd)


func execute_command(cmd: Dictionary) -> void:
	var team: int = int(cmd.get("team", 1))
	var kind: String = str(cmd.get("cmd", ""))
	var st: Dictionary = team_state[team]

	match kind:
		"deploy_mcv":
			var uid: int = int(cmd.get("unit_id", -1))
			if units.has(uid) and units[uid]["team"] == team and units[uid]["type"] == "mcv":
				var u: Dictionary = units[uid]
				var origin := Vector2i(int(floor(u["pos"].x)) - 1, int(floor(u["pos"].y)) - 1)
				if _can_deploy_at(origin, Vector2i(3, 3)):
					selected_unit_ids.erase(uid)
					units.erase(uid)
					_create_building("conyard", team, origin)
					if team == local_team:
						Sfx.play("deploy")
						hud_notice.emit("กางฐานแม่สำเร็จ! สร้างโรงไฟฟ้าและโรงแร่จากแถบด้านขวาได้เลย", Color(0.35, 1.0, 0.55))
				elif team == local_team:
					Sfx.play("error")
					hud_notice.emit("พื้นที่แคบหรือติดสิ่งกีดขวาง! ขยับรถ MCV ไปที่โล่งก่อนกางฐาน", Color(1.0, 0.4, 0.35))

		"start_building":
			var b_type: String = str(cmd["b_type"])
			if st["building_prog_id"] == "" and st["ready_building"] == "" and can_afford_and_unlock_building(team, b_type):
				st["credits"] -= int(GameData.BUILDINGS[b_type]["cost"])
				st["building_prog_id"] = b_type
				st["building_prog_t"] = 0.0

		"cancel_building":
			if st["ready_building"] != "":
				var rb: String = st["ready_building"]
				st["credits"] += int(GameData.BUILDINGS[rb]["cost"])
				st["ready_building"] = ""
			elif st["building_prog_id"] != "":
				var pb: String = st["building_prog_id"]
				st["credits"] += int(GameData.BUILDINGS[pb]["cost"])
				st["building_prog_id"] = ""
				st["building_prog_t"] = 0.0

		"place_building":
			var b_type2: String = str(cmd["b_type"])
			var cell := Vector2i(int(cmd["gx"]), int(cmd["gy"]))
			var sz: Vector2i = GameData.BUILDINGS[b_type2]["size"]
			if st["ready_building"] == b_type2 and can_place_building(team, b_type2, cell, sz):
				st["ready_building"] = ""
				_create_building(b_type2, team, cell)
				if team == local_team:
					placing_building_type = ""
					Sfx.play("place")

		"queue_unit":
			var u_type: String = str(cmd["u_type"])
			if st["unit_queue"].size() < 9 and can_afford_and_unlock_unit(team, u_type):
				st["credits"] -= int(GameData.UNITS[u_type]["cost"])
				st["unit_queue"].append(u_type)

		"sell_building":
			var bid: int = int(cmd.get("building_id", -1))
			if buildings.has(bid) and buildings[bid]["team"] == team:
				var b_type3: String = buildings[bid]["type"]
				var refund: int = maxi(250, int(GameData.BUILDINGS[b_type3]["cost"]) / 2)
				st["credits"] += refund
				destroy_building(bid)
				if team == local_team:
					Sfx.play("cash")

		"move_units", "attack_move":
			var ids: Array = cmd.get("unit_ids", [])
			var dest := Vector2(float(cmd["gx"]), float(cmd["gy"]))
			var is_atk: bool = (kind == "attack_move")
			var n_ids: int = ids.size()
			var cols: int = maxi(1, int(ceil(sqrt(float(n_ids)))))
			for i in range(n_ids):
				var uid2: int = int(ids[i])
				if units.has(uid2) and units[uid2]["team"] == team:
					var u2: Dictionary = units[uid2]
					var spread := Vector2.ZERO
					if n_ids > 1:
						var fspace: float = 1.6 if bool(u2["flying"]) else 0.85
						spread = Vector2(float(i % cols) - float(cols - 1) * 0.5, float(int(i / cols)) - float(int((n_ids - 1) / cols)) * 0.5) * fspace
					u2["target_ref"] = {}
					u2["attack_move"] = is_atk
					if u2["type"] == "miner":
						var dest_cell := Vector2i(int(dest.x), int(dest.y))
						if _is_valid_cell(dest_cell) and ore_grid[dest_cell.y * MAP_W + dest_cell.x] > 0:
							u2["ore_cell"] = dest_cell
							u2["miner_state"] = "to_ore"
							assign_unit_path(u2, Vector2(dest_cell) + Vector2(0.5, 0.5))
						else:
							u2["miner_state"] = "moving"
							assign_unit_path(u2, dest + spread)
					else:
						assign_unit_path(u2, dest + spread)

		"attack_target":
			var ids2: Array = cmd.get("unit_ids", [])
			var t_kind: String = str(cmd["t_kind"])
			var t_id: int = int(cmd["t_id"])
			for uid3 in ids2:
				var id_int: int = int(uid3)
				if units.has(id_int) and units[id_int]["team"] == team:
					units[id_int]["target_ref"] = {"kind": t_kind, "id": t_id}
					units[id_int]["attack_move"] = false

		"admin_cheat":
			_execute_admin_cheat(team, str(cmd.get("sub", "")))

		"set_country":
			var c_id: String = str(cmd.get("country", "usa"))
			if GameData.COUNTRIES.has(c_id):
				st["country"] = c_id
				if team == local_team:
					roster_changed.emit()


func _execute_admin_cheat(team: int, sub: String) -> void:
	var st: Dictionary = team_state[team]
	var home := Vector2(12.5, 39.5) if team == 1 else Vector2(37.5, 10.5)
	for b in buildings.values():
		if b["team"] == team and b["type"] == "conyard":
			home = find_free_spawn_near(b["cell"], b["size"])
			break

	match sub:
		"cash":
			st["credits"] = int(st["credits"]) + 50000
			if team == local_team:
				Sfx.play("cash")
				spawn_credit_popup(home, 50000)
				hud_notice.emit("[ADMIN] เสกงบประมาณพิเศษ +$50,000 สำเร็จ!", Color(1.0, 0.88, 0.28))
		"heal_all":
			for b in buildings.values():
				if b["team"] == team:
					b["hp"] = b["max_hp"]
			for u in units.values():
				if u["team"] == team:
					u["hp"] = u["max_hp"]
			if team == local_team:
				Sfx.play("ready")
				hud_notice.emit("[ADMIN] ซ่อมแซมอาคารและยูนิตทั้งหมดเต็ม 100%!", Color(0.35, 1.0, 0.58))
		"toggle_power":
			st["inf_power"] = not bool(st.get("inf_power", false))
			_recalc_power(team)
			if team == local_team:
				Sfx.play("click")
				hud_notice.emit("[ADMIN] โหมดไฟไม่จำกัด: %s" % ("เปิด" if st["inf_power"] else "ปิด"), Color(0.45, 0.92, 1.0))
		"toggle_fast_build":
			st["fast_build"] = not bool(st.get("fast_build", false))
			if team == local_team:
				Sfx.play("click")
				hud_notice.emit("[ADMIN] โหมดสร้างเสร็จพริบตา: %s" % ("เปิด" if st["fast_build"] else "ปิด"), Color(0.45, 0.92, 1.0))
		"toggle_reveal":
			st["reveal_map"] = not bool(st.get("reveal_map", false))
			_update_fog_of_war()
			if team == local_team:
				Sfx.play("click")
				hud_notice.emit("[ADMIN] เปิดหมอกทั้งแผนที่: %s" % ("เปิด" if st["reveal_map"] else "ปิด"), Color(0.75, 0.65, 1.0))
		"toggle_god":
			st["god_mode"] = not bool(st.get("god_mode", false))
			if team == local_team:
				Sfx.play("ready", -1.0)
				hud_notice.emit("[ADMIN] โหมดอมตะ (God Mode): %s" % ("เปิด" if st["god_mode"] else "ปิด"), Color(1.0, 0.55, 0.95))
		"spawn_kirov":
			for i in range(3):
				spawn_unit("kirov", team, home + Vector2(i * 1.4 - 1.4, -i * 1.2))
			if team == local_team:
				Sfx.play("kirov", 2.0)
				hud_notice.emit("[ADMIN] เสกฝูงบิน Kirov Airship x3 เข้าสู่สนามรบ!", Color(1.0, 0.45, 0.35))
		"spawn_prism":
			for i in range(4):
				var sp_p: Vector2 = _find_nearest_walkable_cell(Vector2i(int(home.x) + (i % 2) * 2, int(home.y) + int(i / 2) * 2))
				spawn_unit("prism_tank", team, sp_p + Vector2(0.5, 0.5))
			if team == local_team:
				Sfx.play("prism")
				hud_notice.emit("[ADMIN] เสกกองพันรถยิงแสง Prism Tank x4 สำเร็จ!", Color(0.38, 0.95, 1.0))
		"instant_win":
			_game_over_emitted = true
			match_ended.emit(team == local_team)


func _create_building(b_type: String, team: int, cell: Vector2i) -> int:
	var b_def: Dictionary = GameData.BUILDINGS[b_type]
	var sz: Vector2i = b_def["size"]
	var bid: int = _next_id
	_next_id += 1

	buildings[bid] = {
		"id": bid,
		"type": b_type,
		"team": team,
		"cell": cell,
		"size": sz,
		"hp": int(b_def["hp"]),
		"max_hp": int(b_def["hp"]),
		"cooldown": 0.0
	}

	for dy in range(sz.y):
		for dx in range(sz.x):
			var cx: int = cell.x + dx
			var cy: int = cell.y + dy
			occ_grid[cy * MAP_W + cx] = bid
			astar.set_point_solid(Vector2i(cx, cy), true)

	_recalc_power(team)

	# RA2 Classic: Free Ore Miner comes with every Ore Refinery!
	if b_type == "refinery":
		var sp: Vector2 = find_free_spawn_near(cell, sz)
		spawn_unit("miner", team, sp)

	_update_fog_of_war()
	return bid


func destroy_building(bid: int) -> void:
	if not buildings.has(bid):
		return
	var b: Dictionary = buildings[bid]
	var cell: Vector2i = b["cell"]
	var sz: Vector2i = b["size"]
	var team: int = b["team"]

	for dy in range(sz.y):
		for dx in range(sz.x):
			var cx: int = cell.x + dx
			var cy: int = cell.y + dy
			var idx: int = cy * MAP_W + cx
			if occ_grid[idx] == bid:
				occ_grid[idx] = -1
			var t_val: int = terrain_grid[idx]
			astar.set_point_solid(Vector2i(cx, cy), t_val in [1, 3, 4])

	var center_sp: Vector2 = IsoUtils.grid_to_screen(Vector2(cell) + Vector2(sz) * 0.5)
	spawn_explosion(center_sp, 34.0)
	Sfx.play("explosion")
	if selected_building_id == bid:
		selected_building_id = -1
	buildings.erase(bid)
	_recalc_power(team)


func spawn_unit(u_type: String, team: int, pos: Vector2) -> int:
	var u_def: Dictionary = GameData.UNITS[u_type]
	var uid: int = _next_id
	_next_id += 1
	var init_ang: float = PI * 0.25 if team == 1 else PI * 1.25
	units[uid] = {
		"id": uid,
		"type": u_type,
		"team": team,
		"pos": pos,
		"facing": Vector2(cos(init_ang), sin(init_ang)),
		"heading": init_ang,
		"target_heading": init_ang,
		"walk_phase": 0.0,
		"shoot_timer": 0.0,
		"is_moving": false,
		"hp": float(u_def["hp"]),
		"max_hp": float(u_def["hp"]),
		"flying": bool(u_def["flying"]),
		"cooldown": 0.0,
		"path": [],
		"target_ref": {},
		"attack_move": false,
		"cargo": 0,
		"cargo_value": 0,
		"speed_cur": 0.0,
		"repath_t": 0.0,
		"miner_state": "idle"
	}
	return uid


func assign_unit_path(u: Dictionary, target_pos: Vector2) -> void:
	var clamped := Vector2(clampf(target_pos.x, 1.0, MAP_W - 1.5), clampf(target_pos.y, 1.0, MAP_H - 1.5))
	if bool(u["flying"]):
		u["path"] = [clamped]
		return
	var start_c := Vector2i(clampi(int(u["pos"].x), 0, MAP_W - 1), clampi(int(u["pos"].y), 0, MAP_H - 1))
	var end_c := Vector2i(clampi(int(clamped.x), 0, MAP_W - 1), clampi(int(clamped.y), 0, MAP_H - 1))
	if astar.is_point_solid(end_c):
		end_c = _find_nearest_walkable_cell(end_c)
	var id_path: Array[Vector2i] = astar.get_id_path(start_c, end_c)
	var raw: Array = []
	for i in range(1, id_path.size()):
		raw.append(Vector2(id_path[i]) + Vector2(0.5, 0.5))
	if raw.is_empty() and not astar.is_point_solid(end_c):
		raw.append(Vector2(end_c) + Vector2(0.5, 0.5))
	# Final waypoint: keep the sub-cell formation offset when the spot is walkable
	if not raw.is_empty() and end_c == Vector2i(int(clamped.x), int(clamped.y)):
		raw[raw.size() - 1] = clamped
	u["path"] = _smooth_path(u["pos"], raw)


# String-pulling: drop intermediate grid waypoints that have clear line of sight,
# so units drive in straight diagonal lines instead of zig-zagging cell by cell.
func _smooth_path(start: Vector2, pts: Array) -> Array:
	if pts.size() <= 2:
		return pts
	var out: Array = []
	var anchor: Vector2 = start
	var i: int = 0
	while i < pts.size():
		var far: int = i
		var j: int = i + 1
		while j < pts.size() and j <= i + 12:
			if _has_clear_line(anchor, pts[j]):
				far = j
			j += 1
		out.append(pts[far])
		anchor = pts[far]
		i = far + 1
	return out


func _has_clear_line(a: Vector2, b: Vector2) -> bool:
	var d: Vector2 = b - a
	var dist: float = d.length()
	if dist < 0.01:
		return true
	var steps: int = int(ceil(dist / 0.2))
	var perp: Vector2 = Vector2(-d.y, d.x) / dist * 0.32
	for s_i in range(1, steps + 1):
		var p: Vector2 = a + d * (float(s_i) / float(steps))
		for off in [Vector2.ZERO, perp, -perp]:
			var c := Vector2i(int(floor(p.x + off.x)), int(floor(p.y + off.y)))
			if not _is_valid_cell(c) or astar.is_point_solid(c):
				return false
	return true


func _find_nearest_walkable_cell(c: Vector2i) -> Vector2i:
	for r in range(1, 7):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var cand := c + Vector2i(dx, dy)
				if _is_valid_cell(cand) and not astar.is_point_solid(cand):
					return cand
	return c


func find_free_spawn_near(cell: Vector2i, sz: Vector2i) -> Vector2:
	for r in range(1, 5):
		for dy in range(-r, sz.y + r):
			for dx in range(-r, sz.x + r):
				var c := cell + Vector2i(dx, dy)
				if _is_valid_cell(c) and not astar.is_point_solid(c):
					return Vector2(c) + Vector2(0.5, 0.5)
	return Vector2(cell) + Vector2(sz) + Vector2(0.5, 0.5)


func _find_producer_exit(team: int, prod_type: String) -> Vector2:
	for b in buildings.values():
		if b["team"] == team and b["type"] == prod_type:
			return find_free_spawn_near(b["cell"], b["size"])
	return Vector2(10, 40) if team == 1 else Vector2(40, 10)


func _can_deploy_at(cell: Vector2i, sz: Vector2i) -> bool:
	for dy in range(sz.y):
		for dx in range(sz.x):
			var c := cell + Vector2i(dx, dy)
			if not _is_valid_cell(c):
				return false
			var idx: int = c.y * MAP_W + c.x
			if terrain_grid[idx] not in [0, 5] or occ_grid[idx] != -1:
				return false
	return true


func can_place_building(team: int, _b_type: String, cell: Vector2i, sz: Vector2i) -> bool:
	if not _can_deploy_at(cell, sz):
		return false
	# Check build proximity (within 10 tiles of any friendly building)
	var center := Vector2(cell) + Vector2(sz) * 0.5
	for b in buildings.values():
		if b["team"] == team:
			var bc := Vector2(b["cell"]) + Vector2(b["size"]) * 0.5
			if center.distance_to(bc) <= 11.0:
				return true
	return false


func _recalc_power(team: int) -> void:
	var gen: int = 9999 if bool(team_state[team].get("inf_power", false)) else 0
	var drain: int = 0
	for b in buildings.values():
		if b["team"] == team:
			var p: int = int(GameData.BUILDINGS[b["type"]]["power"])
			if p >= 0:
				gen += p
			else:
				drain += -p
	team_state[team]["power_gen"] = gen
	team_state[team]["power_use"] = drain


func is_team_powered(team: int) -> bool:
	return int(team_state[team]["power_gen"]) >= int(team_state[team]["power_use"])


func get_team_power_net(team: int) -> int:
	return int(team_state[team]["power_gen"]) - int(team_state[team]["power_use"])


func add_team_credits(team: int, amount: int) -> void:
	team_state[team]["credits"] = int(team_state[team]["credits"]) + amount


func team_has_building(team: int, b_type: String) -> bool:
	for b in buildings.values():
		if b["team"] == team and b["type"] == b_type:
			return true
	return false


func count_team_buildings(team: int, b_type: String) -> int:
	var n: int = 0
	for b in buildings.values():
		if b["team"] == team and b["type"] == b_type:
			n += 1
	return n


func count_team_units(team: int, u_type: String) -> int:
	var n: int = 0
	for u in units.values():
		if u["team"] == team and u["type"] == u_type:
			n += 1
	return n


func team_country(team: int) -> String:
	return str(team_state[team].get("country", "usa"))


func basic_infantry(team: int) -> String:
	return "conscript" if GameData.country_side(team_country(team)) == "soviet" else "gi"


func is_item_available(team: int, item_id: String) -> bool:
	return GameData.is_item_available(team_country(team), item_id)


func is_building_unlocked(team: int, b_type: String) -> bool:
	if not is_item_available(team, b_type):
		return false
	for req in GameData.BUILDINGS[b_type]["requires"]:
		if not team_has_building(team, req):
			return false
	return true


func is_unit_unlocked(team: int, u_type: String) -> bool:
	if not is_item_available(team, u_type):
		return false
	for req in GameData.UNITS[u_type]["requires"]:
		if not team_has_building(team, req):
			return false
	return true


func can_afford_and_unlock_building(team: int, b_type: String) -> bool:
	return is_building_unlocked(team, b_type) and int(team_state[team]["credits"]) >= int(GameData.BUILDINGS[b_type]["cost"])


func can_afford_and_unlock_unit(team: int, u_type: String) -> bool:
	return is_unit_unlocked(team, u_type) and int(team_state[team]["credits"]) >= int(GameData.UNITS[u_type]["cost"])


func _is_valid_cell(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < MAP_W and c.y < MAP_H


func is_walkable_pos(p: Vector2) -> bool:
	var c := Vector2i(int(p.x), int(p.y))
	return _is_valid_cell(c) and not astar.is_point_solid(c)


func _update_fog_of_war() -> void:
	if team_state.has(local_team) and bool(team_state[local_team].get("reveal_map", false)):
		fog_grid.fill(2)
		return

	for i in range(fog_grid.size()):
		if fog_grid[i] == 2:
			fog_grid[i] = 1

	# Radar Dome active + powered reveals tactical vision around enemy structures too? Keep authentic fog around own forces!
	for b in buildings.values():
		if b["team"] == local_team:
			var s: int = int(GameData.BUILDINGS[b["type"]]["sight"])
			var bc := Vector2(b["cell"]) + Vector2(b["size"]) * 0.5
			_reveal_circle(bc, s)

	for u in units.values():
		if u["team"] == local_team:
			var s2: int = int(GameData.UNITS[u["type"]]["sight"])
			_reveal_circle(u["pos"], s2)


func _reveal_circle(center: Vector2, radius: int) -> void:
	var r_sq: float = float(radius * radius)
	var min_x: int = maxi(0, int(center.x) - radius)
	var max_x: int = mini(MAP_W - 1, int(center.x) + radius)
	var min_y: int = maxi(0, int(center.y) - radius)
	var max_y: int = mini(MAP_H - 1, int(center.y) + radius)
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			if center.distance_squared_to(Vector2(x + 0.5, y + 0.5)) <= r_sq:
				fog_grid[y * MAP_W + x] = 2


func is_pos_visible(pos: Vector2) -> bool:
	var c := Vector2i(clampi(int(pos.x), 0, MAP_W - 1), clampi(int(pos.y), 0, MAP_H - 1))
	return fog_grid[c.y * MAP_W + c.x] == 2


func is_rect_explored(cell: Vector2i, sz: Vector2i) -> bool:
	for dy in range(sz.y):
		for dx in range(sz.x):
			var c := cell + Vector2i(dx, dy)
			if _is_valid_cell(c) and fog_grid[c.y * MAP_W + c.x] > 0:
				return true
	return false


func _check_victory_state() -> void:
	var t1_alive: bool = _team_has_vital_assets(1)
	var t2_alive: bool = _team_has_vital_assets(2)
	if not t1_alive or not t2_alive:
		_game_over_emitted = true
		var won: bool = (t1_alive and local_team == 1) or (t2_alive and local_team == 2)
		match_ended.emit(won)


func _team_has_vital_assets(team: int) -> bool:
	for b in buildings.values():
		if b["team"] == team:
			return true
	for u in units.values():
		if u["team"] == team:
			return true
	return false


# ---------------- Camera & RTS Input ----------------

func focus_camera_on_grid(grid_pos: Vector2, instant: bool = false) -> void:
	_cam_target_pos = IsoUtils.grid_to_screen(grid_pos)
	_clamp_camera()
	if instant and cam != null:
		cam.position = _cam_target_pos
		cam.zoom = Vector2(_cam_target_zoom, _cam_target_zoom)


func _handle_camera_keys(delta: float) -> void:
	var pan := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		pan.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		pan.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		pan.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or (Input.is_key_pressed(KEY_D) and not _selection_has_mcv()):
		pan.x += 1.0

	if pan.length_squared() > 0.0:
		_cam_target_pos += pan.normalized() * (640.0 / maxf(_cam_target_zoom, 0.4)) * delta
		_clamp_camera()

	if cam != null:
		var t_pos: float = 1.0 - exp(-14.0 * delta)
		var t_zm: float = 1.0 - exp(-12.0 * delta)
		cam.position = cam.position.lerp(_cam_target_pos, t_pos)
		var z: float = lerpf(cam.zoom.x, _cam_target_zoom, t_zm)
		cam.zoom = Vector2(z, z)


func _clamp_camera() -> void:
	var top := IsoUtils.grid_to_screen(Vector2(0, 0))
	var bot := IsoUtils.grid_to_screen(Vector2(MAP_W, MAP_H))
	var left := IsoUtils.grid_to_screen(Vector2(0, MAP_H))
	var right := IsoUtils.grid_to_screen(Vector2(MAP_W, 0))
	_cam_target_pos.x = clampf(_cam_target_pos.x, left.x - 100.0, right.x + 240.0)
	_cam_target_pos.y = clampf(_cam_target_pos.y, top.y - 100.0, bot.y + 100.0)


func _selection_has_mcv() -> bool:
	for uid in selected_unit_ids:
		if units.has(uid) and units[uid]["type"] == "mcv":
			return true
	return false


func deploy_selected_mcv() -> void:
	for uid in selected_unit_ids.duplicate():
		if units.has(uid) and units[uid]["team"] == local_team and units[uid]["type"] == "mcv":
			issue_player_command({"cmd": "deploy_mcv", "unit_id": uid})
			return


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return

	var vp_size: Vector2 = get_viewport_rect().size
	if event is InputEventMouse and event.position.x >= vp_size.x - SIDEBAR_WIDTH:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_D:
			deploy_selected_mcv()
		elif event.keycode == KEY_SPACE:
			var home := Vector2(9, 41) if local_team == 1 else Vector2(41, 9)
			focus_camera_on_grid(home, false)
		elif event.keycode == KEY_ESCAPE:
			placing_building_type = ""
			sell_mode = false

	if event is InputEventMouseMotion:
		var world_pt: Vector2 = get_global_mouse_position()
		hover_cell = IsoUtils.screen_to_cell(world_pt)
		if is_dragging_box:
			drag_curr_world = world_pt
		if _pan_dragging:
			_cam_target_pos -= event.relative / maxf(cam.zoom.x, 0.35)
			_clamp_camera()
			cam.position = _cam_target_pos

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var world_pt2: Vector2 = get_global_mouse_position()

		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_cam_target_zoom = clampf(_cam_target_zoom * 1.13, 0.55, 1.68)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_cam_target_zoom = clampf(_cam_target_zoom / 1.13, 0.55, 1.68)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_pan_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_on_left_mouse_down(mb.position, world_pt2)
			else:
				_on_left_mouse_up(mb.position, world_pt2)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_on_right_click(world_pt2)


func _on_left_mouse_down(screen_pt: Vector2, world_pt: Vector2) -> void:
	if placing_building_type != "":
		var sz: Vector2i = GameData.BUILDINGS[placing_building_type]["size"]
		var cell := IsoUtils.screen_to_cell(world_pt)
		if can_place_building(local_team, placing_building_type, cell, sz):
			issue_player_command({
				"cmd": "place_building",
				"b_type": placing_building_type,
				"gx": cell.x,
				"gy": cell.y
			})
		else:
			Sfx.play("error")
			hud_notice.emit("วางตรงนี้ไม่ได้! ต้องเป็นพื้นหญ้าโล่งและอยู่ใกล้ฐานเดิม", Color(1.0, 0.4, 0.35))
		return

	if sell_mode:
		var hit_b: int = _pick_building_at(world_pt, local_team)
		if hit_b != -1:
			issue_player_command({"cmd": "sell_building", "building_id": hit_b})
			sell_mode = false
		return

	is_dragging_box = true
	drag_start_screen = screen_pt
	drag_start_world = world_pt
	drag_curr_world = world_pt


func _on_left_mouse_up(screen_pt: Vector2, world_pt: Vector2) -> void:
	if not is_dragging_box:
		return
	is_dragging_box = false

	if screen_pt.distance_to(drag_start_screen) > 10.0:
		var box := Rect2(drag_start_world, world_pt - drag_start_world).abs()
		selected_unit_ids.clear()
		selected_building_id = -1
		for u in units.values():
			if u["team"] == local_team:
				var sp: Vector2 = IsoUtils.grid_to_screen(u["pos"])
				var check_pt: Vector2 = sp + (Vector2(0, -54.0) if bool(u["flying"]) else Vector2.ZERO)
				if box.has_point(check_pt):
					selected_unit_ids.append(int(u["id"]))
		if not selected_unit_ids.is_empty():
			Sfx.play("click", -4.0)
	else:
		_single_click_select(world_pt)


func _single_click_select(world_pt: Vector2) -> void:
	var uid: int = _pick_unit_at(world_pt, local_team)
	var now_ms: int = Time.get_ticks_msec()
	if uid != -1:
		selected_building_id = -1
		if uid == _last_clicked_unit and (now_ms - _last_click_msec) < 380:
			var u: Dictionary = units[uid]
			if u["type"] == "mcv":
				issue_player_command({"cmd": "deploy_mcv", "unit_id": uid})
				return
			# Select all visible units of same type!
			selected_unit_ids.clear()
			for other in units.values():
				if other["team"] == local_team and other["type"] == u["type"]:
					selected_unit_ids.append(int(other["id"]))
		else:
			selected_unit_ids = [uid]
		_last_clicked_unit = uid
		_last_click_msec = now_ms
		Sfx.play("click", -4.0)
		return

	var bid: int = _pick_building_at(world_pt, local_team)
	selected_unit_ids.clear()
	selected_building_id = bid
	if bid != -1:
		Sfx.play("click", -4.0)


func _on_right_click(world_pt: Vector2) -> void:
	if placing_building_type != "" or sell_mode:
		placing_building_type = ""
		sell_mode = false
		return

	if selected_unit_ids.is_empty():
		return

	var enemy_team: int = 2 if local_team == 1 else 1
	var e_uid: int = _pick_unit_at(world_pt, enemy_team)
	if e_uid != -1 and is_pos_visible(units[e_uid]["pos"]):
		effects.append({"kind": "ring", "pos": world_pt, "color": Color(1.0, 0.25, 0.25), "ttl": 0.35, "max_ttl": 0.35})
		issue_player_command({"cmd": "attack_target", "unit_ids": selected_unit_ids.duplicate(), "t_kind": "u", "t_id": e_uid})
		Sfx.play("click", -2.0)
		return

	var e_bid: int = _pick_building_at(world_pt, enemy_team)
	if e_bid != -1 and is_rect_explored(buildings[e_bid]["cell"], buildings[e_bid]["size"]):
		effects.append({"kind": "ring", "pos": world_pt, "color": Color(1.0, 0.25, 0.25), "ttl": 0.35, "max_ttl": 0.35})
		issue_player_command({"cmd": "attack_target", "unit_ids": selected_unit_ids.duplicate(), "t_kind": "b", "t_id": e_bid})
		Sfx.play("click", -2.0)
		return

	var dest_grid: Vector2 = IsoUtils.screen_to_grid(world_pt)
	effects.append({"kind": "ring", "pos": world_pt, "color": Color(0.25, 1.0, 0.45), "ttl": 0.35, "max_ttl": 0.35})
	var atk_mod: bool = Input.is_key_pressed(KEY_CTRL)
	issue_player_command({
		"cmd": "attack_move" if atk_mod else "move_units",
		"unit_ids": selected_unit_ids.duplicate(),
		"gx": dest_grid.x,
		"gy": dest_grid.y
	})
	Sfx.play("click", -4.0)


func _pick_unit_at(world_pt: Vector2, filter_team: int) -> int:
	var best_id: int = -1
	var best_d: float = 22.0
	for u in units.values():
		if u["team"] != filter_team:
			continue
		var sp: Vector2 = IsoUtils.grid_to_screen(u["pos"]) + (Vector2(0, -54.0) if bool(u["flying"]) else Vector2(0, -4.0))
		var d: float = world_pt.distance_to(sp)
		if d < best_d:
			best_d = d
			best_id = int(u["id"])
	return best_id


func _pick_building_at(world_pt: Vector2, filter_team: int) -> int:
	var c := IsoUtils.screen_to_cell(world_pt)
	if _is_valid_cell(c):
		var bid: int = occ_grid[c.y * MAP_W + c.x]
		if bid != -1 and buildings.has(bid) and buildings[bid]["team"] == filter_team:
			return bid
	return -1
