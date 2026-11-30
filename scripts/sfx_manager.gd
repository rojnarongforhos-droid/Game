extends Node

signal settings_changed()

const SAVE_PATH: String = "user://audio_settings.cfg"
const SAMPLE_RATE: int = 22050

var muted: bool = false
var master_vol: float = 0.85
var music_vol: float = 0.45
var sfx_vol: float = 0.85
var alert_vol: float = 0.90

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _bgm_player: AudioStreamPlayer
var _alert_keys: Dictionary = {"cash": true, "ready": true, "kirov": true, "deploy": true, "error": true}


func _ready() -> void:
	_load_settings()

	for i in range(12):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)

	_bgm_player = AudioStreamPlayer.new()
	add_child(_bgm_player)

	_streams["click"] = _make_tone(920.0, 1280.0, 0.045, 0.0)
	_streams["place"] = _make_tone(190.0, 95.0, 0.18, 0.35)
	_streams["deploy"] = _make_tone(240.0, 520.0, 0.28, 0.15)
	_streams["cash"] = _make_arpeggio([660.0, 880.0, 1320.0], 0.055)
	_streams["mgun"] = _make_tone(320.0, 140.0, 0.055, 0.65)
	_streams["cannon"] = _make_tone(150.0, 48.0, 0.22, 0.55)
	_streams["rocket"] = _make_tone(420.0, 180.0, 0.18, 0.45)
	_streams["prism"] = _make_tone(1350.0, 460.0, 0.24, 0.08)
	_streams["bomb"] = _make_tone(120.0, 36.0, 0.36, 0.7)
	_streams["explosion"] = _make_tone(110.0, 32.0, 0.34, 0.85)
	_streams["kirov"] = _make_arpeggio([220.0, 277.0, 220.0, 165.0], 0.14)
	_streams["ready"] = _make_arpeggio([523.0, 659.0, 784.0], 0.07)
	_streams["error"] = _make_tone(210.0, 155.0, 0.14, 0.1)
	_streams["tesla"] = _make_tone(1800.0, 240.0, 0.26, 0.55)
	_streams["rad"] = _make_tone(260.0, 520.0, 0.30, 0.35)
	_streams["sniper"] = _make_tone(900.0, 120.0, 0.16, 0.6)

	_bgm_player.stream = _make_tactical_march_loop()
	_apply_bgm_volume()
	_bgm_player.play()


func set_channel_volume(channel: String, value: float) -> void:
	var v: float = clampf(value, 0.0, 1.0)
	match channel:
		"master":
			master_vol = v
		"music":
			music_vol = v
		"sfx":
			sfx_vol = v
		"alert":
			alert_vol = v
	_apply_bgm_volume()
	_save_settings()
	settings_changed.emit()


func set_muted(val: bool) -> void:
	muted = val
	_apply_bgm_volume()
	_save_settings()
	settings_changed.emit()


func _apply_bgm_volume() -> void:
	if _bgm_player == null:
		return
	var lin: float = 0.0 if muted else (master_vol * music_vol * 0.45)
	if lin <= 0.001:
		_bgm_player.volume_db = -80.0
	else:
		_bgm_player.volume_db = linear_to_db(lin)


func play(sfx_name: String, vol_offset_db: float = 0.0) -> void:
	if muted or master_vol <= 0.001 or not _streams.has(sfx_name):
		return
	var ch_vol: float = alert_vol if _alert_keys.has(sfx_name) else sfx_vol
	var lin: float = master_vol * ch_vol
	if lin <= 0.001:
		return

	for p in _players:
		if not p.playing:
			p.stream = _streams[sfx_name]
			p.volume_db = linear_to_db(lin * 0.65) + vol_offset_db
			p.pitch_scale = randf_range(0.96, 1.04)
			p.play()
			return


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("audio", "master", master_vol)
	cfg.set_value("audio", "music", music_vol)
	cfg.set_value("audio", "sfx", sfx_vol)
	cfg.set_value("audio", "alert", alert_vol)
	cfg.save(SAVE_PATH)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		muted = bool(cfg.get_value("audio", "muted", false))
		master_vol = float(cfg.get_value("audio", "master", 0.85))
		music_vol = float(cfg.get_value("audio", "music", 0.45))
		sfx_vol = float(cfg.get_value("audio", "sfx", 0.85))
		alert_vol = float(cfg.get_value("audio", "alert", 0.90))


func _make_tactical_march_loop() -> AudioStreamWAV:
	# Driving Red Alert-inspired E-minor synth bass march (16 steps, seamless loop)
	var step_dur: float = 0.18
	var notes := [
		82.41, 82.41, 164.81, 82.41,
		98.00, 82.41, 110.00, 123.47,
		82.41, 82.41, 164.81, 82.41,
		130.81, 123.47, 110.00, 98.00
	]
	var per_step: int = int(step_dur * float(SAMPLE_RATE))
	var total: int = per_step * notes.size()
	var bytes := PackedByteArray()
	bytes.resize(total * 2)
	var phase: float = 0.0
	var sub_phase: float = 0.0

	for s in range(notes.size()):
		var freq: float = float(notes[s])
		var is_kick: bool = (s % 2 == 0)
		for i in range(per_step):
			var idx: int = s * per_step + i
			var t: float = float(i) / float(per_step)
			phase += (TAU * freq) / float(SAMPLE_RATE)
			sub_phase += (TAU * freq * 0.5) / float(SAMPLE_RATE)
			var env: float = pow(1.0 - t * 0.82, 1.5)
			# Saw-like bass harmonic + sub + crisp hi-hat/kick pulse
			var bass: float = (sin(phase) * 0.65 + sin(phase * 2.0) * 0.25 + sin(sub_phase) * 0.35) * env
			var kick: float = sin(pow(1.0 - minf(t * 3.5, 1.0), 2.5) * 42.0) * 0.45 if (is_kick and t < 0.28) else 0.0
			var val: int = clampi(int((bass + kick) * 8500.0), -32767, 32767)
			bytes.encode_s16(idx * 2, val)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = total
	wav.data = bytes
	return wav


func _make_tone(f_start: float, f_end: float, duration: float, noise_mix: float) -> AudioStreamWAV:
	var count: int = maxi(1, int(duration * float(SAMPLE_RATE)))
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var phase: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f_start * 100.0 + duration * 1000.0)

	for i in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(f_start, f_end, t)
		phase += (TAU * freq) / float(SAMPLE_RATE)
		var env: float = pow(1.0 - t, 1.4)
		var sig: float = sin(phase) * (1.0 - noise_mix) + rng.randf_range(-1.0, 1.0) * noise_mix
		var val: int = clampi(int(sig * env * 14000.0), -32767, 32767)
		bytes.encode_s16(i * 2, val)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


func _make_arpeggio(freqs: Array, note_len: float) -> AudioStreamWAV:
	var per_note: int = maxi(1, int(note_len * float(SAMPLE_RATE)))
	var total: int = per_note * freqs.size()
	var bytes := PackedByteArray()
	bytes.resize(total * 2)
	var phase: float = 0.0

	for n in range(freqs.size()):
		var freq: float = float(freqs[n])
		for i in range(per_note):
			var idx: int = n * per_note + i
			var t: float = float(i) / float(per_note)
			phase += (TAU * freq) / float(SAMPLE_RATE)
			var env: float = 1.0 - t * 0.75
			var val: int = clampi(int(sin(phase) * env * 13000.0), -32767, 32767)
			bytes.encode_s16(idx * 2, val)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav
