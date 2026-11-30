extends Node

@onready var battlefield: Battlefield = $Battlefield
@onready var hud: RtsHud = $CanvasLayer/RtsHud
@onready var menu_root: Control = $CanvasLayer/MenuOverlay
@onready var result_root: Control = $CanvasLayer/ResultOverlay

var selected_map_id: int = 0
var ai_difficulty: int = 1
var start_credits_opt: int = 5000
var selected_country: String = "usa"
var _country_desc_lbl: Label

var _mp_status_lbl: Label
var _room_input: LineEdit
var _hosted_code_lbl: Label
var _menu_audio_bar: AudioBar
var _help_modal: PanelContainer
var _login_modal: PanelContainer
var _login_user_in: LineEdit
var _login_pass_in: LineEdit
var _login_name_in: LineEdit
var _login_remember_chk: CheckBox
var _login_msg_lbl: Label
var _profile_lbl: Label
var _auth_action_btn: Button
var _map_desc_lbl: Label
var _result_title: Label
var _result_sub: Label


class TacticalBackdrop extends Control:
	var t: float = 0.0
	func _process(delta: float) -> void:
		if is_visible_in_tree():
			t += delta
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.09), true)
		var step: float = 48.0
		var off: float = fmod(t * 12.0, step)
		var grid_c := Color(0.12, 0.24, 0.38, 0.22)
		var x: float = -step + off
		while x < size.x + step:
			draw_line(Vector2(x, 0), Vector2(x - 120.0, size.y), grid_c, 1.0)
			x += step
		var y: float = 0.0
		while y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y), grid_c, 1.0)
			y += step

		var c: Vector2 = size * 0.5
		for r in [160.0, 280.0, 410.0]:
			draw_arc(c, r, 0, TAU, 48, Color(0.20, 0.45, 0.68, 0.16), 1.2)
		var ang: float = t * 0.85
		draw_line(c, c + Vector2(cos(ang), sin(ang)) * 420.0, Color(0.28, 0.92, 0.65, 0.20), 2.0)


func _ready() -> void:
	_load_saved_prefs()
	hud.setup_hud(battlefield)
	hud.visible = false
	hud.exit_to_menu_requested.connect(_return_to_menu)
	battlefield.match_ended.connect(_on_match_ended)

	NetManager.status_changed.connect(_on_net_status)
	NetManager.match_started.connect(_on_match_started)
	NetManager.peer_disconnected_notice.connect(_on_peer_disconnected)
	AuthManager.auth_changed.connect(_refresh_auth_ui)

	_build_main_menu()
	_build_result_overlay()
	result_root.visible = false
	menu_root.visible = true
	_refresh_auth_ui()


func _load_saved_prefs() -> void:
	if AuthManager.is_logged_in():
		var p: Dictionary = AuthManager.get_profile()
		selected_map_id = clampi(int(p.get("last_map", 0)), 0, 2)
		ai_difficulty = clampi(int(p.get("last_diff", 1)), 0, 2)
		start_credits_opt = int(p.get("last_credits", 5000))
		if start_credits_opt not in [5000, 10000, 20000]:
			start_credits_opt = 5000
	NetManager.selected_map_id = selected_map_id


