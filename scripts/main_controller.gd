extends Node

@onready var battlefield: Battlefield = $Battlefield
@onready var hud: RtsHud = $CanvasLayer/RtsHud
@onready var menu_root: Control = $CanvasLayer/MenuOverlay
@onready var result_root: Control = $CanvasLayer/ResultOverlay

var ai_difficulty: int = 1
var _mp_status_lbl: Label
var _room_input: LineEdit
var _hosted_code_lbl: Label
var _result_title: Label
var _result_sub: Label


func _ready() -> void:
	hud.setup_hud(battlefield)
	hud.visible = false
	hud.exit_to_menu_requested.connect(_return_to_menu)
	battlefield.match_ended.connect(_on_match_ended)

	NetManager.status_changed.connect(_on_net_status)
	NetManager.match_started.connect(_on_match_started)
	NetManager.peer_disconnected_notice.connect(_on_peer_disconnected)

	_build_main_menu()
	_build_result_overlay()
	result_root.visible = false
	menu_root.visible = true


func _build_main_menu() -> void:
	for c in menu_root.get_children():
		c.queue_free()

	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.11, 0.96)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_root.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 510)
	var p_style := StyleBoxFlat.new()
	p_style.bg_color = Color(0.09, 0.12, 0.17, 0.98)
	p_style.border_color = Color(0.86, 0.22, 0.22)
	p_style.set_border_width_all(2)
	p_style.set_corner_radius_all(10)
	p_style.content_margin_left = 26
	p_style.content_margin_right = 26
	p_style.content_margin_top = 20
	p_style.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", p_style)
	center.add_child(panel)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 12)
	panel.add_child(main_v)

	var title := Label.new()
	title.text = "RED HORIZON: TACTICAL COMMAND"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.24))
	main_v.add_child(title)

	var sub := Label.new()
	sub.text = "เกมวางแผนการรบ 2.5D Isometric สไตล์ Red Alert 2 (Godot 4 • เล่นผ่านเว็บ GitHub & Multiplayer)"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color(0.75, 0.84, 0.95))
	main_v.add_child(sub)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_v.add_child(cols)

	# Left Column: Singleplayer Skirmish vs AI
	var sp_box := _make_card_box(cols, "โหมดผู้เล่นคนเดียว (Skirmish vs AI)")

	var diff_lbl := Label.new()
	diff_lbl.text = "เลือกระดับความยากของ AI ศัตรู:"
	diff_lbl.add_theme_font_size_override("font_size", 14)
	sp_box.add_child(diff_lbl)

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	sp_box.add_child(diff_row)

	var diff_names := ["ง่าย", "ปานกลาง", "ยาก"]
	var diff_btns: Array[Button] = []
	for i in range(3):
		var idx: int = i
		var db := Button.new()
		db.text = diff_names[idx]
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.pressed.connect(func():
			ai_difficulty = idx
			Sfx.play("click")
			for j in range(3):
				diff_btns[j].modulate = Color(1.0, 0.88, 0.3) if j == idx else Color(0.8, 0.8, 0.8)
		)
		diff_row.add_child(db)
		diff_btns.append(db)
	diff_btns[1].modulate = Color(1.0, 0.88, 0.3)

	var start_sp_btn := Button.new()
	start_sp_btn.text = "เริ่มรบกับ AI ทันที!"
	start_sp_btn.custom_minimum_size = Vector2(0, 44)
	start_sp_btn.add_theme_font_size_override("font_size", 16)
	start_sp_btn.modulate = Color(0.4, 1.0, 0.6)
	start_sp_btn.pressed.connect(func():
		Sfx.play("deploy")
		NetManager.start_singleplayer()
	)
	sp_box.add_child(start_sp_btn)

	var guide := Label.new()
	guide.text = "วิธีเล่นเบื้องต้น:\n• ดับเบิลคลิก MCV หรือกด [D] เพื่อกางฐานแม่\n• สร้าง โรงไฟฟ้า -> โรงแร่ (แถมรถขุดแร่ฟรี!)\n• สร้าง ค่ายทหาร -> โรงงานรถถัง -> เรดาร์\n• ลากเมาส์คลุมทหาร คลิกขวาเพื่อเดิน/โจมตี\n• เลื่อนจอด้วย WASD / ลูกศร / ซูมด้วยลูกกลิ้งเมาส์"
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.add_theme_font_size_override("font_size", 13)
	guide.add_theme_color_override("font_color", Color(0.76, 0.84, 0.92))
	sp_box.add_child(guide)

	# Right Column: Multiplayer 1v1
	var mp_title := "เล่นกับเพื่อน 1v1 (รหัสห้อง P2P บนเว็บ)" if NetManager.is_web_runtime() else "เล่นกับเพื่อน 1v1 (LAN บน PC / รหัสห้องบนเว็บ)"
	var mp_box := _make_card_box(cols, mp_title)

	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 6)
	mp_box.add_child(host_row)

	var host_btn := Button.new()
	host_btn.text = "สร้างห้อง (Host)"
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.custom_minimum_size = Vector2(0, 38)
	host_btn.pressed.connect(func():
		Sfx.play("click")
		var code := NetManager.host_room()
		_hosted_code_lbl.text = "รหัสห้องของคุณ: %s" % code if code != "" else "เปิดห้องไม่สำเร็จ"
	)
	host_row.add_child(host_btn)

	var copy_btn := Button.new()
	copy_btn.text = "คัดลอกรหัส"
	copy_btn.custom_minimum_size = Vector2(96, 38)
	copy_btn.pressed.connect(func():
		if NetManager.room_code != "":
			NetManager.copy_to_clipboard(NetManager.room_code)
			_mp_status_lbl.text = "คัดลอก '%s' แล้ว! ส่งให้เพื่อนกด Join ได้เลย" % NetManager.room_code
			Sfx.play("click")
	)
	host_row.add_child(copy_btn)

	_hosted_code_lbl = Label.new()
	_hosted_code_lbl.text = "รหัสห้อง: (กด 'สร้างห้อง' เพื่อรับรหัส)"
	_hosted_code_lbl.add_theme_font_size_override("font_size", 15)
	_hosted_code_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.30))
	mp_box.add_child(_hosted_code_lbl)

	var join_lbl := Label.new()
	join_lbl.text = "หรือกรอกรหัสห้อง 6 หลักของเพื่อน (บน PC ใส่ IP เช่น 127.0.0.1):"
	join_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	join_lbl.add_theme_font_size_override("font_size", 13)
	mp_box.add_child(join_lbl)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 6)
	mp_box.add_child(join_row)

	_room_input = LineEdit.new()
	_room_input.placeholder_text = "เช่น AB7K9P" if NetManager.is_web_runtime() else "127.0.0.1:7777"
	_room_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_input.custom_minimum_size = Vector2(0, 36)
	join_row.add_child(_room_input)

	var join_btn := Button.new()
	join_btn.text = "เข้าร่วม (Join)"
	join_btn.custom_minimum_size = Vector2(110, 36)
	join_btn.modulate = Color(0.45, 0.9, 1.0)
	join_btn.pressed.connect(func():
		Sfx.play("click")
		NetManager.join_room(_room_input.text)
	)
	join_row.add_child(join_btn)

	_mp_status_lbl = Label.new()
	_mp_status_lbl.text = "สถานะออนไลน์: พร้อมเชื่อมต่อ (ฝ่ายน้ำเงิน vs ฝ่ายแดง)"
	_mp_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mp_status_lbl.add_theme_font_size_override("font_size", 13)
	_mp_status_lbl.add_theme_color_override("font_color", Color(0.55, 0.92, 0.72))
	mp_box.add_child(_mp_status_lbl)


