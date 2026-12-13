extends Control
## Samurai Iaijutsu Duel View (<= 0.5s per round)
##
## Each combat round plays in ROUND_DUR (0.44s < 0.5s):
##   0.00 - 0.11s: Both pixel sprites dash inward and cross past each other with afterimages
##   0.11 - 0.28s: Stage dims to dramatic samurai blackout while sword/claw slash arcs flash;
##                 at 0.24s the round settles via CombatEngine.step_round()
##   0.28 - 0.44s: Stage brightens back with impact flash, HP bar drain, recoil, and callouts
## Pressing Q at any instant retreats immediately while preserving all settled HP damage!

const CombatEngine = preload("res://scripts/combat_engine.gd")
const GameData = preload("res://scripts/game_data.gd")

signal round_settled(ev: Dictionary, battle: Dictionary)
signal duel_finished(outcome: String, battle: Dictionary)

const STAGE_W := 620.0
const STAGE_H := 330.0
const ROUND_DUR := 0.44      # Strictly <= 0.50s per round
const DASH_END := 0.11
const SETTLE_TIME := 0.24
const DARK_END := 0.28
const END_HOLD_DUR := 0.22

var textures: Dictionary = {}
var font: Font
var sfx = null

var active := false
var battle: Dictionary = {}
var _rng: RandomNumberGenerator = null
var _hero_name := "Gemini 猫猫"
var _hero_sprite := "hero"
var _hero_eff_max_hp := 600
var _monster_name := ""
var _monster_sprite := ""
var _monster_is_boss := false
var _monster_traits_str := ""

var _round_time := 0.0
var _round_settled_flag := false
var _end_holding := false
var _end_timer := 0.0
var _end_outcome := ""
var _last_ev: Dictionary = {}

var _disp_hero_ratio := 1.0
var _disp_m_ratio := 1.0
var _disp_m_barrier := 0.0
var _shake_mag := 0.0
var _sparks: Array[Dictionary] = []
var _callouts: Array[Dictionary] = []
var _slash_rng := RandomNumberGenerator.new()
var _retreat_btn: Button