func _make_box_style(bg: Color, border: Color, radius: int = 10, border_w: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	return s


func _style_btn(btn: Button, bg: Color, border: Color, radius: int = 7) -> void:
	var n := _make_box_style(bg, border, radius, 1)
	n.content_margin_left = 10
	n.content_margin_right = 10
	n.content_margin_top = 5
	n.content_margin_bottom = 5
	var h := _make_box_style(bg.lightened(0.14), border.lightened(0.28), radius, 1)
	h.content_margin_left = 10
	h.content_margin_right = 10
	h.content_margin_top = 5
	h.content_margin_bottom = 5
	var p := _make_box_style(bg.darkened(0.15), Color(1.0, 0.86, 0.30), radius, 2)
	p.content_margin_left = 10
	p.content_margin_right = 10
	p.content_margin_top = 5
	p.content_margin_bottom = 5
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _build_main_menu() -> void:
	for c in menu_root.get_children():
		c.queue_free()

	var backdrop := TacticalBackdrop.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_root.add_child(center)

	var shell := PanelContainer.new()
	shell.custom_minimum_size = Vector2(960, 640)
	var sh_style := _make_box_style(Color(0.06, 0.09, 0.14, 0.96), Color(0.88, 0.68, 0.22, 0.92), 12, 2)
	sh_style.shadow_color = Color(0, 0, 0, 0.6)
	sh_style.shadow_size = 18
	sh_style.content_margin_left = 24
	sh_style.content_margin_right = 24
	sh_style.content_margin_top = 18
	sh_style.content_margin_bottom = 18
	shell.add_theme_stylebox_override("panel", sh_style)
	center.add_child(shell)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 12)
	shell.add_child(main_v)

	# 1. Top Command & Account Bar
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	main_v.add_child(hdr)

	var logo := TextureRect.new()
	if ResourceLoader.exists("res://icon.svg"):
		logo.texture = load("res://icon.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(46, 46)
	hdr.add_child(logo)

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_theme_constant_override("separation", 1)
	hdr.add_child(title_v)

	var title := Label.new()
	title.text = "RED HORIZON : TACTICAL COMMAND"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.26))
	title_v.add_child(title)

	_profile_lbl = Label.new()
	_profile_lbl.text = "สถานะบัญชี: ยังไม่ได้เข้าสู่ระบบ"
	_profile_lbl.add_theme_font_size_override("font_size", 13)
	_profile_lbl.clip_text = true
	_profile_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_profile_lbl.custom_minimum_size = Vector2(420, 0)
	_profile_lbl.add_theme_color_override("font_color", Color(0.55, 0.92, 0.78))
	title_v.add_child(_profile_lbl)

	_auth_action_btn = Button.new()
	_auth_action_btn.text = "เข้าสู่ระบบ / สลับบัญชี"
	_auth_action_btn.custom_minimum_size = Vector2(146, 36)
	_style_btn(_auth_action_btn, Color(0.24, 0.14, 0.24), Color(0.92, 0.52, 0.95))
	_auth_action_btn.pressed.connect(func():
		Sfx.play("click")
		if AuthManager.is_logged_in():
			AuthManager.logout()
		_login_modal.visible = true
	)
	hdr.add_child(_auth_action_btn)

	var help_btn := Button.new()
	help_btn.text = "ปุ่มลัด"
	help_btn.custom_minimum_size = Vector2(84, 36)
	_style_btn(help_btn, Color(0.10, 0.16, 0.24), Color(0.35, 0.58, 0.82))
	help_btn.pressed.connect(func():
		Sfx.play("click")
		_help_modal.visible = not _help_modal.visible
	)
	hdr.add_child(help_btn)

	var snd_btn := Button.new()
	snd_btn.text = "แถบเสียง"
	snd_btn.custom_minimum_size = Vector2(98, 36)
	_style_btn(snd_btn, Color(0.14, 0.24, 0.34), Color(0.42, 0.82, 1.0))
	snd_btn.pressed.connect(func():
		Sfx.play("click")
		_menu_audio_bar.toggle_open()
	)
	hdr.add_child(snd_btn)

	# 2. Visual 3-Map Selector Strip
	var map_sec := PanelContainer.new()
	var ms_st := _make_box_style(Color(0.04, 0.07, 0.11, 0.95), Color(0.26, 0.44, 0.64), 10, 1)
	ms_st.content_margin_left = 14
	ms_st.content_margin_right = 14
	ms_st.content_margin_top = 10
	ms_st.content_margin_bottom = 10
	map_sec.add_theme_stylebox_override("panel", ms_st)
	main_v.add_child(map_sec)

	var map_v := VBoxContainer.new()
	map_v.add_theme_constant_override("separation", 6)
	map_sec.add_child(map_v)

	var map_hdr := HBoxContainer.new()
	map_v.add_child(map_hdr)

	var map_title := Label.new()
	map_title.text = "เลือกสมรภูมิรบ (SELECT BATTLEFIELD MAP):"
	map_title.add_theme_font_size_override("font_size", 14)
	map_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30))
	map_hdr.add_child(map_title)

	_map_desc_lbl = Label.new()
	_map_desc_lbl.clip_text = true
	_map_desc_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_map_desc_lbl.custom_minimum_size = Vector2(200, 0)
	_map_desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_map_desc_lbl.add_theme_font_size_override("font_size", 12)
	_map_desc_lbl.add_theme_color_override("font_color", Color(0.72, 0.88, 1.0))
	map_hdr.add_child(_map_desc_lbl)

	var map_cards_row := HBoxContainer.new()
	map_cards_row.add_theme_constant_override("separation", 12)
	map_v.add_child(map_cards_row)

	var map_panels: Array[PanelContainer] = []
	for i in range(MapCatalog.MAPS.size()):
		var m_idx: int = i
		var mdef: Dictionary = MapCatalog.MAPS[m_idx]
		var mp := PanelContainer.new()
		mp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mp.custom_minimum_size = Vector2(0, 128)
		map_cards_row.add_child(mp)
		map_panels.append(mp)

		var mv := VBoxContainer.new()
		mv.add_theme_constant_override("separation", 4)
		mp.add_child(mv)

		var thumb := TextureRect.new()
		if ResourceLoader.exists(str(mdef["thumb"])):
			thumb.texture = load(str(mdef["thumb"]))
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumb.custom_minimum_size = Vector2(0, 92)
		thumb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mv.add_child(thumb)

		var mlbl := Label.new()
		mlbl.text = str(mdef["name_th"])
		mlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mlbl.add_theme_font_size_override("font_size", 13)
		mv.add_child(mlbl)

		var mbtn := Button.new()
		mbtn.flat = true
		mbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mbtn.pressed.connect(func():
			selected_map_id = m_idx
			NetManager.selected_map_id = selected_map_id
			AuthManager.save_preferences(selected_map_id, ai_difficulty, start_credits_opt)
			Sfx.play("click")
			_refresh_map_cards(map_panels)
		)
		mp.add_child(mbtn)

	_refresh_map_cards(map_panels)

	# 2b. Country / Nation selection (RA2 style: each nation has its own special unit)
	var c_hdr := HBoxContainer.new()
	c_hdr.add_theme_constant_override("separation", 10)
	main_v.add_child(c_hdr)
	var c_title := Label.new()
	c_title.text = "เลือกประเทศ (สังกัดกองทัพ)"
	c_title.add_theme_font_size_override("font_size", 14)
	c_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30))
	c_hdr.add_child(c_title)
	_country_desc_lbl = Label.new()
	_country_desc_lbl.clip_text = true
	_country_desc_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_country_desc_lbl.custom_minimum_size = Vector2(200, 0)
	_country_desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_country_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_country_desc_lbl.add_theme_font_size_override("font_size", 12)
	_country_desc_lbl.add_theme_color_override("font_color", Color(0.72, 0.88, 1.0))
	c_hdr.add_child(_country_desc_lbl)

	var c_row := HBoxContainer.new()
	c_row.add_theme_constant_override("separation", 8)
	main_v.add_child(c_row)
	var c_btns: Array[Button] = []
	for c_id in GameData.COUNTRY_ORDER:
		var cid: String = c_id
		var cdef: Dictionary = GameData.COUNTRIES[cid]
		var cb := Button.new()
		cb.text = "      " + str(cdef["name_th"])
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 34)
		cb.add_theme_font_size_override("font_size", 13)
		cb.tooltip_text = "%s (%s)\n%s" % [cdef["name_th"], "ฝ่ายพันธมิตร" if cdef["side"] == "allies" else "ฝ่ายโซเวียต", cdef["desc"]]
		var fl := FlagIcon.new()
		fl.country = cid
		fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fl.position = Vector2(8, 10)
		fl.size = Vector2(22, 14)
		cb.add_child(fl)
		cb.pressed.connect(func():
			selected_country = cid
			Sfx.play("click")
			_refresh_pill_group(c_btns, GameData.COUNTRY_ORDER.find(cid))
			_refresh_country_desc()
		)
		c_row.add_child(cb)
		c_btns.append(cb)
	_refresh_pill_group(c_btns, GameData.COUNTRY_ORDER.find(selected_country))
	_refresh_country_desc()

	# 3. Two Main Command Decks (Singleplayer & Multiplayer)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_v.add_child(cols)

	# -------- Left Card: Singleplayer Skirmish --------
	var sp_box := _make_deck_card(cols, "ยุทธการเล่นคนเดียว (SKIRMISH VS AI)", Color(0.28, 0.88, 0.58))

	var diff_lbl := Label.new()
	diff_lbl.text = "ระดับความเก่งของ AI ข้าศึก:"
	diff_lbl.add_theme_font_size_override("font_size", 13)
	diff_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0))
	sp_box.add_child(diff_lbl)

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 8)
	sp_box.add_child(diff_row)

	var diff_names := ["ง่าย (ฝึกซ้อม)", "ปานกลาง", "ยาก (ดุเดือด)"]
	var diff_btns: Array[Button] = []
	for i in range(3):
		var idx: int = i
		var db := Button.new()
		db.text = diff_names[idx]
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.custom_minimum_size = Vector2(0, 34)
		db.pressed.connect(func():
			ai_difficulty = idx
			AuthManager.save_preferences(selected_map_id, ai_difficulty, start_credits_opt)
			Sfx.play("click")
			_refresh_pill_group(diff_btns, ai_difficulty)
		)
		diff_row.add_child(db)
		diff_btns.append(db)
	_refresh_pill_group(diff_btns, ai_difficulty)

	var cred_lbl := Label.new()
	cred_lbl.text = "งบประมาณเริ่มต้น (Starting Credits):"
	cred_lbl.add_theme_font_size_override("font_size", 13)
	cred_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0))
	sp_box.add_child(cred_lbl)

	var cred_row := HBoxContainer.new()
	cred_row.add_theme_constant_override("separation", 8)
	sp_box.add_child(cred_row)

	var cred_vals := [5000, 10000, 20000]
	var cred_btns: Array[Button] = []
	for i in range(3):
		var c_idx: int = i
		var cb := Button.new()
		cb.text = "$ %d" % cred_vals[c_idx]
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 34)
		cb.pressed.connect(func():
			start_credits_opt = cred_vals[c_idx]
			AuthManager.save_preferences(selected_map_id, ai_difficulty, start_credits_opt)
			Sfx.play("click")
			_refresh_pill_group(cred_btns, c_idx)
		)
		cred_row.add_child(cb)
		cred_btns.append(cb)
	_refresh_pill_group(cred_btns, cred_vals.find(start_credits_opt))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp_box.add_child(spacer)

	var start_sp_btn := Button.new()
	start_sp_btn.text = "เริ่มยุทธการทันที (LAUNCH BATTLE)"
	start_sp_btn.custom_minimum_size = Vector2(0, 48)
	start_sp_btn.add_theme_font_size_override("font_size", 16)
	_style_btn(start_sp_btn, Color(0.12, 0.42, 0.24), Color(0.38, 1.0, 0.62), 8)
	start_sp_btn.pressed.connect(func():
		if not _require_login_gate():
			return
		NetManager.selected_map_id = selected_map_id
		Sfx.play("deploy")
		NetManager.start_singleplayer()
	)
	sp_box.add_child(start_sp_btn)

	# -------- Right Card: Multiplayer 1v1 --------
	var mp_sub := "รหัสห้อง 6 หลัก (Web P2P)" if NetManager.is_web_runtime() else "LAN / IP หรือรหัสห้องบนเว็บ"
	var mp_box := _make_deck_card(cols, "ออนไลน์ 1v1 (%s)" % mp_sub, Color(0.38, 0.82, 1.0))

	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 8)
	mp_box.add_child(host_row)

	var host_btn := Button.new()
	host_btn.text = "สร้างห้อง (Host)"
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.custom_minimum_size = Vector2(0, 38)
	_style_btn(host_btn, Color(0.14, 0.26, 0.42), Color(0.42, 0.78, 1.0))
	host_btn.pressed.connect(func():
		if not _require_login_gate():
			return
		NetManager.selected_map_id = selected_map_id
		Sfx.play("click")
		var code := NetManager.host_room()
		_hosted_code_lbl.text = code if code != "" else "ERROR"
	)
	host_row.add_child(host_btn)

	var copy_btn := Button.new()
	copy_btn.text = "คัดลอกรหัส"
	copy_btn.custom_minimum_size = Vector2(108, 38)
	_style_btn(copy_btn, Color(0.22, 0.20, 0.10), Color(0.95, 0.78, 0.26))
	copy_btn.pressed.connect(func():
		if NetManager.room_code != "":
			NetManager.copy_to_clipboard(NetManager.room_code)
			_mp_status_lbl.text = "คัดลอกรหัส '%s' แล้ว! ส่งให้เพื่อนกดเข้าร่วมรบได้เลย" % NetManager.room_code
			Sfx.play("ready", -2.0)
	)
	host_row.add_child(copy_btn)

	var code_panel := PanelContainer.new()
	code_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.03, 0.05, 0.09), Color(0.32, 0.48, 0.66), 8))
	mp_box.add_child(code_panel)

	_hosted_code_lbl = Label.new()
	_hosted_code_lbl.text = "— กดสร้างห้องเพื่อรับรหัส —"
	_hosted_code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hosted_code_lbl.custom_minimum_size = Vector2(0, 34)
	_hosted_code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hosted_code_lbl.add_theme_font_size_override("font_size", 16)
	_hosted_code_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.30))
	code_panel.add_child(_hosted_code_lbl)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	mp_box.add_child(join_row)

	_room_input = LineEdit.new()
	_room_input.placeholder_text = "กรอกรหัสห้อง 6 หลัก เช่น AB7K9P" if NetManager.is_web_runtime() else "กรอก IP เช่น 127.0.0.1:7777"
	_room_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_input.custom_minimum_size = Vector2(0, 38)
	join_row.add_child(_room_input)

	var join_btn := Button.new()
	join_btn.text = "เข้าร่วมรบ"
	join_btn.custom_minimum_size = Vector2(114, 38)
	_style_btn(join_btn, Color(0.12, 0.34, 0.44), Color(0.38, 0.92, 1.0))
	join_btn.pressed.connect(func():
		if not _require_login_gate():
			return
		Sfx.play("click")
		NetManager.join_room(_room_input.text)
	)
	join_row.add_child(join_btn)

	var status_box := PanelContainer.new()
	status_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var st_b := _make_box_style(Color(0.04, 0.07, 0.11), Color(0.20, 0.34, 0.46), 8)
	st_b.content_margin_left = 10
	st_b.content_margin_right = 10
	st_b.content_margin_top = 6
	st_b.content_margin_bottom = 6
	status_box.add_theme_stylebox_override("panel", st_b)
	mp_box.add_child(status_box)

	_mp_status_lbl = Label.new()
	_mp_status_lbl.text = "สถานะเครือข่าย: พร้อมเชื่อมต่อ (แผนที่ซิงก์ตามหัวหน้าห้องอัตโนมัติ)"
	_mp_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mp_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mp_status_lbl.add_theme_font_size_override("font_size", 12)
	_mp_status_lbl.add_theme_color_override("font_color", Color(0.52, 0.96, 0.72))
	status_box.add_child(_mp_status_lbl)

	# Floating Audio Mixer Popover
	_menu_audio_bar = AudioBar.new()
	_menu_audio_bar.visible = false
	_menu_audio_bar.anchor_left = 1.0
	_menu_audio_bar.anchor_right = 1.0
	_menu_audio_bar.offset_left = -380.0
	_menu_audio_bar.offset_right = -40.0
	_menu_audio_bar.offset_top = 80.0
	_menu_audio_bar.offset_bottom = 344.0
	menu_root.add_child(_menu_audio_bar)

	_build_help_modal()
	_build_login_modal()


