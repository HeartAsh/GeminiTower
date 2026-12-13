extends Control

const GameData = preload("res://scripts/game_data.gd")

const TILE_PX := 48
const GRID_SIZE := 11

signal tile_hovered(grid_pos: Vector2i)
signal tile_clicked(grid_pos: Vector2i)

var textures: Dictionary = {}
var current_grid: Array = []
var current_large_entities: Array = []
var current_floor_relics: Dictionary = {} # Vector2i -> relic_id
var monster_hp_bars: Dictionary = {}
var floor_theme := 0
var boss_enraged := false
var hero_human_form := false
var hero_sprite_prefix := "hero"
var deepseek_human_form := false
var gpt_human_form := false
var hero_pos := Vector2i(5, 9)
var hero_visual_pos := Vector2(5 * TILE_PX, 9 * TILE_PX)
var hero_facing_left := false
var anim_frame := 0
var hero_bump := Vector2.ZERO
var board_shake := 0.0
var _shake_offset := Vector2.ZERO
var flash_rect_tiles := Rect2i(-1, -1, 0, 0)
var flash_timer := 0.0
var flash_is_crit := false
var hover_pos := Vector2i(-1, -1)
var floating_texts: Array[Dictionary] = []
var slash_sparks: Array[Dictionary] = []
var dash_afterimages: Array[Dictionary] = []
var knocked_monsters: Array[Dictionary] = []
var shatter_particles: Array[Dictionary] = []
var grok_shrink_fx: Dictionary = {}
var is_dashing_visual := false
var font: Font

var _anim_timer := 0.0
var _pulse_time := 0.0
var _vfx_rng := RandomNumberGenerator.new()

func _ready() -> void:
	_vfx_rng.randomize()
	custom_minimum_size = Vector2(GRID_SIZE * TILE_PX, GRID_SIZE * TILE_PX)
	size = custom_minimum_size
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP

func snap_hero_visual() -> void:
	hero_visual_pos = Vector2(hero_pos.x * TILE_PX, hero_pos.y * TILE_PX)
	hero_bump = Vector2.ZERO
	board_shake = 0.0
	_shake_offset = Vector2.ZERO
	queue_redraw()

