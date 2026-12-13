extends Node

const SAMPLE_RATE := 22050
const BGM_DIR := "res://assets/audio/bgm"
const SETTINGS_PATH := "user://audio_settings.json"
const BGM_BASE_DB := -9.0
const SFX_BASE_DB := -8.0
const BGM_SILENT_DB := -48.0

var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}

var _bgm_player: AudioStreamPlayer = null
var _bgm_streams: Dictionary = {}
var _bgm_tween: Tween = null
var _current_bgm := ""
var master_volume := 1.0
var bgm_volume := 0.80
var sfx_volume := 0.85
var bgm_muted := false
var sfx_muted := false

func _ready() -> void:
	load_audio_settings()
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.volume_db = _get_effective_sfx_db()
		add_child(p)
		_players.append(p)

	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.volume_db = _get_effective_bgm_db()
	add_child(_bgm_player)

	_streams["step"] = _build_tone([[190.0, 0.032]], "triangle", 0.24)
	_streams["dash"] = _build_sweep(340.0, 620.0, 0.042, "triangle", 0.20)
	_streams["pickup"] = _build_tone([[523.25, 0.055], [659.25, 0.055], [783.99, 0.08]], "square", 0.35)
	_streams["equip"] = _build_tone([[440.0, 0.06], [554.37, 0.06], [659.25, 0.06], [880.0, 0.14]], "square", 0.4)
	_streams["special_buff"] = _build_special_buff_sfx()
	_streams["knockback"] = _build_knockback_sfx()
	_streams["door"] = _build_tone([[330.0, 0.06], [440.0, 0.09]], "triangle", 0.4)
	_streams["hit"] = _build_tone([[160.0, 0.04], [110.0, 0.05], [220.0, 0.04]], "square", 0.4)
	_streams["crit"] = _build_tone([[330.0, 0.035], [660.0, 0.04], [987.77, 0.075]], "square", 0.45)
	_streams["slash"] = _build_tone([[1120.0, 0.018], [720.0, 0.022], [310.0, 0.032]], "triangle", 0.42)
	_streams["retreat"] = _build_tone([[440.0, 0.04], [330.0, 0.045], [220.0, 0.06]], "triangle", 0.36)
	_streams["hextech"] = _build_tone([[392.0, 0.06], [523.25, 0.06], [659.25, 0.07], [783.99, 0.14]], "triangle", 0.45)
	_streams["error"] = _build_tone([[150.0, 0.07], [115.0, 0.10]], "square", 0.35)
	_streams["stairs"] = _build_tone([[392.0, 0.05], [493.88, 0.05], [587.33, 0.07]], "triangle", 0.35)
	_streams["warp"] = _build_tone([[523.25, 0.04], [783.99, 0.04], [1046.5, 0.08]], "triangle", 0.35)
	_streams["hazard"] = _build_tone([[140.0, 0.04], [95.0, 0.08]], "square", 0.38)
	_streams["shop"] = _build_tone([[587.33, 0.05], [739.99, 0.05], [880.0, 0.10]], "square", 0.35)
	_streams["victory"] = _build_tone([
		[523.25, 0.09], [659.25, 0.09], [783.99, 0.09], [1046.5, 0.18],
		[783.99, 0.09], [1046.5, 0.30]
	], "square", 0.45)

func _get_effective_bgm_db() -> float:
	var lin := master_volume * bgm_volume
	if bgm_muted or lin <= 0.001:
		return -80.0
	return BGM_BASE_DB + linear_to_db(lin)

func _get_effective_sfx_db() -> float:
	var lin := master_volume * sfx_volume
	if sfx_muted or lin <= 0.001:
		return -80.0
	return SFX_BASE_DB + linear_to_db(lin)

func apply_volumes() -> void:
	var sfx_db := _get_effective_sfx_db()
	for p in _players:
		p.volume_db = sfx_db
	if _bgm_player:
		_kill_bgm_tween()
		var lin := master_volume * bgm_volume
		if bgm_muted or lin <= 0.001:
			_bgm_player.stop()
		else:
			_bgm_player.volume_db = _get_effective_bgm_db()
			if not _bgm_player.playing and not _current_bgm.is_empty():
				var stream := _get_or_build_bgm(_current_bgm)
				if stream:
					_bgm_player.stream = stream
					_bgm_player.play()