func _refresh_country_desc() -> void:
	if _country_desc_lbl == null:
		return
	var cdef: Dictionary = GameData.COUNTRIES[selected_country]
	var side_th: String = "พันธมิตร" if cdef["side"] == "allies" else "โซเวียต"
	_country_desc_lbl.text = "ฝ่าย%s • %s" % [side_th, cdef["desc"]]


func _refresh_map_cards(panels: Array[PanelContainer]) -> void:
	for i in range(panels.size()):
		var active_m: bool = (i == selected_map_id)
		var st := _make_box_style(
			Color(0.14, 0.16, 0.08, 0.96) if active_m else Color(0.06, 0.09, 0.14, 0.92),
			Color(1.0, 0.86, 0.26) if active_m else Color(0.24, 0.36, 0.50),
			8,
			2 if active_m else 1
		)
		st.content_margin_left = 6
		st.content_margin_right = 6
		st.content_margin_top = 6
		st.content_margin_bottom = 5
		panels[i].add_theme_stylebox_override("panel", st)

	if _map_desc_lbl != null:
		_map_desc_lbl.text = str(MapCatalog.get_map_def(selected_map_id)["desc"])


func _build_login_modal() -> void:
	_login_modal = PanelContainer.new()
	_login_modal.visible = not AuthManager.is_logged_in()
	_login_modal.custom_minimum_size = Vector2(440, 350)
	_login_modal.anchor_left = 0.5
	_login_modal.anchor_right = 0.5
	_login_modal.anchor_top = 0.5
	_login_modal.anchor_bottom = 0.5
	_login_modal.offset_left = -220.0
	_login_modal.offset_right = 220.0
	_login_modal.offset_top = -175.0
	_login_modal.offset_bottom = 175.0
	var ls := _make_box_style(Color(0.05, 0.08, 0.14, 0.99), Color(0.95, 0.76, 0.25), 12, 2)
	ls.shadow_color = Color(0, 0, 0, 0.75)
	ls.shadow_size = 22
	ls.content_margin_left = 24
	ls.content_margin_right = 24
	ls.content_margin_top = 20
	ls.content_margin_bottom = 20
	_login_modal.add_theme_stylebox_override("panel", ls)
	menu_root.add_child(_login_modal)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_login_modal.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)

	var t := Label.new()
	t.text = "เข้าสู่ระบบผู้บัญชาการ (COMMANDER LOGIN)"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_font_size_override("font_size", 17)
	t.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
	hdr.add_child(t)

	var close_b := Button.new()
	close_b.text = "✕"
	close_b.custom_minimum_size = Vector2(28, 26)
	close_b.pressed.connect(func():
		if AuthManager.is_logged_in():
			_login_modal.visible = false
	)
	hdr.add_child(close_b)

	_login_user_in = LineEdit.new()
	_login_user_in.placeholder_text = "ชื่อผู้ใช้ (Username)"
	_login_user_in.custom_minimum_size = Vector2(0, 36)
	vb.add_child(_login_user_in)

	_login_pass_in = LineEdit.new()
	_login_pass_in.placeholder_text = "รหัสผ่าน (Password)"
	_login_pass_in.secret = true
	_login_pass_in.custom_minimum_size = Vector2(0, 36)
	vb.add_child(_login_pass_in)

	_login_name_in = LineEdit.new()
	_login_name_in.placeholder_text = "ชื่อฉายาในเกม (กรอกเฉพาะตอนสมัครใหม่)"
	_login_name_in.custom_minimum_size = Vector2(0, 34)
	vb.add_child(_login_name_in)

	_login_remember_chk = CheckBox.new()
	_login_remember_chk.text = "บันทึกการเข้าสู่ระบบอัตโนมัติ (Remember Login)"
	_login_remember_chk.button_pressed = true
	vb.add_child(_login_remember_chk)

	_login_msg_lbl = Label.new()
	_login_msg_lbl.text = "เข้าสู่ระบบเพื่อบันทึกสถิติการรบและการตั้งค่าของคุณอัตโนมัติ"
	_login_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_login_msg_lbl.add_theme_font_size_override("font_size", 12)
	_login_msg_lbl.add_theme_color_override("font_color", Color(0.68, 0.86, 1.0))
	vb.add_child(_login_msg_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	vb.add_child(btn_row)

	var login_btn := Button.new()
	login_btn.text = "เข้าสู่ระบบ (Login)"
	login_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	login_btn.custom_minimum_size = Vector2(0, 40)
	_style_btn(login_btn, Color(0.12, 0.40, 0.24), Color(0.38, 1.0, 0.62))
	login_btn.pressed.connect(func():
		var res: Dictionary = AuthManager.login(_login_user_in.text, _login_pass_in.text, _login_remember_chk.button_pressed)
		_handle_auth_result(res)
	)
	btn_row.add_child(login_btn)

	var reg_btn := Button.new()
	reg_btn.text = "สมัครใหม่ (Register)"
	reg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reg_btn.custom_minimum_size = Vector2(0, 40)
	_style_btn(reg_btn, Color(0.14, 0.26, 0.42), Color(0.42, 0.82, 1.0))
	reg_btn.pressed.connect(func():
		var res: Dictionary = AuthManager.register(_login_user_in.text, _login_pass_in.text, _login_name_in.text)
		_handle_auth_result(res)
	)
	btn_row.add_child(reg_btn)


func _handle_auth_result(res: Dictionary) -> void:
	if bool(res.get("ok", false)):
		Sfx.play("ready")
		_login_pass_in.text = ""
		_load_saved_prefs()
		_login_modal.visible = false
		_build_main_menu()
		_refresh_auth_ui()
	else:
		Sfx.play("error")
		_login_msg_lbl.text = str(res.get("msg", "เกิดข้อผิดพลาด"))
		_login_msg_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.42))


func _require_login_gate() -> bool:
	if AuthManager.is_logged_in():
		return true
	Sfx.play("error")
	_login_modal.visible = true
	return false


func _refresh_auth_ui() -> void:
	if _profile_lbl == null:
		return
	if AuthManager.is_logged_in():
		var p: Dictionary = AuthManager.get_profile()
		var role_tag: String = "[ADMIN • มีระบบ Cheat F1] " if AuthManager.is_admin() else "[ผู้เล่น] "
		_profile_lbl.text = "%s%s • สถิติ ชนะ %d / แพ้ %d" % [
			role_tag,
			str(p.get("display_name", p.get("username", ""))),
			int(p.get("wins", 0)),
			int(p.get("losses", 0))
		]
		_profile_lbl.add_theme_color_override("font_color", Color(1.0, 0.58, 0.58) if AuthManager.is_admin() else Color(0.52, 0.96, 0.76))
		_auth_action_btn.text = "ออกจากระบบ"
		if _login_modal != null:
			_login_modal.visible = false
	else:
		_profile_lbl.text = "สถานะบัญชี: กรุณาเข้าสู่ระบบก่อนเริ่มเกม"
		_profile_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.35))
		_auth_action_btn.text = "เข้าสู่ระบบ"
		if _login_modal != null:
			_login_modal.visible = true