func _process(delta: float) -> void:
	var dirty := false
	_pulse_time += delta
	_anim_timer += delta
	if _anim_timer >= 0.36:
		_anim_timer = 0.0
		anim_frame = 1 - anim_frame
		dirty = true

	if not current_floor_relics.is_empty():
		dirty = true
	if not current_large_entities.is_empty():
		for ent in current_large_entities:
			if ent.get("alive", true):
				dirty = true
				break

	var target_px := Vector2(hero_pos.x * TILE_PX, hero_pos.y * TILE_PX)
	if hero_visual_pos.distance_squared_to(target_px) > 0.25:
		var lerp_spd := 48.0 if is_dashing_visual else 28.0
		hero_visual_pos = hero_visual_pos.lerp(target_px, minf(1.0, delta * lerp_spd))
		if hero_visual_pos.distance_squared_to(target_px) <= 1.0:
			hero_visual_pos = target_px
		dirty = true
	elif hero_visual_pos != target_px:
		hero_visual_pos = target_px
		dirty = true

	if hero_bump.length_squared() > 0.25:
		hero_bump = hero_bump.lerp(Vector2.ZERO, minf(1.0, delta * 22.0))
		dirty = true
	elif hero_bump != Vector2.ZERO:
		hero_bump = Vector2.ZERO
		dirty = true

	if board_shake > 0.0:
		board_shake = maxf(0.0, board_shake - delta * 28.0)
		if board_shake > 0.05:
			_shake_offset = Vector2(_vfx_rng.randf_range(-board_shake, board_shake), _vfx_rng.randf_range(-board_shake, board_shake))
		else:
			board_shake = 0.0
			_shake_offset = Vector2.ZERO
		dirty = true

	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - delta)
		if flash_timer <= 0.0:
			flash_rect_tiles = Rect2i(-1, -1, 0, 0)
		dirty = true

	if not slash_sparks.is_empty():
		for i in range(slash_sparks.size() - 1, -1, -1):
			var sp: Dictionary = slash_sparks[i]
			sp["time"] += delta
			sp["pos"] += sp["vel"] * delta
			sp["vel"] *= maxf(0.0, 1.0 - delta * 6.0)
			if sp["time"] >= sp["duration"]:
				slash_sparks.remove_at(i)
		dirty = true

	if not floating_texts.is_empty():
		for i in range(floating_texts.size() - 1, -1, -1):
			var ft: Dictionary = floating_texts[i]
			ft["time"] += delta
			ft["pos"].y -= delta * 36.0
			if ft["time"] >= ft["duration"]:
				floating_texts.remove_at(i)
		dirty = true

	if not dash_afterimages.is_empty():
		for i in range(dash_afterimages.size() - 1, -1, -1):
			var ai: Dictionary = dash_afterimages[i]
			ai["time"] = float(ai["time"]) + delta
			if float(ai["time"]) >= float(ai["duration"]):
				dash_afterimages.remove_at(i)
		dirty = true

	if not knocked_monsters.is_empty():
		var bottom_y := float(GRID_SIZE * TILE_PX) - 10.0
		var max_x := float(GRID_SIZE * TILE_PX) - 10.0
		for i in range(knocked_monsters.size() - 1, -1, -1):
			var km: Dictionary = knocked_monsters[i]
			km["time"] = float(km["time"]) + delta
			var vel: Vector2 = km["vel"]
			vel.y += 1080.0 * delta
			var pos: Vector2 = km["pos"] + vel * delta
			# Soft bounce off left/right board edges so monster stays in frame until hitting bottom
			if pos.x < 10.0:
				pos.x = 10.0
				vel.x = absf(vel.x) * 0.65
			elif pos.x > max_x:
				pos.x = max_x
				vel.x = -absf(vel.x) * 0.65
			km["pos"] = pos
			km["vel"] = vel
			km["angle"] = float(km["angle"]) + float(km["ang_vel"]) * delta
			if pos.y >= bottom_y or float(km["time"]) > 2.2:
				_spawn_bottom_shatter(Vector2(pos.x, bottom_y), km.get("colors", []))
				knocked_monsters.remove_at(i)
		dirty = true

	if not shatter_particles.is_empty():
		for i in range(shatter_particles.size() - 1, -1, -1):
			var pt: Dictionary = shatter_particles[i]
			pt["time"] = float(pt["time"]) + delta
			var pvel: Vector2 = pt["vel"]
			pvel.y += 620.0 * delta
			pt["vel"] = pvel
			pt["pos"] = Vector2(pt["pos"]) + pvel * delta
			if float(pt["time"]) >= float(pt["duration"]):
				shatter_particles.remove_at(i)
		dirty = true

	if not grok_shrink_fx.is_empty():
		grok_shrink_fx["time"] = float(grok_shrink_fx["time"]) + delta
		dirty = true
	if dirty:
		queue_redraw()

func trigger_bump(dir: Vector2i) -> void:
	hero_bump = Vector2(dir) * 11.0
	queue_redraw()

