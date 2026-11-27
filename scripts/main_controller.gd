extends Node

@onready var battlefield: Battlefield = $Battlefield
@onready var hud: RtsHud = $CanvasLayer/RtsHud
@onready var menu_root: Control = $CanvasLayer/MenuOverlay
@onready var result_root: Control = $CanvasLayer/ResultOverlay

var ai_difficulty: int = 1
var start_credits_opt: int = 5000

var _mp_status_lbl: Label
var _room_input: LineEdit
var _hosted_code_lbl: Label
var _menu_audio_bar: AudioBar
var _help_modal: PanelContainer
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

		# Subtle tactical radar rings in center
		var c: Vector2 = size * 0.5
		for r in [160.0, 280.0, 410.0]:
			draw_arc(c, r, 0, TAU, 48, Color(0.20, 0.45, 0.68, 0.16), 1.2)
		var ang: float = t * 0.85
		draw_line(c, c + Vector2(cos(ang), sin(ang)) * 420.0, Color(0.28, 0.92, 0.65, 0.20), 2.0)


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


func _make_box_style(bg: Color, border: Color, radius: int = 10, border_w: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	return s


func _style_btn(btn: Button, bg: Color, border: Color, radius: int = 7) -> void:
	var n := _make_box_style(bg, border, radius, 1)
	n.content_margin_left = 12
	n.content_margin_right = 12
	n.content_margin_top = 6
	n.content_margin_bottom = 6
	var h := _make_box_style(bg.lightened(0.14), border.lightened(0.28), radius, 1)
	h.content_margin_left = 12
	h.content_margin_right = 12
	h.content_margin_top = 6
	h.content_margin_bottom = 6
	var p := _make_box_style(bg.darkened(0.15), Color(1.0, 0.86, 0.30), radius, 2)
	p.content_margin_left = 12
	p.content_margin_right = 12
	p.content_margin_top = 6
	p.content_margin_bottom = 6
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
	shell.custom_minimum_size = Vector2(880, 560)
	var sh_style := _make_box_style(Color(0.06, 0.09, 0.14, 0.95), Color(0.88, 0.68, 0.22, 0.92), 12, 2)
	sh_style.shadow_color = Color(0, 0, 0, 0.6)
	sh_style.shadow_size = 18
	sh_style.content_margin_left = 28
	sh_style.content_margin_right = 28
	sh_style.content_margin_top = 22
	sh_style.content_margin_bottom = 22
	shell.add_theme_stylebox_override("panel", sh_style)
	center.add_child(shell)

	var main_v := VBoxContainer.new()
	main_v.add_theme_constant_override("separation", 16)
	shell.add_child(main_v)

	# Top Command Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 14)
	main_v.add_child(hdr)

	var logo := TextureRect.new()
	if ResourceLoader.exists("res://icon.svg"):
		logo.texture = load("res://icon.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(54, 54)
	hdr.add_child(logo)

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_theme_constant_override("separation", 2)
	hdr.add_child(title_v)

	var title := Label.new()
	title.text = "RED HORIZON : TACTICAL COMMAND"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.26))
	title_v.add_child(title)

	var sub := Label.new()
	sub.text = "2.5D Isometric Real-Time Strategy • สไตล์ Red Alert 2 พร้อมโหมด AI และ Multiplayer 1v1"
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.68, 0.82, 0.96))
	title_v.add_child(sub)

	var help_btn := Button.new()
	help_btn.text = "วิธีเล่น / ปุ่มลัด"
	help_btn.custom_minimum_size = Vector2(124, 38)
	_style_btn(help_btn, Color(0.10, 0.16, 0.24), Color(0.35, 0.58, 0.82))
	help_btn.pressed.connect(func():
		Sfx.play("click")
		_help_modal.visible = not _help_modal.visible
	)
	hdr.add_child(help_btn)

	var snd_btn := Button.new()
	snd_btn.text = "แถบตั้งค่าเสียง"
	snd_btn.custom_minimum_size = Vector2(132, 38)
	_style_btn(snd_btn, Color(0.14, 0.24, 0.34), Color(0.42, 0.82, 1.0))
	snd_btn.pressed.connect(func():
		Sfx.play("click")
		_menu_audio_bar.toggle_open()
	)
	hdr.add_child(snd_btn)

	# Two Main Command Columns
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 20)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_v.add_child(cols)

	# -------- Left Card: Singleplayer Skirmish --------
	var sp_box := _make_deck_card(cols, "ยุทธการเล่นคนเดียว (SKIRMISH VS AI)", Color(0.28, 0.88, 0.58))

	var diff_lbl := Label.new()
	diff_lbl.text = "ระดับความเก่งของ AI ข้าศึก:"
	diff_lbl.add_theme_font_size_override("font_size", 14)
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
		db.custom_minimum_size = Vector2(0, 36)
		db.pressed.connect(func():
			ai_difficulty = idx
			Sfx.play("click")
			_refresh_pill_group(diff_btns, ai_difficulty)
		)
		diff_row.add_child(db)
		diff_btns.append(db)
	_refresh_pill_group(diff_btns, ai_difficulty)

	var cred_lbl := Label.new()
	cred_lbl.text = "งบประมาณเริ่มต้น (Starting Credits):"
	cred_lbl.add_theme_font_size_override("font_size", 14)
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
			Sfx.play("click")
			_refresh_pill_group(cred_btns, c_idx)
		)
		cred_row.add_child(cb)
		cred_btns.append(cb)
	_refresh_pill_group(cred_btns, 0)

	# Unit Preview Strip
	var preview_row := HBoxContainer.new()
	preview_row.add_theme_constant_override("separation", 8)
	preview_row.alignment = BoxContainer.ALIGNMENT_CENTER
	preview_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp_box.add_child(preview_row)

	for u_id in ["conyard", "tank", "prism_tank", "kirov"]:
		var tr := TextureRect.new()
		tr.texture = IsoUtils.get_icon(u_id)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(86, 64)
		preview_row.add_child(tr)

	var start_sp_btn := Button.new()
	start_sp_btn.text = "▶  เริ่มยุทธการทันที (LAUNCH BATTLE)"
	start_sp_btn.custom_minimum_size = Vector2(0, 50)
	start_sp_btn.add_theme_font_size_override("font_size", 17)
	_style_btn(start_sp_btn, Color(0.12, 0.42, 0.24), Color(0.38, 1.0, 0.62), 8)
	start_sp_btn.pressed.connect(func():
		Sfx.play("deploy")
		NetManager.start_singleplayer()
	)
	sp_box.add_child(start_sp_btn)

	# -------- Right Card: Multiplayer 1v1 --------
	var mp_sub := "เล่นผ่านรหัสห้อง 6 หลัก (Web P2P)" if NetManager.is_web_runtime() else "เล่นผ่าน LAN / IP หรือรหัสห้องบนเว็บ"
	var mp_box := _make_deck_card(cols, "ออนไลน์ 1v1 (%s)" % mp_sub, Color(0.38, 0.82, 1.0))

	var step1 := Label.new()
	step1.text = "1) สร้างห้องใหม่แล้วส่งรหัสให้เพื่อน:"
	step1.add_theme_font_size_override("font_size", 14)
	step1.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0))
	mp_box.add_child(step1)

	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 8)
	mp_box.add_child(host_row)

	var host_btn := Button.new()
	host_btn.text = "สร้างห้อง (Host)"
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.custom_minimum_size = Vector2(0, 40)
	_style_btn(host_btn, Color(0.14, 0.26, 0.42), Color(0.42, 0.78, 1.0))
	host_btn.pressed.connect(func():
		Sfx.play("click")
		var code := NetManager.host_room()
		_hosted_code_lbl.text = code if code != "" else "ERROR"
	)
	host_row.add_child(host_btn)

	var copy_btn := Button.new()
	copy_btn.text = "คัดลอกรหัส"
	copy_btn.custom_minimum_size = Vector2(110, 40)
	_style_btn(copy_btn, Color(0.22, 0.20, 0.10), Color(0.95, 0.78, 0.26))
	copy_btn.pressed.connect(func():
		if NetManager.room_code != "":
			NetManager.copy_to_clipboard(NetManager.room_code)
			_mp_status_lbl.text = "คัดลอกรหัส '%s' แล้ว! ส่งให้เพื่อนกดเข้าห้องได้เลย" % NetManager.room_code
			Sfx.play("ready", -2.0)
	)
	host_row.add_child(copy_btn)

	# Stylized Room Code Display Box
	var code_panel := PanelContainer.new()
	code_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.03, 0.05, 0.09), Color(0.32, 0.48, 0.66), 8))
	mp_box.add_child(code_panel)

	_hosted_code_lbl = Label.new()
	_hosted_code_lbl.text = "— กดสร้างห้องเพื่อรับรหัส —"
	_hosted_code_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hosted_code_lbl.custom_minimum_size = Vector2(0, 38)
	_hosted_code_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hosted_code_lbl.add_theme_font_size_override("font_size", 18)
	_hosted_code_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.30))
	code_panel.add_child(_hosted_code_lbl)

	var step2 := Label.new()
	step2.text = "2) หรือกรอกรหัสห้องของเพื่อนเพื่อเข้าร่วม:"
	step2.add_theme_font_size_override("font_size", 14)
	step2.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0))
	mp_box.add_child(step2)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	mp_box.add_child(join_row)

	_room_input = LineEdit.new()
	_room_input.placeholder_text = "กรอกรหัส 6 หลัก เช่น AB7K9P" if NetManager.is_web_runtime() else "กรอก IP เช่น 127.0.0.1:7777"
	_room_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_input.custom_minimum_size = Vector2(0, 40)
	join_row.add_child(_room_input)

	var join_btn := Button.new()
	join_btn.text = "เข้าร่วมรบ"
	join_btn.custom_minimum_size = Vector2(118, 40)
	_style_btn(join_btn, Color(0.12, 0.34, 0.44), Color(0.38, 0.92, 1.0))
	join_btn.pressed.connect(func():
		Sfx.play("click")
		NetManager.join_room(_room_input.text)
	)
	join_row.add_child(join_btn)

	var status_box := PanelContainer.new()
	status_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var st_b := _make_box_style(Color(0.04, 0.07, 0.11), Color(0.20, 0.34, 0.46), 8)
	st_b.content_margin_left = 12
	st_b.content_margin_right = 12
	st_b.content_margin_top = 8
	st_b.content_margin_bottom = 8
	status_box.add_theme_stylebox_override("panel", st_b)
	mp_box.add_child(status_box)

	_mp_status_lbl = Label.new()
	_mp_status_lbl.text = "สถานะเครือข่าย: พร้อมเชื่อมต่อ (หัวหน้าห้อง = สีน้ำเงิน / ผู้เข้าร่วม = สีแดง)"
	_mp_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mp_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mp_status_lbl.add_theme_font_size_override("font_size", 13)
	_mp_status_lbl.add_theme_color_override("font_color", Color(0.52, 0.96, 0.72))
	status_box.add_child(_mp_status_lbl)

	# Floating Audio Mixer Popover on Main Menu
	_menu_audio_bar = AudioBar.new()
	_menu_audio_bar.visible = false
	_menu_audio_bar.anchor_left = 1.0
	_menu_audio_bar.anchor_right = 1.0
	_menu_audio_bar.offset_left = -380.0
	_menu_audio_bar.offset_right = -40.0
	_menu_audio_bar.offset_top = 88.0
	_menu_audio_bar.offset_bottom = 352.0
	menu_root.add_child(_menu_audio_bar)

	# Controls Help Modal
	_build_help_modal()


func _build_help_modal() -> void:
	_help_modal = PanelContainer.new()
	_help_modal.visible = false
	_help_modal.custom_minimum_size = Vector2(480, 310)
	_help_modal.anchor_left = 0.5
	_help_modal.anchor_right = 0.5
	_help_modal.anchor_top = 0.5
	_help_modal.anchor_bottom = 0.5
	_help_modal.offset_left = -240.0
	_help_modal.offset_right = 240.0
	_help_modal.offset_top = -155.0
	_help_modal.offset_bottom = 155.0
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
	body.text = "• กางฐานแม่: เลือกรถ MCV แล้วกดปุ่ม [D] หรือดับเบิลคลิกซ้าย\n• เลือกกองทัพ: คลิกซ้าย หรือลากกรอบคลุมหลายยูนิต\n• เลือกยูนิตชนิดเดียวกันทั้งหมด: ดับเบิลคลิกซ้ายที่ยูนิต\n• สั่งเดิน / ขุดแร่ / โจมตี: คลิกขวาบนเป้าหมาย\n• เดินพร้อมโจมตีอัตโนมัติ (Attack-Move): Ctrl + คลิกขวา\n• เลื่อนกล้อง: WASD / ปุ่มลูกศร / คลิกเมาส์กลางลาก / คลิกบนเรดาร์\n• ซูมเข้า-ออกนุ่มนวล: ลูกกลิ้งเมาส์ (Scroll Wheel)\n• กลับไปที่ฐานหลักทันที: ปุ่ม Spacebar"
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
	for i in range(btns.size()):
		if i == active_idx:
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
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 16
	st.content_margin_bottom = 16
	pc.add_theme_stylebox_override("panel", st)
	parent_row.add_child(pc)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 11)
	pc.add_child(vb)

	var h := Label.new()
	h.text = heading
	h.add_theme_font_size_override("font_size", 16)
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
	battlefield.start_battle(seed_val, my_team, mp, ai_difficulty, start_c)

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
	result_root.modulate.a = 0.0
	result_root.visible = true
	create_tween().tween_property(result_root, "modulate:a", 1.0, 0.25)

	if victory:
		_result_title.text = "MISSION ACCOMPLISHED!"
		_result_title.add_theme_color_override("font_color", Color(0.35, 1.0, 0.58))
		_result_sub.text = "ภารกิจสำเร็จ! กองทัพและฐานทัพของข้าศึกถูกทำลายราบคาบ"
		Sfx.play("ready", 2.0)
	else:
		_result_title.text = "MISSION FAILED"
		_result_title.add_theme_color_override("font_color", Color(1.0, 0.38, 0.35))
		_result_sub.text = "ฐานทัพของคุณถูกทำลายทั้งหมด ลองปรับแผนเศรษฐกิจและแนวป้องกันใหม่อีกครั้ง!"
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
	create_tween().tween_property(menu_root, "modulate:a", 1.0, 0.20)
