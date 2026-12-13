extends SceneTree

# Offline high-quality 16-bit Stereo Retro/Chiptune BGM Composer & Preview Exporter
# Generates 4 completely distinct Act BGM themes for user review:
#   1. Act 1 (1-5F):  Quiet / Water Sanctuary (D Major / B Minor pentatonic, 84 BPM, 4/4)
#   2. Act 2 (6-10F): Starlight Observatory Waltz (F# Minor, 114 BPM, 3/4)
#   3. Act 3 (11-15F): Crimson Lava March (E Phrygian Dominant, 148 BPM, 4/4)
#   4. Act 4 (16-20F): Abyssal Boss Pipe Organ (C Harmonic Minor + Tritone, 96 BPM, 4/4)

const SAMPLE_RATE := 32000
const TABLE_SIZE := 4096
const TABLE_MASK := 4095
const OUT_DIR := "res://assets/audio/bgm_preview"
const GAME_OUT_DIR := "res://assets/audio/bgm"

const HOLD := -1
const REST := 0

var _sin_tab := PackedFloat32Array()

func _init() -> void:
	_build_wavetable()
	var args := OS.get_cmdline_user_args()
	var game_only := args.has("--game-only")
	var t0 := Time.get_ticks_msec()

	var abs_game_dir := ProjectSettings.globalize_path(GAME_OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_game_dir)

	var t1 := _compose_act1_water()
	var t2 := _compose_act2_starlight()
	var t3 := _compose_act3_lava()
	var t4 := _compose_act4_organ()

	print("=== Exporting 4 Seamless Game BGM Tracks (32kHz 16-bit Stereo, 1x Loop) ===")
	_export_track(abs_game_dir.path_join("bgm_act1.wav"), t1, 1, "")
	_export_track(abs_game_dir.path_join("bgm_act2.wav"), t2, 1, "")
	_export_track(abs_game_dir.path_join("bgm_act3.wav"), t3, 1, "")
	_export_track(abs_game_dir.path_join("bgm_act4.wav"), t4, 1, "")

	if not game_only:
		var abs_dir := ProjectSettings.globalize_path(OUT_DIR)
		DirAccess.make_dir_recursive_absolute(abs_dir)
		print("=== Exporting 4 Preview Tracks (2x Loop + Resolving Outro) ===")
		_export_track(abs_dir.path_join("01_act1_quiet_water_1F-5F.wav"), t1, 2, "act1")
		_export_track(abs_dir.path_join("02_act2_starlight_waltz_6F-10F.wav"), t2, 2, "act2")
		_export_track(abs_dir.path_join("03_act3_crimson_forge_11F-15F.wav"), t3, 2, "act3")
		_export_track(abs_dir.path_join("04_act4_evil_organ_16F-20F.wav"), t4, 2, "act4")

	var elapsed := float(Time.get_ticks_msec() - t0) / 1000.0
	print("=== Done in %.2fs ===" % elapsed)
	quit(0)

func _build_wavetable() -> void:
	_sin_tab.resize(TABLE_SIZE)
	for i in range(TABLE_SIZE):
		_sin_tab[i] = sin(TAU * float(i) / float(TABLE_SIZE))

func _fast_sin(phase: float) -> float:
	var idx := int(phase * float(TABLE_SIZE)) & TABLE_MASK
	return _sin_tab[idx]

func _midi_hz(midi: int) -> float:
	if midi <= 0:
		return 0.0
	return 440.0 * pow(2.0, float(midi - 69) / 12.0)

# Parses a step array containing MIDI notes, REST (0), and HOLD (-1)
# into note spans: [{midi, start_step, len_steps}]
func _steps_to_spans(steps: Array) -> Array:
	var spans: Array = []
	var n := steps.size()
	var i := 0
	while i < n:
		var m := int(steps[i])
		if m > 0:
			var j := i + 1
			while j < n and int(steps[j]) == HOLD:
				j += 1
			spans.append({"midi": m, "start": i, "len": j - i})
			i = j
		else:
			i += 1
	return spans

