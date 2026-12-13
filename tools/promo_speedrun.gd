extends Node

const GameData = preload("res://scripts/game_data.gd")
const RoguelikeData = preload("res://scripts/roguelike_data.gd")
const CombatEngine = preload("res://scripts/combat_engine.gd")
const SaveManager = preload("res://scripts/save_manager.gd")

const VICTORY_PNG := "K:/deepseek-harness/default-workspace/output/GeminiTower_Victory_V2.png"
const STEP_INTERVAL := 0.055
const MODAL_WAIT := 0.70
const SHOP_BUY_WAIT := 0.22

const RELIC_PRIORITY := [
	"rel_google_pigeon", "rel_burning_blood", "rel_crimson_chalice", "rel_star_lantern", "rel_gemini_core",
	"rel_amber_heart", "rel_obsidian_fang", "rel_frost_mirror", "rel_marbles",
	"rel_dragon_tooth", "rel_void_crystal", "rel_lucky_clover", "rel_ancient_coin",
	"rel_hourglass", "rel_golden_idol", "rel_metronome", "rel_kimi_tome",
	"rel_gpt_scale", "rel_glm_lockpick", "rel_claude_glow", "rel_compass", "rel_spyglass",
]

const HEXTECH_PRIORITY := [
	"hex_prism_bastion", "hex_titan_shield", "hex_vamp_scepter", "hex_star_reaper",
	"hex_true_star", "hex_phantom_barrage", "hex_infinity_surge",
	"hex_shield_bash", "hex_battle_frenzy", "hex_sunder_blade", "hex_thorns",
	"hex_heartsteel", "hex_crit_heal", "hex_collector", "hex_first_strike", "hex_gold_power",
	"hex_vitality", "hex_iron_wall", "hex_claw", "hex_armor_pierce", "hex_lucky_dice",
	"hex_key_hoarder", "hex_bounty", "hex_locksmith", "hex_glass_cannon",
]

const QWEN_EQUIP_PRIORITY := [
	"eq_warmog", "eq_thornmail", "eq_bloodthirster", "eq_bork", "eq_infinity",
	"eq_doran_shield", "eq_vamp", "eq_collector_blade", "eq_phantom", "eq_cloak",
]

var main: Node = null
var _temp_save_dir := ""
var _timer := 0.0
var _modal_timer := 0.0
var _victory_timer := 0.0
var _victory_saved := false
var _elapsed := 0.0
var _frames := 0
var _dry_run := false

var _path: Array[Vector2i] = []
var _final_bump := Vector2i.ZERO
var _last_bump := Vector2i.ZERO
var _qwen_visited_gold: Dictionary = {}
var _kimi_visited_gold: Dictionary = {}
var _returning_to_gpt := false
var _returning_to_deepseek := false
var _back_to_max_floor := false
var _stuck_ticks := 0
var _last_floor := -1
var _last_pos := Vector2i(-1, -1)
var _floor_entries: Dictionary = {}
var _log_floor := -1

func _enter_tree() -> void:
	_temp_save_dir = OS.get_temp_dir().path_join("geminitower_promo_saves_%d" % Time.get_ticks_msec())
	DirAccess.make_dir_recursive_absolute(_temp_save_dir)
	SaveManager.save_dir_override = _temp_save_dir
	for a in OS.get_cmdline_user_args():
		if a == "--dry-run":
			_dry_run = true

func _ready() -> void:
	var scene: PackedScene = load("res://scenes/Main.tscn")
	main = scene.instantiate()
	add_child(main)
	# Deterministic showcase seed verified for clean 1F->20F victory with all AI Girl transformations
	main.rng.seed = 20261211
	main._reset_game(20261211)
	main._open_character_modal("new_run", false)
	print("[PROMO] Speedrun started (dry_run=%s, seed=20261211, viewport=%s)" % [str(_dry_run), str(get_viewport().size)])