func _build_help_modal() -> void:
	_help_modal = PanelContainer.new()
	_help_modal.visible = false
	_help_modal.custom_minimum_size = Vector2(490, 320)
	_help_modal.anchor_left = 0.5
	_help_modal.anchor_right = 0.5
	_help_modal.anchor_top = 0.5
	_help_modal.anchor_bottom = 0.5
	_help_modal.offset_left = -245.0
	_help_modal.offset_right = 245.0
	_help_modal.offset_top = -160.0
	_help_modal.offset_bottom = 160.0
	var hs := _make_box_style(Color(0.05, 0.08, 0.14, 0.98), Color(0.42, 0.82, 1.0), 10, 2)
	hs.shadow_color = Color(0, 0, 0, 0.65)
	hs.shadow_size = 16
	hs.content_margin_left = 22
	hs.content_margin_right = 22
	hs.content_margin_top = 18
	hs.content_margin_bottom = 18
	_help_modal.add_theme_stylebox_override("panel", hs)
	menu_root.add_child(_help_modal)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_help_modal.add_child(vb)

	var t := Label.new()
	t.text = "คู่มือการบังคับบัญชาการรบ (CONTROLS)"
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
	vb.add_child(t)

	var body := Label.new()
	body.text = "• กางฐานแม่: เลือกรถ MCV แล้วกดปุ่ม [D] หรือดับเบิลคลิกซ้าย\n• เลือกกองทัพ: คลิกซ้าย หรือลากกรอบคลุมหลายยูนิต\n• สั่งเดิน / ขุดแร่ / โจมตี: คลิกขวาบนเป้าหมาย\n• เดินพร้อมโจมตีอัตโนมัติ (Attack-Move): Ctrl + คลิกขวา\n• เลื่อนกล้อง: WASD / ปุ่มลูกศร / คลิกเมาส์กลางลาก / คลิกบนเรดาร์\n• ซูมเข้า-ออกนุ่มนวล: ลูกกลิ้งเมาส์ • กลับฐานหลัก: Spacebar"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_font_size_override("font_size", 14)
	body.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0))
	vb.add_child(body)

	var ok := Button.new()
	ok.text = "เข้าใจแล้ว (ปิดหน้าต่าง)"
	ok.custom_minimum_size = Vector2(0, 36)
	_style_btn(ok, Color(0.14, 0.28, 0.42), Color(0.45, 0.85, 1.0))
	ok.pressed.connect(func():
		Sfx.play("click")
		_help_modal.visible = false
	)
	vb.add_child(ok)


