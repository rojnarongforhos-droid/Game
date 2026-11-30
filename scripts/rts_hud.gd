class_name RtsHud
extends Control

signal exit_to_menu_requested()

var bf: Battlefield = null
var current_tab: String = "building"

var _display_credits: float = 5000.0
var _last_credits_int: int = -1
var _credits_label: Label
var _sel_label: Label
var _radar_state_lbl: Label
var _country_lbl: Label
var _flag: FlagIcon
var _power_label: Label
var _power_bar: ProgressBar
var _power_fill_style: StyleBoxFlat
var _notice_label: Label
var _tooltip_title: Label
var _tooltip_desc: Label
var _grid_box: GridContainer
var _tab_buttons: Dictionary = {}
var _cards: Array[Dictionary] = []
var _deploy_btn: Button
var _sell_btn: Button
var _sound_btn: Button
var _admin_btn: Button
var _minimap: MinimapControl
var _audio_bar: AudioBar
var _admin_bar: AdminCheatBar


func setup_hud(battlefield_ref: Battlefield) -> void:
	bf = battlefield_ref
	if not bf.hud_notice.is_connected(show_notice):
		bf.hud_notice.connect(show_notice)
	if not bf.roster_changed.is_connected(_on_roster_changed):
		bf.roster_changed.connect(_on_roster_changed)
	_build_ui()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F1 and AuthManager.is_admin() and _admin_bar != null:
			Sfx.play("click", -2.0)
			_admin_bar.toggle_open()