func set_master_volume(v: float) -> void:
	master_volume = clampf(v, 0.0, 1.0)
	apply_volumes()
	save_audio_settings()

func set_bgm_volume(v: float) -> void:
	bgm_volume = clampf(v, 0.0, 1.0)
	apply_volumes()
	save_audio_settings()

func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	apply_volumes()
	save_audio_settings()

func set_bgm_muted(m: bool) -> void:
	bgm_muted = m
	apply_volumes()
	save_audio_settings()

func set_sfx_muted(m: bool) -> void:
	sfx_muted = m
	apply_volumes()
	save_audio_settings()

func reset_audio_defaults() -> void:
	master_volume = 1.0
	bgm_volume = 0.80
	sfx_volume = 0.85
	bgm_muted = false
	sfx_muted = false
	apply_volumes()
	save_audio_settings()

func save_audio_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f == null:
		return
	var payload := {
		"master_volume": master_volume,
		"bgm_volume": bgm_volume,
		"sfx_volume": sfx_volume,
		"bgm_muted": bgm_muted,
		"sfx_muted": sfx_muted,
	}
	f.store_string(JSON.stringify(payload))
	f.close()

func load_audio_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		var d: Dictionary = parsed
		master_volume = clampf(float(d.get("master_volume", 1.0)), 0.0, 1.0)
		bgm_volume = clampf(float(d.get("bgm_volume", 0.80)), 0.0, 1.0)
		sfx_volume = clampf(float(d.get("sfx_volume", 0.85)), 0.0, 1.0)
		bgm_muted = bool(d.get("bgm_muted", false))
		sfx_muted = bool(d.get("sfx_muted", false))

func play(sfx_name: String) -> void:
	if sfx_muted or master_volume * sfx_volume <= 0.001:
		return
	if not _streams.has(sfx_name):
		return
	var sfx_db := _get_effective_sfx_db()
	for p in _players:
		if not p.playing:
			p.volume_db = sfx_db
			p.stream = _streams[sfx_name]
			p.play()
			return
	_players[0].volume_db = sfx_db
	_players[0].stream = _streams[sfx_name]
	_players[0].play()

func play_map_bgm(theme_idx: int) -> void:
	var idx := posmod(theme_idx, 4) + 1
	play_bgm("bgm_act%d" % idx)

func play_battle_bgm(_is_boss: bool = false) -> void:
	# Battle BGM intentionally disabled so floor BGM plays uninterrupted during fast runs
	pass

func _kill_bgm_tween() -> void:
	if _bgm_tween != null and is_instance_valid(_bgm_tween):
		_bgm_tween.kill()
	_bgm_tween = null

func play_bgm(track_name: String) -> void:
	if _bgm_player == null:
		return
	if _current_bgm == track_name and _bgm_player.playing:
		return
	_current_bgm = track_name
	_kill_bgm_tween()
	if bgm_muted or master_volume * bgm_volume <= 0.001:
		_bgm_player.stop()
		return
	var stream := _get_or_build_bgm(track_name)
	if stream == null:
		return
	var target_db := _get_effective_bgm_db()
	if not is_inside_tree():
		_bgm_player.stream = stream
		_bgm_player.volume_db = target_db
		_bgm_player.play()
		return
	var fade_in_start := minf(target_db - 16.0, -28.0)
	if _bgm_player.playing:
		# Smooth crossfade: fade out old act BGM, swap, fade in new act BGM
		_bgm_tween = create_tween()
		_bgm_tween.tween_property(_bgm_player, "volume_db", BGM_SILENT_DB, 0.35)
		_bgm_tween.tween_callback(func():
			if bgm_muted or master_volume * bgm_volume <= 0.001 or _current_bgm != track_name:
				return
			_bgm_player.stream = stream
			_bgm_player.volume_db = fade_in_start
			_bgm_player.play()
		)
		_bgm_tween.tween_property(_bgm_player, "volume_db", target_db, 0.45)
	else:
		_bgm_player.stream = stream
		_bgm_player.volume_db = fade_in_start
		_bgm_player.play()
		_bgm_tween = create_tween()
		_bgm_tween.tween_property(_bgm_player, "volume_db", target_db, 0.45)