func _exit_tree() -> void:
	SaveManager.save_dir_override = ""
	if not _temp_save_dir.is_empty() and DirAccess.dir_exists_absolute(_temp_save_dir):
		var da := DirAccess.open(_temp_save_dir)
		if da:
			da.list_dir_begin()
			var fn := da.get_next()
			while fn != "":
				if not da.current_is_dir():
					da.remove(fn)
				fn = da.get_next()
			da.list_dir_end()
		DirAccess.remove_absolute(_temp_save_dir)

func _process(delta: float) -> void:
	if main == null:
		return
	_elapsed += delta
	_frames += 1

	# Safety timeout so it can never hang indefinitely
	if _elapsed > (90.0 if _dry_run else 600.0):
		printerr("[PROMO] Timeout after %.1fs on floor %dF pos=%s mode=%s" % [_elapsed, int(main.current_floor) + 1, str(main.hero_pos), str(main.modal_mode)])
		get_tree().quit(3)
		return

	var mode := str(main.modal_mode)
	if mode == "victory":
		_victory_timer += delta
		if not _victory_saved and _victory_timer >= 1.35:
			_victory_saved = true
			if not _dry_run:
				var img := get_viewport().get_texture().get_image()
				if img:
					var err := img.save_png(VICTORY_PNG)
					print("[PROMO] Saved victory screenshot -> %s (err=%d, size=%dx%d)" % [VICTORY_PNG, err, img.get_width(), img.get_height()])
		if _victory_timer >= (0.6 if _dry_run else 3.4):
			print("[PROMO] VICTORY! elapsed=%.2fs frames=%d floor=%dF hp=%d/%d steps=%d kills=%d" % [
				_elapsed, _frames, int(main.current_floor) + 1, int(main.hero_hp), int(main._get_eff_max_hp()),
				int(main.steps_taken), int(main.kill_count)
			])
			get_tree().quit(0)
		return

	if mode == "gameover":
		printerr("[PROMO] GAMEOVER on floor %dF at %.1fs" % [int(main.current_floor) + 1, _elapsed])
		get_tree().quit(2)
		return

	if mode == "combat":
		# Let the real Samurai Duel animation play out!
		if _dry_run and main.duel_view.active:
			main.duel_view.advance(0.15)
		return

	if mode != "":
		_modal_timer += delta
		var wait_t := 0.05 if _dry_run else (SHOP_BUY_WAIT if (mode == "qwen" or mode == "kimi") else MODAL_WAIT)
		if _modal_timer >= wait_t:
			_modal_timer = 0.0
			_handle_modal(mode)
		return

	_modal_timer = 0.0
	_timer += delta
	var step_t := 0.01 if _dry_run else STEP_INTERVAL
	if _timer < step_t:
		return
	_timer = 0.0
	_do_one_step()

func _handle_modal(mode: String) -> void:
	match mode:
		"char_select":
			main._confirm_character_start()
		"relic_choice":
			var best_idx := _pick_best_index(main.current_relic_choices, RELIC_PRIORITY)
			main._pick_deepseek_relic(best_idx)
		"hextech":
			var best_idx := _pick_best_index(main.current_hextech_choices, HEXTECH_PRIORITY)
			main._pick_hextech(best_idx)
		"dialogue":
			main._close_modal()
		"qwen":
			if not _try_qwen_purchase():
				_qwen_visited_gold[int(main.current_floor)] = int(main.hero_gold)
				main._close_modal()
		"kimi":
			if not _try_kimi_purchase():
				_kimi_visited_gold[int(main.current_floor)] = int(main.hero_gold)
				main._close_modal()
		_:
			main._close_modal()

func _pick_best_index(choices: Array, priority: Array) -> int:
	var best_idx := 0
	var best_rank := 9999
	for i in range(choices.size()):
		var cid := str(choices[i].get("id", ""))
		var r := priority.find(cid)
		if r == -1:
			r = 500
		if r < best_rank:
			best_rank = r
			best_idx = i
	return best_idx

