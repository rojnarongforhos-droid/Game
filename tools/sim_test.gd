extends Node

# Headless AI-vs-AI soak test: godot --headless res://tools/sim_test.tscn
func _ready() -> void:
	var main_node: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main_node)
	await get_tree().process_frame
	var bf: Battlefield = main_node.get_node("Battlefield")
	for map_id in range(MapCatalog.MAPS.size()):
		for diff in [1, 2]:
			var c1: String = GameData.COUNTRY_ORDER[(map_id * 2 + diff) % 6]
			var c2: String = GameData.COUNTRY_ORDER[(map_id * 2 + diff + 3) % 6]
			bf.start_battle(1234 + map_id, 1, true, diff, 5000, map_id, c1, c2)
			print("  %s vs %s" % [c1, c2])
			var ai1 := AICommander.new()
			var ai2 := AICommander.new()
			ai1.setup(1, diff)
			ai2.setup(2, diff)
			var ended := [false, false]
			var cb := func(v: bool): ended[0] = true; ended[1] = v
			bf.match_ended.connect(cb)
			var dt: float = 1.0 / 30.0
			var t: float = 0.0
			var t0: int = Time.get_ticks_msec()
			while t < 900.0 and not ended[0]:
				ai1.update(dt, bf)
				ai2.update(dt, bf)
				bf._process(dt)
				t += dt
				if int(t / dt) % int(120.0 / dt) == 0:
					print("  map%d d%d t=%3ds  $%d/$%d  bld %d/%d  units %d/%d" % [map_id, diff, int(t),
						bf.team_state[1]["credits"], bf.team_state[2]["credits"],
						_cnt(bf.buildings, 1), _cnt(bf.buildings, 2), _cnt(bf.units, 1), _cnt(bf.units, 2)])
					print("      ", _types(bf))
			bf.match_ended.disconnect(cb)
			print("MAP %d DIFF %d -> %s at t=%ds (real %dms)" % [map_id, diff, ("team1 wins" if ended[1] else "team2 wins") if ended[0] else "no winner", int(t), Time.get_ticks_msec() - t0])
	print("SIM_DONE")
	get_tree().quit()


func _types(bf) -> String:
	var out := {}
	for u in bf.units.values():
		var k: String = "%d:%s" % [u["team"], u["type"]]
		out[k] = out.get(k, 0) + 1
	return str(out)


func _cnt(d: Dictionary, team: int) -> int:
	var n := 0
	for v in d.values():
		if v["team"] == team:
			n += 1
	return n
