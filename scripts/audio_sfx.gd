extends Node

var muted: bool = false
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _last_play_ms: Dictionary = {}
var _next_player: int = 0

const MIX_RATE: int = 22050
const POOL_SIZE: int = 10

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		add_child(p)
		_players.append(p)
	_build_all_sfx()

func set_muted(value: bool) -> void:
	muted = value
	if muted:
		for p in _players:
			p.stop()

func play(sfx_name: String, volume_db: float = -6.0, pitch: float = 1.0, min_gap_ms: int = 45) -> void:
	if muted or not _streams.has(sfx_name):
		return
	var now_ms: int = Time.get_ticks_msec()
	var prev_ms: int = int(_last_play_ms.get(sfx_name, -9999))
	if now_ms - prev_ms < min_gap_ms:
		return
	_last_play_ms[sfx_name] = now_ms

	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % POOL_SIZE
	p.stream = _streams[sfx_name]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()

func _build_all_sfx() -> void:
	# Golpes y tajos
	_streams["swing_1"] = _make_sweep(340.0, 120.0, 0.12, 0.44, 0.42)
	_streams["swing_2"] = _make_sweep(420.0, 145.0, 0.13, 0.46, 0.38)
	_streams["swing_heavy"] = _make_sweep(260.0, 82.0, 0.19, 0.56, 0.48)
	_streams["hit_light"] = _make_impact(195.0, 60.0, 0.14, 0.72, 0.55)
	_streams["hit_heavy"] = _make_impact(145.0, 42.0, 0.24, 0.86, 0.68)
	_streams["hit_finisher"] = _make_finisher_hit()

	# Orbe K
	_streams["orb_cast"] = _make_orb_cast()
	_streams["orb_explode"] = _make_orb_explode()

	# Onda L
	_streams["nova_charge"] = _make_nova_charge()
	_streams["nova_boom"] = _make_nova_boom()

	# Esquiva y UI
	_streams["dodge"] = _make_sweep(360.0, 1080.0, 0.16, 0.36, 0.52)
	_streams["evade"] = _make_chord([659.25, 987.77, 1318.51], 0.24, 0.30)
	_streams["ready"] = _make_tone(880.0, 0.08, 0.14)
	_streams["click"] = _make_tone(620.0, 0.045, 0.22)
	_streams["error"] = _make_sweep(200.0, 140.0, 0.10, 0.20, 0.05)

	# Eventos de ronda
	_streams["round_start"] = _make_chord([293.66, 440.0, 587.33], 0.44, 0.36)
	_streams["victory"] = _make_fanfare(true)
	_streams["defeat"] = _make_fanfare(false)

func _samples_to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var clamped: float = clampf(samples[i], -0.98, 0.98)
		var pcm: int = int(clamped * 32767.0)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav

func _make_tone(freq: float, dur: float, amp: float) -> AudioStreamWAV:
	var count: int = int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t: float = float(i) / float(MIX_RATE)
		var u: float = float(i) / float(max(count - 1, 1))
		var env: float = minf(u * 18.0, 1.0) * pow(1.0 - u, 2.2)
		buf[i] = sin(TAU * freq * t) * amp * env
	return _samples_to_wav(buf)

func _make_sweep(f0: float, f1: float, dur: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var count: int = int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var phase: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f0 * 97.0 + f1 * 13.0)
	for i in range(count):
		var u: float = float(i) / float(max(count - 1, 1))
		var freq: float = lerpf(f0, f1, u)
		phase += TAU * freq / float(MIX_RATE)
		var env: float = sin(PI * minf(u * 5.0, 1.0) * 0.5) * pow(1.0 - u, 1.65)
		var n: float = rng.randf_range(-1.0, 1.0)
		buf[i] = (sin(phase) * (1.0 - noise_mix) + n * noise_mix) * amp * env
	return _samples_to_wav(buf)

func _make_impact(f0: float, f1: float, dur: float, amp: float, punch: float) -> AudioStreamWAV:
	var count: int = int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var phase: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f0 * 37.0 + dur * 1000.0)
	for i in range(count):
		var u: float = float(i) / float(max(count - 1, 1))
		var freq: float = lerpf(f0, f1, pow(u, 0.52))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = pow(1.0 - u, 2.35)
		var crack: float = rng.randf_range(-1.0, 1.0) * pow(1.0 - u, 5.5) * punch
		buf[i] = clampf(sin(phase) * 0.92 + crack, -1.0, 1.0) * amp * env
	return _samples_to_wav(buf)

func _make_finisher_hit() -> AudioStreamWAV:
	var dur: float = 0.34
	var count: int = int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var p_sub: float = 0.0
	var p_ring: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for i in range(count):
		var u: float = float(i) / float(max(count - 1, 1))
		p_sub += TAU * lerpf(165.0, 34.0, pow(u, 0.5)) / float(MIX_RATE)
		p_ring += TAU * lerpf(540.0, 220.0, u) / float(MIX_RATE)
		var env: float = pow(1.0 - u, 1.75)
		var crack: float = rng.randf_range(-1.0, 1.0) * pow(1.0 - u, 4.8) * 0.75
		buf[i] = clampf(sin(p_sub) * 0.78 + sin(p_ring) * 0.25 + crack, -1.0, 1.0) * 0.90 * env
	return _samples_to_wav(buf)