func _make_card_box(parent_row: HBoxContainer, heading: String) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.08, 0.12, 0.94)
	st.border_color = Color(0.25, 0.35, 0.48)
	st.set_border_width_all(1)
	st.set_corner_radius_all(8)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 14
	st.content_margin_bottom = 14
	pc.add_theme_stylebox_override("panel", st)
	parent_row.add_child(pc)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)

	var h := Label.new()
	h.text = heading
	h.add_theme_font_size_override("font_size", 16)
	h.add_theme_color_override("font_color", Color(0.45, 0.88, 1.0))
	vb.add_child(h)
	return vb


func _build_result_overlay() -> void:
	for c in result_root.get_children():
		c.queue_free()

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_root.add_child(center)

	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(440, 230)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.09, 0.12, 0.18, 0.98)
	st.border_color = Color(1.0, 0.82, 0.25)
	st.set_border_width_all(2)
	st.set_corner_radius_all(10)
	st.content_margin_left = 24
	st.content_margin_right = 24
	st.content_margin_top = 20
	st.content_margin_bottom = 20
	box.add_theme_stylebox_override("panel", st)
	center.add_child(box)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(vb)

	_result_title = Label.new()
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title.add_theme_font_size_override("font_size", 26)
	vb.add_child(_result_title)

	_result_sub = Label.new()
	_result_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_sub.add_theme_font_size_override("font_size", 14)
	vb.add_child(_result_sub)

	var back_btn := Button.new()
	back_btn.text = "กลับสู่ศูนย์บัญชาการ (Main Menu)"
	back_btn.custom_minimum_size = Vector2(0, 40)
	back_btn.pressed.connect(_return_to_menu)
	vb.add_child(back_btn)


func _on_net_status(msg: String, _ok: bool) -> void:
	if _mp_status_lbl != null:
		_mp_status_lbl.text = "สถานะออนไลน์: %s" % msg


func _on_match_started(seed_val: int, my_team: int) -> void:
	menu_root.visible = false
	result_root.visible = false
	hud.visible = true
	var mp: bool = NetManager.current_mode != NetManager.Mode.SINGLEPLAYER
	battlefield.start_battle(seed_val, my_team, mp, ai_difficulty)


func _on_match_ended(victory: bool) -> void:
	battlefield.active = false
	result_root.visible = true
	if victory:
		_result_title.text = "MISSION ACCOMPLISHED!"
		_result_title.add_theme_color_override("font_color", Color(0.35, 1.0, 0.55))
		_result_sub.text = "ภารกิจสำเร็จ! กองทัพและฐานทัพของข้าศึกถูกทำลายราบคาบ"
		Sfx.play("ready", 2.0)
	else:
		_result_title.text = "MISSION FAILED"
		_result_title.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
		_result_sub.text = "ฐานทัพของคุณถูกทำลายทั้งหมด ลองวางแผนตั้งรับและบุกใหม่อีกครั้ง!"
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
	menu_root.visible = true