func _try_qwen_purchase() -> bool:
	var tier := int(main.active_qwen_tier)
	var gold := int(main.hero_gold)
	var equips: Array = main.equips
	if equips.size() < int(main.MAX_EQUIPS):
		for eid in QWEN_EQUIP_PRIORITY:
			if eid in equips:
				continue
			var eq: Dictionary = RoguelikeData.EQUIP_ITEMS[eid]
			if int(eq["tier"]) <= tier and gold >= int(eq["price"]):
				main._buy_qwen_equip(eid)
				return true
	# Buy stats if affordable & reasonable
	if gold >= int(main.qwen_stat_cost):
		var eff := CombatEngine.get_effective_stats(main._build_combat_state())
		var kind := "atk"
		if int(main.hero_hp) < int(main._get_eff_max_hp()) * 0.45:
			kind = "hp"
		elif int(eff["def"]) < int(eff["atk"]) * 0.62:
			kind = "def"
		main._buy_qwen_stat(kind)
		return true
	return false

func _try_kimi_purchase() -> bool:
	var gold := int(main.hero_gold)
	if not bool(main.kimi_tome_bought) and not ("rel_kimi_tome" in main.relics) and gold >= RoguelikeData.KIMI_TOME_PRICE:
		main._buy_kimi("tome")
		return true
	if gold >= int(main.kimi_enchant_cost) and int(main.kimi_enchant_cost) <= 220:
		if not main.kimi_crit_btn.disabled:
			main._buy_kimi("crit")
			return true
		if not main.kimi_cdmg_btn.disabled:
			main._buy_kimi("cdmg")
			return true
	return false

func _do_one_step() -> void:
	var fl := int(main.current_floor)
	var hpos: Vector2i = main.hero_pos
	if fl != _log_floor:
		_log_floor = fl
		var eff := CombatEngine.get_effective_stats(main._build_combat_state())
		print("[PROMO] -> %dF (t=%.1fs, hp=%d/%d, atk=%d, def=%d, gold=%d, keys=%s)" % [
			fl + 1, _elapsed, int(main.hero_hp), int(main._get_eff_max_hp()),
			int(eff["atk"]), int(eff["def"]), int(main.hero_gold), str(main.keys)
		])
	if fl == _last_floor and hpos == _last_pos:
		_stuck_ticks += 1
	else:
		_stuck_ticks = 0
		_last_floor = fl
		_last_pos = hpos

	if _stuck_ticks >= 3:
		_path.clear()
		_final_bump = Vector2i.ZERO
		_stuck_ticks = 0
		# If stuck standing on a warp pad or stair, step onto any adjacent open tile
		var grid_s: Array = main.floors[fl]
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var np := hpos + d
			if np.x > 0 and np.x < GameData.GRID_SIZE - 1 and np.y > 0 and np.y < GameData.GRID_SIZE - 1:
				if _is_free_passable(grid_s[np.y][np.x]) and _find_large_at(fl, np).is_empty():
					main._try_move(d)
					return

	# Check if we just obtained Dragon Elixir 'q' -> go return to 4F GPT!
	if bool(main.has_dragon_elixir) and not bool(main.gpt_healed) and not _returning_to_gpt:
		_returning_to_gpt = true
		_path.clear()
	if bool(main.gpt_healed) and _returning_to_gpt:
		_returning_to_gpt = false
		_back_to_max_floor = true
		_path.clear()
	if int(main.max_floor_reached) >= 5 and bool(main._has_compass()) and not bool(main.deepseek_bowl_claimed) and not _returning_to_gpt and not _returning_to_deepseek and fl > 0:
		_returning_to_deepseek = true
		_back_to_max_floor = false
		_path.clear()
	if bool(main.deepseek_bowl_claimed) and _returning_to_deepseek:
		_returning_to_deepseek = false
		_back_to_max_floor = true
		_path.clear()
	if _back_to_max_floor and fl >= int(main.max_floor_reached):
		_back_to_max_floor = false
		_path.clear()

	# If Spyglass/hazard double-bump warning was just triggered on our intentional target, confirm it!
	if not str(main._risk_confirm_key).is_empty() and _last_bump != Vector2i.ZERO:
		var d2 := _last_bump
		_last_bump = Vector2i.ZERO
		main._try_move(d2)
		return

	# Execute queued path step
	if not _path.is_empty():
		var next_tile: Vector2i = _path[0]
		_path.remove_at(0)
		var dir := next_tile - hpos
		if absi(dir.x) + absi(dir.y) == 1:
			_last_bump = dir
			main._try_move(dir)
			return
		_path.clear()

	if _final_bump != Vector2i.ZERO:
		var d := _final_bump
		_final_bump = Vector2i.ZERO
		_last_bump = d
		main._try_move(d)
		return

	# Plan next goal on current floor
	_plan_next_action()

func _is_free_passable(ch: String) -> bool:
	# Never transitively walk across U/D stairs during intra-floor pathfinding!
	return ch in [".", "S", "o", "P", "p"]

func _find_large_at(fl: int, p: Vector2i) -> Dictionary:
	for ent in main.large_entities_by_floor.get(fl, []):
		if not bool(ent.get("alive", true)):
			continue
		var ex := int(ent["x"])
		var ey := int(ent["y"])
		if p.x >= ex and p.x < ex + int(ent["w"]) and p.y >= ey and p.y < ey + int(ent["h"]):
			return ent
	return {}

func _bfs_reach(fl: int, allow_hazards: bool) -> Dictionary:
	# Returns { "parent": {Vector2i: Vector2i}, "dist": {Vector2i: int}, "frontier": {Vector2i: Vector2i} }
	# parent maps walkable tile -> previous tile; frontier maps adjacent interactive/blocked tile -> reachable neighbor
	var grid: Array = main.floors[fl]
	var start: Vector2i = main.hero_pos
	var parent: Dictionary = {start: start}
	var dist: Dictionary = {start: 0}
	var frontier: Dictionary = {}
	var queue: Array[Vector2i] = [start]

	var warp_P := Vector2i(-1, -1)
	var warp_p := Vector2i(-1, -1)
	for y in range(GameData.GRID_SIZE):
		for x in range(GameData.GRID_SIZE):
			if grid[y][x] == "P":
				warp_P = Vector2i(x, y)
			elif grid[y][x] == "p":
				warp_p = Vector2i(x, y)

	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var cd := int(dist[cur])

		# Twin warp pad edge (only triggers when stepping ONTO pad, not when already standing on start)
		var cur_ch: String = grid[cur.y][cur.x]
		if cur != start:
			if cur_ch == "P" and warp_p != Vector2i(-1, -1) and not dist.has(warp_p):
				dist[warp_p] = cd + 1
				parent[warp_p] = cur
				queue.append(warp_p)
			elif cur_ch == "p" and warp_P != Vector2i(-1, -1) and not dist.has(warp_P):
				dist[warp_P] = cd + 1
				parent[warp_P] = cur
				queue.append(warp_P)

		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var np := cur + d
			if np.x <= 0 or np.x >= GameData.GRID_SIZE - 1 or np.y <= 0 or np.y >= GameData.GRID_SIZE - 1:
				continue
			var ch: String = grid[np.y][np.x]
			if ch == "#" or ch == "=":
				continue
			var le := _find_large_at(fl, np)
			if not le.is_empty():
				if not frontier.has(np):
					frontier[np] = cur
				continue
			var walkable := _is_free_passable(ch)
			if allow_hazards and (ch == "^" or ch == "~"):
				var hdmg := int(main._calc_hazard_damage(ch))
				if hdmg < int(main.hero_hp) - 60 and hdmg <= maxi(120, int(float(main.hero_hp) * 0.28)):
					walkable = true
			if walkable:
				if not dist.has(np):
					dist[np] = cd + 1
					parent[np] = cur
					queue.append(np)
			else:
				if not frontier.has(np):
					frontier[np] = cur

	return {"parent": parent, "dist": dist, "frontier": frontier}