func _make_btn_style(bg: Color, border: Color, radius: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s


func _style_button(btn: Button, bg: Color, border: Color) -> void:
	btn.add_theme_stylebox_override("normal", _make_btn_style(bg, border))
	btn.add_theme_stylebox_override("hover", _make_btn_style(bg.lightened(0.14), border.lightened(0.25)))
	btn.add_theme_stylebox_override("pressed", _make_btn_style(bg.darkened(0.15), Color(1.0, 0.86, 0.3)))
	btn.add_theme_stylebox_override("disabled", _make_btn_style(Color(0.08, 0.09, 0.12, 0.6), Color(0.2, 0.22, 0.26, 0.5)))


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()

	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 1. Top Tactical Command Bar
	var top_bar := PanelContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.offset_left = 12.0
	top_bar.offset_top = 10.0
	top_bar.offset_right = -276.0
	top_bar.offset_bottom = 50.0
	var tb_style := StyleBoxFlat.new()
	tb_style.bg_color = Color(0.05, 0.08, 0.13, 0.90)
	tb_style.border_color = Color(0.28, 0.52, 0.78, 0.75)
	tb_style.set_border_width_all(1)
	tb_style.set_corner_radius_all(8)
	tb_style.content_margin_left = 14
	tb_style.content_margin_right = 12
	tb_style.content_margin_top = 4
	tb_style.content_margin_bottom = 4
	top_bar.add_theme_stylebox_override("panel", tb_style)
	add_child(top_bar)

	var top_h := HBoxContainer.new()
	top_h.add_theme_constant_override("separation", 14)
	top_bar.add_child(top_h)

	_sel_label = Label.new()
	_sel_label.text = "กองกำลัง: พร้อมรบ"
	_sel_label.add_theme_font_size_override("font_size", 14)
	_sel_label.add_theme_color_override("font_color", Color(0.55, 0.92, 1.0))
	top_h.add_child(_sel_label)

	var sep := VSeparator.new()
	top_h.add_child(sep)

	_notice_label = Label.new()
	_notice_label.text = "ลากเมาส์คลุมยูนิต • คลิกขวาสั่งเดิน/โจมตี • กด [D] กางรถฐานแม่ MCV"
	_notice_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice_label.clip_text = true
	_notice_label.add_theme_font_size_override("font_size", 14)
	_notice_label.add_theme_color_override("font_color", Color(0.86, 0.94, 1.0))
	top_h.add_child(_notice_label)

	_admin_btn = Button.new()
	_admin_btn.text = "ADMIN CHEAT"
	_admin_btn.custom_minimum_size = Vector2(114, 30)
	_admin_btn.add_theme_font_size_override("font_size", 12)
	_style_button(_admin_btn, Color(0.32, 0.10, 0.14), Color(1.0, 0.44, 0.44))
	_admin_btn.visible = AuthManager.is_admin()
	_admin_btn.pressed.connect(func():
		Sfx.play("click", -2.0)
		_audio_bar.visible = false
		_admin_bar.toggle_open()
	)
	top_h.add_child(_admin_btn)

	_sound_btn = Button.new()
	_sound_btn.text = "แถบเสียง"
	_sound_btn.custom_minimum_size = Vector2(88, 30)
	_sound_btn.add_theme_font_size_override("font_size", 13)
	_style_button(_sound_btn, Color(0.12, 0.22, 0.34), Color(0.38, 0.76, 0.98))
	_sound_btn.pressed.connect(func():
		Sfx.play("click", -3.0)
		_admin_bar.visible = false
		_audio_bar.toggle_open()
	)
	top_h.add_child(_sound_btn)

	# 2. Floating Audio Mixer Bar & Admin Cheat Bar
	_audio_bar = AudioBar.new()
	_audio_bar.visible = false
	_audio_bar.anchor_left = 1.0
	_audio_bar.anchor_right = 1.0
	_audio_bar.offset_left = -610.0
	_audio_bar.offset_right = -276.0
	_audio_bar.offset_top = 56.0
	_audio_bar.offset_bottom = 320.0
	add_child(_audio_bar)

	_admin_bar = AdminCheatBar.new()
	_admin_bar.bf = bf
	_admin_bar.visible = false
	_admin_bar.anchor_left = 1.0
	_admin_bar.anchor_right = 1.0
	_admin_bar.offset_left = -640.0
	_admin_bar.offset_right = -276.0
	_admin_bar.offset_top = 56.0
	_admin_bar.offset_bottom = 340.0
	add_child(_admin_bar)

	# 3. Redesigned Right Tactical Sidebar (264px wide)
	var sidebar := PanelContainer.new()
	sidebar.anchor_left = 1.0
	sidebar.anchor_right = 1.0
	sidebar.anchor_top = 0.0
	sidebar.anchor_bottom = 1.0
	sidebar.offset_left = -264.0
	sidebar.offset_right = 0.0
	var sb_style := StyleBoxFlat.new()
	sb_style.bg_color = Color(0.06, 0.08, 0.13, 0.98)
	sb_style.border_color = Color(0.86, 0.68, 0.22, 0.95)
	sb_style.border_width_left = 2
	sb_style.content_margin_left = 11
	sb_style.content_margin_right = 11
	sb_style.content_margin_top = 10
	sb_style.content_margin_bottom = 10
	sidebar.add_theme_stylebox_override("panel", sb_style)
	add_child(sidebar)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	sidebar.add_child(vbox)

	# Credits Counter + Menu Button
	var cred_row := HBoxContainer.new()
	cred_row.add_theme_constant_override("separation", 6)
	vbox.add_child(cred_row)

	var cred_panel := PanelContainer.new()
	cred_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cred_panel.add_theme_stylebox_override("panel", _make_btn_style(Color(0.04, 0.06, 0.09), Color(0.75, 0.58, 0.18), 6))
	cred_row.add_child(cred_panel)

	_credits_label = Label.new()
	_credits_label.text = "$ 5,000"
	_credits_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_credits_label.add_theme_font_size_override("font_size", 20)
	_credits_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.26))
	cred_panel.add_child(_credits_label)

	var menu_btn := Button.new()
	menu_btn.text = "เมนูหลัก"
	menu_btn.custom_minimum_size = Vector2(68, 34)
	menu_btn.add_theme_font_size_override("font_size", 13)
	_style_button(menu_btn, Color(0.24, 0.12, 0.14), Color(0.78, 0.32, 0.32))
	menu_btn.pressed.connect(func(): exit_to_menu_requested.emit())
	cred_row.add_child(menu_btn)

	# Radar Header + Minimap
	var rad_hdr := HBoxContainer.new()
	vbox.add_child(rad_hdr)

	rad_hdr.add_theme_constant_override("separation", 6)
	_flag = FlagIcon.new()
	_flag.custom_minimum_size = Vector2(22, 14)
	_flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rad_hdr.add_child(_flag)

	_country_lbl = Label.new()
	_country_lbl.text = ""
	_country_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_country_lbl.add_theme_font_size_override("font_size", 12)
	_country_lbl.add_theme_color_override("font_color", Color(0.80, 0.90, 1.0))
	rad_hdr.add_child(_country_lbl)

	_radar_state_lbl = Label.new()
	_radar_state_lbl.text = "LOCAL SENSOR"
	_radar_state_lbl.add_theme_font_size_override("font_size", 11)
	_radar_state_lbl.add_theme_color_override("font_color", Color(0.95, 0.78, 0.28))
	rad_hdr.add_child(_radar_state_lbl)

	_minimap = MinimapControl.new()
	_minimap.bf = bf
	_minimap.custom_minimum_size = Vector2(240, 148)
	vbox.add_child(_minimap)

	# Power Supply Gauge
	var pwr_row := HBoxContainer.new()
	vbox.add_child(pwr_row)

	_power_label = Label.new()
	_power_label.text = "พลังงานไฟฟ้า: 0 / 0"
	_power_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_power_label.add_theme_font_size_override("font_size", 13)
	pwr_row.add_child(_power_label)

	_power_bar = ProgressBar.new()
	_power_bar.show_percentage = false
	_power_bar.custom_minimum_size = Vector2(240, 9)
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.04, 0.05, 0.08)
	pb_bg.set_corner_radius_all(4)
	_power_fill_style = StyleBoxFlat.new()
	_power_fill_style.bg_color = Color(0.22, 0.92, 0.52)
	_power_fill_style.set_corner_radius_all(4)
	_power_bar.add_theme_stylebox_override("background", pb_bg)
	_power_bar.add_theme_stylebox_override("fill", _power_fill_style)
	vbox.add_child(_power_bar)

	# Tactical Command Strip (Deploy, Sell, Cancel)
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 5)
	vbox.add_child(act_row)

	_deploy_btn = Button.new()
	_deploy_btn.text = "กางฐาน [D]"
	_deploy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deploy_btn.custom_minimum_size = Vector2(0, 30)
	_deploy_btn.add_theme_font_size_override("font_size", 12)
	_style_button(_deploy_btn, Color(0.10, 0.25, 0.18), Color(0.28, 0.85, 0.52))
	_deploy_btn.pressed.connect(func(): bf.deploy_selected_mcv())
	act_row.add_child(_deploy_btn)

	_sell_btn = Button.new()
	_sell_btn.text = "ขายฐาน"
	_sell_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sell_btn.custom_minimum_size = Vector2(0, 30)
	_sell_btn.add_theme_font_size_override("font_size", 12)
	_style_button(_sell_btn, Color(0.24, 0.18, 0.08), Color(0.88, 0.66, 0.22))
	_sell_btn.pressed.connect(func():
		bf.placing_building_type = ""
		bf.sell_mode = not bf.sell_mode
		Sfx.play("click")
	)
	act_row.add_child(_sell_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "ยกเลิก"
	cancel_btn.custom_minimum_size = Vector2(58, 30)
	cancel_btn.add_theme_font_size_override("font_size", 12)
	_style_button(cancel_btn, Color(0.18, 0.12, 0.14), Color(0.62, 0.35, 0.38))
	cancel_btn.pressed.connect(func():
		bf.placing_building_type = ""
		bf.sell_mode = false
		bf.issue_player_command({"cmd": "cancel_building"})
		Sfx.play("click")
	)
	act_row.add_child(cancel_btn)

	# 4 Category Tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	vbox.add_child(tab_row)

	var tab_defs := [
		["building", "ฐานทัพ"],
		["defense", "ป้อมปืน"],
		["infantry", "ทหาร"],
		["vehicle", "ยานรบ"]
	]
	_tab_buttons.clear()
	for td in tab_defs:
		var t_id: String = td[0]
		var btn := Button.new()
		btn.text = td[1]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 32)
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func():
			current_tab = t_id
			Sfx.play("click", -3.0)
			_populate_tab_items()
		)
		tab_row.add_child(btn)
		_tab_buttons[t_id] = btn

	# Scrollable 2-Column Cameo Grid
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_grid_box = GridContainer.new()
	_grid_box.columns = 2
	_grid_box.add_theme_constant_override("h_separation", 6)
	_grid_box.add_theme_constant_override("v_separation", 6)
	_grid_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid_box)

	# Styled Info Footer Card
	var info_box := PanelContainer.new()
	info_box.add_theme_stylebox_override("panel", _make_btn_style(Color(0.04, 0.06, 0.10), Color(0.22, 0.34, 0.48), 6))
	vbox.add_child(info_box)

	var info_v := VBoxContainer.new()
	info_v.add_theme_constant_override("separation", 2)
	info_box.add_child(info_v)

	_tooltip_title = Label.new()
	_tooltip_title.text = "ศูนย์บัญชาการยุทธการ"
	_tooltip_title.add_theme_font_size_override("font_size", 13)
	_tooltip_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.32))
	info_v.add_child(_tooltip_title)

	_tooltip_desc = Label.new()
	_tooltip_desc.text = "ชี้เมาส์ที่ไอคอนเพื่อดูรายละเอียด และกางรถ MCV เพื่อเริ่มสร้างฐาน"
	_tooltip_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip_desc.custom_minimum_size = Vector2(220, 38)
	_tooltip_desc.add_theme_font_size_override("font_size", 12)
	_tooltip_desc.add_theme_color_override("font_color", Color(0.76, 0.86, 0.96))
	info_v.add_child(_tooltip_desc)

	_populate_tab_items()