# Adds a synthesized voice track into stereo buffers L/R using wrap-around indexing
func _render_spans(
	buf_l: PackedFloat32Array,
	buf_r: PackedFloat32Array,
	spans: Array,
	step_samples: int,
	inst: String,
	amp: float,
	pan: float, # -1.0 (L) to +1.0 (R)
	extra_release_sec: float = 0.08
) -> void:
	var total := buf_l.size()
	var inv_sr := 1.0 / float(SAMPLE_RATE)
	var gain_l := amp * sqrt(0.5 * (1.0 - clampf(pan, -1.0, 1.0)))
	var gain_r := amp * sqrt(0.5 * (1.0 + clampf(pan, -1.0, 1.0)))
	var rel_samples := int(extra_release_sec * float(SAMPLE_RATE))

	for sp in spans:
		var midi: int = sp["midi"]
		var start_idx: int = int(sp["start"]) * step_samples
		var dur_samples: int = int(sp["len"]) * step_samples
		var render_len := dur_samples + rel_samples
		var freq := _midi_hz(midi)
		var ph := 0.0
		var ph2 := 0.0
		var ph3 := 0.0

		for k in range(render_len):
			var t := float(k) * inv_sr
			var note_dur := float(dur_samples) * inv_sr
			var env := 1.0
			var val := 0.0

			match inst:
				"water_bell":
					# Serene crystalline water-bell: soft attack, bell decay, warm harmonics
					var atk := minf(1.0, t / 0.012)
					var dec := exp(-t * 2.15)
					if k >= dur_samples:
						var rp := float(k - dur_samples) / float(maxi(1, rel_samples))
						dec *= maxf(0.0, 1.0 - rp)
					env = atk * dec
					var f_cur := freq * (1.0 + 0.0025 * _fast_sin(t * 4.5))
					ph = fmod(ph + f_cur * inv_sr, 1.0)
					val = _fast_sin(ph) * 0.72 + _fast_sin(ph * 2.0) * 0.22 * exp(-t * 4.0) + _fast_sin(ph * 3.0) * 0.09 * exp(-t * 6.5)

				"water_harp":
					# Rippling soft triangle+sine harp pluck
					var atk := minf(1.0, t / 0.008)
					var dec := exp(-t * 3.2)
					if k >= dur_samples:
						var rp := float(k - dur_samples) / float(maxi(1, rel_samples))
						dec *= maxf(0.0, 1.0 - rp)
					env = atk * dec
					ph = fmod(ph + freq * inv_sr, 1.0)
					var tri := 4.0 * absf(ph - 0.5) - 1.0
					val = _fast_sin(ph) * 0.58 + tri * 0.36 + _fast_sin(ph * 2.0) * 0.08 * exp(-t * 5.0)

				"water_pad":
					# Deep calm warm sub-pad
					var atk := minf(1.0, t / 0.09)
					var rel := 1.0
					if k >= dur_samples:
						rel = maxf(0.0, 1.0 - float(k - dur_samples) / float(maxi(1, rel_samples)))
					env = atk * rel * (0.85 + 0.15 * _fast_sin(t * 0.8))
					ph = fmod(ph + freq * inv_sr, 1.0)
					ph2 = fmod(ph2 + (freq * 1.002) * inv_sr, 1.0)
					val = _fast_sin(ph) * 0.65 + _fast_sin(ph2) * 0.25 + _fast_sin(ph * 2.0) * 0.10

				"water_drop":
					# Authentic tiny water droplet "plip" (quick upward pitch bend sine)
					if t > 0.14:
						break
					var p := t / 0.14
					var f_cur := freq * (0.72 + 0.48 * pow(p, 0.55))
					ph = fmod(ph + f_cur * inv_sr, 1.0)
					env = minf(1.0, t / 0.004) * exp(-p * 5.5)
					val = _fast_sin(ph)

				"star_flute":
					# Expressive arcane ocarina / triangle flute with delayed vibrato
					var atk := minf(1.0, t / 0.025)
					var rel := 1.0
					if k >= dur_samples:
						rel = maxf(0.0, 1.0 - float(k - dur_samples) / float(maxi(1, rel_samples)))
					env = atk * rel
					var vib_depth := clampf((t - 0.12) * 3.0, 0.0, 1.0) * 0.007
					var f_cur := freq * (1.0 + vib_depth * _fast_sin(t * 5.6))
					ph = fmod(ph + f_cur * inv_sr, 1.0)
					var tri := 4.0 * absf(ph - 0.5) - 1.0
					val = tri * 0.65 + _fast_sin(ph) * 0.28 + _fast_sin(ph * 2.0) * 0.10

				"music_box":
					# Sparkling 12.5% pulse + bell chime
					var atk := minf(1.0, t / 0.004)
					var dec := exp(-t * 4.5)
					if k >= dur_samples:
						dec *= maxf(0.0, 1.0 - float(k - dur_samples) / float(maxi(1, rel_samples)))
					env = atk * dec
					ph = fmod(ph + freq * inv_sr, 1.0)
					var p12 := 1.0 if ph < 0.125 else -1.0
					val = _fast_sin(ph) * 0.55 + p12 * 0.22 * exp(-t * 6.0) + _fast_sin(ph * 3.0) * 0.14 * exp(-t * 8.0)

				"pizz_bass":
					# Plucked warm waltz bass
					var atk := minf(1.0, t / 0.006)
					var dec := exp(-t * 3.8)
					if k >= dur_samples:
						dec *= maxf(0.0, 1.0 - float(k - dur_samples) / float(maxi(1, rel_samples)))
					env = atk * dec
					ph = fmod(ph + freq * inv_sr, 1.0)
					var tri := 4.0 * absf(ph - 0.5) - 1.0
					val = tri * 0.72 + _fast_sin(ph * 0.5) * 0.28

				"lava_lead":
					# Fiery 25% pulse retro lead with sharp attack & heroic vibrato
					var atk := minf(1.0, t / 0.005)
					var sus := 0.85 if t < note_dur * 0.88 else maxf(0.0, 1.0 - (t - note_dur * 0.88) / maxf(0.02, note_dur * 0.12))
					if k >= dur_samples:
						sus = maxf(0.0, 1.0 - float(k - dur_samples) / float(maxi(1, rel_samples))) * 0.35
					env = atk * sus
					var vib := 0.006 * clampf((t - 0.10) * 4.0, 0.0, 1.0) * _fast_sin(t * 6.5)
					ph = fmod(ph + freq * (1.0 + vib) * inv_sr, 1.0)
					# Slightly band-limited 25% pulse blend so it's punchy without ear-piercing fizz
					var pulse := 1.0 if ph < 0.25 else -1.0
					val = pulse * 0.62 + _fast_sin(ph) * 0.26 + _fast_sin(ph * 2.0) * 0.12

				"lava_harm":
					# Secondary 50% square harmony
					var atk := minf(1.0, t / 0.006)
					var rel := 1.0
					if k >= dur_samples:
						rel = maxf(0.0, 1.0 - float(k - dur_samples) / float(maxi(1, rel_samples)))
					env = atk * rel * (0.55 + 0.45 * exp(-t * 4.0))
					ph = fmod(ph + freq * inv_sr, 1.0)
					var sq := 1.0 if ph < 0.5 else -1.0
					val = sq * 0.50 + _fast_sin(ph) * 0.35

				"lava_bass":
					# Driving gritty chug bass
					var atk := minf(1.0, t / 0.004)
					var dec := 0.72 + 0.28 * exp(-t * 10.0)
					if k >= dur_samples:
						dec *= maxf(0.0, 1.0 - float(k - dur_samples) / float(maxi(1, rel_samples)))
					env = atk * dec
					ph = fmod(ph + freq * inv_sr, 1.0)
					var tri := 4.0 * absf(ph - 0.5) - 1.0
					var saw := 2.0 * ph - 1.0
					val = tri * 0.55 + saw * 0.28 + _fast_sin(ph) * 0.22

				"organ_chord":
					# Massive Gothic Cathedral Pipe Organ (sustained long ranks: 16', 8', 4', 2-2/3', 2')
					# Slow majestic wind-chest attack (45ms), full sustained pressure, rich detuned chorus
					var atk := minf(1.0, t / 0.045)
					var rel := 1.0
					if k >= dur_samples:
						rel = maxf(0.0, 1.0 - float(k - dur_samples) / float(maxi(1, rel_samples)))
					# Subtle ominous breath tremulant
					var trem := 1.0 + 0.025 * _fast_sin(t * 3.8)
					env = atk * rel * trem
					ph = fmod(ph + freq * inv_sr, 1.0)
					ph2 = fmod(ph2 + (freq * 1.0032) * inv_sr, 1.0)
					ph3 = fmod(ph3 + (freq * 0.9968) * inv_sr, 1.0)
					var rank8 := (_fast_sin(ph) + _fast_sin(ph2) * 0.65 + _fast_sin(ph3) * 0.65) * 0.26
					var rank4 := _fast_sin(ph * 2.0) * 0.24 + _fast_sin(ph2 * 2.0) * 0.12
					var rank_quint := _fast_sin(ph * 3.0) * 0.14
					var rank2 := _fast_sin(ph * 4.0) * 0.11
					var rank_tierce := _fast_sin(ph * 5.0) * 0.05
					var rank_sharp := _fast_sin(ph * 6.0) * 0.04
					val = rank8 + rank4 + rank_quint + rank2 + rank_tierce + rank_sharp

				"organ_pedal":
					# Earth-shaking 16-foot + 32-foot cathedral pedal pipe
					var atk := minf(1.0, t / 0.06)
					var rel := 1.0
					if k >= dur_samples:
						rel = maxf(0.0, 1.0 - float(k - dur_samples) / float(maxi(1, rel_samples)))
					env = atk * rel
					ph = fmod(ph + freq * inv_sr, 1.0)
					ph2 = fmod(ph2 + (freq * 1.0025) * inv_sr, 1.0)
					# Fundamental + octave + 3rd harmonic for dark growling weight
					val = _fast_sin(ph) * 0.56 + _fast_sin(ph2 * 2.0) * 0.28 + _fast_sin(ph * 3.0) * 0.13 + _fast_sin(ph * 4.0) * 0.07

				"organ_reed":
					# Sinister Gothic Upper-Manual Organ Reed / Trumpet Stop for evil boss lead
					var atk := minf(1.0, t / 0.025)
					var rel := 1.0
					if k >= dur_samples:
						rel = maxf(0.0, 1.0 - float(k - dur_samples) / float(maxi(1, rel_samples)))
					env = atk * rel
					var vib := 0.005 * clampf((t - 0.18) * 2.5, 0.0, 1.0) * _fast_sin(t * 5.2)
					ph = fmod(ph + freq * (1.0 + vib) * inv_sr, 1.0)
					ph2 = fmod(ph2 + freq * (1.0028 + vib) * inv_sr, 1.0)
					# Nasal brassy organ reed (rich odd + even harmonics)
					val = (
						_fast_sin(ph) * 0.34 +
						_fast_sin(ph2 * 2.0) * 0.26 +
						_fast_sin(ph * 3.0) * 0.20 +
						_fast_sin(ph2 * 4.0) * 0.12 +
						_fast_sin(ph * 5.0) * 0.08 +
						_fast_sin(ph * 6.0) * 0.05 +
						_fast_sin(ph * 7.0) * 0.03
					)

				"doom_bell":
					# Dark cathedral tubular bell toll (inharmonic metallic overtones)
					var atk := minf(1.0, t / 0.006)
					var dec := exp(-t * 1.25)
					if k >= dur_samples:
						dec *= maxf(0.0, 1.0 - float(k - dur_samples) / float(maxi(1, rel_samples)))
					env = atk * dec
					ph = fmod(ph + freq * inv_sr, 1.0)
					ph2 = fmod(ph2 + (freq * 2.756) * inv_sr, 1.0)
					ph3 = fmod(ph3 + (freq * 5.404) * inv_sr, 1.0)
					val = _fast_sin(ph) * 0.55 + _fast_sin(ph * 2.0) * 0.25 * exp(-t * 1.8) + _fast_sin(ph2) * 0.14 * exp(-t * 3.2) + _fast_sin(ph3) * 0.07 * exp(-t * 5.0)

			var out_v := val * env
			var idx := (start_idx + k) % total
			buf_l[idx] += out_v * gain_l
			buf_r[idx] += out_v * gain_r