func _refresh_pill_group(btns: Array[Button], active_idx: int) -> void:
	var safe_idx: int = maxi(0, active_idx)
	for i in range(btns.size()):
		if i == safe_idx:
			_style_btn(btns[i], Color(0.26, 0.21, 0.08), Color(1.0, 0.86, 0.28))
			btns[i].add_theme_color_override("font_color", Color(1.0, 0.92, 0.42))
		else:
			_style_btn(btns[i], Color(0.08, 0.11, 0.17), Color(0.24, 0.34, 0.46))
			btns[i].add_theme_color_override("font_color", Color(0.76, 0.84, 0.92))


func _make_deck_card(parent_row: HBoxContainer, heading: String, accent: Color) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var st := _make_box_style(Color(0.04, 0.07, 0.11, 0.94), accent * Color(1, 1, 1, 0.55), 10, 1)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	pc.add_theme_stylebox_override("panel", st)
	parent_row.add_child(pc)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 9)
	pc.add_child(vb)

	var h := Label.new()
	h.text = heading
	h.add_theme_font_size_override("font_size", 15)
	h.add_theme_color_override("font_color", accent)
	vb.add_child(h)
	return vb


func _build_result_overlay() -> void:
	for c in result_root.get_children():
		c.queue_free()

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.74)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_root.add_child(center)

	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(460, 240)
	var st := _make_box_style(Color(0.07, 0.10, 0.16, 0.98), Color(1.0, 0.84, 0.26), 12, 2)
	st.shadow_color = Color(0, 0, 0, 0.65)
	st.shadow_size = 18
	st.content_margin_left = 26
	st.content_margin_right = 26
	st.content_margin_top = 22
	st.content_margin_bottom = 22
	box.add_theme_stylebox_override("panel", st)
	center.add_child(box)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(vb)

	_result_title = Label.new()
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title.add_theme_font_size_override("font_size", 28)
	vb.add_child(_result_title)

	_result_sub = Label.new()
	_result_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_sub.add_theme_font_size_override("font_size", 14)
	vb.add_child(_result_sub)

	var back_btn := Button.new()
	back_btn.text = "กลับสู่ศูนย์บัญชาการ (MAIN MENU)"
	back_btn.custom_minimum_size = Vector2(0, 42)
	_style_btn(back_btn, Color(0.14, 0.26, 0.40), Color(0.45, 0.82, 1.0))
	back_btn.pressed.connect(_return_to_menu)
	vb.add_child(back_btn)