func _on_roster_changed() -> void:
	if _grid_box == null:
		return
	if _flag != null and bf.team_state.has(bf.local_team):
		var c_id: String = bf.team_country(bf.local_team)
		_flag.country = c_id
		_country_lbl.text = str(GameData.COUNTRIES[c_id]["name_th"])
	_populate_tab_items()


func _populate_tab_items() -> void:
	for c in _grid_box.get_children():
		c.queue_free()
	_cards.clear()

	for k in _tab_buttons.keys():
		var b: Button = _tab_buttons[k]
		if k == current_tab:
			_style_button(b, Color(0.24, 0.20, 0.08), Color(1.0, 0.84, 0.25))
			b.add_theme_color_override("font_color", Color(1.0, 0.92, 0.42))
		else:
			_style_button(b, Color(0.09, 0.12, 0.18), Color(0.24, 0.32, 0.44))
			b.add_theme_color_override("font_color", Color(0.76, 0.82, 0.90))

	var items: Array = GameData.BUILD_ORDER_TABS[current_tab]
	var is_struct_tab: bool = current_tab in ["building", "defense"]

	for item_id in items:
		if bf != null and bf.team_state.has(bf.local_team) and not bf.is_item_available(bf.local_team, item_id):
			continue
		var def: Dictionary = GameData.BUILDINGS[item_id] if is_struct_tab else GameData.UNITS[item_id]
		var card_panel := PanelContainer.new()
		card_panel.custom_minimum_size = Vector2(115, 108)
		card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c_style := _make_btn_style(Color(0.08, 0.11, 0.17), Color(0.32, 0.44, 0.58), 6)
		c_style.content_margin_left = 4
		c_style.content_margin_right = 4
		c_style.content_margin_top = 4
		c_style.content_margin_bottom = 4
		card_panel.add_theme_stylebox_override("panel", c_style)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 3)
		card_panel.add_child(cv)

		# Cameo Image Holder
		var img_wrap := Control.new()
		img_wrap.custom_minimum_size = Vector2(105, 76)
		img_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(img_wrap)

		var tex_rect := TextureRect.new()
		tex_rect.texture = IsoUtils.get_icon(item_id)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		img_wrap.add_child(tex_rect)

		# Progress sweep overlay across Cameo
		var prog_overlay := ColorRect.new()
		prog_overlay.color = Color(0.15, 0.85, 1.0, 0.34)
		prog_overlay.visible = false
		prog_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		img_wrap.add_child(prog_overlay)

		# Top-right Cost Pill
		var cost_bg := ColorRect.new()
		cost_bg.color = Color(0.03, 0.05, 0.09, 0.86)
		cost_bg.anchor_left = 1.0
		cost_bg.anchor_right = 1.0
		cost_bg.offset_left = -52.0
		cost_bg.offset_top = 2.0
		cost_bg.offset_right = -2.0
		cost_bg.offset_bottom = 20.0
		cost_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		img_wrap.add_child(cost_bg)

		var cost_lbl := Label.new()
		cost_lbl.text = "$%d" % int(def["cost"])
		cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cost_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cost_lbl.add_theme_font_size_override("font_size", 11)
		cost_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.30))
		cost_bg.add_child(cost_lbl)

		# Status / Queue Badge (Top-Left)
		var badge_lbl := Label.new()
		badge_lbl.text = ""
		badge_lbl.offset_left = 4.0
		badge_lbl.offset_top = 2.0
		badge_lbl.add_theme_font_size_override("font_size", 11)
		badge_lbl.add_theme_color_override("font_color", Color(0.35, 1.0, 0.62))
		img_wrap.add_child(badge_lbl)

		# Thai Name Label below Cameo
		var name_lbl := Label.new()
		name_lbl.text = str(def["name_th"])
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.clip_text = true
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.add_theme_color_override("font_color", Color(0.90, 0.95, 1.0))
		cv.add_child(name_lbl)

		# Clickable transparent Hit Button over entire card
		var hit_btn := Button.new()
		hit_btn.flat = true
		hit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hit_btn.mouse_entered.connect(func():
			var pwr_info := ""
			if is_struct_tab:
				var pv: int = int(def.get("power", 0))
				pwr_info = " • ไฟ +%d" % pv if pv > 0 else (" • ใช้ไฟ %d" % abs(pv) if pv < 0 else "")
			_tooltip_title.text = "%s ($%d%s)" % [def["name_th"], int(def["cost"]), pwr_info]
			_tooltip_desc.text = str(def["desc"])
		)
		hit_btn.pressed.connect(func(): _on_card_pressed(item_id, is_struct_tab))
		card_panel.add_child(hit_btn)

		_grid_box.add_child(card_panel)
		_cards.append({
			"id": item_id,
			"is_struct": is_struct_tab,
			"panel": card_panel,
			"style": c_style,
			"tex": tex_rect,
			"prog": prog_overlay,
			"badge": badge_lbl,
			"btn": hit_btn,
			"last_badge": "__init__"
		})


