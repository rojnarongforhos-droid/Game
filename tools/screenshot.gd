extends Node

func _ready() -> void:
	var bdir := OS.get_environment("BRAIN_DIR")
	var auth = get_node("/root/AuthManager")
	auth.logout()

	var main_node: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main_node)
	for _i in range(6):
		await get_tree().process_frame

	# 1. Capture Login Modal over Main Menu
	if bdir != "":
		get_viewport().get_texture().get_image().save_png(bdir + "/shot_login_menu.png")

	# 2. Test Admin Login & Persistence
	var login_res: Dictionary = auth.login("admin", "1234", true)
	assert(bool(login_res["ok"]), "Admin login must succeed")
	assert(auth.is_admin(), "Admin role must be active")
	main_node._handle_auth_result(login_res)
	for _i in range(5):
		await get_tree().process_frame
	if bdir != "":
		get_viewport().get_texture().get_image().save_png(bdir + "/shot_menu_3maps.png")

	var bf: Battlefield = main_node.get_node("Battlefield")
	var hud: RtsHud = main_node.get_node("CanvasLayer/RtsHud")
	main_node.menu_root.visible = false

	# 3. Capture Map 0 (Emerald River) + Admin Cheat Console active!
	await _setup_demo_scene(bf, hud, 0, Vector2(14.5, 36.5), true)
	if bdir != "":
		get_viewport().get_texture().get_image().save_png(bdir + "/shot_map1_emerald_admin.png")

	# 4. Capture Map 1 (Arctic Permafrost — center ice pass & snow pines)
	await _setup_demo_scene(bf, hud, 1, Vector2(21.0, 27.0), false)
	if bdir != "":
		get_viewport().get_texture().get_image().save_png(bdir + "/shot_map2_arctic.png")

	# 5. Capture Map 2 (Desert Oasis — central oasis lake, palms & purple gems)
	await _setup_demo_scene(bf, hud, 2, Vector2(23.5, 25.5), false)
	if bdir != "":
		get_viewport().get_texture().get_image().save_png(bdir + "/shot_map3_desert.png")

	print("ALL_MAPS_AUTH_ADMIN_OK")
	get_tree().quit()


func _setup_demo_scene(bf: Battlefield, hud: RtsHud, map_idx: int, cam_grid: Vector2, show_admin: bool) -> void:
	bf.start_battle(2026, 1, false, 1, 10000, map_idx)
	hud.visible = true
	bf.deploy_selected_mcv()
	bf.issue_player_command({"cmd": "admin_cheat", "sub": "toggle_reveal"})
	if show_admin:
		bf.issue_player_command({"cmd": "admin_cheat", "sub": "cash"})
		bf.issue_player_command({"cmd": "admin_cheat", "sub": "toggle_power"})
		bf.issue_player_command({"cmd": "admin_cheat", "sub": "toggle_god"})
		bf.team_state[1]["ready_building"] = "refinery"
		bf.execute_command({"cmd": "place_building", "team": 1, "b_type": "refinery", "gx": 12, "gy": 41})
		bf.team_state[1]["ready_building"] = "war_factory"
		bf.execute_command({"cmd": "place_building", "team": 1, "b_type": "war_factory", "gx": 8, "gy": 44})
		bf.issue_player_command({"cmd": "admin_cheat", "sub": "spawn_kirov"})
		hud._admin_bar.visible = true
		hud._admin_bar._refresh_toggles()
	else:
		hud._admin_bar.visible = false
		bf.spawn_unit("tank", 1, cam_grid + Vector2(-2.5, 2.5))
		bf.spawn_unit("prism_tank", 1, cam_grid + Vector2(-1.2, 3.2))
		bf.spawn_unit("tank", 2, cam_grid + Vector2(3.0, -2.0))
		bf.spawn_unit("kirov", 2, cam_grid + Vector2(2.2, -3.5))

	bf.focus_camera_on_grid(cam_grid, true)
	bf._cam_target_zoom = 1.15
	bf.cam.zoom = Vector2(1.15, 1.15)
	for _i in range(10):
		await get_tree().process_frame
