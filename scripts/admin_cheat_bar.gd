class_name AdminCheatBar
extends PanelContainer

var bf: Battlefield = null
var _toggle_btns: Dictionary = {}


func _init() -> void:
	custom_minimum_size = Vector2(360, 0)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.09, 0.06, 0.12, 0.97)
	st.border_color = Color(1.0, 0.36, 0.36, 0.95)
	st.set_border_width_all(2)
	st.set_corner_radius_all(10)
	st.shadow_color = Color(0, 0, 0, 0.65)
	st.shadow_size = 14
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 14
	st.content_margin_bottom = 14
	add_theme_stylebox_override("panel", st)


func _ready() -> void:
	_build_ui()


func toggle_open() -> void:
	if not AuthManager.is_admin():
		visible = false
		return
	visible = not visible
	if visible:
		_refresh_toggles()


func _make_btn(text_str: String, bg: Color, border: Color) -> Button:
	var b := Button.new()
	b.text = text_str
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 34)
	b.add_theme_font_size_override("font_size", 12)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(6)
	s.content_margin_left = 8
	s.content_margin_right = 8
	var h := s.duplicate()
	h.bg_color = bg.lightened(0.15)
	h.border_color = border.lightened(0.25)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", s)
	return b


func _build_ui() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)

	var title := Label.new()
	title.text = "แผงควบคุมแอดมิน (ADMIN CHEATS • F1)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.52, 0.52))
	hdr.add_child(title)

	var close_b := Button.new()
	close_b.text = "✕"
	close_b.custom_minimum_size = Vector2(28, 26)
	close_b.pressed.connect(func(): visible = false)
	hdr.add_child(close_b)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)

	# 1. +$50,000 Credits
	var b_cash := _make_btn("เสกเงิน +$50,000", Color(0.24, 0.20, 0.06), Color(1.0, 0.84, 0.24))
	b_cash.pressed.connect(func(): _exec_cheat("cash"))
	grid.add_child(b_cash)

	# 2. Heal All 100%
	var b_heal := _make_btn("ซ่อมฐาน/ยูนิตเต็ม 100%", Color(0.08, 0.24, 0.16), Color(0.32, 0.96, 0.58))
	b_heal.pressed.connect(func(): _exec_cheat("heal_all"))
	grid.add_child(b_heal)

	# 3. Toggle Infinite Power
	var b_pwr := _make_btn("ไฟไม่จำกัด: OFF", Color(0.12, 0.18, 0.28), Color(0.38, 0.78, 1.0))
	b_pwr.pressed.connect(func(): _exec_cheat("toggle_power"))
	grid.add_child(b_pwr)
	_toggle_btns["inf_power"] = b_pwr

	# 4. Toggle Instant Build
	var b_fast := _make_btn("สร้างเสร็จพริบตา: OFF", Color(0.12, 0.18, 0.28), Color(0.38, 0.78, 1.0))
	b_fast.pressed.connect(func(): _exec_cheat("toggle_fast_build"))
	grid.add_child(b_fast)
	_toggle_btns["fast_build"] = b_fast

	# 5. Toggle Full Map Reveal
	var b_fog := _make_btn("เปิดหมอกทั้งแมพ: OFF", Color(0.16, 0.14, 0.28), Color(0.68, 0.55, 1.0))
	b_fog.pressed.connect(func(): _exec_cheat("toggle_reveal"))
	grid.add_child(b_fog)
	_toggle_btns["reveal_map"] = b_fog

	# 6. Toggle God Mode
	var b_god := _make_btn("อมตะฝั่งเรา: OFF", Color(0.22, 0.12, 0.22), Color(0.95, 0.45, 0.95))
	b_god.pressed.connect(func(): _exec_cheat("toggle_god"))
	grid.add_child(b_god)
	_toggle_btns["god_mode"] = b_god

	# 7. Spawn Kirov x3
	var b_kirov := _make_btn("เสกฝูง Kirov x3!", Color(0.28, 0.10, 0.12), Color(1.0, 0.42, 0.38))
	b_kirov.pressed.connect(func(): _exec_cheat("spawn_kirov"))
	grid.add_child(b_kirov)

	# 8. Spawn Prism Tank x4
	var b_prism := _make_btn("เสกรถ Prism x4!", Color(0.08, 0.22, 0.28), Color(0.35, 0.95, 1.0))
	b_prism.pressed.connect(func(): _exec_cheat("spawn_prism"))
	grid.add_child(b_prism)

	# Full-width Instant Win button
	var b_win := _make_btn("ชนะศึกนี้ทันที (INSTANT VICTORY)", Color(0.32, 0.12, 0.12), Color(1.0, 0.80, 0.28))
	b_win.pressed.connect(func(): _exec_cheat("instant_win"))
	vb.add_child(b_win)


func _exec_cheat(action: String) -> void:
	if bf == null or not bf.active or not AuthManager.is_admin():
		return
	bf.issue_player_command({"cmd": "admin_cheat", "sub": action})
	_refresh_toggles()


func _refresh_toggles() -> void:
	if bf == null or not bf.team_state.has(bf.local_team):
		return
	var st: Dictionary = bf.team_state[bf.local_team]
	var labels := {
		"inf_power": "ไฟไม่จำกัด",
		"fast_build": "สร้างไวพริบตา",
		"reveal_map": "เปิดหมอกทั้งแมพ",
		"god_mode": "อมตะฝั่งเรา"
	}
	for k in labels.keys():
		var on: bool = bool(st.get(k, false))
		var btn: Button = _toggle_btns[k]
		btn.text = "%s: %s" % [labels[k], "ON ✓" if on else "OFF"]
		btn.modulate = Color(0.45, 1.0, 0.65) if on else Color.WHITE