func _on_card_pressed(item_id: String, is_struct: bool) -> void:
	if bf == null or not bf.active:
		return
	var st: Dictionary = bf.team_state[bf.local_team]

	if is_struct:
		if st["ready_building"] == item_id:
			bf.placing_building_type = item_id
			bf.sell_mode = false
			Sfx.play("click")
			return
		if st["building_prog_id"] != "" or st["ready_building"] != "":
			Sfx.play("error")
			show_notice("กำลังสร้างหรือรอวางอาคารอื่นอยู่! กด 'ยกเลิก' หากต้องการเปลี่ยน", Color(1.0, 0.78, 0.25))
			return
		if not bf.can_afford_and_unlock_building(bf.local_team, item_id):
			Sfx.play("error")
			return
		Sfx.play("click")
		bf.issue_player_command({"cmd": "start_building", "b_type": item_id})
	else:
		if not bf.can_afford_and_unlock_unit(bf.local_team, item_id):
			Sfx.play("error")
			return
		Sfx.play("click")
		bf.issue_player_command({"cmd": "queue_unit", "u_type": item_id})


func show_notice(msg: String, col: Color = Color(0.4, 0.95, 1.0)) -> void:
	if _notice_label != null:
		_notice_label.text = msg
		_notice_label.add_theme_color_override("font_color", col)