func _ready() -> void:
	_slash_rng.randomize()
	custom_minimum_size = Vector2(STAGE_W, STAGE_H)
	size = custom_minimum_size
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP

	_retreat_btn = Button.new()
	_retreat_btn.text = "撤退 (Q)"
	_retreat_btn.focus_mode = Control.FOCUS_NONE
	_retreat_btn.position = Vector2(STAGE_W - 116.0, STAGE_H - 42.0)
	_retreat_btn.size = Vector2(102.0, 30.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#7f1d1d")
	sb.border_color = Color("#f87171")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	var sb_h := sb.duplicate()
	sb_h.bg_color = Color("#991b1b")
	sb_h.border_color = Color("#fca5a5")
	_retreat_btn.add_theme_stylebox_override("normal", sb)
	_retreat_btn.add_theme_stylebox_override("hover", sb_h)
	_retreat_btn.add_theme_stylebox_override("pressed", sb_h)
	_retreat_btn.add_theme_color_override("font_color", Color("#fef2f2"))
	_retreat_btn.pressed.connect(request_retreat)
	add_child(_retreat_btn)

func start_duel(p_battle: Dictionary, p_rng: RandomNumberGenerator, hero_name: String, hero_sprite: String, hero_eff_max: int) -> void:
	battle = p_battle
	_rng = p_rng
	_hero_name = hero_name
	_hero_sprite = hero_sprite
	_hero_eff_max_hp = maxi(1, hero_eff_max)
	var m: Dictionary = battle["monster"]
	_monster_name = str(m.get("name", "怪物"))
	_monster_sprite = str(m.get("sprite", "slime_green"))
	_monster_is_boss = bool(battle.get("is_boss", false))
	var t_arr: Array[String] = []
	for t in battle.get("traits", []):
		var info: Dictionary = GameData.TRAIT_INFO.get(str(t), {})
		if not info.is_empty():
			t_arr.append("[%s]" % str(info["name"]))
	_monster_traits_str = "".join(t_arr)

	_round_time = 0.0
	_round_settled_flag = false
	_end_holding = false
	_end_timer = 0.0
	_end_outcome = ""
	_last_ev = {}
	_sparks.clear()
	_callouts.clear()
	_shake_mag = 0.0

	_disp_hero_ratio = clampf(float(int(battle["hero_hp"])) / float(_hero_eff_max_hp), 0.0, 1.0)
	_disp_m_ratio = clampf(float(int(battle["m_hp"])) / float(maxi(1, int(battle["m_max_hp"]))), 0.0, 1.0)
	var mb_max := int(battle["m_max_barrier"])
	_disp_m_barrier = clampf(float(int(battle["m_barrier"])) / float(maxi(1, mb_max)), 0.0, 1.0) if mb_max > 0 else 0.0

	active = true
	if _retreat_btn:
		_retreat_btn.disabled = false
	queue_redraw()

func request_retreat() -> void:
	if not active:
		return
	if _end_holding:
		# Battle already reached final lethal/victory settlement; finish cleanly
		_finish_now(_end_outcome)
		return
	active = false
	if sfx:
		sfx.play("retreat")
	duel_finished.emit("retreat", battle)

func _finish_now(outcome: String) -> void:
	active = false
	_end_holding = false
	duel_finished.emit(outcome, battle)

func _process(delta: float) -> void:
	if not active:
		return
	advance(delta)

## Public deterministic stepper (called by _process and headless integration tests)
func advance(delta: float) -> void:
	if not active:
		return
	var dt := minf(delta, 0.12)

	# Smoothly animate displayed HP bars toward actual settled values
	var target_h := clampf(float(int(battle["hero_hp"])) / float(_hero_eff_max_hp), 0.0, 1.0)
	var target_m := clampf(float(int(battle["m_hp"])) / float(maxi(1, int(battle["m_max_hp"]))), 0.0, 1.0)
	var mb_max := int(battle["m_max_barrier"])
	var target_b := clampf(float(int(battle["m_barrier"])) / float(maxi(1, mb_max)), 0.0, 1.0) if mb_max > 0 else 0.0
	_disp_hero_ratio = lerpf(_disp_hero_ratio, target_h, minf(1.0, dt * 18.0))
	_disp_m_ratio = lerpf(_disp_m_ratio, target_m, minf(1.0, dt * 18.0))
	_disp_m_barrier = lerpf(_disp_m_barrier, target_b, minf(1.0, dt * 18.0))

	if _shake_mag > 0.0:
		_shake_mag = maxf(0.0, _shake_mag - dt * 36.0)

	for i in range(_sparks.size() - 1, -1, -1):
		var sp: Dictionary = _sparks[i]
		sp["t"] = float(sp["t"]) + dt
		sp["pos"] = Vector2(sp["pos"]) + Vector2(sp["vel"]) * dt
		sp["vel"] = Vector2(sp["vel"]) * maxf(0.0, 1.0 - dt * 6.5)
		if float(sp["t"]) >= float(sp["dur"]):
			_sparks.remove_at(i)

	for i in range(_callouts.size() - 1, -1, -1):
		var c: Dictionary = _callouts[i]
		c["t"] = float(c["t"]) + dt
		c["pos"] = Vector2(c["pos"]) + Vector2(0.0, -34.0 * dt)
		if float(c["t"]) >= float(c["dur"]):
			_callouts.remove_at(i)

	if _end_holding:
		_end_timer += dt
		queue_redraw()
		if _end_timer >= END_HOLD_DUR:
			_finish_now(_end_outcome)
		return

	_round_time += dt

	# Trigger round math settlement at the peak of the blackout clash!
	if not _round_settled_flag and _round_time >= SETTLE_TIME:
		_round_settled_flag = true
		_settle_current_round()

	if _round_time >= ROUND_DUR:
		if bool(battle["finished"]):
			_end_holding = true
			_end_timer = 0.0
			_end_outcome = "victory" if bool(battle["victory"]) else "defeat"
			if _retreat_btn:
				_retreat_btn.disabled = true
		else:
			_round_time = 0.0
			_round_settled_flag = false

	queue_redraw()

func _settle_current_round() -> void:
	_last_ev = CombatEngine.step_round(battle, "real", _rng, true)
	round_settled.emit(_last_ev, battle)

	var is_crit := bool(_last_ev.get("is_crit", false))
	var vuln_boosted := bool(_last_ev.get("vuln_boosted", false))
	var vuln_applied := bool(_last_ev.get("vuln_applied", false))
	var no_pierce := bool(_last_ev.get("no_pierce", false))
	var executed := bool(_last_ev.get("executed", false))
	var barrier_broken := bool(_last_ev.get("barrier_broken", false))
	var hero_delta := int(_last_ev.get("hero_net_delta", 0))
	var shield_blk := int(_last_ev.get("shield_blocked", 0))

	if sfx:
		if is_crit or executed:
			sfx.play("crit")
		else:
			sfx.play("slash")

	_shake_mag = 9.0 if (is_crit or vuln_boosted or executed) else 5.0
	_spawn_clash_sparks(is_crit or vuln_boosted)

	# Monster-side callouts (monster crossed to LEFT at x=175 during iaijutsu clash; NEVER show numeric monster HP!)
	var m_cx := 175.0
	var m_cy := 148.0
	if executed:
		_add_callout(Vector2(m_cx, m_cy), "★ 收集者处决!", Color("#facc15"), 17)
	elif no_pierce:
		_add_callout(Vector2(m_cx, m_cy), "未破防! 按Q撤退", Color("#f87171"), 15)
	elif is_crit and vuln_boosted:
		_add_callout(Vector2(m_cx, m_cy), "暴击×易伤 重创!", Color("#fde047"), 17)
	elif is_crit:
		_add_callout(Vector2(m_cx, m_cy), "CRIT! 暴击!", Color("#fde047"), 16)
	elif vuln_boosted:
		_add_callout(Vector2(m_cx, m_cy), "易伤 +50%!", Color("#fb923c"), 15)
	elif bool(_last_ev.get("metro_proc", false)):
		_add_callout(Vector2(m_cx, m_cy), "节拍器 ×200%!", Color("#facc15"), 15)
	else:
		_add_callout(Vector2(m_cx, m_cy), "斩击命中!", Color("#e2e8f0"), 14)

	if vuln_applied:
		_add_callout(Vector2(m_cx, m_cy - 22.0), "喵爪→施加【易伤】!", Color("#fb923c"), 14)
	elif barrier_broken:
		_add_callout(Vector2(m_cx, m_cy - 22.0), "护壁碎裂!", Color("#38bdf8"), 14)
	elif bool(_last_ev.get("phase2_triggered", false)):
		_add_callout(Vector2(m_cx, m_cy - 22.0), "狂怒二阶段!", Color("#ef4444"), 15)

	# Hero-side callouts (hero crossed to RIGHT at x=445 during iaijutsu clash!)
	var h_cx := 445.0
	var h_cy := 148.0
	if bool(_last_ev.get("whale_blocked", false)):
		_add_callout(Vector2(h_cx, h_cy - 18.0), "铁盆完全格挡!", Color("#38bdf8"), 15)
	if hero_delta < 0:
		_add_callout(Vector2(h_cx, h_cy), "%d HP" % hero_delta, Color("#f87171"), 16)
	elif shield_blk > 0:
		_add_callout(Vector2(h_cx, h_cy), "护盾抵挡 %d" % shield_blk, Color("#38bdf8"), 14)
	elif hero_delta > 0:
		_add_callout(Vector2(h_cx, h_cy), "+%d HP" % hero_delta, Color("#4ade80"), 15)
	elif not bool(_last_ev.get("victory", false)) and not bool(_last_ev.get("whale_blocked", false)):
		_add_callout(Vector2(h_cx, h_cy), "无伤格挡!", Color("#4ade80"), 14)

func _spawn_clash_sparks(intense: bool) -> void:
	var count := 20 if intense else 12
	var center := Vector2(STAGE_W * 0.5, 192.0)
	for i in range(count):
		var ang := _slash_rng.randf_range(0.0, TAU)
		var spd := _slash_rng.randf_range(110.0, 290.0 if intense else 210.0)
		var col := Color("#fde047") if (intense and i % 2 == 0) else (Color("#38bdf8") if i % 3 == 0 else Color("#ffffff"))
		_sparks.append({
			"pos": center + Vector2(_slash_rng.randf_range(-16.0, 16.0), _slash_rng.randf_range(-16.0, 16.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"col": col,
			"sz": 4.5 if intense else 3.0,
			"t": 0.0,
			"dur": _slash_rng.randf_range(0.16, 0.28),
		})

func _add_callout(pos: Vector2, txt: String, col: Color, sz: int) -> void:
	_callouts.append({"pos": pos, "txt": txt, "col": col, "sz": sz, "t": 0.0, "dur": 0.42})

func _draw_bar(rect: Rect2, ratio: float, fill_col: Color, bg_col := Color("#131828"), segments := 0) -> void:
	draw_rect(rect, Color("#06080f"), true)
	var inner := Rect2(rect.position.x + 1.5, rect.position.y + 1.5, maxf(1.0, rect.size.x - 3.0), maxf(1.0, rect.size.y - 3.0))
	draw_rect(inner, bg_col, true)
	var r := clampf(ratio, 0.0, 1.0)
	if r > 0.0:
		var fw := maxf(2.0, inner.size.x * r)
		draw_rect(Rect2(inner.position.x, inner.position.y, fw, inner.size.y), fill_col, true)
		draw_rect(Rect2(inner.position.x, inner.position.y, fw, 2.5), fill_col.lightened(0.3), true)
	if segments > 1:
		for s in range(1, segments):
			var sx := inner.position.x + inner.size.x * float(s) / float(segments)
			draw_line(Vector2(sx, inner.position.y), Vector2(sx, inner.position.y + inner.size.y), Color(0.04, 0.06, 0.10, 0.55), 1.0)
	draw_rect(rect, Color("#475569"), false, 1.5)

func _draw() -> void:
	if battle.is_empty():
		return

	# Outer dark samurai duel card frame
	draw_rect(Rect2(0, 0, STAGE_W, STAGE_H), Color("#0d111e"), true)
	draw_rect(Rect2(1, 1, STAGE_W - 2, STAGE_H - 2), Color("#60a5fa") if not _monster_is_boss else Color("#ef4444"), false, 2.0)

	# === HEADER BAR ===
	var turn_disp := maxi(1, int(battle["turns"]) + (0 if _round_settled_flag or _end_holding else 1))
	if font:
		var hdr := "⚔ 拔刀决斗 · 第 %d 回合" % turn_disp
		draw_string(font, Vector2(18, 26), hdr, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#fde047"))
		if not _monster_traits_str.is_empty():
			var tsz := font.get_string_size(_monster_traits_str, HORIZONTAL_ALIGNMENT_RIGHT, -1, 12)
			draw_string(font, Vector2(STAGE_W - 18.0 - tsz.x, 25), _monster_traits_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#fb923c"))

	# === TOP COMBATANT STATUS BARS ===
	# Left: Hero (numeric HP + bar + shield + Meow Claw counter)
	var h_bar := Rect2(18, 52, 246, 16)
	var h_col := Color("#22c55e") if _disp_hero_ratio > 0.5 else (Color("#f59e0b") if _disp_hero_ratio > 0.25 else Color("#ef4444"))
	_draw_bar(h_bar, _disp_hero_ratio, h_col, Color("#111726"), 5)
	if font:
		draw_string(font, Vector2(18, 46), "%s  %d / %d" % [_hero_name, int(battle["hero_hp"]), _hero_eff_max_hp], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#e2e8f0"))
		var sub_h := ""
		var sub_col := Color("#7dd3fc")
		if int(battle["shield"]) > 0:
			sub_h += "护盾 %d  " % int(battle["shield"])
		if bool(battle.get("has_meow_claw", false)):
			var mc := int(battle["meow_count"])
			var mt := maxi(1, int(battle.get("meow_threshold", 3)))
			sub_h += "喵爪 %d/%d" % [mc, mt] + (" (下刀易伤!)" if mc >= mt - 1 else "")
			if mc >= mt - 1:
				sub_col = Color("#fde047")
		elif bool(battle.get("has_whale_block", false)):
			var wc := int(battle.get("whale_hit_count", 0))
			var wt := maxi(1, int(battle.get("whale_threshold", 3)))
			sub_h += "铁盆 %d/%d" % [wc, wt] + (" (下击格挡!)" if wc >= wt else "")
			if wc >= wt:
				sub_col = Color("#fde047")
		elif bool(battle.get("has_claude_insight", false)):
			var ins := int(battle.get("insight_stacks", 0))
			var imax := int(battle.get("insight_max", 6))
			sub_h += "洞察 %d/%d (+%d%%伤)" % [ins, imax, int(round(float(ins) * float(battle.get("insight_dmg_pct", 0.06)) * 100.0))]
			sub_col = Color("#f59e6c") if ins < imax else Color("#fde047")
		if not sub_h.is_empty():
			draw_string(font, Vector2(18, 84), sub_h, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, sub_col)

	# Right: Monster (PURE HP BAR — ZERO NUMERIC HP per Requirement 5!)
	var m_bar := Rect2(STAGE_W - 264.0, 52, 246, 16)
	var m_col := Color("#ef4444") if _disp_m_ratio > 0.5 else (Color("#f97316") if _disp_m_ratio > 0.25 else Color("#dc2626"))
	var segs := 10 if _monster_is_boss else 5
	_draw_bar(m_bar, _disp_m_ratio, m_col, Color("#22121d"), segs)
	if _disp_m_barrier > 0.0:
		var b_rect := Rect2(m_bar.position.x + 2.0, m_bar.position.y - 5.0, (m_bar.size.x - 4.0) * _disp_m_barrier, 4.0)
		draw_rect(b_rect, Color("#38bdf8"), true)
	if font:
		var m_title := _monster_name + (" [二阶段]" if bool(battle.get("phase2", false)) else "")
		var m_tsz := font.get_string_size(m_title, HORIZONTAL_ALIGNMENT_RIGHT, -1, 13)
		draw_string(font, Vector2(STAGE_W - 18.0 - m_tsz.x, 46), m_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#fca5a5"))
		var m_tags := ""
		if int(battle["m_vuln"]) > 0:
			m_tags += "【易伤 %d回合 · 受伤+50%%】 " % int(battle["m_vuln"])
		if int(battle["m_barrier"]) > 0:
			m_tags += "[护壁激活]"
		if not m_tags.is_empty():
			var m_stsz := font.get_string_size(m_tags, HORIZONTAL_ALIGNMENT_RIGHT, -1, 12)
			draw_string(font, Vector2(STAGE_W - 18.0 - m_stsz.x, 84), m_tags, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#fb923c") if int(battle["m_vuln"]) > 0 else Color("#38bdf8"))

	# === CENTER SAMURAI DUEL ARENA ===
	var arena := Rect2(18, 94, STAGE_W - 36.0, 182.0)
	var shake := Vector2.ZERO
	if _shake_mag > 0.2:
		shake = Vector2(_slash_rng.randf_range(-_shake_mag, _shake_mag), _slash_rng.randf_range(-_shake_mag, _shake_mag))

	draw_rect(arena, Color("#13182a"), true)
	# Subtle samurai horizon floor gradient & center dojo line
	var ground_y := arena.position.y + arena.size.y - 36.0
	draw_rect(Rect2(arena.position.x, ground_y, arena.size.x, 36.0), Color("#1c2238"), true)
	draw_line(Vector2(arena.position.x, ground_y), Vector2(arena.position.x + arena.size.x, ground_y), Color("#3b4770"), 2.0)
	# Subtle moon / spotlight circle behind center clash
	draw_circle(Vector2(STAGE_W * 0.5, arena.position.y + 84.0), 58.0, Color(0.22, 0.30, 0.52, 0.16))

	# Compute dash/cross/blackout choreography parameters
	var t := _round_time
	var darkness := 0.0
	var bright_flash := 0.0
	var hero_x := 140.0
	var mon_x := 480.0
	var hero_face_right := true
	var mon_face_left := true
	var speed_lines_alpha := 0.0
	var slash_alpha := 0.0
	var slash_prog := 0.0
	var draw_afterimages := false
	var recoil_hit_hero := false
	var recoil_hit_mon := false

	if _end_holding:
		hero_x = 170.0
		mon_x = 450.0
		darkness = 0.0
	elif t < DASH_END:
		# Phase 1: Dash & Cross!
		var p1 := clampf(t / DASH_END, 0.0, 1.0)
		var ease_p := 1.0 - pow(1.0 - p1, 2.0)
		hero_x = lerpf(135.0, 445.0, ease_p)
		mon_x = lerpf(485.0, 175.0, ease_p)
		speed_lines_alpha = 0.55 * sin(p1 * PI)
		draw_afterimages = true
	elif t < DARK_END:
		# Phase 2: Dramatic Samurai Blackout + Sword Flashes!
		var p2 := clampf((t - DASH_END) / (DARK_END - DASH_END), 0.0, 1.0)
		hero_x = 445.0
		mon_x = 175.0
		hero_face_right = false
		mon_face_left = false
		darkness = 0.88 if p2 < 0.82 else lerpf(0.88, 0.0, (p2 - 0.82) / 0.18)
		slash_alpha = 1.0 if p2 < 0.72 else lerpf(1.0, 0.0, (p2 - 0.72) / 0.28)
		slash_prog = p2
	else:
		# Phase 3: Re-illuminate + Recoil + Settlement!
		var p3 := clampf((t - DARK_END) / maxf(0.01, ROUND_DUR - DARK_END), 0.0, 1.0)
		bright_flash = maxf(0.0, (1.0 - p3 * 4.5) * 0.20)
		var back_e := 1.0 - pow(1.0 - minf(1.0, p3 * 1.8), 2.0)
		hero_x = lerpf(445.0, 145.0, back_e) if p3 > 0.55 else 445.0
		mon_x = lerpf(175.0, 475.0, back_e) if p3 > 0.55 else 175.0
		hero_face_right = (p3 > 0.55)
		mon_face_left = (p3 > 0.55)
		if p3 < 0.45:
			recoil_hit_mon = int(_last_ev.get("hero_hit", 0)) > 0
			recoil_hit_hero = int(_last_ev.get("hero_net_delta", 0)) < 0

	# Speed lines during dash
	if speed_lines_alpha > 0.02:
		for i in range(9):
			var ly := arena.position.y + 18.0 + float(i) * 18.0
			draw_line(Vector2(arena.position.x + 12.0, ly), Vector2(arena.position.x + arena.size.x - 12.0, ly), Color(0.75, 0.90, 1.0, speed_lines_alpha * 0.45), 1.5)

	# Draw sprites (with pixel-crisp 3x scale!)
	var h_tex: Texture2D = textures.get("%s_0" % _hero_sprite)
	var m_tex: Texture2D = textures.get("%s_0" % _monster_sprite)
	var h_sz := Vector2(72.0, 72.0)
	var m_sz := Vector2(120.0, 80.0) if _monster_is_boss else Vector2(72.0, 72.0)
	var h_y := ground_y - h_sz.y + 8.0
	var m_y := ground_y - m_sz.y + 8.0

	# Afterimages during dash
	if draw_afterimages:
		for k in range(1, 4):
			var a := 0.34 - float(k) * 0.09
			if h_tex:
				draw_texture_rect(h_tex, Rect2(hero_x - float(k) * 28.0 - h_sz.x * 0.5, h_y, h_sz.x, h_sz.y), false, Color(0.45, 0.85, 1.0, a))
			if m_tex:
				draw_texture_rect(m_tex, Rect2(mon_x + float(k) * 28.0 - m_sz.x * 0.5, m_y, m_sz.x, m_sz.y), false, Color(1.0, 0.35, 0.45, a))

	# Draw Monster sprite
	if m_tex:
		var m_alpha := 0.25 if (_end_holding and _end_outcome == "victory") else 1.0
		var m_mod := Color(1.8, 1.8, 1.8, m_alpha) if recoil_hit_mon else Color(1.0, 1.0, 1.0, m_alpha)
		var mp := Vector2(mon_x - m_sz.x * 0.5, m_y) + shake
		if not mon_face_left:
			draw_set_transform(Vector2(mp.x + m_sz.x, mp.y), 0.0, Vector2(-1.0, 1.0))
			draw_texture_rect(m_tex, Rect2(0, 0, m_sz.x, m_sz.y), false, m_mod)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_texture_rect(m_tex, Rect2(mp, m_sz), false, m_mod)

	# Draw Hero sprite
	if h_tex:
		var h_alpha := 0.30 if (_end_holding and _end_outcome == "defeat") else 1.0
		var h_mod := Color(1.9, 0.7, 0.7, h_alpha) if recoil_hit_hero else Color(1.0, 1.0, 1.0, h_alpha)
		var hp_pos := Vector2(hero_x - h_sz.x * 0.5, h_y) + shake
		if not hero_face_right:
			draw_set_transform(Vector2(hp_pos.x + h_sz.x, hp_pos.y), 0.0, Vector2(-1.0, 1.0))
			draw_texture_rect(h_tex, Rect2(0, 0, h_sz.x, h_sz.y), false, h_mod)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_texture_rect(h_tex, Rect2(hp_pos, h_sz), false, h_mod)

	# Samurai Blackout Curtain (dims stage dramatically during blade clash!)
	if darkness > 0.01:
		draw_rect(arena, Color(0.01, 0.015, 0.04, darkness), true)

	# Blade / Claw Slash Arcs across darkened stage!
	if slash_alpha > 0.05:
		var sa := clampf(slash_alpha, 0.0, 1.0)
		var is_big := bool(_last_ev.get("is_crit", false)) or bool(_last_ev.get("vuln_boosted", false)) or bool(_last_ev.get("vuln_applied", false))
		var hero_slash_col := Color("#fde047") if is_big else Color("#38bdf8")
		# Primary samurai horizontal-diagonal katana sweep (left-to-right)
		var s1_a := Vector2(arena.position.x + 42.0, arena.position.y + 132.0)
		var s1_b := Vector2(arena.position.x + arena.size.x - 42.0, arena.position.y + 42.0)
		var s1_cur := s1_a.lerp(s1_b, clampf(slash_prog * 1.8, 0.0, 1.0))
		draw_line(s1_a, s1_cur, Color(hero_slash_col.r, hero_slash_col.g, hero_slash_col.b, sa * 0.65), 11.0 if is_big else 7.0)
		draw_line(s1_a, s1_cur, Color(1.0, 1.0, 1.0, sa), 3.5 if is_big else 2.5)
		# Counter cross-slash (crimson monster blade)
		if slash_prog > 0.18:
			var s2_a := Vector2(arena.position.x + arena.size.x - 65.0, arena.position.y + 138.0)
			var s2_b := Vector2(arena.position.x + 65.0, arena.position.y + 48.0)
			var s2_cur := s2_a.lerp(s2_b, clampf((slash_prog - 0.18) * 2.0, 0.0, 1.0))
			draw_line(s2_a, s2_cur, Color(0.95, 0.22, 0.30, sa * 0.7), 6.0)
			draw_line(s2_a, s2_cur, Color(1.0, 0.85, 0.85, sa * 0.9), 2.0)
		# Extra 4-color star cross glint on CRIT / Vulnerable!
		if is_big and slash_prog > 0.25:
			var c_pt := Vector2(STAGE_W * 0.5, arena.position.y + 88.0)
			var r_len := 42.0 * sa
			draw_line(c_pt - Vector2(r_len, 0), c_pt + Vector2(r_len, 0), Color(0.38, 0.72, 1.0, sa), 3.0)
			draw_line(c_pt - Vector2(0, r_len), c_pt + Vector2(0, r_len), Color(0.98, 0.80, 0.15, sa), 3.0)
			draw_circle(c_pt, 10.0 * sa, Color(1.0, 1.0, 1.0, sa * 0.85))

	# Bright flash when lights snap back on!
	if bright_flash > 0.01:
		draw_rect(arena, Color(1.0, 0.98, 0.92, bright_flash), true)

	# Sparks
	for sp in _sparks:
		var a := 1.0 - clampf(float(sp["t"]) / float(sp["dur"]), 0.0, 1.0)
		var c: Color = sp["col"]
		c.a = a
		var sz := float(sp["sz"])
		var p: Vector2 = sp["pos"]
		draw_rect(Rect2(p.x - sz * 0.5, p.y - sz * 0.5, sz, sz), c, true)

	# Floating combat callouts
	if font:
		for co in _callouts:
			var a := 1.0 - clampf(maxf(0.0, (float(co["t"]) / float(co["dur"]) - 0.5) * 2.0), 0.0, 1.0)
			var col: Color = co["col"]
			col.a = a
			var txt := str(co["txt"])
			var sz := int(co["sz"])
			var tsize := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, sz)
			var dp := Vector2(co["pos"]) - Vector2(tsize.x * 0.5, 0.0)
			dp.x = clampf(dp.x, arena.position.x + 8.0, arena.position.x + arena.size.x - tsize.x - 8.0)
			draw_string(font, dp + Vector2(1.5, 1.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0, 0, 0, a * 0.92))
			draw_string(font, dp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

	draw_rect(arena, Color("#3b4770"), false, 1.5)

	# Victory / Defeat stamp during brief end hold
	if _end_holding and font:
		var msg := "★ 拔刀制胜！★" if _end_outcome == "victory" else "力竭倒下……"
		var mcol := Color("#fde047") if _end_outcome == "victory" else Color("#f87171")
		var msz := font.get_string_size(msg, HORIZONTAL_ALIGNMENT_CENTER, -1, 24)
		var mp2 := Vector2(STAGE_W * 0.5 - msz.x * 0.5, arena.position.y + 96.0)
		draw_string(font, mp2 + Vector2(2, 2), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0, 0, 0, 0.9))
		draw_string(font, mp2, msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, mcol)

	# === FOOTER HINT ===
	if font:
		draw_string(font, Vector2(18, STAGE_H - 22.0), "按 [Q] 随时立刻撤退（已结算的双方血量与易伤/喵爪计数都会保留）", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#94a3b8"))
