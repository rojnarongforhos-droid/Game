class_name RtsHud
extends Control

signal exit_to_menu_requested()

var bf: Battlefield = null
var current_tab: String = "building"

var _credits_label: Label
var _power_label: Label
var _power_bar: ProgressBar
var _notice_label: Label
var _notice_timer: float = 0.0
var _tooltip_label: Label
var _grid_box: GridContainer
var _tab_buttons: Dictionary = {}
var _item_buttons: Array[Button] = []
var _deploy_btn: Button
var _sell_btn: Button
var _minimap: MinimapControl


func setup_hud(battlefield_ref: Battlefield) -> void:
	bf = battlefield_ref
	bf.hud_notice.connect(show_notice)
	_build_ui()


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()

	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Top Battle Banner
	var top_bar := PanelContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.offset_left = 12.0
	top_bar.offset_top = 10.0
	top_bar.offset_right = -262.0
	top_bar.offset_bottom = 46.0
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tb_style := StyleBoxFlat.new()
	tb_style.bg_color = Color(0.06, 0.09, 0.14, 0.82)
	tb_style.border_color = Color(0.24, 0.44, 0.68, 0.65)
	tb_style.set_border_width_all(1)
	tb_style.set_corner_radius_all(6)
	tb_style.content_margin_left = 12
	tb_style.content_margin_right = 12
	top_bar.add_theme_stylebox_override("panel", tb_style)
	add_child(top_bar)

	_notice_label = Label.new()
	_notice_label.text = "พร้อมรบ! ลากเมาส์คลุมยูนิต คลิกขวาเพื่อสั่งเคลื่อนพล/โจมตี"
	_notice_label.add_theme_font_size_override("font_size", 14)
	_notice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_bar.add_child(_notice_label)

	# Classic RA2 Right Sidebar (248px wide)
	var sidebar := PanelContainer.new()
	sidebar.anchor_left = 1.0
	sidebar.anchor_right = 1.0
	sidebar.anchor_top = 0.0
	sidebar.anchor_bottom = 1.0
	sidebar.offset_left = -248.0
	sidebar.offset_right = 0.0
	var sb_style := StyleBoxFlat.new()
	sb_style.bg_color = Color(0.09, 0.11, 0.15, 0.98)
	sb_style.border_color = Color(0.75, 0.58, 0.18)
	sb_style.border_width_left = 3
	sb_style.content_margin_left = 10
	sb_style.content_margin_right = 10
	sb_style.content_margin_top = 8
	sb_style.content_margin_bottom = 8
	sidebar.add_theme_stylebox_override("panel", sb_style)
	add_child(sidebar)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	sidebar.add_child(vbox)

	# Credits + Menu row
	var top_row := HBoxContainer.new()
	vbox.add_child(top_row)

	_credits_label = Label.new()
	_credits_label.text = "$ 5,000"
	_credits_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_credits_label.add_theme_font_size_override("font_size", 20)
	_credits_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.22))
	top_row.add_child(_credits_label)

	var mute_btn := Button.new()
	mute_btn.text = "เสียง"
	mute_btn.custom_minimum_size = Vector2(46, 26)
	mute_btn.add_theme_font_size_override("font_size", 12)
	mute_btn.pressed.connect(func():
		Sfx.muted = not Sfx.muted
		mute_btn.text = "ปิดเสียง" if Sfx.muted else "เสียง"
	)
	top_row.add_child(mute_btn)

	var menu_btn := Button.new()
	menu_btn.text = "เมนู"
	menu_btn.custom_minimum_size = Vector2(44, 26)
	menu_btn.add_theme_font_size_override("font_size", 12)
	menu_btn.pressed.connect(func(): exit_to_menu_requested.emit())
	top_row.add_child(menu_btn)

	# Radar / Minimap
	_minimap = MinimapControl.new()
	_minimap.bf = bf
	_minimap.custom_minimum_size = Vector2(224, 152)
	vbox.add_child(_minimap)

	# Power status bar
	_power_label = Label.new()
	_power_label.text = "ไฟฟ้า: 0 / 0"
	_power_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_power_label)

	_power_bar = ProgressBar.new()
	_power_bar.show_percentage = false
	_power_bar.custom_minimum_size = Vector2(224, 10)
	vbox.add_child(_power_bar)

	# Tactical Action Row (Deploy MCV, Sell, Cancel Build)
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 4)
	vbox.add_child(act_row)

	_deploy_btn = Button.new()
	_deploy_btn.text = "กางฐาน [D]"
	_deploy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deploy_btn.add_theme_font_size_override("font_size", 12)
	_deploy_btn.pressed.connect(func(): bf.deploy_selected_mcv())
	act_row.add_child(_deploy_btn)

	_sell_btn = Button.new()
	_sell_btn.text = "ขายฐาน"
	_sell_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sell_btn.add_theme_font_size_override("font_size", 12)
	_sell_btn.pressed.connect(func():
		bf.placing_building_type = ""
		bf.sell_mode = not bf.sell_mode
		Sfx.play("click")
	)
	act_row.add_child(_sell_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "ยกเลิก"
	cancel_btn.custom_minimum_size = Vector2(54, 28)
	cancel_btn.add_theme_font_size_override("font_size", 12)
	cancel_btn.pressed.connect(func():
		bf.placing_building_type = ""
		bf.sell_mode = false
		bf.issue_player_command({"cmd": "cancel_building"})
		Sfx.play("click")
	)
	act_row.add_child(cancel_btn)

	# 4 RA2 Build Category Tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	vbox.add_child(tab_row)

	var tab_defs := [
		["building", "ฐาน"],
		["defense", "ป้อม"],
		["infantry", "ทหาร"],
		["vehicle", "รถรบ"]
	]
	_tab_buttons.clear()
	for td in tab_defs:
		var t_id: String = td[0]
		var btn := Button.new()
		btn.text = td[1]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 30)
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func():
			current_tab = t_id
			Sfx.play("click", -3.0)
			_populate_tab_items()
		)
		tab_row.add_child(btn)
		_tab_buttons[t_id] = btn

	# Scrollable 2-Column Item Grid
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_grid_box = GridContainer.new()
	_grid_box.columns = 2
	_grid_box.add_theme_constant_override("h_separation", 6)
	_grid_box.add_theme_constant_override("v_separation", 6)
	_grid_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid_box)

	# Bottom Unit/Structure Info Box
	_tooltip_label = Label.new()
	_tooltip_label.text = "เคล็ดลับ: กางรถ MCV ก่อนเพื่อเปิดสายการสร้างฐาน"
	_tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip_label.custom_minimum_size = Vector2(224, 54)
	_tooltip_label.add_theme_font_size_override("font_size", 12)
	_tooltip_label.add_theme_color_override("font_color", Color(0.78, 0.86, 0.95))
	vbox.add_child(_tooltip_label)

	_populate_tab_items()