func _process(delta: float) -> void:
	if bf == null or not bf.active or not bf.team_state.has(bf.local_team):
		return

	var st: Dictionary = bf.team_state[bf.local_team]

	# Smooth rolling RA2 credits ticker!
	var target_c: float = float(st["credits"])
	_display_credits = move_toward(_display_credits, target_c, maxf(180.0, absf(target_c - _display_credits) * 9.0) * delta)
	var disp_int: int = int(round(_display_credits))
	if disp_int != _last_credits_int:
		_last_credits_int = disp_int
		_credits_label.text = "$ %d" % disp_int

	# Selection status in Top Bar
	var sel_cnt: int = bf.selected_unit_ids.size()
	if sel_cnt > 0:
		_sel_label.text = "เลือกยูนิต: %d นาย" % sel_cnt
	elif bf.selected_building_id != -1 and bf.buildings.has(bf.selected_building_id):
		var sb: Dictionary = bf.buildings[bf.selected_building_id]
		_sel_label.text = "%s (%d/%d)" % [GameData.BUILDINGS[sb["type"]]["name_th"], int(sb["hp"]), int(sb["max_hp"])]
	else:
		_sel_label.text = "กองกำลัง: พร้อมรบ"

	# Radar status
	var has_rad: bool = bf.team_has_building(bf.local_team, "radar") and bf.is_team_powered(bf.local_team)
	_radar_state_lbl.text = "RADAR ONLINE" if has_rad else "LOCAL SENSOR"
	_radar_state_lbl.add_theme_color_override("font_color", Color(0.32, 1.0, 0.58) if has_rad else Color(0.95, 0.78, 0.28))

	# Power status
	var gen: int = int(st["power_gen"])
	var drain: int = int(st["power_use"])
	var ok_pwr: bool = gen >= drain
	_power_label.text = "ไฟฟ้า: %d / %d %s" % [gen, drain, "" if ok_pwr else "(ไฟตก!)"]
	_power_label.add_theme_color_override("font_color", Color(0.38, 0.98, 0.58) if ok_pwr else Color(1.0, 0.38, 0.34))
	_power_fill_style.bg_color = Color(0.22, 0.92, 0.52) if ok_pwr else Color(0.96, 0.25, 0.22)
	_power_bar.max_value = maxi(100, maxi(gen, drain))
	_power_bar.value = gen

	_sell_btn.modulate = Color(1.0, 0.55, 0.40) if bf.sell_mode else Color.WHITE
	_sound_btn.text = "ปิดเสียงอยู่" if Sfx.muted else "แถบเสียง"
	if _admin_btn != null:
		_admin_btn.visible = AuthManager.is_admin()

	# Update Cameo Cards without redundant text reshaping!
	for c in _cards:
		var item_id: String = c["id"]
		var is_struct: bool = c["is_struct"]
		var tex_r: TextureRect = c["tex"]
		var prog: ColorRect = c["prog"]
		var badge: Label = c["badge"]
		var st_box: StyleBoxFlat = c["style"]
		var badge_str := ""

		if is_struct:
			var def: Dictionary = GameData.BUILDINGS[item_id]
			var unlocked: bool = bf.is_building_unlocked(bf.local_team, item_id)
			if st["ready_building"] == item_id:
				badge_str = "พร้อมวาง!"
				prog.visible = true
				prog.color = Color(0.20, 0.95, 0.48, 0.28)
				prog.size = Vector2(105, 76)
				st_box.border_color = Color(0.30, 1.0, 0.55)
				tex_r.modulate = Color.WHITE
			elif st["building_prog_id"] == item_id:
				var ratio: float = clampf(st["building_prog_t"] / float(def["build_time"]), 0.0, 1.0)
				badge_str = "%d%%" % int(ratio * 100.0)
				prog.visible = true
				prog.color = Color(0.20, 0.85, 1.0, 0.35)
				prog.size = Vector2(105.0 * ratio, 76.0)
				st_box.border_color = Color(1.0, 0.86, 0.28)
				tex_r.modulate = Color.WHITE
			else:
				prog.visible = false
				st_box.border_color = Color(0.32, 0.44, 0.58) if unlocked else Color(0.18, 0.22, 0.28)
				tex_r.modulate = Color.WHITE if unlocked else Color(0.38, 0.40, 0.45)
		else:
			var udef: Dictionary = GameData.UNITS[item_id]
			var u_unlocked: bool = bf.is_unit_unlocked(bf.local_team, item_id)
			var q_cnt: int = 0
			for q in st["unit_queue"]:
				if q == item_id:
					q_cnt += 1
			if q_cnt > 0:
				if st["unit_queue"][0] == item_id:
					var ur: float = clampf(st["unit_prog_t"] / float(udef["build_time"]), 0.0, 1.0)
					badge_str = "x%d • %d%%" % [q_cnt, int(ur * 100.0)]
					prog.visible = true
					prog.color = Color(0.20, 0.85, 1.0, 0.32)
					prog.size = Vector2(105.0 * ur, 76.0)
				else:
					badge_str = "คิว x%d" % q_cnt
					prog.visible = false
				st_box.border_color = Color(0.38, 0.90, 1.0)
				tex_r.modulate = Color.WHITE
			else:
				prog.visible = false
				st_box.border_color = Color(0.32, 0.44, 0.58) if u_unlocked else Color(0.18, 0.22, 0.28)
				tex_r.modulate = Color.WHITE if u_unlocked else Color(0.38, 0.40, 0.45)

		if badge_str != c["last_badge"]:
			c["last_badge"] = badge_str
			badge.text = badge_str