# Renders percussion hits (kick, snare, hat, brush, timpani) with wrap-around
func _render_drums(
	buf_l: PackedFloat32Array,
	buf_r: PackedFloat32Array,
	pattern: Array, # strings: "K", "S", "H", "B" (brush), "T" (doom timpani), ""
	step_samples: int,
	amp: float,
	seed_val: int
) -> void:
	var total := buf_l.size()
	var inv_sr := 1.0 / float(SAMPLE_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	for s in range(pattern.size()):
		var hit := str(pattern[s])
		if hit.is_empty():
			continue
		var start_idx := s * step_samples
		match hit:
			"K":
				var len_s := int(0.14 * float(SAMPLE_RATE))
				var ph := 0.0
				for k in range(len_s):
					var p := float(k) / float(len_s)
					var f := lerpf(145.0, 42.0, pow(p, 0.55))
					ph = fmod(ph + f * inv_sr, 1.0)
					var v := _fast_sin(ph) * exp(-p * 5.0) * amp * 0.95
					var idx := (start_idx + k) % total
					buf_l[idx] += v
					buf_r[idx] += v
			"S":
				var len_s := int(0.11 * float(SAMPLE_RATE))
				var ph := 0.0
				for k in range(len_s):
					var p := float(k) / float(len_s)
					ph = fmod(ph + lerpf(220.0, 130.0, p) * inv_sr, 1.0)
					var body := _fast_sin(ph) * exp(-p * 9.0) * 0.45
					var noise := rng.randf_range(-1.0, 1.0) * exp(-p * 6.5) * 0.65
					var v := (body + noise) * amp * 0.62
					var idx := (start_idx + k) % total
					buf_l[idx] += v * 0.95
					buf_r[idx] += v * 1.05
			"H":
				var len_s := int(0.038 * float(SAMPLE_RATE))
				for k in range(len_s):
					var p := float(k) / float(len_s)
					var v := rng.randf_range(-1.0, 1.0) * exp(-p * 9.0) * amp * 0.26
					var idx := (start_idx + k) % total
					buf_l[idx] += v * 1.1
					buf_r[idx] += v * 0.9
			"B":
				# Soft waltz brush tick
				var len_s := int(0.05 * float(SAMPLE_RATE))
				for k in range(len_s):
					var p := float(k) / float(len_s)
					var v := rng.randf_range(-1.0, 1.0) * exp(-p * 7.5) * amp * 0.16
					var idx := (start_idx + k) % total
					buf_l[idx] += v * 0.85
					buf_r[idx] += v * 1.15
			"T":
				# Massive booming cathedral doom timpani (C2 = 65.4Hz)
				var len_s := int(0.65 * float(SAMPLE_RATE))
				var ph := 0.0
				var ph2 := 0.0
				for k in range(len_s):
					var p := float(k) / float(len_s)
					var f := lerpf(98.0, 65.4, minf(1.0, p * 6.0))
					ph = fmod(ph + f * inv_sr, 1.0)
					ph2 = fmod(ph2 + (f * 1.5) * inv_sr, 1.0)
					var noise := rng.randf_range(-1.0, 1.0) * exp(-p * 28.0) * 0.25
					var v := (_fast_sin(ph) * 0.78 + _fast_sin(ph2) * 0.22 + noise) * exp(-p * 3.8) * amp * 1.05
					var idx := (start_idx + k) % total
					buf_l[idx] += v
					buf_r[idx] += v

# Seamless wrap-around stereo reverb / echo (zero seam at loop point!)
func _apply_wrap_reverb(
	buf_l: PackedFloat32Array,
	buf_r: PackedFloat32Array,
	taps_ms_l: Array,
	taps_ms_r: Array,
	gains: Array,
	wet: float
) -> void:
	var n := buf_l.size()
	var dry_l := buf_l.duplicate()
	var dry_r := buf_r.duplicate()
	var sr_ms := float(SAMPLE_RATE) / 1000.0

	for t_i in range(taps_ms_l.size()):
		var dl := int(float(taps_ms_l[t_i]) * sr_ms) % n
		var dr := int(float(taps_ms_r[t_i]) * sr_ms) % n
		var g := float(gains[t_i]) * wet
		# Cross-feed slight stereo width on odd taps
		var cross := (t_i % 2 == 1)
		for i in range(n):
			var sl := (i - dl + n) % n
			var sr := (i - dr + n) % n
			if cross:
				buf_l[i] += dry_r[sl] * g
				buf_r[i] += dry_l[sr] * g
			else:
				buf_l[i] += dry_l[sl] * g
				buf_r[i] += dry_r[sr] * g

# Gentle one-pole low-pass warmth filter (wrap-around) + soft-clip normalization
func _master_stereo(buf_l: PackedFloat32Array, buf_r: PackedFloat32Array, lp_alpha: float, target_peak: float = 0.88) -> Dictionary:
	var n := buf_l.size()
	if lp_alpha < 0.999:
		# Warm up filter state from tail for seamless loop
		var yl := buf_l[n - 1]
		var yr := buf_r[n - 1]
		for i in range(maxi(0, n - 512), n):
			yl = yl + lp_alpha * (buf_l[i] - yl)
			yr = yr + lp_alpha * (buf_r[i] - yr)
		for i in range(n):
			yl = yl + lp_alpha * (buf_l[i] - yl)
			yr = yr + lp_alpha * (buf_r[i] - yr)
			buf_l[i] = yl
			buf_r[i] = yr

	var peak := 0.001
	for i in range(n):
		peak = maxf(peak, maxf(absf(buf_l[i]), absf(buf_r[i])))
	var scale := target_peak / peak
	for i in range(n):
		# Gentle tanh soft-clip safeguard
		buf_l[i] = tanh(buf_l[i] * scale * 1.05) * 0.95
		buf_r[i] = tanh(buf_r[i] * scale * 1.05) * 0.95
	return {"l": buf_l, "r": buf_r}

# ==============================================================================
# TRACK 1: ACT 1 (1-5F) — 寂静之水 (Quiet Water Sanctuary)
# D Major / B Minor pentatonic, 84 BPM, 4/4, 16 bars (128 eighth-note steps, ~45.7s)
# Wait: 12 bars or 8 bars? Let's do 12 bars (96 steps = 34.3s) or 16 bars (128 steps = 45.7s).
# At 92 BPM, 12 bars = 31.3s; 16 bars at 92 BPM = 41.7s. Let's use 88 BPM, 12 bars? No, 16 bars is classic A-A'-B-A''!
# 88 BPM, 16 bars = 64 beats = 43.6s — calm, unhurried, deeply atmospheric!
# ==============================================================================
func _compose_act1_water() -> Dictionary:
	var bpm := 88.0
	var steps := 128 # 16 bars * 8 eighth-notes
	var step_samples := int(round((60.0 / bpm * 0.5) * float(SAMPLE_RATE)))
	var total := steps * step_samples
	var buf_l := PackedFloat32Array(); buf_l.resize(total)
	var buf_r := PackedFloat32Array(); buf_r.resize(total)

	# 1. Crystalline Water-Bell Lead (spacious, lyrical, serene)
	var H := HOLD
	var R := REST
	var lead := [
		# Bar 1-4 (Dmaj7 -> Bm7 -> Gmaj7 -> A6) — gentle awakening over still water
		78, H, H, 76, 74, H, 69, H,
		71, H, H, 74, 76, H, H, R,
		74, H, 71, H, 69, H, 66, H,
		69, H, H, H, H, H, R, R,
		# Bar 5-8 (Dmaj7 -> Bm9 -> Gmaj7 -> A7sus4 -> A) — floating higher shimmer
		78, H, 81, H, 83, H, 81, 78,
		76, H, H, 74, 71, H, H, R,
		74, H, 76, 78, 76, H, 74, 71,
		73, H, H, H, 76, H, R, R,
		# Bar 9-12 (Gmaj7 -> F#m7 -> Em7 -> Bm7) — reflective B-section (deep pool)
		83, H, H, 81, 78, H, 76, H,
		81, H, H, 78, 76, H, 73, H,
		79, H, 78, H, 76, H, 74, H,
		78, H, H, H, H, H, R, R,
		# Bar 13-16 (Gmaj7 -> Aadd9 -> Bm7 -> Dmaj9) — peaceful resolution into stillness
		74, H, 76, H, 78, H, 81, H,
		76, H, H, 74, 73, H, 69, H,
		71, H, 74, H, 76, H, 73, H,
		74, H, H, H, H, H, R, R,
	]

	# 2. Rippling Water Harp Arpeggio (flowing 8th notes, soft undulating pattern)
	var harp := [
		# Bar 1-4
		62, 66, 69, 73, 69, 66, 62, 69,
		59, 62, 66, 69, 66, 62, 59, 66,
		55, 59, 62, 66, 62, 59, 55, 62,
		57, 61, 64, 69, 64, 61, 57, 64,
		# Bar 5-8
		62, 66, 69, 74, 73, 69, 66, 69,
		59, 62, 66, 73, 69, 66, 62, 66,
		55, 59, 62, 66, 71, 66, 62, 59,
		57, 62, 64, 69, 64, 61, 57, 61,
		# Bar 9-12
		55, 59, 62, 66, 69, 66, 62, 59,
		54, 57, 61, 64, 69, 64, 61, 57,
		52, 55, 59, 62, 66, 62, 59, 55,
		59, 62, 66, 69, 71, 69, 66, 62,
		# Bar 13-16
		55, 59, 62, 66, 62, 59, 55, 62,
		57, 61, 64, 69, 64, 61, 57, 64,
		59, 62, 66, 69, 66, 62, 59, 66,
		62, 66, 69, 73, 74, 73, 69, 66,
	]

	# 3. Deep Still Pool Pad / Sustained Bass (whole-note / half-note holds)
	var pad := [
		50, H, H, H, H, H, H, H,
		47, H, H, H, H, H, H, H,
		43, H, H, H, H, H, H, H,
		45, H, H, H, H, H, H, H,
		50, H, H, H, H, H, H, H,
		47, H, H, H, H, H, H, H,
		43, H, H, H, H, H, H, H,
		45, H, H, H, 45, H, H, H,
		43, H, H, H, H, H, H, H,
		42, H, H, H, H, H, H, H,
		40, H, H, H, H, H, H, H,
		47, H, H, H, H, H, H, H,
		43, H, H, H, H, H, H, H,
		45, H, H, H, H, H, H, H,
		47, H, H, H, 45, H, H, H,
		50, H, H, H, H, H, H, H,
	]

	# 4. Sparse Cavern Water Droplets (delicate high "plip" accents in quiet spaces)
	var drops := []
	drops.resize(steps)
	for i in range(steps):
		drops[i] = R
	drops[6] = 86; drops[15] = 90; drops[29] = 86; drops[31] = 93
	drops[47] = 88; drops[61] = 90; drops[63] = 86; drops[78] = 93
	drops[93] = 90; drops[95] = 86; drops[110] = 88; drops[125] = 90; drops[127] = 93

	_render_spans(buf_l, buf_r, _steps_to_spans(lead), step_samples, "water_bell", 0.34, 0.12, 0.45)
	_render_spans(buf_l, buf_r, _steps_to_spans(harp), step_samples, "water_harp", 0.21, -0.28, 0.25)
	_render_spans(buf_l, buf_r, _steps_to_spans(pad), step_samples, "water_pad", 0.30, 0.0, 0.30)
	_render_spans(buf_l, buf_r, _steps_to_spans(drops), step_samples, "water_drop", 0.16, 0.48, 0.02)

	# Spacious water-cavern ping-pong delay + gentle reverb
	_apply_wrap_reverb(
		buf_l, buf_r,
		[255.0, 511.0, 767.0, 1022.0, 1340.0],
		[340.0, 681.0, 1022.0, 1190.0, 1520.0],
		[0.34, 0.24, 0.16, 0.10, 0.06],
		0.68
	)
	return _master_stereo(buf_l, buf_r, 0.55, 0.84)

# ==============================================================================
# TRACK 2: ACT 2 (6-10F) — 星辉圆舞曲 (Starlight Observatory Waltz)
# F# Minor, 116 BPM, 3/4 Waltz Time, 16 bars (96 eighth-note steps, ~24.8s)
# ==============================================================================
func _compose_act2_starlight() -> Dictionary:
	var bpm := 116.0
	var steps := 96 # 16 bars * 6 eighth-notes (3/4 meter!)
	var step_samples := int(round((60.0 / bpm * 0.5) * float(SAMPLE_RATE)))
	var total := steps * step_samples
	var buf_l := PackedFloat32Array(); buf_l.resize(total)
	var buf_r := PackedFloat32Array(); buf_r.resize(total)

	var H := HOLD
	var R := REST

	# 1. Arcane Flute Lead (graceful, mysterious 3/4 waltz melody)
	var lead := [
		# Bar 1-4 (F#m -> Bm -> C#7 -> F#m)
		73, H, 78, 81, 80, 78,
		74, H, 78, 83, 81, 78,
		77, H, 80, 83, 81, 80,
		78, H, H, H, R, R,
		# Bar 5-8 (Dmaj7 -> A -> G#dim -> C#7)
		81, H, 78, 74, 78, 81,
		80, H, 76, 73, 76, 80,
		78, H, 74, 71, 74, 78,
		77, H, H, 80, H, R,
		# Bar 9-12 (B section: soaring starry climax: Bm -> E -> A -> D)
		83, H, 81, 78, 81, 83,
		85, H, 83, 80, 76, 80,
		81, H, 80, 76, 73, 76,
		78, H, 81, 86, 85, 81,
		# Bar 13-16 (G#m7b5 -> C#7 -> F#m -> C#7 turnaround)
		80, H, 78, 74, 71, 74,
		77, H, 80, 85, 83, 80,
		78, H, H, 73, H, R,
		78, H, H, H, R, R,
	]

	# 2. Sparkling Music-Box Waltz Accompaniment (beats 2 & 3 twinkling arps)
	var box := [
		R, R, 69, 73, 78, 73,
		R, R, 71, 74, 78, 74,
		R, R, 71, 77, 80, 77,
		R, R, 69, 73, 78, 73,
		R, R, 69, 74, 78, 74,
		R, R, 69, 73, 76, 73,
		R, R, 68, 71, 74, 71,
		R, R, 71, 77, 80, 77,
		R, R, 71, 74, 78, 74,
		R, R, 71, 76, 80, 76,
		R, R, 69, 73, 76, 73,
		R, R, 69, 74, 78, 74,
		R, R, 68, 71, 74, 71,
		R, R, 71, 77, 80, 77,
		R, R, 69, 73, 78, 73,
		R, R, 69, 73, 78, 81,
	]

	# 3. Pizzicato Waltz Bass (Beat 1 roots + gentle Beat 3 fifth pickup)
	var bass := [
		42, H, R, R, 49, R,
		47, H, R, R, 54, R,
		49, H, R, R, 44, R,
		42, H, R, R, 49, R,
		50, H, R, R, 45, R,
		45, H, R, R, 52, R,
		44, H, R, R, 50, R,
		49, H, R, R, 44, R,
		47, H, R, R, 54, R,
		52, H, R, R, 47, R,
		45, H, R, R, 52, R,
		50, H, R, R, 45, R,
		44, H, R, R, 50, R,
		49, H, R, R, 44, R,
		42, H, R, R, 49, R,
		42, H, R, R, 49, R,
	]

	# 4. Soft Waltz Brush Rhythm (oom - ch - ch)
	var drums := []
	drums.resize(steps)
	for b in range(16):
		var o := b * 6
		drums[o + 0] = ""
		drums[o + 1] = ""
		drums[o + 2] = "B"
		drums[o + 3] = ""
		drums[o + 4] = "B"
		drums[o + 5] = ""

	_render_spans(buf_l, buf_r, _steps_to_spans(lead), step_samples, "star_flute", 0.34, -0.10, 0.22)
	_render_spans(buf_l, buf_r, _steps_to_spans(box), step_samples, "music_box", 0.22, 0.35, 0.25)
	_render_spans(buf_l, buf_r, _steps_to_spans(bass), step_samples, "pizz_bass", 0.36, -0.05, 0.14)
	_render_drums(buf_l, buf_r, drums, step_samples, 0.25, 202602)

	_apply_wrap_reverb(
		buf_l, buf_r,
		[170.0, 345.0, 520.0, 740.0],
		[210.0, 415.0, 620.0, 850.0],
		[0.28, 0.18, 0.11, 0.06],
		0.55
	)
	return _master_stereo(buf_l, buf_r, 0.68, 0.86)

# ==============================================================================
# TRACK 3: ACT 3 (11-15F) — 猩红熔炉行军 (Crimson Lava Fortress March)
# E Phrygian Dominant (E F G# A B C D), 148 BPM, 4/4, 16 bars (128 steps, ~25.9s)
# ==============================================================================
func _compose_act3_lava() -> Dictionary:
	var bpm := 148.0
	var steps := 128 # 16 bars * 8 eighth-notes
	var step_samples := int(round((60.0 / bpm * 0.5) * float(SAMPLE_RATE)))
	var total := steps * step_samples
	var buf_l := PackedFloat32Array(); buf_l.resize(total)
	var buf_r := PackedFloat32Array(); buf_r.resize(total)

	var H := HOLD
	var R := REST

	# 1. Fiery Phrygian 25% Pulse Lead
	var lead := [
		# Bar 1-4: Exotic fiery riff (E - F - G# - B - C - B - G# - F - E)
		76, H, 77, 80, 83, H, 84, 83,
		80, 77, 76, R, 77, 76, 74, R,
		76, H, 77, 80, 83, 84, 86, 84,
		83, H, H, R, 80, 77, 76, R,
		# Bar 5-8: Rising tension (Am -> F -> Dm -> E7)
		81, H, 84, 83, 81, 80, 77, 76,
		77, H, 81, 80, 77, 76, 74, 72,
		74, H, 77, 76, 74, 72, 71, 74,
		76, H, 80, H, 83, H, R, R,
		# Bar 9-12: B section heroic volcanic climax (high register!)
		88, H, 89, 88, 86, 84, 83, H,
		84, H, 86, 84, 83, 81, 80, H,
		81, 83, 84, 86, 88, H, 84, 81,
		83, H, H, R, 80, 83, 88, R,
		# Bar 13-16: Fierce Phrygian descent & turnaround
		89, H, 88, 84, 83, H, 80, 77,
		84, H, 83, 81, 80, H, 77, 76,
		77, 80, 81, 83, 84, 83, 80, 77,
		76, H, H, H, R, 76, 77, 80,
	]

	# 2. Harmonizing Square Counter-Voice (adds thick 8-bit metal power in B section & accents)
	var harm := [
		# Bar 1-8: Rhythmic stabs & harmony
		64, R, 65, 68, 71, R, 72, 71,
		68, R, 64, R, 65, R, 62, R,
		64, R, 65, 68, 71, R, 74, 72,
		71, H, R, R, 68, 65, 64, R,
		69, H, 72, 71, 69, R, 65, 64,
		65, H, 69, 68, 65, R, 62, 60,
		62, H, 65, 64, 62, R, 59, 62,
		64, H, 68, H, 71, H, R, R,
		# Bar 9-16: Full harmonized third/sixth counter-lead!
		80, H, 81, 80, 77, 76, 76, H,
		76, H, 77, 76, 74, 72, 71, H,
		72, 74, 76, 77, 80, H, 76, 72,
		76, H, H, R, 71, 76, 80, R,
		81, H, 80, 76, 76, H, 71, 69,
		76, H, 74, 72, 71, H, 69, 68,
		69, 71, 72, 76, 77, 76, 71, 69,
		68, H, H, H, R, 64, 65, 68,
	]

	# 3. Relentless Galloping Lava Bass
	var bass := [
		# Bar 1-4 (E -> F -> E -> Dm/E)
		40, 40, 41, 40, 40, 47, 41, 40,
		40, 40, 41, 40, 38, 38, 41, 38,
		40, 40, 41, 40, 40, 47, 48, 47,
		40, 40, 47, 40, 44, 41, 40, 47,
		# Bar 5-8 (Am -> F -> Dm -> E)
		45, 45, 52, 45, 45, 45, 48, 45,
		41, 41, 48, 41, 41, 41, 45, 41,
		38, 38, 45, 38, 38, 38, 41, 38,
		40, 40, 44, 40, 47, 44, 40, 47,
		# Bar 9-12 (E -> Am -> F -> E)
		40, 40, 52, 40, 41, 41, 48, 41,
		45, 45, 52, 45, 43, 43, 50, 43,
		41, 41, 48, 41, 38, 38, 45, 38,
		40, 40, 47, 40, 44, 47, 52, 47,
		# Bar 13-16 (F -> Dm -> F -> E)
		41, 41, 48, 41, 40, 40, 47, 40,
		38, 38, 45, 38, 40, 40, 44, 40,
		41, 41, 45, 41, 47, 47, 44, 41,
		40, 40, 47, 40, 40, 40, 41, 44,
	]

	# 4. Driving 8-bit Action Drum Kit with fills at Bar 8 & Bar 16
	var drums := []
	drums.resize(steps)
	for b in range(16):
		var o := b * 8
		if b == 7 or b == 15:
			# Drum fill
			drums[o + 0] = "K"; drums[o + 1] = "H"; drums[o + 2] = "S"; drums[o + 3] = "K"
			drums[o + 4] = "S"; drums[o + 5] = "S"; drums[o + 6] = "K"; drums[o + 7] = "S"
		else:
			drums[o + 0] = "K"; drums[o + 1] = "H"; drums[o + 2] = "S"; drums[o + 3] = "H"
			drums[o + 4] = "K"; drums[o + 5] = "K"; drums[o + 6] = "S"; drums[o + 7] = "H"

	_render_spans(buf_l, buf_r, _steps_to_spans(lead), step_samples, "lava_lead", 0.28, -0.18, 0.06)
	_render_spans(buf_l, buf_r, _steps_to_spans(harm), step_samples, "lava_harm", 0.16, 0.24, 0.06)
	_render_spans(buf_l, buf_r, _steps_to_spans(bass), step_samples, "lava_bass", 0.34, 0.0, 0.04)
	_render_drums(buf_l, buf_r, drums, step_samples, 0.36, 202603)

	_apply_wrap_reverb(
		buf_l, buf_r,
		[95.0, 195.0, 310.0],
		[115.0, 230.0, 360.0],
		[0.20, 0.11, 0.05],
		0.38
	)
	return _master_stereo(buf_l, buf_r, 0.78, 0.88)

# ==============================================================================
# TRACK 4: ACT 4 (16-20F) — 终焉管风琴 (Abyssal Boss Pipe Organ)
# C Harmonic Minor + Evil Tritone (F#) + Dark Phrygian (Db)
# 94 BPM, 4/4, 16 bars (128 eighth-note steps, ~40.8s)
# Heavy sustained pipe-organ long chords + booming 16' pedal + sinister reed lead + doom timpani & bell
# ==============================================================================
func _compose_act4_organ() -> Dictionary:
	var bpm := 94.0
	var steps := 128 # 16 bars * 8 eighth-notes
	var step_samples := int(round((60.0 / bpm * 0.5) * float(SAMPLE_RATE)))
	var total := steps * step_samples
	var buf_l := PackedFloat32Array(); buf_l.resize(total)
	var buf_r := PackedFloat32Array(); buf_r.resize(total)

	var H := HOLD
	var R := REST

	# 1. MASSIVE SUSTAINED PIPE ORGAN CHORDS (3-voice polyphonic long tones!)
	# Progression (16 bars of crushing gothic dread):
	# A (1-8):  Cm (2 bars) -> Ab/C -> F#dim7 (tritone!) -> G7 (2 bars) -> Db (Phrygian evil!) -> G7b9
	# B (9-16): Fm -> Cm/G -> F#dim7 -> G7 -> Ab -> F#dim7 -> G7sus4 -> G7 (resolves back into Bar 1 Cm!)
	var chord_low := [
		# Bar 1-4: Cm -> Cm -> Ab/C -> F#dim7
		48, H, H, H, H, H, H, H,
		48, H, H, H, H, H, H, H,
		48, H, H, H, H, H, H, H,
		48, H, H, H, H, H, H, H,
		# Bar 5-8: G7 -> G7 -> Dbmaj (dark Phrygian!) -> G7b9
		47, H, H, H, H, H, H, H,
		47, H, H, H, H, H, H, H,
		49, H, H, H, H, H, H, H,
		47, H, H, H, H, H, H, H,
		# Bar 9-12: Fm -> Cm/G -> F#dim7 -> G7
		48, H, H, H, H, H, H, H,
		48, H, H, H, H, H, H, H,
		48, H, H, H, H, H, H, H,
		47, H, H, H, H, H, H, H,
		# Bar 13-16: Ab -> F#dim7 -> Gsus4 -> G7
		48, H, H, H, H, H, H, H,
		48, H, H, H, H, H, H, H,
		48, H, H, H, 47, H, H, H,
		47, H, H, H, H, H, H, H,
	]

	var chord_mid := [
		# Bar 1-4
		51, H, H, H, H, H, H, H,
		51, H, H, H, H, H, H, H,
		51, H, H, H, H, H, H, H,
		54, H, H, H, H, H, H, H, # F# tritone!
		# Bar 5-8
		53, H, H, H, H, H, H, H,
		53, H, H, H, H, H, H, H,
		53, H, H, H, H, H, H, H,
		53, H, H, H, H, H, H, H,
		# Bar 9-12
		53, H, H, H, H, H, H, H,
		51, H, H, H, H, H, H, H,
		54, H, H, H, H, H, H, H, # F# tritone!
		53, H, H, H, H, H, H, H,
		# Bar 13-16
		51, H, H, H, H, H, H, H,
		54, H, H, H, H, H, H, H,
		55, H, H, H, 53, H, H, H,
		53, H, H, H, H, H, H, H,
	]

	var chord_top := [
		# Bar 1-4
		55, H, H, H, H, H, H, H,
		55, H, H, H, H, H, H, H,
		56, H, H, H, H, H, H, H, # Ab!
		57, H, H, H, H, H, H, H, # A (dim7)
		# Bar 5-8
		55, H, H, H, H, H, H, H,
		56, H, H, H, H, H, H, H, # G7b9 tension!
		56, H, H, H, H, H, H, H, # Db (F-Ab)
		56, H, H, H, 55, H, H, H,
		# Bar 9-12
		56, H, H, H, H, H, H, H,
		55, H, H, H, H, H, H, H,
		57, H, H, H, H, H, H, H,
		55, H, H, H, H, H, H, H,
		# Bar 13-16
		56, H, H, H, H, H, H, H,
		57, H, H, H, H, H, H, H,
		60, H, H, H, 59, H, H, H, # Dramatic C -> B suspension
		56, H, H, H, 59, H, H, H, # Evil Ab -> B augmented 2nd pull to C!
	]

	# 2. BOOMING 16-FOOT CATHEDRAL PEDAL BASS (crushing long pedal tones)
	var pedal := [
		36, H, H, H, H, H, H, H, # C2
		36, H, H, H, 34, H, H, H, # C2 -> Bb1
		32, H, H, H, H, H, H, H, # Ab1
		30, H, H, H, H, H, H, H, # F#1 (crushing tritone bass!)
		31, H, H, H, H, H, H, H, # G1
		31, H, H, H, 35, H, H, H, # G1 -> B1
		37, H, H, H, H, H, H, H, # Db2 (Phrygian menace!)
		31, H, H, H, H, H, H, H, # G1
		41, H, H, H, H, H, H, H, # F2
		39, H, H, H, H, H, H, H, # Eb2
		42, H, H, H, H, H, H, H, # F#2
		43, H, H, H, 31, H, H, H, # G2 -> G1
		32, H, H, H, H, H, H, H, # Ab1
		30, H, H, H, H, H, H, H, # F#1
		31, H, H, H, H, H, H, H, # G1
		31, H, H, H, 31, H, 35, H, # G1 -> B1
	]

	# 3. SINISTER GOTHIC ORGAN REED LEAD (long oppressive held tones + menacing Baroque ornaments)
	var reed := [
		# Bar 1-4: Ominous long sustained notes with slow regal dread
		72, H, H, H, H, H, 71, 72, # C5 (long!) ... B4-C5
		75, H, H, H, H, H, 74, 72, # Eb5 (long!) ... D5-C5
		68, H, H, H, H, H, 72, 75, # Ab4 (long!) ... C5-Eb5
		78, H, H, H, H, H, 75, 72, # F#5 (EVIL TRITONE SCREAM!) ... Eb5-C5
		# Bar 5-8: Heavy descending doom + dark Phrygian whisper
		71, H, H, H, H, H, 74, 71, # B4 (long!)
		67, H, H, H, 74, H, 72, 71, # G4 -> D5-C5-B4
		73, H, H, H, H, H, 72, 68, # Db5 (long Phrygian dread!) ... C5-Ab4
		71, H, H, H, H, H, R, R,   # B4 (ominous pause)
		# Bar 9-12: Apocalyptic rising organ climax (higher, louder, terrifying!)
		77, H, H, H, 80, H, 77, 75, # F5 -> Ab5 -> F5-Eb5
		75, H, H, H, 72, H, 75, 79, # Eb5 -> C5 -> Eb5-G5
		78, H, H, H, 81, H, 78, 75, # F#5 -> A5 -> F#5-Eb5 (diminished arpeggio!)
		79, H, H, H, 74, H, 71, 74, # G5 -> D5 -> B4-D5
		# Bar 13-16: Crushing finale before loop
		80, H, H, H, H, H, 79, 77, # Ab5 (towering long note!)
		78, H, H, H, H, H, 75, 72, # F#5 (tritone hold!)
		79, H, H, H, 74, H, 71, 72, # G5 -> D5 -> B4-C5
		74, H, 71, H, 67, H, 71, H, # D5 -> B4 -> G4 -> B4 (pulls back to C5!)
	]

	# 4. Distant Dark Cathedral Tubular Bell Tolls (Bars 1, 5, 9, 13, 15)
	var bells := []
	bells.resize(steps)
	for i in range(steps):
		bells[i] = R
	bells[0] = 60; bells[1] = H; bells[2] = H; bells[3] = H; bells[4] = H; bells[5] = H
	bells[32] = 55; bells[33] = H; bells[34] = H; bells[35] = H; bells[36] = H; bells[37] = H
	bells[64] = 65; bells[65] = H; bells[66] = H; bells[67] = H; bells[68] = H; bells[69] = H
	bells[96] = 56; bells[97] = H; bells[98] = H; bells[99] = H; bells[100] = H; bells[101] = H
	bells[112] = 55; bells[113] = H; bells[114] = H; bells[115] = H; bells[116] = H; bells[117] = H

	# 5. Solemn Doom Timpani Strikes (heavy slow war-drum pulse, not pop drums!)
	var drums := []
	drums.resize(steps)
	for i in range(steps):
		drums[i] = ""
	for b in range(16):
		var o := b * 8
		drums[o + 0] = "T"
		if b >= 8:
			# Second half adds heavy ominous beat-3 timpani & pickup roll
			drums[o + 4] = "T"
		if b == 7 or b == 15:
			drums[o + 6] = "T"

	_render_spans(buf_l, buf_r, _steps_to_spans(chord_low), step_samples, "organ_chord", 0.24, -0.32, 0.28)
	_render_spans(buf_l, buf_r, _steps_to_spans(chord_mid), step_samples, "organ_chord", 0.22, 0.0, 0.28)
	_render_spans(buf_l, buf_r, _steps_to_spans(chord_top), step_samples, "organ_chord", 0.22, 0.32, 0.28)
	_render_spans(buf_l, buf_r, _steps_to_spans(pedal), step_samples, "organ_pedal", 0.38, 0.0, 0.32)
	_render_spans(buf_l, buf_r, _steps_to_spans(reed), step_samples, "organ_reed", 0.26, 0.08, 0.26)
	_render_spans(buf_l, buf_r, _steps_to_spans(bells), step_samples, "doom_bell", 0.19, -0.45, 0.60)
	_render_drums(buf_l, buf_r, drums, step_samples, 0.32, 202604)

	# Huge dark cathedral acoustic reverb (long tail, wide stereo)
	_apply_wrap_reverb(
		buf_l, buf_r,
		[110.0, 245.0, 410.0, 620.0, 890.0, 1210.0],
		[145.0, 295.0, 480.0, 710.0, 990.0, 1340.0],
		[0.34, 0.26, 0.20, 0.14, 0.09, 0.05],
		0.72
	)
	return _master_stereo(buf_l, buf_r, 0.62, 0.88)

# Renders a complete musical tonic-resolution ending + natural reverb ring-out
# so preview WAVs finish like complete standalone pieces instead of cutting off abruptly.
func _build_outro_tail(track_id: String) -> Dictionary:
	var outro_sec := 4.8
	var total := int(outro_sec * float(SAMPLE_RATE))
	var buf_l := PackedFloat32Array(); buf_l.resize(total)
	var buf_r := PackedFloat32Array(); buf_r.resize(total)

	match track_id:
		"act1":
			var step_s := int(round((60.0 / 88.0 * 0.5) * float(SAMPLE_RATE)))
			_render_spans(buf_l, buf_r, [{"midi": 50, "start": 0, "len": 6}], step_s, "water_pad", 0.30, 0.0, 1.8)
			_render_spans(buf_l, buf_r, [{"midi": 74, "start": 0, "len": 6}], step_s, "water_bell", 0.32, 0.10, 1.8)
			_render_spans(buf_l, buf_r, [{"midi": 78, "start": 1, "len": 5}], step_s, "water_bell", 0.22, -0.15, 1.6)
			_render_spans(buf_l, buf_r, [
				{"midi": 62, "start": 0, "len": 2},
				{"midi": 66, "start": 1, "len": 2},
				{"midi": 69, "start": 2, "len": 2},
				{"midi": 74, "start": 3, "len": 3},
			], step_s, "water_harp", 0.20, -0.25, 1.2)
			_render_spans(buf_l, buf_r, [{"midi": 86, "start": 5, "len": 1}], step_s, "water_drop", 0.14, 0.45, 0.05)
			_apply_wrap_reverb(
				buf_l, buf_r,
				[255.0, 511.0, 767.0, 1022.0, 1340.0],
				[340.0, 681.0, 1022.0, 1190.0, 1520.0],
				[0.34, 0.24, 0.16, 0.10, 0.06],
				0.65
			)
		"act2":
			var step_s := int(round((60.0 / 116.0 * 0.5) * float(SAMPLE_RATE)))
			_render_spans(buf_l, buf_r, [{"midi": 42, "start": 0, "len": 6}], step_s, "pizz_bass", 0.36, -0.05, 1.2)
			_render_spans(buf_l, buf_r, [{"midi": 78, "start": 0, "len": 6}], step_s, "star_flute", 0.32, -0.10, 1.4)
			_render_spans(buf_l, buf_r, [
				{"midi": 69, "start": 0, "len": 2},
				{"midi": 73, "start": 1, "len": 2},
				{"midi": 78, "start": 2, "len": 2},
				{"midi": 81, "start": 3, "len": 3},
			], step_s, "music_box", 0.22, 0.32, 1.2)
			_apply_wrap_reverb(
				buf_l, buf_r,
				[170.0, 345.0, 520.0, 740.0],
				[210.0, 415.0, 620.0, 850.0],
				[0.28, 0.18, 0.11, 0.06],
				0.55
			)
		"act3":
			var step_s := int(round((60.0 / 148.0 * 0.5) * float(SAMPLE_RATE)))
			_render_spans(buf_l, buf_r, [{"midi": 40, "start": 0, "len": 6}], step_s, "lava_bass", 0.36, 0.0, 0.9)
			_render_spans(buf_l, buf_r, [{"midi": 76, "start": 0, "len": 6}], step_s, "lava_lead", 0.28, -0.18, 1.0)
			_render_spans(buf_l, buf_r, [{"midi": 71, "start": 0, "len": 6}], step_s, "lava_harm", 0.18, 0.22, 1.0)
			_render_spans(buf_l, buf_r, [{"midi": 68, "start": 0, "len": 6}], step_s, "lava_harm", 0.14, 0.0, 1.0)
			_render_drums(buf_l, buf_r, ["K", "S", "", ""], step_s, 0.42, 202633)
			_apply_wrap_reverb(
				buf_l, buf_r,
				[95.0, 195.0, 310.0, 460.0],
				[115.0, 230.0, 360.0, 520.0],
				[0.24, 0.15, 0.09, 0.05],
				0.45
			)
		"act4":
			var step_s := int(round((60.0 / 94.0 * 0.5) * float(SAMPLE_RATE)))
			# Colossal resolving Cm cathedral pipe-organ chord + doom timpani + tubular bell
			_render_spans(buf_l, buf_r, [{"midi": 36, "start": 0, "len": 6}], step_s, "organ_pedal", 0.40, 0.0, 1.9)
			_render_spans(buf_l, buf_r, [{"midi": 48, "start": 0, "len": 6}], step_s, "organ_chord", 0.25, -0.32, 1.8)
			_render_spans(buf_l, buf_r, [{"midi": 51, "start": 0, "len": 6}], step_s, "organ_chord", 0.23, 0.0, 1.8)
			_render_spans(buf_l, buf_r, [{"midi": 55, "start": 0, "len": 6}], step_s, "organ_chord", 0.23, 0.32, 1.8)
			_render_spans(buf_l, buf_r, [{"midi": 72, "start": 0, "len": 6}], step_s, "organ_reed", 0.26, 0.08, 1.6)
			_render_spans(buf_l, buf_r, [{"midi": 60, "start": 0, "len": 6}], step_s, "doom_bell", 0.22, -0.45, 2.0)
			_render_drums(buf_l, buf_r, ["T"], step_s, 0.38, 202644)
			_apply_wrap_reverb(
				buf_l, buf_r,
				[110.0, 245.0, 410.0, 620.0, 890.0, 1210.0],
				[145.0, 295.0, 480.0, 710.0, 990.0, 1340.0],
				[0.34, 0.26, 0.20, 0.14, 0.09, 0.05],
				0.72
			)

	# Smooth fade-out on the last 1.2s so the WAV ends in absolute clean silence
	var fade_len := int(1.2 * float(SAMPLE_RATE))
	var fade_start := total - fade_len
	for i in range(fade_start, total):
		var g := maxf(0.0, 1.0 - float(i - fade_start) / float(fade_len))
		g = g * g
		buf_l[i] *= g
		buf_r[i] *= g

	return _master_stereo(buf_l, buf_r, 0.65, 0.84)

# Writes a standard 16-bit Stereo RIFF WAV file: `loops` seamless cycles + complete resolving outro
func _export_track(abs_path: String, stereo: Dictionary, loops: int = 2, track_id: String = "") -> void:
	var buf_l: PackedFloat32Array = stereo["l"]
	var buf_r: PackedFloat32Array = stereo["r"]
	var one_len := buf_l.size()
	var outro_l := PackedFloat32Array()
	var outro_r := PackedFloat32Array()
	if not track_id.is_empty():
		var outro := _build_outro_tail(track_id)
		outro_l = outro["l"]
		outro_r = outro["r"]
	var outro_len := outro_l.size()
	var total_frames := one_len * loops + outro_len
	var data_bytes := total_frames * 4 # 2 channels * 2 bytes

	var pcm := PackedByteArray()
	pcm.resize(data_bytes)
	var off := 0
	for _lp in range(loops):
		for i in range(one_len):
			var sl := int(clampf(buf_l[i], -1.0, 1.0) * 32767.0)
			var sr := int(clampf(buf_r[i], -1.0, 1.0) * 32767.0)
			pcm[off + 0] = sl & 0xFF
			pcm[off + 1] = (sl >> 8) & 0xFF
			pcm[off + 2] = sr & 0xFF
			pcm[off + 3] = (sr >> 8) & 0xFF
			off += 4
	# Append complete tonic resolution & natural decay tail
	# Blend first 64 samples with loop tail so there's zero discontinuity
	var xfade := mini(64, mini(one_len, outro_len))
	for i in range(outro_len):
		var vl := outro_l[i]
		var vr := outro_r[i]
		if i < xfade:
			var w := float(i) / float(xfade)
			vl = lerpf(buf_l[i], vl, w)
			vr = lerpf(buf_r[i], vr, w)
		var sl := int(clampf(vl, -1.0, 1.0) * 32767.0)
		var sr := int(clampf(vr, -1.0, 1.0) * 32767.0)
		pcm[off + 0] = sl & 0xFF
		pcm[off + 1] = (sl >> 8) & 0xFF
		pcm[off + 2] = sr & 0xFF
		pcm[off + 3] = (sr >> 8) & 0xFF
		off += 4

	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		push_error("Failed to open for write: " + abs_path)
		return
	# RIFF header
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + data_bytes)
	f.store_buffer("WAVE".to_ascii_buffer())
	# fmt chunk
	f.store_buffer("fmt ".to_ascii_buffer())
	f.store_32(16) # PCM chunk size
	f.store_16(1)  # PCM format
	f.store_16(2)  # Stereo
	f.store_32(SAMPLE_RATE)
	f.store_32(SAMPLE_RATE * 4) # byte rate
	f.store_16(4)  # block align
	f.store_16(16) # bits per sample
	# data chunk
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(data_bytes)
	f.store_buffer(pcm)
	f.close()

	var loop_sec := float(one_len) / float(SAMPLE_RATE)
	var total_sec := float(total_frames) / float(SAMPLE_RATE)
	print("  [OK] %s  (1 loop = %.1fs, preview %dx + outro = %.1fs, %.2f MB)" % [
		abs_path.get_file(), loop_sec, loops, total_sec, float(44 + data_bytes) / (1024.0 * 1024.0)
	])