func trigger_flash(pos: Vector2i, is_crit := false, tile_w := 1, tile_h := 1, is_boss := false) -> void:
	flash_rect_tiles = Rect2i(pos.x, pos.y, tile_w, tile_h)
	flash_is_crit = is_crit
	flash_timer = 0.24 if (is_crit or is_boss) else 0.16
	board_shake = 6.0 if (is_crit or is_boss) else 3.0
	_shake_offset = Vector2(_vfx_rng.randf_range(-board_shake, board_shake), _vfx_rng.randf_range(-board_shake, board_shake))

	var center := Vector2((pos.x + tile_w * 0.5) * TILE_PX, (pos.y + tile_h * 0.5) * TILE_PX)
	var count := 12 if (is_crit or is_boss) else 7
	for _i in range(count):
		var ang := _vfx_rng.randf_range(0.0, TAU)
		var spd := _vfx_rng.randf_range(70.0, 175.0 if (is_crit or is_boss) else 125.0)
		var col := Color("#fde047") if (is_crit and _i % 2 == 0) else (Color("#f87171") if is_boss else Color("#fffbeb"))
		slash_sparks.append({
			"pos": center + Vector2(_vfx_rng.randf_range(-6.0, 6.0), _vfx_rng.randf_range(-6.0, 6.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"color": col,
			"size": 3.5 if (is_crit or is_boss) else 2.5,
			"time": 0.0,
			"duration": _vfx_rng.randf_range(0.18, 0.30),
		})
	queue_redraw()

func add_floating_text(grid_pos: Vector2i, text: String, color: Color, big := false) -> void:
	var px := Vector2(grid_pos.x * TILE_PX + TILE_PX * 0.5, grid_pos.y * TILE_PX + 10.0)
	floating_texts.append({
		"pos": px,
		"text": text,
		"color": color,
		"time": 0.0,
		"duration": 1.05 if big else 0.85,
		"size": 18 if big else 14,
	})
	queue_redraw()

func add_dash_afterimage(grid_pos: Vector2i, facing_left: bool, intensity := 1.0) -> void:
	dash_afterimages.append({
		"pos": Vector2(grid_pos.x * TILE_PX, grid_pos.y * TILE_PX),
		"facing_left": facing_left,
		"frame": anim_frame,
		"time": 0.0,
		"duration": 0.24,
		"alpha": clampf(0.42 + 0.18 * intensity, 0.35, 0.65),
	})
	queue_redraw()

func trigger_grok_shrink(grid_pos: Vector2i, w_tiles := 3, h_tiles := 2) -> void:
	grok_shrink_fx = {
		"x": grid_pos.x,
		"y": grid_pos.y,
		"w": w_tiles,
		"h": h_tiles,
		"time": 0.0,
	}
	add_floating_text(grid_pos + Vector2i(1, 0), "大斧碎了...缩小!", Color("#fde047"), true)
	queue_redraw()

func trigger_monster_knockback(grid_pos: Vector2i, sprite_base: String, hit_dir: Vector2i) -> void:
	var spr_name := "%s_%d" % [sprite_base, anim_frame]
	var tex: Texture2D = textures.get(spr_name)
	var colors: Array[Color] = []
	if tex:
		var img := tex.get_image()
		if img and not img.is_empty():
			var w := img.get_width()
			var h := img.get_height()
			for _i in range(16):
				var sx := _vfx_rng.randi_range(2, maxi(2, w - 3))
				var sy := _vfx_rng.randi_range(2, maxi(2, h - 3))
				var c := img.get_pixel(sx, sy)
				if c.a > 0.6 and (c.r + c.g + c.b) > 0.25:
					colors.append(c)
	if colors.is_empty():
		colors = [Color("#f87171"), Color("#fbbf24"), Color("#e2e8f0"), Color("#a78bfa")]

	var center := Vector2((grid_pos.x + 0.5) * TILE_PX, (grid_pos.y + 0.5) * TILE_PX)
	var vx := float(hit_dir.x) * 185.0 + _vfx_rng.randf_range(-55.0, 55.0)
	if absf(vx) < 45.0:
		vx = (95.0 if _vfx_rng.randf() < 0.5 else -95.0)
	var vy := -290.0 + float(hit_dir.y) * 45.0 + _vfx_rng.randf_range(-35.0, 15.0)
	var spin := (12.5 if vx >= 0.0 else -12.5) + _vfx_rng.randf_range(-2.5, 2.5)

	knocked_monsters.append({
		"tex": tex,
		"pos": center,
		"vel": Vector2(vx, vy),
		"angle": 0.0,
		"ang_vel": spin,
		"time": 0.0,
		"colors": colors,
	})
	# Impact sparks & crisp micro-shake
	board_shake = maxf(board_shake, 4.5)
	_shake_offset = Vector2(_vfx_rng.randf_range(-board_shake, board_shake), _vfx_rng.randf_range(-board_shake, board_shake))
	for _i in range(10):
		var ang := _vfx_rng.randf_range(0.0, TAU)
		var spd := _vfx_rng.randf_range(85.0, 185.0)
		slash_sparks.append({
			"pos": center + Vector2(_vfx_rng.randf_range(-5.0, 5.0), _vfx_rng.randf_range(-5.0, 5.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"color": Color("#38bdf8") if _i % 2 == 0 else Color("#fde047"),
			"size": 3.5,
			"time": 0.0,
			"duration": _vfx_rng.randf_range(0.18, 0.30),
		})
	queue_redraw()

func _spawn_bottom_shatter(impact_pos: Vector2, colors: Array) -> void:
	var count := 22
	for i in range(count):
		var col: Color = colors[i % colors.size()] if not colors.is_empty() else Color("#fde047")
		var ang := _vfx_rng.randf_range(-PI * 0.92, -PI * 0.08)
		var spd := _vfx_rng.randf_range(95.0, 260.0)
		shatter_particles.append({
			"pos": impact_pos + Vector2(_vfx_rng.randf_range(-10.0, 10.0), _vfx_rng.randf_range(-4.0, 2.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"color": col,
			"size": _vfx_rng.randf_range(3.5, 6.5),
			"time": 0.0,
			"duration": _vfx_rng.randf_range(0.32, 0.56),
		})
	board_shake = maxf(board_shake, 2.5)

func _find_large_at(gp: Vector2i) -> Dictionary:
	for ent in current_large_entities:
		if not ent.get("alive", true):
			continue
		var ex := int(ent["x"])
		var ey := int(ent["y"])
		var ew := int(ent["w"])
		var eh := int(ent["h"])
		if gp.x >= ex and gp.x < ex + ew and gp.y >= ey and gp.y < ey + eh:
			return ent
	return {}

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var gp := Vector2i(int(event.position.x / TILE_PX), int(event.position.y / TILE_PX))
		if gp.x >= 0 and gp.x < GRID_SIZE and gp.y >= 0 and gp.y < GRID_SIZE:
			if gp != hover_pos:
				hover_pos = gp
				tile_hovered.emit(gp)
				queue_redraw()
		elif hover_pos != Vector2i(-1, -1):
			hover_pos = Vector2i(-1, -1)
			tile_hovered.emit(hover_pos)
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var gp := Vector2i(int(event.position.x / TILE_PX), int(event.position.y / TILE_PX))
		if gp.x >= 0 and gp.x < GRID_SIZE and gp.y >= 0 and gp.y < GRID_SIZE:
			tile_clicked.emit(gp)

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		hover_pos = Vector2i(-1, -1)
		tile_hovered.emit(hover_pos)
		queue_redraw()

func _get_theme_tex(base_name: String) -> Texture2D:
	if floor_theme >= 1:
		var act_key := "%s_act%d" % [base_name, floor_theme + 1]
		if textures.has(act_key):
			return textures[act_key]
	return textures.get(base_name)

func _draw_aura_ellipse(rect: Rect2, fill_col: Color, ring_col: Color) -> void:
	var center := Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.80)
	var rx := rect.size.x * 0.42
	var ry := rect.size.y * 0.14
	var pts := PackedVector2Array()
	var steps := 24
	for i in range(steps + 1):
		var a := float(i) / float(steps) * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, fill_col)
	draw_polyline(pts, ring_col, 1.5, true)

func _draw() -> void:
	if current_grid.is_empty():
		return

	if _shake_offset != Vector2.ZERO:
		draw_set_transform(_shake_offset, 0.0, Vector2.ONE)

	var floor_tex: Texture2D = _get_theme_tex("floor")
	var wall_tex: Texture2D = _get_theme_tex("wall")

	for y in range(GRID_SIZE):
		var row: Array = current_grid[y]
		for x in range(GRID_SIZE):
			var ch: String = row[x]
			var rect := Rect2(x * TILE_PX, y * TILE_PX, TILE_PX, TILE_PX)
			if ch == "#":
				if wall_tex:
					draw_texture_rect(wall_tex, rect, false)
			else:
				if floor_tex:
					draw_texture_rect(floor_tex, rect, false)
				_draw_cell_entity(ch, rect, Vector2i(x, y))

	# Ground Relic Drops (rendered directly with their real 24x24 icon + golden aura!)
	var r_pulse := 0.5 + 0.5 * sin(_pulse_time * 4.2)
	for rpos_var in current_floor_relics.keys():
		var rpos: Vector2i = rpos_var
		var rid := str(current_floor_relics[rpos])
		var rtex: Texture2D = textures.get(rid)
		var cell_r := Rect2(rpos.x * TILE_PX, rpos.y * TILE_PX, TILE_PX, TILE_PX)
		_draw_aura_ellipse(cell_r, Color(0.98, 0.80, 0.16, 0.22 + 0.14 * r_pulse), Color(1.0, 0.92, 0.45, 0.65 + 0.30 * r_pulse))
		if rtex:
			var bob := sin(_pulse_time * 4.2 + float(rpos.x + rpos.y)) * 2.5
			var icon_sz := 34.0
			var ir := Rect2(cell_r.position.x + (TILE_PX - icon_sz) * 0.5, cell_r.position.y + (TILE_PX - icon_sz) * 0.5 - 2.0 + bob, icon_sz, icon_sz)
			draw_texture_rect(rtex, ir, false)

	# Large multi-tile NPCs & Bosses (DeepSeek 2x2, White Dragon GPT 3x2, Boss Grok 3x2)
	var pulse := 0.5 + 0.5 * sin(_pulse_time * 3.5)
	for ent in current_large_entities:
		if not ent.get("alive", true):
			continue
		var rect := Rect2(int(ent["x"]) * TILE_PX, int(ent["y"]) * TILE_PX, int(ent["w"]) * TILE_PX, int(ent["h"]) * TILE_PX)
		var eid := str(ent["id"])
		match eid:
			"npc_deepseek":
				_draw_aura_ellipse(rect, Color(0.18, 0.55, 0.98, 0.16 + 0.08 * pulse), Color(0.38, 0.78, 1.0, 0.45 + 0.25 * pulse))
			"npc_gpt":
				_draw_aura_ellipse(rect, Color(0.16, 0.85, 0.62, 0.15 + 0.07 * pulse), Color(0.35, 0.95, 0.72, 0.42 + 0.22 * pulse))
			"boss_grok":
				if boss_enraged:
					var ep := 0.5 + 0.5 * sin(_pulse_time * 6.5)
					_draw_aura_ellipse(rect, Color(0.95, 0.14, 0.24, 0.24 + 0.14 * ep), Color(1.0, 0.32, 0.38, 0.65 + 0.30 * ep))
				else:
					_draw_aura_ellipse(rect, Color(0.68, 0.16, 0.55, 0.18 + 0.08 * pulse), Color(0.92, 0.32, 0.65, 0.48 + 0.22 * pulse))
		var spr_base := str(ent["sprite"])
		var draw_rect_ent := rect
		if eid == "npc_deepseek" and deepseek_human_form:
			spr_base = "npc_deepseek_human"
			draw_rect_ent = Rect2(rect.position.x + (rect.size.x - TILE_PX) * 0.5, rect.position.y + rect.size.y - TILE_PX - 6.0, TILE_PX, TILE_PX)
		elif eid == "npc_gpt" and gpt_human_form:
			spr_base = "npc_gpt_human"
			draw_rect_ent = Rect2(rect.position.x + (rect.size.x - TILE_PX) * 0.5, rect.position.y + rect.size.y - TILE_PX - 6.0, TILE_PX, TILE_PX)
		var spr_name := "%s_%d" % [spr_base, anim_frame]
		var tex: Texture2D = textures.get(spr_name)
		if tex:
			draw_texture_rect(tex, draw_rect_ent, false)
		if eid == "boss_grok" and monster_hp_bars.has("boss_grok"):
			var binfo: Dictionary = monster_hp_bars["boss_grok"]
			var bar_r := Rect2(rect.position.x + 8.0, rect.position.y + rect.size.y - 10.0, rect.size.x - 16.0, 8.0)
			_draw_monster_hp_bar(bar_r, float(binfo.get("ratio", 1.0)), float(binfo.get("barrier_ratio", 0.0)), int(binfo.get("vuln", 0)), true)

	# Defeated Boss Grok flashing & shrinking into unarmed normal Grok on 20F altar
	if not grok_shrink_fx.is_empty():
		var gx := int(grok_shrink_fx["x"])
		var gy := int(grok_shrink_fx["y"])
		var gw := int(grok_shrink_fx["w"])
		var gh := int(grok_shrink_fx["h"])
		var gt := float(grok_shrink_fx["time"])
		var full_rect := Rect2(gx * TILE_PX, gy * TILE_PX, gw * TILE_PX, gh * TILE_PX)
		var cx := full_rect.position.x + full_rect.size.x * 0.5
		var bottom_y := full_rect.position.y + full_rect.size.y - 6.0
		if gt < 0.85:
			var p := clampf(gt / 0.85, 0.0, 1.0)
			var cur_w := lerpf(full_rect.size.x, float(TILE_PX), p * p)
			var cur_h := lerpf(full_rect.size.y, float(TILE_PX), p * p)
			var jitter_x := sin(gt * 62.0) * (1.0 - p) * 5.0
			var draw_r := Rect2(cx - cur_w * 0.5 + jitter_x, bottom_y - cur_h, cur_w, cur_h)
			var flash_on := int(floor(gt * 18.0)) % 2 == 0
			var g_tex: Texture2D = textures.get("boss_grok_%d" % anim_frame)
			if g_tex:
				draw_texture_rect(g_tex, draw_r, false, Color(1.8, 1.8, 2.0, 1.0) if flash_on else Color(1.0, 0.75, 0.9, 0.85))
		else:
			var post_t := clampf((gt - 0.85) / 0.25, 0.0, 1.0)
			var bounce := 1.0 + sin(post_t * PI) * 0.14
			var sz := float(TILE_PX) * bounce
			var draw_r := Rect2(cx - sz * 0.5, bottom_y - sz, sz, sz)
			var u_tex: Texture2D = textures.get("npc_grok_unarmed_%d" % anim_frame)
			if u_tex:
				draw_texture_rect(u_tex, draw_r, false)

	# Subtle highlight on hero's exact logical tile
	var hero_tile_rect := Rect2(hero_pos.x * TILE_PX + 2, hero_pos.y * TILE_PX + 2, TILE_PX - 4, TILE_PX - 4)
	draw_rect(hero_tile_rect, Color(0.45, 0.72, 1.0, 0.30), false, 1.5)

	# Hover highlight (spans full w x h if hovering a large entity!)
	var hovered_large := {}
	if hover_pos.x >= 0 and hover_pos.y >= 0:
		hovered_large = _find_large_at(hover_pos)
		var hrect: Rect2
		if not hovered_large.is_empty():
			hrect = Rect2(int(hovered_large["x"]) * TILE_PX + 1, int(hovered_large["y"]) * TILE_PX + 1, int(hovered_large["w"]) * TILE_PX - 2, int(hovered_large["h"]) * TILE_PX - 2)
		else:
			hrect = Rect2(hover_pos.x * TILE_PX + 1, hover_pos.y * TILE_PX + 1, TILE_PX - 2, TILE_PX - 2)
		draw_rect(hrect, Color(1.0, 0.95, 0.6, 0.55), false, 2.0)

	# Dash afterimages (trailing behind hero during sprint!)
	var hero_spr_prefix := hero_sprite_prefix if not hero_sprite_prefix.is_empty() else ("hero_human" if hero_human_form else "hero")
	for ai in dash_afterimages:
		var t_ratio := clampf(float(ai["time"]) / float(ai["duration"]), 0.0, 1.0)
		var a_alpha := float(ai["alpha"]) * (1.0 - t_ratio) * (1.0 - t_ratio)
		var ai_tex: Texture2D = textures.get("%s_%d" % [hero_spr_prefix, int(ai["frame"])])
		if ai_tex and a_alpha > 0.02:
			var apos: Vector2 = ai["pos"]
			var tint := Color(0.50, 0.86, 1.0, a_alpha)
			if bool(ai["facing_left"]):
				draw_set_transform(_shake_offset + Vector2(apos.x + TILE_PX, apos.y), 0.0, Vector2(-1.0, 1.0))
				draw_texture_rect(ai_tex, Rect2(0, 0, TILE_PX, TILE_PX), false, tint)
				draw_set_transform(_shake_offset, 0.0, Vector2.ONE)
			else:
				draw_texture_rect(ai_tex, Rect2(apos.x, apos.y, TILE_PX, TILE_PX), false, tint)

	# Hero: Gemini Cat (or Gemini Cat-Girl after rel_google_pigeon!)
	var hero_tex: Texture2D = textures.get("%s_%d" % [hero_spr_prefix, anim_frame])
	if hero_tex:
		var hpos := hero_visual_pos + hero_bump
		if hero_facing_left:
			draw_set_transform(_shake_offset + Vector2(hpos.x + TILE_PX, hpos.y), 0.0, Vector2(-1.0, 1.0))
			draw_texture_rect(hero_tex, Rect2(0, 0, TILE_PX, TILE_PX), false)
			draw_set_transform(_shake_offset, 0.0, Vector2.ONE)
		else:
			draw_texture_rect(hero_tex, Rect2(hpos.x, hpos.y, TILE_PX, TILE_PX), false)

	# Combat slash / CRIT flash & sparks
	if flash_timer > 0.0 and flash_rect_tiles.size.x > 0:
		var frect := Rect2(flash_rect_tiles.position.x * TILE_PX, flash_rect_tiles.position.y * TILE_PX, flash_rect_tiles.size.x * TILE_PX, flash_rect_tiles.size.y * TILE_PX)
		var max_dur := 0.24 if flash_is_crit else 0.16
		var alpha := clampf(flash_timer / max_dur, 0.0, 1.0)
		var fill_col := Color(1.0, 0.85, 0.25, alpha * 0.68) if flash_is_crit else Color(1.0, 0.95, 0.75, alpha * 0.55)
		draw_rect(frect, fill_col, true)
		var p1 := frect.position + Vector2(6, 6)
		var p2 := frect.position + frect.size - Vector2(6, 6)
		var p3 := frect.position + Vector2(frect.size.x - 6, 6)
		var p4 := frect.position + Vector2(6, frect.size.y - 6)
		var line_w := 4.5 if flash_is_crit else 3.0
		draw_line(p1, p2, Color(1.0, 0.35, 0.2, alpha), line_w)
		draw_line(p3, p4, Color(1.0, 0.92, 0.3, alpha), line_w)

	for sp in slash_sparks:
		var sa := 1.0 - clampf(float(sp["time"]) / float(sp["duration"]), 0.0, 1.0)
		var sc: Color = sp["color"]
		sc.a = sa
		var ssz := float(sp["size"])
		draw_rect(Rect2(sp["pos"] - Vector2(ssz * 0.5, ssz * 0.5), Vector2(ssz, ssz)), sc, true)

	# Knocked-back flying & spinning monsters!
	for km in knocked_monsters:
		var ktex: Texture2D = km["tex"]
		if ktex:
			var kpos: Vector2 = km["pos"]
			draw_set_transform(_shake_offset + kpos, float(km["angle"]), Vector2.ONE)
			draw_texture_rect(ktex, Rect2(-TILE_PX * 0.5, -TILE_PX * 0.5, TILE_PX, TILE_PX), false)
			draw_set_transform(_shake_offset, 0.0, Vector2.ONE)

	# Bottom-edge shatter pixel particles!
	for pt in shatter_particles:
		var pa := 1.0 - clampf(float(pt["time"]) / float(pt["duration"]), 0.0, 1.0)
		var pc: Color = pt["color"]
		pc.a = pa
		var psz := float(pt["size"]) * (0.45 + 0.55 * pa)
		draw_rect(Rect2(Vector2(pt["pos"]) - Vector2(psz * 0.5, psz * 0.5), Vector2(psz, psz)), pc, true)

	if _shake_offset != Vector2.ZERO:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Floating Large-Entity Nameplate Tag on Hover (clamped inside board bounds)
	if font and not hovered_large.is_empty():
		var eid := str(hovered_large["id"])
		var tag_txt := "%s %dx%d" % [str(hovered_large["name"]), int(hovered_large["w"]), int(hovered_large["h"])]
		if eid == "npc_deepseek":
			tag_txt = "DeepSeek 娘" if deepseek_human_form else "DeepSeek 2x2"
		elif eid == "npc_gpt":
			tag_txt = "龙娘 GPT" if gpt_human_form else "白龙 GPT 3x2"
		elif eid == "boss_grok":
			tag_txt = "魔王 Grok 3x2" + (" [狂斧霸体]" if boss_enraged else "")
		var tsize := font.get_string_size(tag_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
		var pw := tsize.x + 12.0
		var ph := 20.0
		var lx := int(hovered_large["x"]) * TILE_PX + int(hovered_large["w"]) * TILE_PX * 0.5 - pw * 0.5
		var ly := int(hovered_large["y"]) * TILE_PX - ph - 3.0
		if ly < 4.0:
			ly = int(hovered_large["y"]) * TILE_PX + 4.0
		lx = clampf(lx, 4.0, GRID_SIZE * TILE_PX - pw - 4.0)
		var pill := Rect2(lx, ly, pw, ph)
		draw_rect(pill, Color(0.06, 0.08, 0.14, 0.90), true)
		var border_col := Color("#ef4444") if eid == "boss_grok" else (Color("#34d399") if eid == "npc_gpt" else Color("#60a5fa"))
		draw_rect(pill, border_col, false, 1.5)
		draw_string(font, Vector2(lx + 6.0, ly + 15.0), tag_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#f8fafc"))

	# Outer crisp border
	draw_rect(Rect2(0, 0, GRID_SIZE * TILE_PX, GRID_SIZE * TILE_PX), Color("#4a5378"), false, 2.0)

	# Floating combat / pickup / CRIT text
	if font:
		for ft in floating_texts:
			var progress: float = ft["time"] / ft["duration"]
			var col: Color = ft["color"]
			col.a = clampf(1.0 - maxf(0.0, (progress - 0.55) / 0.45), 0.0, 1.0)
			var text: String = ft["text"]
			var fsz := int(ft.get("size", 14))
			var tsize := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fsz)
			var draw_p: Vector2 = ft["pos"] - Vector2(tsize.x * 0.5, 0.0)
			draw_p.x = clampf(draw_p.x, 6.0, GRID_SIZE * TILE_PX - tsize.x - 6.0)
			draw_string(font, draw_p + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0, 0, 0, col.a * 0.9))
			draw_string(font, draw_p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, col)

func _draw_monster_hp_bar(bar_rect: Rect2, ratio: float, barrier_ratio: float, vuln: int, is_boss := false) -> void:
	draw_rect(bar_rect, Color("#070a12"), true)
	var inner := Rect2(bar_rect.position.x + 1.0, bar_rect.position.y + 1.0, maxf(1.0, bar_rect.size.x - 2.0), maxf(1.0, bar_rect.size.y - 2.0))
	draw_rect(inner, Color("#241524"), true)
	var r := clampf(ratio, 0.0, 1.0)
	if r > 0.0:
		var fw := maxf(1.0, inner.size.x * r)
		var fill_col := Color("#ef4444") if r > 0.5 else (Color("#f97316") if r > 0.25 else Color("#dc2626"))
		draw_rect(Rect2(inner.position.x, inner.position.y, fw, inner.size.y), fill_col, true)
		if inner.size.y >= 3.0:
			draw_rect(Rect2(inner.position.x, inner.position.y, fw, 1.0), fill_col.lightened(0.28), true)
	if barrier_ratio > 0.0:
		var bw := maxf(2.0, inner.size.x * clampf(barrier_ratio, 0.0, 1.0))
		var bh := 2.5 if is_boss else 1.5
		draw_rect(Rect2(inner.position.x, bar_rect.position.y - bh - 1.0, bw, bh), Color("#38bdf8"), true)
	if vuln > 0 and font:
		var vx := bar_rect.position.x
		var vy := bar_rect.position.y - 11.0
		draw_rect(Rect2(vx, vy, 13.0, 10.0), Color("#7c2d12"), true)
		draw_rect(Rect2(vx, vy, 13.0, 10.0), Color("#fb923c"), false, 1.0)
		draw_string(font, Vector2(vx + 2.0, vy + 9.0), "易", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("#fed7aa"))

func _draw_cell_entity(ch: String, rect: Rect2, gp := Vector2i(-1, -1)) -> void:
	var tex: Texture2D = null
	var traits: Array = []
	var is_monster := false
	match ch:
		"U":
			tex = textures.get("stairs_up")
		"D":
			tex = textures.get("stairs_down")
		"^":
			tex = textures.get("hazard_spikes")
		"~":
			tex = textures.get("hazard_lava_%d" % anim_frame)
		"P", "p":
			tex = textures.get("warp_pad_%d" % anim_frame)
		"O":
			tex = textures.get("switch_off")
		"o":
			tex = textures.get("switch_on")
		"=":
			tex = textures.get("barrier_gate")
		_:
			if GameData.DOORS.has(ch):
				tex = textures.get(GameData.DOORS[ch]["sprite"])
			elif GameData.ITEMS.has(ch):
				tex = textures.get(GameData.ITEMS[ch]["sprite"])
				if ch == "T":
					var g_pulse := 0.5 + 0.5 * sin(_pulse_time * 4.5)
					_draw_aura_ellipse(rect, Color(0.96, 0.65, 0.10, 0.22 + 0.10 * g_pulse), Color(0.99, 0.85, 0.30, 0.60 + 0.25 * g_pulse))
			elif GameData.SINGLE_NPCS.has(ch):
				tex = textures.get("%s_%d" % [GameData.SINGLE_NPCS[ch]["sprite"], anim_frame])
			elif GameData.MONSTERS.has(ch):
				var m: Dictionary = GameData.MONSTERS[ch]
				tex = textures.get("%s_%d" % [m["sprite"], anim_frame])
				traits = m.get("traits", [])
				is_monster = true
	if tex:
		draw_texture_rect(tex, rect, false)

	if not traits.is_empty():
		var count := mini(traits.size(), 4)
		for i in range(count):
			var tname := str(traits[i])
			var info: Dictionary = GameData.TRAIT_INFO.get(tname, {})
			var col := Color(str(info.get("color", "#e2e8f0")))
			var px := rect.position.x + TILE_PX - 8.0 - float(i) * 7.0
			var py := rect.position.y + 2.0
			draw_rect(Rect2(px, py, 6.0, 6.0), Color("#0b0e17"), true)
			draw_rect(Rect2(px + 1.0, py + 1.0, 4.0, 4.0), col, true)

	if is_monster:
		var info: Dictionary = monster_hp_bars.get(gp, {})
		var ratio := float(info.get("ratio", 1.0))
		var b_ratio := float(info.get("barrier_ratio", 0.0))
		var vuln := int(info.get("vuln", 0))
		var bh := 6.0 if bool(info.get("damaged", false)) else 5.0
		var bar_r := Rect2(rect.position.x + 3.0, rect.position.y + TILE_PX - bh - 1.0, TILE_PX - 6.0, bh)
		_draw_monster_hp_bar(bar_r, ratio, b_ratio, vuln, false)
