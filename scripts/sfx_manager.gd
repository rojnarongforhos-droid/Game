extends Node

var muted: bool = false
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
const SAMPLE_RATE: int = 22050


func _ready() -> void:
	for i in range(10):
		var p := AudioStreamPlayer.new()
		p.volume_db = -8.0
		add_child(p)
		_players.append(p)

	_streams["click"] = _make_tone(880.0, 1200.0, 0.05, 0.0)
	_streams["place"] = _make_tone(190.0, 95.0, 0.18, 0.35)
	_streams["deploy"] = _make_tone(240.0, 520.0, 0.28, 0.15)
	_streams["cash"] = _make_arpeggio([660.0, 880.0, 1320.0], 0.055)
	_streams["mgun"] = _make_tone(320.0, 140.0, 0.06, 0.65)
	_streams["cannon"] = _make_tone(150.0, 48.0, 0.22, 0.55)
	_streams["rocket"] = _make_tone(420.0, 180.0, 0.18, 0.45)
	_streams["prism"] = _make_tone(1350.0, 460.0, 0.24, 0.08)
	_streams["bomb"] = _make_tone(120.0, 36.0, 0.36, 0.7)
	_streams["explosion"] = _make_tone(110.0, 32.0, 0.34, 0.85)
	_streams["kirov"] = _make_arpeggio([220.0, 277.0, 220.0, 165.0], 0.14)
	_streams["ready"] = _make_arpeggio([523.0, 659.0, 784.0], 0.07)
	_streams["error"] = _make_tone(210.0, 155.0, 0.14, 0.1)


func play(sfx_name: String, vol_offset_db: float = 0.0) -> void:
	if muted or not _streams.has(sfx_name):
		return
	for p in _players:
		if not p.playing:
			p.stream = _streams[sfx_name]
			p.volume_db = -9.0 + vol_offset_db
			p.pitch_scale = randf_range(0.95, 1.05)
			p.play()
			return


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
