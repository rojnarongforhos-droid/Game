class_name AudioBar
extends PanelContainer

var _mute_btn: Button
var _sliders: Dictionary = {}
var _pct_labels: Dictionary = {}
var _updating: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(330, 0)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.09, 0.14, 0.97)
	st.border_color = Color(0.92, 0.72, 0.22, 0.92)
	st.set_border_width_all(2)
	st.set_corner_radius_all(10)
	st.shadow_color = Color(0, 0, 0, 0.55)
	st.shadow_size = 12
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 14
	st.content_margin_bottom = 14
	add_theme_stylebox_override("panel", st)


func _ready() -> void:
	_build_mixer_ui()
	Sfx.settings_changed.connect(_sync_from_sfx)
	_sync_from_sfx()


func toggle_open() -> void:
	if visible:
		var tw := create_tween()
		tw.tween_property(self, "modulate:a", 0.0, 0.12)
		tw.tween_callback(func(): visible = false)
	else:
		modulate.a = 0.0
		scale = Vector2(0.96, 0.96)
		visible = true
		_sync_from_sfx()
		var tw := create_tween().set_parallel(true)
		tw.tween_property(self, "modulate:a", 1.0, 0.14)
		tw.tween_property(self, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build_mixer_ui() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)

	# Header row
	var hdr := HBoxContainer.new()
	vb.add_child(hdr)

	var title := Label.new()
	title.text = "แถบควบคุมเสียง (AUDIO MIXER)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
	hdr.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.pressed.connect(func():
		Sfx.play("click", -3.0)
		toggle_open()
	)
	hdr.add_child(close_btn)

	# Channel Sliders
	_add_slider_row(vb, "master", "เสียงรวมทั้งหมด (Master)")
	_add_slider_row(vb, "music", "เพลงประกอบยุทธการ (BGM)")
	_add_slider_row(vb, "sfx", "เสียงยิงและระเบิด (Combat SFX)")
	_add_slider_row(vb, "alert", "เสียงแจ้งเตือนฐานทัพ (Alerts)")

	# Bottom quick buttons
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 8)
	vb.add_child(bot)

	_mute_btn = Button.new()
	_mute_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mute_btn.custom_minimum_size = Vector2(0, 32)
	_mute_btn.pressed.connect(func():
		Sfx.set_muted(not Sfx.muted)
		if not Sfx.muted:
			Sfx.play("ready", -2.0)
	)
	bot.add_child(_mute_btn)

	var test_btn := Button.new()
	test_btn.text = "ทดสอบเสียง"
	test_btn.custom_minimum_size = Vector2(108, 32)
	test_btn.pressed.connect(func():
		if Sfx.muted:
			Sfx.set_muted(false)
		Sfx.play("prism", -1.0)
	)
	bot.add_child(test_btn)


func _add_slider_row(parent: VBoxContainer, ch_key: String, label_text: String) -> void:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 3)
	parent.add_child(wrap)

	var top := HBoxContainer.new()
	wrap.add_child(top)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0))
	top.add_child(lbl)

	var pct := Label.new()
	pct.text = "85%"
	pct.add_theme_font_size_override("font_size", 13)
	pct.add_theme_color_override("font_color", Color(0.45, 0.95, 0.72))
	top.add_child(pct)
	_pct_labels[ch_key] = pct

	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 100.0
	sl.step = 1.0
	sl.custom_minimum_size = Vector2(0, 20)
	sl.value_changed.connect(func(val: float):
		if _updating:
			return
		Sfx.set_channel_volume(ch_key, val / 100.0)
		_pct_labels[ch_key].text = "%d%%" % int(val)
	)
	wrap.add_child(sl)
	_sliders[ch_key] = sl


func _sync_from_sfx() -> void:
	if _sliders.is_empty():
		return
	_updating = true
	var vals := {
		"master": Sfx.master_vol,
		"music": Sfx.music_vol,
		"sfx": Sfx.sfx_vol,
		"alert": Sfx.alert_vol
	}
	for k in vals.keys():
		var pct_i: int = int(round(vals[k] * 100.0))
		(_sliders[k] as HSlider).value = pct_i
		(_pct_labels[k] as Label).text = "%d%%" % pct_i

	if _mute_btn != null:
		_mute_btn.text = "ปิดเสียงอยู่ (กดเพื่อเปิด)" if Sfx.muted else "ปิดเสียงทั้งหมด (Mute)"
		_mute_btn.modulate = Color(1.0, 0.45, 0.42) if Sfx.muted else Color(0.85, 0.95, 1.0)
	_updating = false