func stop_bgm() -> void:
	_current_bgm = ""
	_kill_bgm_tween()
	if _bgm_player == null or not _bgm_player.playing:
		return
	if not is_inside_tree():
		_bgm_player.stop()
		return
	_bgm_tween = create_tween()
	_bgm_tween.tween_property(_bgm_player, "volume_db", BGM_SILENT_DB, 0.65)
	_bgm_tween.tween_callback(func():
		if _current_bgm.is_empty() and _bgm_player:
			_bgm_player.stop()
			_bgm_player.volume_db = _get_effective_bgm_db()
	)

func toggle_bgm() -> bool:
	set_bgm_muted(not bgm_muted)
	return not bgm_muted

func _midi_to_hz(midi: int) -> float:
	if midi <= 0:
		return 0.0
	return 440.0 * pow(2.0, float(midi - 69) / 12.0)

func _build_tone(notes: Array, wave: String, amp: float) -> AudioStreamWAV:
	var total_samples := 0
	for n in notes:
		total_samples += int(float(n[1]) * SAMPLE_RATE)

	var data := PackedByteArray()
	data.resize(total_samples * 2)
	var offset := 0

	for n in notes:
		var freq: float = float(n[0])
		var dur: float = float(n[1])
		var count := int(dur * SAMPLE_RATE)
		for i in range(count):
			var t := float(i) / float(SAMPLE_RATE)
			var env := 1.0
			var progress := float(i) / float(maxi(1, count))
			if progress > 0.75:
				env = (1.0 - progress) / 0.25
			var phase := fmod(t * freq, 1.0)
			var val := 0.0
			if wave == "square":
				val = 1.0 if phase < 0.5 else -1.0
			else:
				val = 4.0 * absf(phase - 0.5) - 1.0
			var sample := int(clampf(val * amp * env, -1.0, 1.0) * 32767.0)
			data[offset] = sample & 0xFF
			data[offset + 1] = (sample >> 8) & 0xFF
			offset += 2

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav

func _build_sweep(f0: float, f1: float, dur: float, wave: String, amp: float) -> AudioStreamWAV:
	var count := int(dur * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var p := float(i) / float(maxi(1, count))
		var freq := lerpf(f0, f1, p)
		phase = fmod(phase + freq / float(SAMPLE_RATE), 1.0)
		var env := (1.0 - p) * (1.0 - p)
		var val := (1.0 if phase < 0.5 else -1.0) if wave == "square" else (4.0 * absf(phase - 0.5) - 1.0)
		var sample := int(clampf(val * amp * env, -1.0, 1.0) * 32767.0)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav

func _build_special_buff_sfx() -> AudioStreamWAV:
	# Radiant 8-bit rising arpeggio fanfare with sparkling upper harmony for relics / hextech / special buffs
	var notes := [523.25, 659.25, 783.99, 987.77, 1046.50, 1318.51, 1567.98]
	var step_dur := 0.055
	var tail_dur := 0.24
	var total_dur := step_dur * float(notes.size() - 1) + tail_dur
	var count := int(total_dur * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)

	var phase_a := 0.0
	var phase_b := 0.0
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var idx := mini(notes.size() - 1, int(t / step_dur))
		var local_t := t - float(idx) * step_dur
		var cur_dur := tail_dur if idx == notes.size() - 1 else step_dur
		var f := float(notes[idx])
		# Slight sparkle vibrato on the final high note
		if idx == notes.size() - 1:
			f *= (1.0 + 0.012 * sin(t * 48.0))
		phase_a = fmod(phase_a + f / float(SAMPLE_RATE), 1.0)
		phase_b = fmod(phase_b + (f * 0.5) / float(SAMPLE_RATE), 1.0)
		var w_a := 1.0 if phase_a < 0.25 else -1.0 # 25% pulse lead
		var w_b := 4.0 * absf(phase_b - 0.5) - 1.0 # warm triangle octave below
		var env := clampf(1.0 - (local_t / cur_dur) * 0.65, 0.0, 1.0)
		if idx == notes.size() - 1:
			env = pow(clampf(1.0 - local_t / tail_dur, 0.0, 1.0), 1.2)
		var val := (w_a * 0.28 + w_b * 0.18) * env
		var sample := int(clampf(val, -1.0, 1.0) * 32767.0)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav

func _build_knockback_sfx() -> AudioStreamWAV:
	# Punchy 8-bit impact THWACK + cartoon launch pitch-up + crisp shatter pop!
	var dur := 0.24
	var count := int(dur * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 808123
	for i in range(count):
		var t := float(i) / float(SAMPLE_RATE)
		var val := 0.0
		if t < 0.055:
			# Low punchy impact thud + short noise burst
			var p := t / 0.055
			var f := lerpf(210.0, 68.0, p)
			phase = fmod(phase + f / float(SAMPLE_RATE), 1.0)
			var sq := 1.0 if phase < 0.5 else -1.0
			var noise := rng.randf_range(-1.0, 1.0) * (1.0 - p)
			val = (sq * 0.42 + noise * 0.25) * (1.0 - p * 0.35)
		else:
			# Upward cartoon launch whoosh-boing!
			var p := (t - 0.055) / (dur - 0.055)
			var f := lerpf(260.0, 920.0, pow(p, 0.75))
			phase = fmod(phase + f / float(SAMPLE_RATE), 1.0)
			var tri := 4.0 * absf(phase - 0.5) - 1.0
			var pulse := 1.0 if phase < 0.25 else -1.0
			var env := pow(1.0 - p, 1.35)
			val = (tri * 0.28 + pulse * 0.16) * env
		var sample := int(clampf(val, -1.0, 1.0) * 32767.0)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav

func _get_or_build_bgm(track_name: String) -> AudioStreamWAV:
	if _bgm_streams.has(track_name):
		return _bgm_streams[track_name]

	var path := "%s/%s.wav" % [BGM_DIR, track_name]
	var stream := _load_bgm_wav(path)
	if stream:
		_bgm_streams[track_name] = stream
	return stream

func _load_bgm_wav(path: String) -> AudioStreamWAV:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("BGM wav not found: " + path)
		return null
	var file_len := f.get_length()
	if file_len < 44:
		f.close()
		return null
	var riff := f.get_buffer(4).get_string_from_ascii()
	f.get_32() # file size
	var wave := f.get_buffer(4).get_string_from_ascii()
	if riff != "RIFF" or wave != "WAVE":
		f.close()
		return null

	var channels := 2
	var sample_rate := 32000
	var bits := 16
	var pcm := PackedByteArray()

	while f.get_position() + 8 <= file_len:
		var chunk_id := f.get_buffer(4).get_string_from_ascii()
		var chunk_size := f.get_32()
		if chunk_id == "fmt ":
			var fmt_start := f.get_position()
			var _audio_fmt := f.get_16()
			channels = f.get_16()
			sample_rate = f.get_32()
			var _byte_rate := f.get_32()
			var _block_align := f.get_16()
			bits = f.get_16()
			f.seek(fmt_start + chunk_size)
		elif chunk_id == "data":
			pcm = f.get_buffer(chunk_size)
			break
		else:
			f.seek(f.get_position() + chunk_size)
	f.close()

	if pcm.is_empty():
		return null

	var bytes_per_frame := maxi(1, channels * (bits / 8))
	var total_frames := pcm.size() / bytes_per_frame

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS if bits == 16 else AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = sample_rate
	wav.stereo = (channels >= 2)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = total_frames
	wav.data = pcm
	return wav