func _make_orb_cast() -> AudioStreamWAV:
	var dur: float = 0.24
	var count: int = int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var p1: float = 0.0
	var p2: float = 0.0
	for i in range(count):
		var u: float = float(i) / float(max(count - 1, 1))
		p1 += TAU * lerpf(780.0, 240.0, pow(u, 0.75)) / float(MIX_RATE)
		p2 += TAU * lerpf(1180.0, 390.0, u) / float(MIX_RATE)
		var env: float = minf(u * 16.0, 1.0) * pow(1.0 - u, 1.5)
		buf[i] = (sin(p1) * 0.65 + sin(p2) * 0.25 + sin(p1 * 2.0) * 0.12) * 0.64 * env
	return _samples_to_wav(buf)

func _make_orb_explode() -> AudioStreamWAV:
	var dur: float = 0.30
	var count: int = int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var p1: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for i in range(count):
		var u: float = float(i) / float(max(count - 1, 1))
		p1 += TAU * lerpf(230.0, 48.0, pow(u, 0.6)) / float(MIX_RATE)
		var env: float = pow(1.0 - u, 1.85)
		var n: float = rng.randf_range(-1.0, 1.0) * pow(1.0 - u, 2.4) * 0.52
		buf[i] = clampf(sin(p1) * 0.72 + n, -1.0, 1.0) * 0.84 * env
	return _samples_to_wav(buf)

func _make_nova_charge() -> AudioStreamWAV:
	var dur: float = 0.22
	var count: int = int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var p1: float = 0.0
	var p2: float = 0.0
	for i in range(count):
		var u: float = float(i) / float(max(count - 1, 1))
		p1 += TAU * lerpf(180.0, 620.0, u * u) / float(MIX_RATE)
		p2 += TAU * lerpf(360.0, 980.0, u) / float(MIX_RATE)
		var env: float = pow(u, 0.65) * (1.0 - maxf(0.0, (u - 0.88) / 0.12))
		buf[i] = (sin(p1) * 0.5 + sin(p2) * 0.35) * 0.45 * env
	return _samples_to_wav(buf)

func _make_nova_boom() -> AudioStreamWAV:
	var dur: float = 0.62
	var count: int = int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var p1: float = 0.0
	var p2: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4096
	for i in range(count):
		var u: float = float(i) / float(max(count - 1, 1))
		p1 += TAU * lerpf(150.0, 32.0, pow(u, 0.48)) / float(MIX_RATE)
		p2 += TAU * lerpf(580.0, 140.0, u) / float(MIX_RATE)
		var env: float = minf(u * 20.0, 1.0) * pow(1.0 - u, 1.40)
		var rumble: float = rng.randf_range(-1.0, 1.0) * pow(1.0 - u, 1.9) * 0.42
		buf[i] = clampf(sin(p1) * 0.62 + sin(p2) * 0.24 + rumble, -1.0, 1.0) * 0.90 * env
	return _samples_to_wav(buf)

func _make_chord(freqs: Array, dur: float, amp: float) -> AudioStreamWAV:
	var count: int = int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var inv_n: float = 1.0 / float(max(freqs.size(), 1))
	for i in range(count):
		var t: float = float(i) / float(MIX_RATE)
		var u: float = float(i) / float(max(count - 1, 1))
		var env: float = minf(u * 14.0, 1.0) * pow(1.0 - u, 1.7)
		var s: float = 0.0
		for f in freqs:
			s += sin(TAU * float(f) * t)
		buf[i] = s * inv_n * amp * env
	return _samples_to_wav(buf)

func _make_fanfare(win: bool) -> AudioStreamWAV:
	var notes: Array = [392.0, 493.88, 587.33, 783.99] if win else [261.63, 233.08, 196.0, 146.83]
	var dur: float = 0.72
	var count: int = int(MIX_RATE * dur)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var seg: float = dur / float(notes.size())
	for i in range(count):
		var t: float = float(i) / float(MIX_RATE)
		var idx: int = mini(int(t / seg), notes.size() - 1)
		var local_t: float = t - float(idx) * seg
		var u: float = clampf(local_t / seg, 0.0, 1.0)
		var env: float = minf(u * 14.0, 1.0) * pow(1.0 - u * 0.65, 1.4)
		var f: float = float(notes[idx])
		var tail_fade: float = pow(1.0 - (t / dur), 0.7)
		buf[i] = (sin(TAU * f * t) * 0.7 + sin(TAU * f * 2.0 * t) * 0.22) * 0.44 * env * tail_fade
	return _samples_to_wav(buf)