func _populate_tab_items() -> void:
	for c in _grid_box.get_children():
		c.queue_free()
	_item_buttons.clear()

	for k in _tab_buttons.keys():
		var b: Button = _tab_buttons[k]
		b.modulate = Color(1.0, 0.92, 0.45) if k == current_tab else Color(0.82, 0.85, 0.9)

	var items: Array = GameData.BUILD_ORDER_TABS[current_tab]
	var is_struct_tab: bool = current_tab in ["building", "defense"]

	for item_id in items:
		var def: Dictionary = GameData.BUILDINGS[item_id] if is_struct_tab else GameData.UNITS[item_id]
		var card := Button.new()
		card.custom_minimum_size = Vector2(108, 118)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_theme_font_size_override("font_size", 11)
		card.icon = IsoUtils.get_icon(item_id)
		card.expand_icon = true
		card.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		card.add_theme_constant_override("icon_max_width", 100)
		card.set_meta("item_id", item_id)
		card.set_meta("is_struct", is_struct_tab)

		card.mouse_entered.connect(func():
			_tooltip_label.text = "%s ($%d)\n%s" % [def["name_th"], int(def["cost"]), def["desc"]]
		)
		card.pressed.connect(func(): _on_card_pressed(item_id, is_struct_tab))
		_grid_box.add_child(card)
		_item_buttons.append(card)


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
		_notice_timer = 6.0