func _reconstruct_path(parent: Dictionary, start: Vector2i, dest: Vector2i) -> Dictionary:
	# Returns {"path": Array[Vector2i], "warped": bool}
	var rev: Array[Vector2i] = []
	var warped := false
	var cur := dest
	var guard := 0
	while cur != start and guard < 200:
		rev.append(cur)
		if not parent.has(cur):
			return {"path": [], "warped": false}
		var prev: Vector2i = parent[cur]
		# Jumping across twin warp pad: stop at `prev` (the pad itself), game teleports us to `cur`
		if absi(cur.x - prev.x) + absi(cur.y - prev.y) > 1:
			rev.clear()
			warped = true
		cur = prev
		guard += 1
	rev.reverse()
	return {"path": rev, "warped": warped}

func _plan_next_action() -> void:
	var fl := int(main.current_floor)
	var grid: Array = main.floors[fl]
	var hpos: Vector2i = main.hero_pos
	var state: Dictionary = main._build_combat_state()
	var eff_max_hp := int(main._get_eff_max_hp())
	var hp := int(main.hero_hp)

	# Special fast-travel using Tower Compass if unlocked & returning to 4F GPT, 1F DeepSeek, or back to max floor!
	if _returning_to_gpt and fl != 3:
		if bool(main._has_compass()):
			main._change_floor(3, "U")
			return
		if _walk_to_stairs(fl, "D"):
			return
	if _returning_to_deepseek and fl != 0:
		if bool(main._has_compass()):
			main._change_floor(0, "U")
			return
		if _walk_to_stairs(fl, "D"):
			return
	if _back_to_max_floor and fl < int(main.max_floor_reached):
		if bool(main._has_compass()):
			main._change_floor(int(main.max_floor_reached), "D")
			return
		if _walk_to_stairs(fl, "U"):
			return

	var reach := _bfs_reach(fl, false)
	var reach_haz := _bfs_reach(fl, true)

	# 1. Check critical Large NPCs / Boss on current floor
	if fl == 0 and (not bool(main.deepseek_met) or (int(main.max_floor_reached) >= 5 and not bool(main.deepseek_bowl_claimed))):
		if _route_to_large(fl, "npc_deepseek", reach):
			return
	if fl == 3 and bool(main.has_dragon_elixir) and not bool(main.gpt_healed):
		if _route_to_large(fl, "npc_gpt", reach):
			return
	# 1b. Grab any visible ground relic icons on this floor (including guaranteed Google Pigeon!)
	var g_relics: Dictionary = main.floor_relic_drops.get(fl, {})
	if not g_relics.is_empty():
		var dist_map: Dictionary = reach["dist"]
		var best_rp := Vector2i(-1, -1)
		var best_rd := 9999
		for rp_v in g_relics.keys():
			var rp: Vector2i = rp_v
			if dist_map.has(rp) and int(dist_map[rp]) < best_rd:
				best_rd = int(dist_map[rp])
				best_rp = rp
		if best_rp != Vector2i(-1, -1):
			var rec := _reconstruct_path(reach["parent"], hpos, best_rp)
			_path = rec["path"]
			_final_bump = Vector2i.ZERO
			if not _path.is_empty():
				return
	if fl == 19:
		# On 20F, grab any easy items/monsters first, then engage Boss Grok!
		if _pick_best_floor_target(fl, reach, reach_haz, state, hp, eff_max_hp, false):
			return
		if _route_to_large(fl, "boss_grok", reach_haz):
			return

	# 2. Normal floor exploration: items, switches, NPCs, safe monsters, useful doors
	if _pick_best_floor_target(fl, reach, reach_haz, state, hp, eff_max_hp, true):
		return

	# 3. Go up stairs 'U' if reachable!
	if fl < 19:
		if _walk_to_stairs(fl, "U"):
			return

	# 4. Fallback: try slightly riskier monster or hazard-crossing to unblock 'U'
	if _pick_best_floor_target(fl, reach, reach_haz, state, hp, eff_max_hp, false, true):
		return

	# 4b. If standing on a twin warp pad and nothing left on this side, step off & back onto pad to warp back!
	if grid[hpos.y][hpos.x] in ["P", "p"]:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var np := hpos + d
			if np.x > 0 and np.x < GameData.GRID_SIZE - 1 and np.y > 0 and np.y < GameData.GRID_SIZE - 1:
				if _is_free_passable(grid[np.y][np.x]) and _find_large_at(fl, np).is_empty():
					_path = [np, hpos]
					_final_bump = Vector2i.ZERO
					return

	# 5. If still stuck (low HP), retreat down to grab leftover potions or visit Qwen
	if fl > 0:
		if _walk_to_stairs(fl, "D"):
			return

	printerr("[PROMO] No action found on floor %dF at %s (hp=%d/%d)" % [fl + 1, str(hpos), hp, eff_max_hp])
	get_tree().quit(4)

