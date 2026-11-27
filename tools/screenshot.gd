extends Node

func _ready() -> void:
	var main_node: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main_node)
	await get_tree().process_frame
	get_node("/root/NetManager").start_singleplayer()
	await get_tree().process_frame
	var bf = main_node.get_node("Battlefield")
	bf.deploy_selected_mcv()
	bf.add_team_credits(1, 30000)
	var plan := [["power", Vector2i(12, 37)], ["refinery", Vector2i(12, 41)], ["barracks", Vector2i(5, 37)],
		["war_factory", Vector2i(8, 44)], ["radar", Vector2i(4, 41)], ["pillbox", Vector2i(13, 35)], ["prism_tower", Vector2i(15, 38)]]
	for p in plan:
		bf.team_state[1]["ready_building"] = p[0]
		bf.execute_command({"cmd": "place_building", "team": 1, "b_type": p[0], "gx": p[1].x, "gy": p[1].y})

	var p1_ids: Array[int] = []
	var x := 14.5
	for u in ["gi", "rocketeer", "tank", "prism_tank", "mcv", "kirov"]:
		var uid: int = bf.spawn_unit(u, 1, Vector2(x, 43.8))
		p1_ids.append(uid)
		x += 1.5

	# Spawn enemy strike force so units turn, walk, and fire in live action!
	bf.spawn_unit("tank", 2, Vector2(18.5, 39.2))
	bf.spawn_unit("prism_tank", 2, Vector2(20.0, 40.5))
	bf.spawn_unit("gi", 2, Vector2(17.5, 40.8))
	bf.spawn_unit("kirov", 2, Vector2(19.5, 38.2))

	bf.execute_command({"cmd": "attack_move", "team": 1, "unit_ids": p1_ids, "gx": 19.0, "gy": 39.5})
	bf._update_fog_of_war()
	bf.focus_camera_on_grid(Vector2(13.2, 40.2))
	bf.cam.zoom = Vector2(1.22, 1.22)

	for _i in range(22):
		await get_tree().process_frame

	var img := get_viewport().get_texture().get_image()
	img.save_png(OS.get_environment("SHOT_PATH"))
	get_tree().quit()
