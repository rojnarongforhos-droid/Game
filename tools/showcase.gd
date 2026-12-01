extends Node

# Visual check of the Blender-rendered art: builds a base with every structure, lines up every unit
# for both teams and saves screenshots.
#   xvfb-run -a godot --rendering-driver opengl3 res://tools/showcase.tscn   (SHOT_DIR=/tmp/shots)

func _ready() -> void:
	var out := OS.get_environment("SHOT_DIR")
	if out == "":
		out = "/tmp/shots"
	DirAccess.make_dir_recursive_absolute(out)
	var auth = get_node_or_null("/root/AuthManager")
	var main_node: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main_node)
	for _i in range(6):
		await get_tree().process_frame
	if auth != null:
		var res: Dictionary = auth.login("admin", "1234", true)
		main_node._handle_auth_result(res)
		for _i in range(4):
			await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/menu.png")

	var bf: Battlefield = main_node.get_node("Battlefield")
	var hud: RtsHud = main_node.get_node("CanvasLayer/RtsHud")
	main_node.menu_root.visible = false
	hud.visible = true
	if hud.get("_admin_bar") != null:
		hud._admin_bar.visible = false

	for map_idx in [3, 0, 1, 2]:
		bf.start_battle(2026, 1, false, 1, 10000, map_idx)
		bf.deploy_selected_mcv()
		bf.issue_player_command({"cmd": "admin_cheat", "sub": "toggle_reveal"})
		var places := [["power", 13, 37], ["refinery", 13, 41], ["barracks", 5, 36], ["war_factory", 8, 45],
			["radar", 16, 38], ["pillbox", 16, 42], ["prism_tower", 17, 44]]
		for p in places:
			bf.team_state[1]["ready_building"] = p[0]
			bf.execute_command({"cmd": "place_building", "team": 1, "b_type": p[0], "gx": p[1], "gy": p[2]})
		var kinds := ["gi", "conscript", "rocketeer", "sniper", "seal", "desolator", "tank", "tank_destroyer",
			"prism_tank", "tesla_tank", "miner", "mcv"]
		var base := Vector2(18.5, 33.5)
		for i in range(kinds.size()):
			var g := base + Vector2(float(i % 6) * 1.3, float(i / 6) * 1.6)
			bf.spawn_unit(kinds[i], 1 if i % 2 == 0 else 2, g)
		bf.spawn_unit("kirov", 2, base + Vector2(2.0, -2.5))
		bf.spawn_unit("black_eagle", 1, base + Vector2(6.0, -1.5))
		bf.focus_camera_on_grid(Vector2(15.0, 38.0), true)
		bf._cam_target_zoom = 1.0
		bf.cam.zoom = Vector2(1.0, 1.0)
		for _i in range(40):
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(out + "/map%d_base.png" % map_idx)
		bf.focus_camera_on_grid(Vector2(24.5, 24.5), true)
		bf._cam_target_zoom = 0.6
		bf.cam.zoom = Vector2(0.6, 0.6)
		for _i in range(20):
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(out + "/map%d_overview.png" % map_idx)
	print("SHOWCASE_DONE")
	get_tree().quit()