func _route_to_large(fl: int, ent_id: String, reach: Dictionary) -> bool:
	var frontier: Dictionary = reach["frontier"]
	var dist: Dictionary = reach["dist"]
	var parent: Dictionary = reach["parent"]
	var best_adj := Vector2i(-1, -1)
	var best_ent_cell := Vector2i(-1, -1)
	var best_d := 9999
	for cell: Vector2i in frontier.keys():
		var le := _find_large_at(fl, cell)
		if le.get("id", "") == ent_id:
			var adj: Vector2i = frontier[cell]
			var d := int(dist.get(adj, 9999))
			if d < best_d:
				best_d = d
				best_adj = adj
				best_ent_cell = cell
	if best_adj == Vector2i(-1, -1):
		return false
	var rp := _reconstruct_path(parent, main.hero_pos, best_adj)
	_path = rp["path"]
	_final_bump = Vector2i.ZERO if bool(rp["warped"]) else (best_ent_cell - best_adj)
	return true

func _walk_to_stairs(fl: int, stair_ch: String) -> bool:
	var grid: Array = main.floors[fl]
	var target := Vector2i(-1, -1)
	for y in range(GameData.GRID_SIZE):
		for x in range(GameData.GRID_SIZE):
			if grid[y][x] == stair_ch:
				target = Vector2i(x, y)
				break
	if target == Vector2i(-1, -1):
		return false
	for allow_h in [false, true]:
		var r := _bfs_reach(fl, allow_h)
		if target == main.hero_pos:
			# Step off and back onto stairs
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var np: Vector2i = target + d
				if _is_free_passable(grid[np.y][np.x]):
					_path = [np, target]
					_final_bump = Vector2i.ZERO
					return true
			return false
		if r["frontier"].has(target):
			var adj: Vector2i = r["frontier"][target]
			var rp := _reconstruct_path(r["parent"], main.hero_pos, adj)
			_path = rp["path"]
			_final_bump = Vector2i.ZERO if bool(rp["warped"]) else (target - adj)
			return true
	return false