func _on_net_status(msg: String, _ok: bool) -> void:
	if _mp_status_lbl != null:
		_mp_status_lbl.text = "สถานะเครือข่าย: %s" % msg


func _on_match_started(seed_val: int, my_team: int) -> void:
	result_root.visible = false
	var mp: bool = NetManager.current_mode != NetManager.Mode.SINGLEPLAYER
	var start_c: int = 5000 if mp else start_credits_opt
	var map_to_load: int = NetManager.selected_map_id if mp else selected_map_id
	battlefield.start_battle(seed_val, my_team, mp, ai_difficulty, start_c, map_to_load, selected_country)

	hud.modulate.a = 0.0
	hud.visible = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(menu_root, "modulate:a", 0.0, 0.22)
	tw.tween_property(hud, "modulate:a", 1.0, 0.25)
	tw.chain().tween_callback(func():
		menu_root.visible = false
		menu_root.modulate.a = 1.0
	)


func _on_match_ended(victory: bool) -> void:
	battlefield.active = false
	AuthManager.record_match_result(victory)
	_refresh_auth_ui()

	result_root.modulate.a = 0.0
	result_root.visible = true
	create_tween().tween_property(result_root, "modulate:a", 1.0, 0.25)

	if victory:
		_result_title.text = "MISSION ACCOMPLISHED!"
		_result_title.add_theme_color_override("font_color", Color(0.35, 1.0, 0.58))
		_result_sub.text = "ภารกิจสำเร็จ! บันทึกสถิติชัยชนะลงในบัญชีของคุณเรียบร้อยแล้ว"
		Sfx.play("ready", 2.0)
	else:
		_result_title.text = "MISSION FAILED"
		_result_title.add_theme_color_override("font_color", Color(1.0, 0.38, 0.35))
		_result_sub.text = "ฐานทัพถูกทำลาย บันทึกผลการรบเรียบร้อยแล้ว ลองวางแผนบุกใหม่อีกครั้ง!"
		Sfx.play("explosion")


func _on_peer_disconnected() -> void:
	if battlefield.active:
		hud.show_notice("ผู้เล่นฝ่ายตรงข้ามหลุดจากการเชื่อมต่อ!", Color(1.0, 0.45, 0.3))


func _return_to_menu() -> void:
	Sfx.play("click")
	battlefield.active = false
	NetManager.reset_network()
	hud.visible = false
	result_root.visible = false
	menu_root.modulate.a = 0.0
	menu_root.visible = true
	_refresh_auth_ui()
	create_tween().tween_property(menu_root, "modulate:a", 1.0, 0.20)
