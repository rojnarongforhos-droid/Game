extends Node

func _ready() -> void:
	var main_node: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main_node)
	for _i in range(6):
		await get_tree().process_frame

	# 1. Capture Redesigned Main Menu with Audio Mixer open
	main_node._menu_audio_bar.visible = true
	main_node._menu_audio_bar.modulate.a = 1.0
	for _i in range(4):
		await get_tree().process_frame
	var menu_dir := OS.get_environment("BRAIN_DIR")
	if menu_dir != "":
		get_viewport().get_texture().get_image().save_png(menu_dir + "/ui_menu_screenshot.png")
	main_node._menu_audio_bar.visible = false

	# 2. Launch Battle & Capture Redesigned HUD + Audio Mixer
	get_node("/root/NetManager").start_singleplayer()
	for _i in range(10):
		await get_tree().process_frame

	var bf = main_node.get_node("Battlefield")
	bf.deploy_selected_mcv()
	bf.add_team_credits(1, 25000)
	var plan := [["power", Vector2i(12, 37)], ["refinery", Vector2i(12, 41)], ["barracks", Vector2i(5, 37)],
		["war_factory", Vector2i(8, 44)], ["radar", Vector2i(4, 41)], ["pillbox", Vector2i(13, 35)], ["prism_tower", Vector2i(15, 38)]]
	for p in plan:
		bf.team_state[1]["ready_building"] = p[0]
		bf.execute_command({"cmd": "place_building", "team": 1, "b_type": p[0], "gx": p[1].x, "gy": p[1].y})

	bf.issue_player_command({"cmd": "start_building", "b_type": "power"})
	bf._update_production(1, 2.4)

	var p1_ids: Array[int] = []
	var x := 14.5
	for u in ["gi", "rocketeer", "tank", "prism_tank", "mcv", "kirov"]:
		var uid: int = bf.spawn_unit(u, 1, Vector2(x, 43.8))
		p1_ids.append(uid)
		x += 1.5
	bf.selected_unit_ids = p1_ids.duplicate()

	bf.spawn_unit("tank", 2, Vector2(18.5, 39.2))
	bf.spawn_unit("kirov", 2, Vector2(19.5, 38.2))
	bf.execute_command({"cmd": "attack_move", "team": 1, "unit_ids": p1_ids, "gx": 19.0, "gy": 39.5})
	bf._update_fog_of_war()
	bf.focus_camera_on_grid(Vector2(13.2, 40.2), true)
	bf._cam_target_zoom = 1.22
	bf.cam.zoom = Vector2(1.22, 1.22)

	var hud = main_node.get_node("CanvasLayer/RtsHud")
	hud._audio_bar.visible = true
	hud._audio_bar.modulate.a = 1.0

	for _i in range(22):
		await get_tree().process_frame

	if menu_dir != "":
		get_viewport().get_texture().get_image().save_png(menu_dir + "/ui_hud_audio_screenshot.png")
	get_tree().quit()