func _pick_best_floor_target(fl: int, reach: Dictionary, reach_haz: Dictionary, state: Dictionary, hp: int, eff_max_hp: int, allow_shops: bool, desperate: bool = false) -> bool:
	var grid: Array = main.floors[fl]
	var best_score := -999999.0
	var best_adj := Vector2i(-1, -1)
	var best_cell := Vector2i(-1, -1)
	var best_parent: Dictionary = {}

	var passes := [reach] if not desperate else [reach, reach_haz]
	# Also always consider reach_haz for high-value items if safe
	if not desperate:
		passes = [reach, reach_haz]

	for p_idx in range(passes.size()):
		var r: Dictionary = passes[p_idx]
		var is_haz_pass := (p_idx == 1)
		var frontier: Dictionary = r["frontier"]
		var dist: Dictionary = r["dist"]
		var parent: Dictionary = r["parent"]

		for cell: Vector2i in frontier.keys():
			var ch: String = grid[cell.y][cell.x]
			var adj: Vector2i = frontier[cell]
			var d := float(dist.get(adj, 99))
			var score := -999999.0
			var haz_pen := 45.0 if is_haz_pass else 0.0

			if ch == "O":
				score = 950.0 - d * 3.0 - haz_pen
			elif GameData.ITEMS.has(ch):
				var it: Dictionary = GameData.ITEMS[ch]
				var itype := str(it["type"])
				match itype:
					"quest_dragon", "relic_compass":
						score = 1200.0 - d * 3.0 - haz_pen
					"atk_crit", "def_crit":
						score = 980.0 - d * 3.0 - haz_pen
					"mystery":
						score = 920.0 - d * 3.0 - haz_pen
					"atk", "def", "crit", "crit_dmg", "max_hp", "key":
						score = 820.0 - d * 3.0 - haz_pen
					"holy_elixir":
						if hp <= eff_max_hp - 120 or fl >= 18:
							score = 860.0 - d * 3.0 - haz_pen
						else:
							score = 450.0 - d * 3.0 - haz_pen
					"hp":
						var missing := eff_max_hp - hp
						var val := int(it["value"])
						if missing >= int(val * 0.55) or hp < int(eff_max_hp * 0.65):
							score = 780.0 - d * 3.0 - haz_pen
						elif fl >= 18 and missing > 0:
							score = 500.0 - d * 3.0 - haz_pen
						else:
							# Save potions when nearly full unless desperate
							score = -999999.0
			elif GameData.SINGLE_NPCS.has(ch):
				if ch == "L" and not bool(main.glm_rescued):
					score = 1150.0 - d * 3.0 - haz_pen
				elif ch == "C" and not bool(main.claude_rescued):
					score = 1180.0 - d * 3.0 - haz_pen
				elif ch == "Q" and allow_shops:
					var last_g := int(_qwen_visited_gold.get(fl, -1))
					if last_g == -1 or int(main.hero_gold) >= last_g + 150:
						if int(main.hero_gold) >= int(main.qwen_stat_cost) or int(main.hero_gold) >= 100:
							score = 760.0 - d * 3.0 - haz_pen
				elif ch == "K" and allow_shops:
					var last_kg := int(_kimi_visited_gold.get(fl, -1))
					if last_kg == -1 or int(main.hero_gold) >= last_kg + 180:
						if (not bool(main.kimi_tome_bought) and int(main.hero_gold) >= RoguelikeData.KIMI_TOME_PRICE) or (int(main.hero_gold) >= int(main.kimi_enchant_cost) and int(main.kimi_enchant_cost) <= 220):
							score = 750.0 - d * 3.0 - haz_pen
			elif GameData.DOORS.has(ch):
				var door: Dictionary = GameData.DOORS[ch]
				var ck := str(door["color"])
				if ck != "secret" and int(main.keys.get(ck, 0)) > 0:
					# Open doors generously so we explore full floor and reach stairs/loot
					var door_base := 560.0 if ck == "yellow" else (530.0 if ck == "blue" else 510.0)
					score = door_base - d * 3.0 - haz_pen
			elif GameData.MONSTERS.has(ch):
				var m: Dictionary = GameData.MONSTERS[ch]
				var m_key := "%d,%d" % [cell.x, cell.y]
				var ov: Dictionary = main._get_monster_override(fl, m_key)
				var pv := CombatEngine.preview_combat(state, m, ov)
				if bool(pv["can_damage"]):
					var exp_loss := int(pv["expected_loss"])
					var worst_loss := int(pv["worst_loss"])
					var max_allow := int(hp * (0.88 if desperate else 0.55))
					var safe_worst := (worst_loss < hp - 20) or desperate
					if exp_loss <= max_allow and exp_loss < hp - 15 and safe_worst:
						# Strongly prefer low-damage monsters
						score = 680.0 - float(exp_loss) * 1.4 - d * 4.0 - haz_pen

			if score > best_score:
				best_score = score
				best_adj = adj
				best_cell = cell
				best_parent = parent

	if best_score <= -500000.0 or best_adj == Vector2i(-1, -1):
		return false

	var rp := _reconstruct_path(best_parent, main.hero_pos, best_adj)
	_path = rp["path"]
	_final_bump = Vector2i.ZERO if bool(rp["warped"]) else (best_cell - best_adj)
	return true