func _process(delta: float) -> void:
	if bf == null or not bf.active or not bf.team_state.has(bf.local_team):
		return

	if _notice_timer > 0.0:
		_notice_timer -= delta

	var st: Dictionary = bf.team_state[bf.local_team]
	_credits_label.text = "$ %d" % int(st["credits"])

	var gen: int = int(st["power_gen"])
	var drain: int = int(st["power_use"])
	var ok_pwr: bool = gen >= drain
	_power_label.text = "ไฟฟ้า: %d / %d %s" % [gen, drain, "" if ok_pwr else "(ไฟตก!)"]
	_power_label.add_theme_color_override("font_color", Color(0.35, 0.98, 0.55) if ok_pwr else Color(1.0, 0.35, 0.3))
	_power_bar.max_value = maxi(100, maxi(gen, drain))
	_power_bar.value = gen

	_sell_btn.modulate = Color(1.0, 0.45, 0.35) if bf.sell_mode else Color(1, 1, 1)

	# Highlight deploy button if an MCV is selected
	var has_mcv: bool = false
	for uid in bf.selected_unit_ids:
		if bf.units.has(uid) and bf.units[uid]["type"] == "mcv":
			has_mcv = true
			break
	_deploy_btn.modulate = Color(0.35, 1.0, 0.55) if has_mcv else Color(0.85, 0.85, 0.85)

	# Update item cards
	for btn in _item_buttons:
		var item_id: String = btn.get_meta("item_id")
		var is_struct: bool = bool(btn.get_meta("is_struct"))
		if is_struct:
			var def: Dictionary = GameData.BUILDINGS[item_id]
			var unlocked: bool = bf.is_building_unlocked(bf.local_team, item_id)
			var status := ""
			if st["ready_building"] == item_id:
				status = "\n[พร้อมวาง!]"
				btn.modulate = Color(0.35, 1.0, 0.55)
			elif st["building_prog_id"] == item_id:
				var pct: int = int(clampf(st["building_prog_t"] / float(def["build_time"]), 0.0, 1.0) * 100.0)
				status = "\n[%d%%]" % pct
				btn.modulate = Color(1.0, 0.90, 0.35)
			else:
				btn.modulate = Color(1, 1, 1) if unlocked else Color(0.45, 0.48, 0.52)
			btn.disabled = not unlocked and st["ready_building"] != item_id
			btn.text = "%s\n$%d%s" % [def["name_th"], int(def["cost"]), status]
		else:
			var udef: Dictionary = GameData.UNITS[item_id]
			var u_unlocked: bool = bf.is_unit_unlocked(bf.local_team, item_id)
			var q_count: int = 0
			for q in st["unit_queue"]:
				if q == item_id:
					q_count += 1
			var extra := ""
			if q_count > 0:
				if st["unit_queue"][0] == item_id:
					var upct: int = int(clampf(st["unit_prog_t"] / float(udef["build_time"]), 0.0, 1.0) * 100.0)
					extra = "\n[x%d - %d%%]" % [q_count, upct]
				else:
					extra = "\n[คิว x%d]" % q_count
				btn.modulate = Color(0.45, 0.92, 1.0)
			else:
				btn.modulate = Color(1, 1, 1) if u_unlocked else Color(0.45, 0.48, 0.52)
			btn.disabled = not u_unlocked
			btn.text = "%s\n$%d%s" % [udef["name_th"], int(udef["cost"]), extra]
