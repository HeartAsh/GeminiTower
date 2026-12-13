extends SceneTree

const GameData = preload("res://scripts/game_data.gd")
const RoguelikeData = preload("res://scripts/roguelike_data.gd")
const CombatEngine = preload("res://scripts/combat_engine.gd")
const SaveManager = preload("res://scripts/save_manager.gd")
const MapGenerator = preload("res://scripts/map_generator.gd")

var _failures: Array[String] = []
var _temp_save_dir := ""

func _fail(msg: String) -> void:
	_failures.append(msg)
	printerr("[FAIL] ", msg)

func _pass(msg: String) -> void:
	print("[PASS] ", msg)

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_fail(msg)

func _audit_sprites_and_pipeline() -> void:
	var expected_sizes := {
		"npc_qwen_0": Vector2i(48, 48),
		"npc_qwen_1": Vector2i(48, 48),
		"npc_kimi_0": Vector2i(48, 48),
		"npc_kimi_1": Vector2i(48, 48),
		"npc_glm_0": Vector2i(48, 48),
		"npc_glm_1": Vector2i(48, 48),
		"npc_claude_0": Vector2i(48, 48),
		"npc_claude_1": Vector2i(48, 48),
		"hero_human_0": Vector2i(48, 48),
		"hero_human_1": Vector2i(48, 48),
		"hero_deepseek_0": Vector2i(48, 48),
		"hero_deepseek_1": Vector2i(48, 48),
		"hero_claude_0": Vector2i(48, 48),
		"hero_claude_1": Vector2i(48, 48),
		"hero_claude_human_0": Vector2i(48, 48),
		"hero_claude_human_1": Vector2i(48, 48),
		"npc_deepseek_0": Vector2i(48, 48),
		"npc_deepseek_1": Vector2i(48, 48),
		"npc_deepseek_human_0": Vector2i(48, 48),
		"npc_deepseek_human_1": Vector2i(48, 48),
		"npc_gpt_0": Vector2i(72, 48),
		"npc_gpt_1": Vector2i(72, 48),
		"npc_gpt_human_0": Vector2i(48, 48),
		"npc_gpt_human_1": Vector2i(48, 48),
		"boss_grok_0": Vector2i(72, 48),
		"boss_grok_1": Vector2i(72, 48),
		"npc_grok_unarmed_0": Vector2i(48, 48),
		"npc_grok_unarmed_1": Vector2i(48, 48),
	}
	var required := [
		"floor", "floor_act2", "floor_act3", "floor_act4", "floor_act5", "floor_act6", "floor_act7", "floor_act8",
		"wall", "wall_act2", "wall_act3", "wall_act4", "wall_act5", "wall_act6", "wall_act7", "wall_act8",
		"stairs_up", "stairs_down",
		"hazard_lava_0", "hazard_lava_1", "hazard_spikes",
		"warp_pad_0", "warp_pad_1", "switch_off", "switch_on", "barrier_gate",
		"door_yellow", "door_blue", "door_red", "door_secret",
		"key_yellow", "key_blue", "key_red",
		"gem_red", "gem_blue", "gem_crit", "gem_crit_dmg", "gem_maxhp",
		"potion_red", "potion_blue", "potion_holy", "dragon_elixir",
		"sword_star", "shield_star", "sword_holy", "shield_dragon", "mystery_chest",
		"icon_hp", "icon_atk", "icon_def", "icon_crit", "icon_cdmg", "icon_gold",
		"hex_claw", "hex_locksmith", "hex_bounty", "hex_armor_pierce", "hex_vitality",
		"hex_iron_wall", "hex_lucky_dice", "hex_key_hoarder",
		"hex_collector", "hex_heartsteel", "hex_crit_heal", "hex_thorns", "hex_first_strike",
		"hex_shield_bash", "hex_gold_power", "hex_sunder_blade", "hex_battle_frenzy",
		"hex_infinity_surge", "hex_titan_shield", "hex_vamp_scepter", "hex_glass_cannon", "hex_true_star",
		"hex_prism_bastion", "hex_phantom_barrage", "hex_star_reaper",
		"rel_gemini_core", "rel_burning_blood", "rel_metronome", "rel_marbles", "rel_golden_idol",
		"rel_kimi_tome", "rel_glm_lockpick", "rel_gpt_scale", "rel_claude_glow",
		"rel_four_color_star", "rel_spyglass", "rel_compass",
		"rel_star_lantern", "rel_obsidian_fang", "rel_amber_heart", "rel_lucky_clover", "rel_frost_mirror",
		"rel_crimson_chalice", "rel_hourglass", "rel_ancient_coin", "rel_dragon_tooth", "rel_void_crystal",
		"rel_google_pigeon", "rel_deepseek_logo", "rel_claude_logo",
		"rel_rice_cooker", "rel_constitution_book", "rel_steel_bowl",
		"hero_0", "hero_1",
		"hero_human_0", "hero_human_1",
		"hero_deepseek_0", "hero_deepseek_1",
		"hero_claude_0", "hero_claude_1",
		"hero_claude_human_0", "hero_claude_human_1",
		"npc_deepseek_0", "npc_deepseek_1",
		"npc_deepseek_human_0", "npc_deepseek_human_1",
		"npc_gpt_0", "npc_gpt_1",
		"npc_gpt_human_0", "npc_gpt_human_1",
		"npc_qwen_0", "npc_qwen_1",
		"npc_kimi_0", "npc_kimi_1",
		"npc_glm_0", "npc_glm_1",
		"npc_claude_0", "npc_claude_1",
		"boss_grok_0", "boss_grok_1",
		"npc_grok_unarmed_0", "npc_grok_unarmed_1",
	]
	for mk in GameData.MONSTERS.keys():
		var sp := str(GameData.MONSTERS[mk]["sprite"])
		required.append(sp + "_0")
		required.append(sp + "_1")

	var checked := 0
	for key in required:
		var path := ProjectSettings.globalize_path("res://assets/sprites/%s.png" % key)
		if not FileAccess.file_exists(path):
			_fail("Missing sprite PNG: %s" % path)
			continue
		var img := Image.load_from_file(path)
		if img == null or img.is_empty():
			_fail("Corrupt/empty sprite PNG: %s" % path)
			continue
		var exp_sz: Vector2i = expected_sizes.get(key, Vector2i(24, 24))
		var got_sz := Vector2i(img.get_width(), img.get_height())
		if got_sz != exp_sz:
			_fail("Sprite %s size=%s, expected=%s" % [key, str(got_sz), str(exp_sz)])
		checked += 1

	# Verify legacy unused PNGs are removed
	for leg in ["boss_claude_0.png", "boss_claude_1.png", "npc_sage.png", "shop_altar.png"]:
		var lp := ProjectSettings.globalize_path("res://assets/sprites/" + leg)
		if FileAccess.file_exists(lp):
			_fail("Legacy unused sprite still present: " + leg)

	# Verify procedural pixel-drawing code is retired in generate_sprites*.gd
	for gscript in ["res://scripts/generate_sprites.gd", "res://scripts/generate_sprites_v2.gd"]:
		var gp := ProjectSettings.globalize_path(gscript)
		var fa := FileAccess.open(gp, FileAccess.READ)
		if fa == null:
			_fail("Missing retired manifest script: " + gscript)
			continue
		var txt := fa.get_as_text()
		fa.close()
		if "_rect(" in txt or "_ellipse(" in txt or "set_pixel(" in txt:
			_fail("Procedural pixel drawing still present in " + gscript)

	_pass("Sprite & pipeline audit: %d/%d PNGs verified, legacy removed, procedural drawing retired" % [checked, required.size()])

func _find_tile_on_floor(main: Node, floor_idx: int, ch: String) -> Vector2i:
	var grid: Array = main.floors[floor_idx]
	for y in range(GameData.GRID_SIZE):
		for x in range(GameData.GRID_SIZE):
			if grid[y][x] == ch:
				return Vector2i(x, y)
	return Vector2i(-1, -1)

func _find_adjacent_open(main: Node, floor_idx: int, target: Vector2i) -> Vector2i:
	var grid: Array = main.floors[floor_idx]
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var p: Vector2i = target + dir
		if p.x > 0 and p.x < GameData.GRID_SIZE - 1 and p.y > 0 and p.y < GameData.GRID_SIZE - 1:
			if grid[p.y][p.x] != "#":
				return p
	return Vector2i(-1, -1)

func _test_main_integration() -> void:
	# Isolate saves in a temp directory so saves/auto.json is untouched
	_temp_save_dir = OS.get_temp_dir().path_join("geminitower_test_saves_%d" % Time.get_ticks_msec())
	DirAccess.make_dir_recursive_absolute(_temp_save_dir)
	SaveManager.save_dir_override = _temp_save_dir

	var scene: PackedScene = ResourceLoader.load("res://scenes/Main.tscn")
	_assert(scene != null, "Failed to load res://scenes/Main.tscn")
	if scene == null:
		return

	var main: Node = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	_assert(main.textures.size() == 168, "Expected Main to load 168 textures (115 base + 53 hextech/relic icons), got %d" % main.textures.size())
	_assert(RoguelikeData.HEXTECH_AUGMENTS.size() == 25, "Expected 25 Hextech augments, got %d" % RoguelikeData.HEXTECH_AUGMENTS.size())
	_assert(RoguelikeData.RELICS.size() == 28, "Expected 28 Relics, got %d" % RoguelikeData.RELICS.size())
	# Verify reroll excludes previously shown choices when pool is large enough
	var rr_rng := RandomNumberGenerator.new()
	rr_rng.seed = 98765
	var hex_first := RoguelikeData.roll_hextech_choices("silver", [], rr_rng)
	var hex_prev_ids: Array = []
	for h in hex_first:
		hex_prev_ids.append(str(h["id"]))
	var hex_second := RoguelikeData.roll_hextech_choices("silver", [], rr_rng, hex_prev_ids)
	for h in hex_second:
		_assert(not (str(h["id"]) in hex_prev_ids), "Hextech reroll repeated previously shown silver augment: %s" % str(h["id"]))
	var rel_first := RoguelikeData.roll_relic_choices([], rr_rng, 3)
	var rel_prev_ids: Array = []
	for r in rel_first:
		rel_prev_ids.append(str(r["id"]))
	var rel_second := RoguelikeData.roll_relic_choices([], rr_rng, 3, rel_prev_ids)
	for r in rel_second:
		_assert(not (str(r["id"]) in rel_prev_ids), "Relic reroll repeated previously shown relic: %s" % str(r["id"]))
	# Verify dynamic stats for new augments & relics
	var exp_eff := CombatEngine.get_effective_stats({
		"base_atk": 20, "base_def": 10, "base_crit": 10.0, "base_crit_dmg": 150.0,
		"hero_gold": 350, "keys": {"yellow": 4, "blue": 2, "red": 1},
		"augments": ["hex_iron_wall", "hex_key_hoarder", "hex_gold_power", "hex_star_reaper"],
		"equips": [],
		"relics": ["rel_star_lantern", "rel_obsidian_fang", "rel_amber_heart", "rel_ancient_coin", "rel_void_crystal"],
	})
	# base 20 + key_hoarder(7) + gold_power(9) + star_reaper(14) + obsidian_fang(6) = 56
	_assert(int(exp_eff["atk"]) == 56, "New augments/relics ATK mismatch: expected 56, got %d" % int(exp_eff["atk"]))
	_assert(int(exp_eff["flat_dr"]) == 5, "New augments/relics flat_dr mismatch: expected 5, got %d" % int(exp_eff["flat_dr"]))
	_assert(int(exp_eff["max_hp_bonus"]) == 160, "rel_amber_heart max_hp_bonus mismatch: got %d" % int(exp_eff["max_hp_bonus"]))
	_assert(int(exp_eff["kill_gold_flat"]) == 18, "star_reaper + ancient_coin kill_gold_flat mismatch: got %d" % int(exp_eff["kill_gold_flat"]))
	# Verify rel_google_pigeon (2-hit vulnerable + human form) & rel_steel_bowl (DEF+10, DR+3)
	var gp_eff := CombatEngine.get_effective_stats({
		"base_atk": 20, "base_def": 10, "base_crit": 0.0, "base_crit_dmg": 150.0,
		"augments": [], "equips": [], "relics": ["rel_google_pigeon", "rel_steel_bowl"],
	})
	_assert(int(gp_eff["meow_claw_threshold"]) == 2, "rel_google_pigeon must lower meow_claw_threshold to 2")
	_assert(int(gp_eff["def"]) == 20 and int(gp_eff["flat_dr"]) == 3, "rel_steel_bowl must grant +10 DEF and +3 flat_dr")
	var gp_rng := RandomNumberGenerator.new()
	gp_rng.seed = 4242
	var gp_battle := CombatEngine.create_battle({
		"base_atk": 20, "base_def": 10, "base_crit": 0.0, "base_crit_dmg": 150.0,
		"augments": [], "equips": [], "relics": ["rel_google_pigeon"], "meow_claw_count": 0,
	}, {"name": "Dummy", "hp": 500, "atk": 12, "def": 5, "gold": 5, "traits": []}, 500)
	var ev1 := CombatEngine.step_round(gp_battle, "random", gp_rng)
	_assert(not bool(ev1["vuln_applied"]), "1st hit with rel_google_pigeon should not trigger vuln yet")
	var ev2 := CombatEngine.step_round(gp_battle, "random", gp_rng)
	_assert(bool(ev2["vuln_applied"]), "2nd hit with rel_google_pigeon must trigger vuln")
	# Verify Hero / DeepSeek / GPT human form toggles & DeepSeek bowl event
	_assert(not main.board.hero_human_form, "Hero should start in cat form")
	main.relics.append("rel_google_pigeon")
	main._sync_board_and_hud()
	_assert(main.board.hero_human_form and main.hero_name_label.text == "Gemini 猫娘", "Hero must switch to human form after rel_google_pigeon")
	main.relics.erase("rel_google_pigeon")
	main.deepseek_gift_claimed = true
	main.max_floor_reached = 5
	main._sync_board_and_hud()
	_assert(main.board.deepseek_human_form, "DeepSeek must switch to human form after reaching floor 6 (max_floor_reached >= 5)")
	main._interact_large_entity({"id": "npc_deepseek"}, Vector2i(2, 5), Vector2i.LEFT)
	_assert(main.deepseek_bowl_claimed and ("rel_steel_bowl" in main.relics), "DeepSeek human interaction must grant rel_steel_bowl")
	_assert(main.dialog_body.text.contains("好想吃大白饭"), "DeepSeek human dialog must mention 好想吃大白饭")
	main.gpt_healed = true
	main._sync_board_and_hud()
	_assert(main.board.gpt_human_form, "GPT must switch to human form after gpt_healed")
	# Reset back to clean initial state for subsequent tests
	main._reset_game()
	# Verify guaranteed ground drop of rel_google_pigeon on 2F..5F for Gemini Cat
	var found_gp_drop := false
	for fi in range(1, 5):
		var fdict: Dictionary = main.floor_relic_drops.get(fi, {})
		for pos_k in fdict.keys():
			if str(fdict[pos_k]) == "rel_google_pigeon":
				found_gp_drop = true
				break
	_assert(found_gp_drop, "Gemini Cat run must guarantee a ground drop of rel_google_pigeon on 2F..5F")
	main._open_character_modal("new_run", false)
	_assert(main.current_floor == 0, "Expected start floor 0")
	_assert(main.hero_hp == 500 and main.max_hp == 600, "Expected initial HP 500/600")
	_assert(main._get_eff_max_hp() == 600, "Expected initial eff_max_hp 600")

	# 0. Slay-the-Spire-2 Style Character Card Select on launch + Gemini Cat Starter Relic
	_assert(main.modal_mode == "char_select", "Fresh launch must open char_select modal (got '%s')" % main.modal_mode)
	_assert(main.character_id == "gemini_cat", "Expected default character_id gemini_cat")
	_assert("rel_four_color_star" in main.relics, "Gemini Cat must start with rel_four_color_star")
	main._confirm_character_start()
	_assert(main.modal_mode == "", "Confirming character select must start gameplay")

	# 1. 1F DeepSeek 2x2 interaction -> Full Relic Pool 3-of-1 gift (excludes starter rel_four_color_star)
	var ds_list: Array = main.large_entities_by_floor.get(0, [])
	_assert(ds_list.size() == 1 and ds_list[0].get("id") == "npc_deepseek", "1F procedural map missing DeepSeek large entity")
	var ds_x := int(ds_list[0]["x"])
	var ds_y := int(ds_list[0]["y"])
	var ds_adj := Vector2i(ds_x + int(ds_list[0]["w"]), ds_y) if ds_x + int(ds_list[0]["w"]) < GameData.GRID_SIZE - 1 else Vector2i(ds_x - 1, ds_y)
	var ds_dir := Vector2i(-1, 0) if ds_adj.x > ds_x else Vector2i(1, 0)
	main.hero_pos = ds_adj
	main._try_move(ds_dir)
	_assert(main.deepseek_met == true, "DeepSeek interaction did not set deepseek_met")
	_assert(main.max_hp == 660 and main.hero_hp == 600, "DeepSeek HP reward mismatch: %d/%d" % [main.hero_hp, main.max_hp])
	_assert(main.modal_mode == "relic_choice", "DeepSeek first talk must open relic_choice 3-of-1 modal (got '%s')" % main.modal_mode)
	_assert(main.current_relic_choices.size() == 3, "DeepSeek relic gift must offer 3 choices")
	for rc in main.current_relic_choices:
		_assert(str(rc["id"]) != "rel_four_color_star", "Starter relic must not appear in DeepSeek gift pool")
	var picked_rid := str(main.current_relic_choices[0]["id"])
	main._pick_deepseek_relic(0)
	_assert(main.deepseek_gift_claimed and picked_rid in main.relics and main.modal_mode == "", "Picking DeepSeek gift relic failed")

	# 1b. Spyglass-gated damage prediction + Monster HP bar (no numeric HP!)
	main.relics.erase("rel_spyglass")
	var m1_pos := _find_tile_on_floor(main, 0, "1")
	_assert(m1_pos != Vector2i(-1, -1), "1F missing monster '1'")
	main._on_tile_hovered(m1_pos)
	_assert("???" in main.status_label.text, "Without Spyglass, hovering monster must hide expected damage with '???': %s" % main.status_label.text)
	_assert(not (("血%d" % int(GameData.MONSTERS["1"]["hp"])) in main.status_label.text) and not ("血 " in main.status_label.text), "Monster hover must NOT print numeric monster HP: %s" % main.status_label.text)
	_assert(main.hover_hp_row.visible, "Hovering monster must display graphical HP bar row")
	main.relics.append("rel_spyglass")
	main._on_tile_hovered(m1_pos)
	_assert(not ("???" in main.status_label.text), "With Spyglass, hovering monster must reveal expected damage: %s" % main.status_label.text)

	# 1c. Samurai Duel Animated Combat + Q-Retreat keeping partial damage on BOTH sides!
	var duel_mon_pos := _find_tile_on_floor(main, 0, "2")
	_assert(duel_mon_pos != Vector2i(-1, -1), "1F missing monster '2'")
	var duel_adj := _find_adjacent_open(main, 0, duel_mon_pos)
	main.floors[0][duel_adj.y][duel_adj.x] = "."
	main.hero_pos = duel_adj
	main.base_atk = 15
	main.base_def = 5
	main.relics = ["rel_four_color_star"]
	main.base_crit = 0.0
	main.hero_hp = 500
	var hp_before_duel: int = main.hero_hp
	main._engage_monster(GameData.MONSTERS["2"], duel_mon_pos, duel_mon_pos - duel_adj, false, {})
	_assert(main.modal_mode == "combat" and main.duel_view.active, "Engaging monster must open Samurai Duel combat modal")
	_assert(main.duel_view.ROUND_DUR <= 0.50, "Each Samurai Duel round must be <= 0.5s")
	# Advance 0.30s -> settles round 1 (SETTLE_TIME=0.24s)
	for _s in range(6):
		main.duel_view.advance(0.05)
	_assert(int(main.duel_view.battle["turns"]) == 1, "Advancing 0.30s must settle round 1")
	var m_hp_after_r1 := int(main.duel_view.battle["m_hp"])
	_assert(m_hp_after_r1 < int(GameData.MONSTERS["2"]["hp"]), "Round 1 must damage monster")
	_assert(main.hero_hp < hp_before_duel, "Round 1 must damage hero")
	# Press Q to retreat immediately!
	var ev_q := InputEventKey.new()
	ev_q.keycode = KEY_Q
	ev_q.pressed = true
	main._input(ev_q)
	_assert(main.modal_mode == "" and not main.duel_view.active, "Pressing Q in combat must retreat immediately")
	_assert(main.hero_pos == duel_adj, "Retreating must keep hero on original tile")
	_assert(main.hero_hp < hp_before_duel, "Retreating must preserve hero HP loss")
	var m_key_duel := "%d,%d" % [duel_mon_pos.x, duel_mon_pos.y]
	_assert(main.monster_states.has(0) and main.monster_states[0].has(m_key_duel), "Retreating must persist wounded monster state")
	_assert(int(main.monster_states[0][m_key_duel]["hp"]) == m_hp_after_r1, "Persisted monster HP mismatch after Q retreat")
	_assert(float(main.board.monster_hp_bars[duel_mon_pos]["ratio"]) < 1.0, "Board HP bar must show monster damaged after Q retreat")
	_assert(main.meow_claw_count == 1, "Meow Claw counter must persist across retreated fight (expected 1, got %d)" % main.meow_claw_count)
	# Re-engage wounded monster and finish combat
	main._engage_monster(GameData.MONSTERS["2"], duel_mon_pos, duel_mon_pos - duel_adj, false, {})
	for _s in range(140):
		if not main.duel_view.active:
			break
		main.duel_view.advance(0.05)
	_assert(main.modal_mode == "" and main.hero_pos == duel_mon_pos, "Re-engaging wounded monster must finish fight and move onto tile")
	_assert(not main.monster_states.get(0, {}).has(m_key_duel), "Defeated monster must be cleared from monster_states")
	main.hero_hp = 600
	main.base_crit = 8.0

	# 1c-2. 4-Act Stereo BGM loading, battle BGM disabled, Dash safe-stop on item/risky monster, and 0-loss instant knockback chain!
	for track_k in ["bgm_act1", "bgm_act2", "bgm_act3", "bgm_act4"]:
		var st: AudioStreamWAV = main.sfx._get_or_build_bgm(track_k)
		_assert(st != null and st.data.size() > 100000 and st.stereo and st.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Failed to load stereo looping BGM track: %s" % track_k)
	main.sfx.play_map_bgm(0)
	main.sfx.play_battle_bgm(false)
	main.sfx.play_battle_bgm(true)
	_assert(main.sfx._current_bgm == "bgm_act1", "Battle BGM must be disabled and keep floor BGM playing")
	for sfx_k in ["special_buff", "knockback", "dash"]:
		_assert(main.sfx._streams.has(sfx_k), "Missing new SFX stream: %s" % sfx_k)

	# Build a clean test corridor on 1F row 1 (temporarily isolate large entities so random DeepSeek placement never overlaps)
	var saved_f0: Array = main.floors[0].duplicate(true)
	var saved_le0: Array = main.large_entities_by_floor.get(0, [])
	main.large_entities_by_floor[0] = []
	main.current_floor = 0
	main.floors[0][1] = ["#", ".", "a", "1", "1", "8", ".", ".", ".", ".", "#"]
	main.hero_pos = Vector2i(1, 1)
	main._reset_dash_state()
	# Hold-dash into item 'a' must stop in front without picking it up!
	main._try_move(Vector2i(1, 0), true, true)
	_assert(main.hero_pos == Vector2i(1, 1) and main._dash_locked and main.floors[0][1][2] == "a", "Hold-dash must stop before item without auto-pickup")
	# Now place two 0-loss slimes '1','1' followed by a risky knight '8'
	main.base_atk = 45
	main.base_def = 40
	main.hero_pos = Vector2i(2, 1)
	main._reset_dash_state()
	main._hold_steps = 3
	main.board.knocked_monsters.clear()
	# Dash through first 0-loss slime -> instant knockback without stopping or opening duel modal!
	main._try_move(Vector2i(1, 0), true, true)
	_assert(main.hero_pos == Vector2i(3, 1) and main.modal_mode == "" and not main._dash_locked, "Dash through 1st 0-loss monster must knockback without stopping")
	_assert(main.board.knocked_monsters.size() == 1 and main._dash_streak == 1, "1st 0-loss knockback must spawn flying monster & streak=1")
	# Dash through second 0-loss slime -> chain knockback streak=2!
	main._try_move(Vector2i(1, 0), true, true)
	_assert(main.hero_pos == Vector2i(4, 1) and main.modal_mode == "" and not main._dash_locked, "Dash through 2nd 0-loss monster must chain knockback without stopping")
	_assert(main.board.knocked_monsters.size() == 2 and main._dash_streak == 2, "2nd 0-loss knockback must spawn 2nd flying monster & streak=2")
	# Advance physics until knocked monsters hit bottom and shatter into particles!
	var saw_shatter := false
	for _f in range(90):
		main.board._process(0.02)
		if not main.board.shatter_particles.is_empty():
			saw_shatter = true
	_assert(main.board.knocked_monsters.is_empty() and saw_shatter, "Knocked monsters must shatter into particles at bottom boundary")
	# Next tile (5,1) is risky monster '8' -> dash must stop safely in front!
	main._try_move(Vector2i(1, 0), true, true)
	_assert(main.hero_pos == Vector2i(4, 1) and main._dash_locked and main.modal_mode == "", "Dash must stop safely before non-zero-loss monster")
	main.floors[0] = saved_f0
	main.large_entities_by_floor[0] = saved_le0
	main.base_atk = 15
	main.base_def = 10
	main._reset_dash_state()

	# 1d. Tower Compass (7F-10F) Teleport Gating
	main.relics.erase("rel_compass")
	main._sync_board_and_hud()
	_assert(main.compass_floor >= 6 and main.compass_floor <= 9, "Tower Compass must spawn on 7F-10F (got floor index %d)" % main.compass_floor)
	var compass_pos := _find_tile_on_floor(main, main.compass_floor, "T")
	_assert(compass_pos != Vector2i(-1, -1), "Tower Compass tile 'T' missing on floor %dF" % (main.compass_floor + 1))
	main._toggle_teleport_modal()
	_assert(main.modal_mode == "", "Teleport must be blocked without rel_compass")
	main.current_floor = main.compass_floor
	main._pickup_item("T", compass_pos)
	_assert("rel_compass" in main.relics, "Picking up 'T' must grant rel_compass")
	main._toggle_teleport_modal()
	_assert(main.modal_mode == "teleport", "Teleport must unlock after acquiring rel_compass")
	main._close_modal()
	main.current_floor = 0

	# 2. 2F Hextech 3-of-1 entry modal
	main._change_floor(1, "D")
	_assert(main.current_floor == 1, "Failed to change to 2F")
	_assert(main.modal_mode == "hextech", "2F entry should trigger hextech modal")
	_assert(main.current_hextech_choices.size() == 3, "Hextech should offer 3 choices")
	main._pick_hextech(0)
	_assert(main.augments.size() == 1 and main.modal_mode == "", "Picking hextech failed")

	# 3. 3F Qwen Shop + eq_warmog non-mutation of max_hp
	main._change_floor(2, "D")
	main.active_qwen_tier = 3
	main.hero_gold = 1000
	var pre_warmog_max: int = main.max_hp
	main._buy_qwen_equip("eq_warmog")
	_assert("eq_warmog" in main.equips, "Failed to purchase eq_warmog")
	_assert(main.max_hp == pre_warmog_max, "eq_warmog must NOT mutate base max_hp directly")
	_assert(main._get_eff_max_hp() == pre_warmog_max + 120, "eff_max_hp must include eq_warmog +120")

	# Save & load V4 round-trip verifies eq_warmog +120 is not double-counted
	main._save_to_slot("test_v3", "Test V4")
	_assert(SaveManager.has_slot("test_v3"), "V4 save file was not created in save_dir_override")
	var v3_raw := SaveManager.load_slot("test_v3")
	_assert(int(v3_raw.get("version", 0)) == 4, "V4 save version must be 4")
	_assert("血" in SaveManager.get_slot_summary("test_v3"), "V3 slot summary formatting failed")
	main._load_from_slot("test_v3", "Test V3")
	_assert(main.max_hp == pre_warmog_max and main._get_eff_max_hp() == pre_warmog_max + 120, "eq_warmog double-counted after V3 load")

	# 4. 5F Switch 'O' & Energy Barrier '=' puzzle
	main._change_floor(4, "D")
	var eq_pos := _find_tile_on_floor(main, 4, "=")
	var o_pos := _find_tile_on_floor(main, 4, "O")
	_assert(eq_pos != Vector2i(-1, -1) and o_pos != Vector2i(-1, -1), "5F missing 'O'/'=' tiles")
	# Attempt bumping '=' before 'O' (choose an interior neighbor != o_pos dynamically)
	var adj_eq := Vector2i(-1, -1)
	for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var cand: Vector2i = eq_pos + d
		if cand.x > 0 and cand.x < GameData.GRID_SIZE - 1 and cand.y > 0 and cand.y < GameData.GRID_SIZE - 1 and cand != o_pos:
			adj_eq = cand
			break
	main.floors[4][adj_eq.y][adj_eq.x] = "."
	main.hero_pos = adj_eq
	main._try_move(eq_pos - adj_eq)
	_assert(main.hero_pos == adj_eq, "Hero passed '=' barrier before hitting 'O' switch")
	# Step onto 'O'
	var adj_o := _find_adjacent_open(main, 4, o_pos)
	main.hero_pos = adj_o
	main._try_move(o_pos - adj_o)
	_assert(main.hero_pos == o_pos, "Hero did not step onto 'O' switch")
	_assert(main.floors[4][eq_pos.y][eq_pos.x] == ".", "'=' barrier was not cleared after 'O'")
	# Now pass former '=' tile
	main.hero_pos = adj_eq
	main._try_move(eq_pos - adj_eq)
	_assert(main.hero_pos == eq_pos, "Hero could not pass cleared '=' tile")

	# 5. 6F Twin Warp Pads 'P'/'p' anti-ping-pong + Kimi Shop
	main._change_floor(5, "D")
	if main.modal_mode == "hextech":
		main._pick_hextech(0)
	var p_upper := _find_tile_on_floor(main, 5, "P")
	var p_lower := _find_tile_on_floor(main, 5, "p")
	_assert(p_upper != Vector2i(-1, -1) and p_lower != Vector2i(-1, -1), "6F missing P/p warps")
	var adj_pu := _find_adjacent_open(main, 5, p_upper)
	if adj_pu == p_upper:
		adj_pu = Vector2i(p_upper.x, p_upper.y - 1) if p_upper.y > 1 else Vector2i(p_upper.x, p_upper.y + 1)
		main.floors[5][adj_pu.y][adj_pu.x] = "."
	main.hero_pos = adj_pu
	main._dir_stack.append(p_upper - adj_pu)
	main._try_move(p_upper - adj_pu)
	_assert(main.hero_pos == p_lower, "Warp P did not teleport hero to p (%s vs %s)" % [str(main.hero_pos), str(p_lower)])
	_assert(main._dir_stack.is_empty(), "Warp did not clear _dir_stack for anti-ping-pong")

	# Kimi Tome & Enchant + overflow-cap anti-waste guard
	main.relics.erase("rel_kimi_tome")
	main.kimi_tome_bought = false
	main.hero_gold = 500
	main._buy_kimi("tome")
	_assert(main.kimi_tome_bought and "rel_kimi_tome" in main.relics, "Kimi tome purchase failed")
	main._buy_kimi("crit")
	_assert(main.base_crit > 8.0, "Kimi crit enchant failed")
	var saved_crit: float = main.base_crit
	var saved_gold_k: int = main.hero_gold
	main.base_crit = 160.0
	main._refresh_kimi_ui()
	_assert(main.kimi_crit_btn.disabled, "Kimi crit button must disable when both crit & overflow_atk hit cap")
	main._buy_kimi("crit")
	_assert(main.hero_gold == saved_gold_k, "Buying capped Kimi crit must not waste gold")
	main.base_crit = saved_crit

	# 6. 7F GLM Rescue unlocks 'G' on 10F & 16F (unless DeepSeek already gifted rel_glm_lockpick on 1F)
	main._change_floor(6, "D")
	var l_pos := _find_tile_on_floor(main, 6, "L")
	_assert(l_pos != Vector2i(-1, -1), "7F missing GLM 'L'")
	var g10_before := _find_tile_on_floor(main, 9, "G")
	var g16_before := _find_tile_on_floor(main, 15, "G")
	if picked_rid == "rel_glm_lockpick":
		_assert(g10_before == Vector2i(-1, -1) and g16_before == Vector2i(-1, -1), "Picking rel_glm_lockpick from DeepSeek must immediately unlock 10F/16F 'G' doors")
	else:
		_assert(g10_before != Vector2i(-1, -1) and g16_before != Vector2i(-1, -1), "Expected 'G' doors on 10F and 16F")
	main.hero_pos = Vector2i(l_pos.x, l_pos.y - 1)
	main._interact_single_npc("L", l_pos)
	_assert(main.glm_rescued and "rel_glm_lockpick" in main.relics, "GLM rescue failed")
	if g10_before != Vector2i(-1, -1):
		_assert(main.floors[9][g10_before.y][g10_before.x] == "." and main.floors[15][g16_before.y][g16_before.x] == ".", "GLM did not unlock 10F/16F 'G' doors")
	main._close_modal()

	# 7. worst_timeout 2-step confirmation check (requires rel_spyglass!)
	main.base_atk = 30
	main.base_def = 5
	main.base_crit = 50.0
	main.base_crit_dmg = 200.0
	main.augments = []
	main.equips = []
	main.relics = ["rel_spyglass"]
	main.hero_hp = 500
	main._risk_confirm_key = ""
	var regen_mon := {"name": "TestRegen", "hp": 120, "atk": 12, "def": 20, "gold": 10, "traits": ["regen"], "regen_hp": 15}
	main._engage_monster(regen_mon, Vector2i(2, 2), Vector2i(1, 0), false, {})
	_assert(main._risk_confirm_key == "6:2,2", "worst_timeout first bump with Spyglass must set _risk_confirm_key")
	_assert(main.hero_hp == 500 and main.modal_mode == "", "worst_timeout first bump with Spyglass must not execute combat")

	# 8. Hazards ('^' spikes and '~' lava) + rel_gpt_scale halving + lethal double-bump GameOver
	main._change_floor(10, "D") # 11F has '~'
	var lava_pos := _find_tile_on_floor(main, 10, "~")
	_assert(lava_pos != Vector2i(-1, -1), "11F missing '~' lava")
	var lava_full: int = main._calc_hazard_damage("~")
	main.relics.append("rel_gpt_scale")
	var lava_half: int = main._calc_hazard_damage("~")
	_assert(lava_half < lava_full and lava_half == int(floor(float(lava_full) * 0.5)), "rel_gpt_scale must halve lava damage (%d vs %d)" % [lava_half, lava_full])
	# Non-lethal hazard step
	main.hero_hp = 500
	var adj_lava := _find_adjacent_open(main, 10, lava_pos)
	main.hero_pos = adj_lava
	main._dir_stack.append(lava_pos - adj_lava)
	main._try_move(lava_pos - adj_lava)
	_assert(main.hero_pos == lava_pos and main.hero_hp == 500 - lava_half, "Non-lethal lava step damage mismatch")
	_assert(main.floors[10][lava_pos.y][lava_pos.x] == "~", "Lava tile must remain permanent '~'")
	_assert(main._dir_stack.is_empty(), "Hazard step must clear _dir_stack")
	# Lethal double-bump confirmation -> GameOver
	main.hero_hp = 5
	main.hero_pos = adj_lava
	main._try_move(lava_pos - adj_lava)
	_assert(main.hero_hp == 5 and main.modal_mode == "", "First bump on lethal hazard must warn & block")
	_assert(main._risk_confirm_key.begins_with("haz:"), "Lethal hazard bump must set haz: confirm key")
	main._try_move(lava_pos - adj_lava)
	_assert(main.hero_hp == 0 and main.modal_mode == "gameover", "Second bump on lethal hazard must trigger gameover")
	main._close_modal()

	# 9. V2 -> V3 Save Migration check (omitting "large_entities" & with uncapped eff_crit)
	var v2_floors: Array = main.floors.duplicate(true)
	var v2_save := {
		"version": 2,
		"floor_index": 11,
		"max_floor_reached": 11,
		"floor_name": "12F 橙光禁室",
		"hero_pos": [5, 5],
		"hero_hp": 1234,
		"base_atk": 180,
		"base_def": 120,
		"base_crit": 110.0,
		"base_crit_dmg": 290.0,
		"eff_crit": 110,
		"hero_gold": 500,
		"keys": {"yellow": 3, "blue": 2, "red": 1},
		"augments": ["hex_claw"],
		"equips": [],
		"relics": [],
		"floors": v2_floors,
	}
	SaveManager.save_slot("test_v2", v2_save)
	var v2_sum := SaveManager.get_slot_summary("test_v2")
	_assert("血1234" in v2_sum, "V2 slot summary HP failed: %s" % v2_sum)
	_assert("暴75%" in v2_sum, "V2 slot summary must clamp displayed eff_crit to 75%%: %s" % v2_sum)
	main._load_from_slot("test_v2", "V2 Migration")
	_assert(main.max_hp == 1234 and main.hero_hp == 1234, "V2->V3 migration must set max_hp=1234 without truncating HP")
	var v2_eff := CombatEngine.get_effective_stats(main._build_combat_state())
	_assert(float(v2_eff["crit_rate"]) == 75.0 and float(v2_eff["crit_dmg"]) == 235.0, "V2 migrated stats must be dynamically capped at 75%/235%")
	var ds_ent: Dictionary = main._find_large_entity(0, Vector2i(2, 5))
	var gpt_ent: Dictionary = main._find_large_entity(3, Vector2i(4, 3))
	var grk_ent: Dictionary = main._find_large_entity(19, Vector2i(5, 2))
	_assert(not ds_ent.is_empty() and ds_ent.get("id") == "npc_deepseek" and bool(ds_ent.get("alive", false)), "V2 save without large_entities must repopulate alive 1F npc_deepseek")
	_assert(not gpt_ent.is_empty() and gpt_ent.get("id") == "npc_gpt" and bool(gpt_ent.get("alive", false)), "V2 save without large_entities must repopulate alive 4F npc_gpt")
	_assert(not grk_ent.is_empty() and grk_ent.get("id") == "boss_grok" and bool(grk_ent.get("alive", false)), "V2 save without large_entities must repopulate alive 20F boss_grok")

	# 10. 12F Claude Rescue + 20F Boss Grok Victory (via animated Samurai Duel)
	var c_pos := _find_tile_on_floor(main, 11, "C")
	_assert(c_pos != Vector2i(-1, -1), "12F missing Claude 'C'")
	main._interact_single_npc("C", c_pos)
	_assert(main.claude_rescued and "rel_claude_glow" in main.relics, "Claude rescue failed")
	main._close_modal()

	main._change_floor(19, "D")
	main.base_atk = 450
	main.base_def = 260
	main.base_crit = 75.0
	main.base_crit_dmg = 235.0
	main.max_hp = 5000
	main.hero_hp = 5000
	var grok_ent: Dictionary = main._find_large_entity(19, Vector2i(5, 2))
	_assert(not grok_ent.is_empty() and grok_ent["id"] == "boss_grok", "20F Boss Grok not found at (5,2)")
	main.hero_pos = Vector2i(5, 3)
	main._try_move(Vector2i(0, -1))
	_assert(main.modal_mode == "combat" and main.duel_view.active, "Engaging Boss Grok must start Samurai Duel")
	for _s in range(240):
		if not main.duel_view.active:
			break
		main.duel_view.advance(0.05)
	_assert(main.modal_mode == "victory", "Defeating Boss Grok should trigger victory modal (got '%s')" % main.modal_mode)
	_assert(not bool(grok_ent.get("alive", true)), "Boss Grok should be marked alive=false")

	# Verify Monster Book & Build Modal render cleanly without error
	main._close_modal()
	main._toggle_monster_book()
	_assert(main.modal_mode == "book", "Monster book toggle failed")
	main._close_modal()
	main._toggle_build_modal()
	_assert(main.modal_mode == "build", "Build modal toggle failed")
	main._close_modal()

	# 11. Restart (R) 2-step confirmation check & procedural map re-roll
	var saved_floor: int = main.current_floor
	var saved_gold: int = main.hero_gold
	var ev_r := InputEventKey.new()
	ev_r.keycode = KEY_R
	ev_r.pressed = true
	main._input(ev_r)
	_assert(main.modal_mode == "confirm_restart", "Pressing R during gameplay must open confirm_restart modal (got '%s')" % main.modal_mode)
	_assert(main.current_floor == saved_floor and main.hero_gold == saved_gold, "First R press must NOT reset game state")
	var ev_esc := InputEventKey.new()
	ev_esc.keycode = KEY_ESCAPE
	ev_esc.pressed = true
	main._input(ev_esc)
	_assert(main.modal_mode == "" and main.current_floor == saved_floor, "Esc on confirm_restart must cancel without resetting")
	# Confirm restart -> new procedural seed, back to 1F, and opens char_select so player can switch characters
	var old_seed: int = main.run_seed
	main._input(ev_r)
	var ev_enter := InputEventKey.new()
	ev_enter.keycode = KEY_ENTER
	ev_enter.pressed = true
	main._input(ev_enter)
	_assert(main.modal_mode == "char_select" and main._char_select_mode == "new_run" and main.current_floor == 0 and main.run_seed != old_seed, "Confirming restart must reset to 1F with a new run_seed and open new_run char_select (got modal='%s', mode='%s')" % [main.modal_mode, main._char_select_mode])
	main.character_id = "claude_cube"
	main._confirm_character_start()
	_assert(main.modal_mode == "" and main.current_floor == 0 and main.character_id == "claude_cube" and ("rel_constitution_book" in main.relics), "Switching character after restart must initialize the newly selected character cleanly")
	main.character_id = "gemini_cat"
	main._reset_game(main.run_seed)
	main._change_floor(1, "D")
	if main.modal_mode == "hextech":
		main._pick_hextech(0)
	main._change_floor(0, "S")
	_assert(main.hero_pos == main.floor0_start and main._is_safe_spawn(0, main.hero_pos), "Teleporting back to 1F must land safely on procedural floor0_start")

	# 12. Roguelike Procedural Map Stress Check (25 runs = 500 floors, 0 fallbacks, 0 validate errors, 7F-10F guarded Compass)
	var map_fb := 0
	var map_err := 0
	var f0_hashes := {}
	for s_i in range(1, 26):
		var gr := MapGenerator.generate_run(s_i * 104729 + 7)
		map_fb += gr["fallbacks"].size()
		var cf := int(gr["compass_floor"])
		var cg := str(gr["compass_guard"])
		_assert(cf >= 6 and cf <= 9, "Compass floor out of 7F-10F range: %d" % cf)
		var f0_sig := ""
		for row in gr["floors"][0]:
			f0_sig += "".join(row)
		f0_hashes[f0_sig] = true
		for f_i in range(20):
			var st_p: Vector2i = gr["start"] if f_i == 0 else _find_d_in_grid(gr["floors"][f_i])
			var eg := {"item": "T", "guard": cg} if f_i == cf else {}
			var v_err := MapGenerator.validate(f_i, gr["floors"][f_i], gr["large"].get(f_i, []), st_p, eg)
			if v_err != "":
				map_err += 1
				_fail("Procedural seed %d floor %dF invalid: %s" % [s_i, f_i + 1, v_err])
	_assert(map_fb == 0 and map_err == 0, "Procedural MapGenerator stress test failed (fallbacks=%d, errors=%d)" % [map_fb, map_err])
	_assert(f0_hashes.size() >= 20, "Procedural 1F maps lack diversity (%d unique in 25 runs)" % f0_hashes.size())

	# 13. Playable DeepSeek & Claude Character Cards, Traits, Starter Relics, & LOGO Transform Relics
	# 13a. DeepSeek Whale: starts with rel_rice_cooker, guaranteed rel_deepseek_logo on 2F-5F, 3-hit -> 4th-hit full block (2-hit with logo)
	main.character_id = "deepseek_whale"
	main.steps_taken = 0
	main._confirm_character_start()
	_assert("rel_rice_cooker" in main.relics and not ("rel_four_color_star" in main.relics), "DeepSeek startup confirm must apply rel_rice_cooker (not Gemini starter)")
	_assert(main._get_hero_sprite_prefix() == "hero_deepseek", "DeepSeek initial sprite must be hero_deepseek")
	var found_ds_logo := false
	for fl in range(20):
		for dp in main.floor_relic_drops.get(fl, {}).values():
			var dps := str(dp)
			_assert(dps != "rel_google_pigeon" and dps != "rel_claude_logo", "DeepSeek run must never drop other company LOGO relic: %s" % dps)
			if fl >= 1 and fl <= 4 and dps == "rel_deepseek_logo":
				found_ds_logo = true
	_assert(found_ds_logo, "DeepSeek run must guarantee rel_deepseek_logo on 2F-5F")
	var ds_mon := {"name": "Dummy", "hp": 500, "atk": 30, "def": 0, "gold": 10, "traits": []}
	var ds_rng := RandomNumberGenerator.new()
	ds_rng.seed = 42
	var ds_b := CombatEngine.create_battle(main._build_combat_state(), ds_mon, 500)
	var b1 := CombatEngine.step_round(ds_b, "worst", ds_rng)
	var b2 := CombatEngine.step_round(ds_b, "worst", ds_rng)
	var b3 := CombatEngine.step_round(ds_b, "worst", ds_rng)
	var b4 := CombatEngine.step_round(ds_b, "worst", ds_rng)
	_assert((not bool(b1["whale_blocked"])) and (not bool(b2["whale_blocked"])) and (not bool(b3["whale_blocked"])) and bool(b4["whale_blocked"]), "DeepSeek must completely block every 4th incoming hit (after 3 hits taken)")
	main.relics.append("rel_deepseek_logo")
	_assert(main._is_hero_human() and main._get_hero_sprite_prefix() == "npc_deepseek_human", "rel_deepseek_logo must transform DeepSeek into npc_deepseek_human")

	# 13b. Claude Cube: starts with rel_constitution_book (unlocks spyglass preview + 2 start insight), guaranteed rel_claude_logo on 2F-5F
	main.character_id = "claude_cube"
	main._reset_game()
	_assert("rel_constitution_book" in main.relics and main._has_spyglass(), "Claude must start with rel_constitution_book granting combat preview")
	_assert(main._get_hero_sprite_prefix() == "hero_claude", "Claude initial sprite must be hero_claude")
	var found_cl_logo := false
	for fl in [1, 2, 3, 4]:
		for dp in main.floor_relic_drops.get(fl, {}).values():
			if str(dp) == "rel_claude_logo":
				found_cl_logo = true
	_assert(found_cl_logo, "Claude run must guarantee rel_claude_logo on 2F-5F")
	var cl_b := CombatEngine.create_battle(main._build_combat_state(), ds_mon, 500)
	_assert(int(cl_b["insight_stacks"]) == 2, "Claude with rel_constitution_book must start combat with 2 Insight stacks")
	var ce1 := CombatEngine.step_round(cl_b, "worst", ds_rng)
	var ce2 := CombatEngine.step_round(cl_b, "worst", ds_rng)
	_assert(int(ce2["hero_hit"]) > int(ce1["hero_hit"]), "Claude Deep Thinking must scale damage up as Insight stacks")
	main.relics.append("rel_claude_logo")
	_assert(main._is_hero_human() and main._get_hero_sprite_prefix() == "hero_claude_human", "rel_claude_logo must transform Claude into wingless hero_claude_human")

	# 13c. Gemini rel_four_color_star lucky rework check
	main.character_id = "gemini_cat"
	main._reset_game()
	var g_eff := CombatEngine.get_effective_stats(main._build_combat_state())
	_assert(float(g_eff["crit_rate"]) >= 13.0, "Gemini rel_four_color_star must grant +5% lucky crit (8 + 5 = 13%)")

	# 14. Expanded instant knockback rules (<5% current HP worst_loss, post-combat relic full heal, never on Boss)
	main.character_id = "gemini_cat"
	main._reset_game(42069)
	main.hero_hp = 1000
	main.max_hp = 1000
	main.base_atk = 35
	main.base_def = 15
	main.base_crit = 0.0
	main.relics.clear()
	main.augments.clear()
	main.equips.clear()
	# Against Green Slime (atk=23, hp=60, def=3): hero hits 32/turn (2 turns), takes 1 hit = 8 dmg (< 5% of 1000 = 50) -> instant knockback!
	var slime_pos := Vector2i(3, 3)
	main.floors[0][slime_pos.y][slime_pos.x] = "1"
	_assert(main._can_instant_knockback_monster(GameData.MONSTERS["1"], slime_pos), "Monster with worst_loss < 5% current HP must qualify for instant knockback")
	main._engage_monster(GameData.MONSTERS["1"], slime_pos, Vector2i(1, 0), false, {})
	_assert(main.modal_mode == "" and main.floors[0][slime_pos.y][slime_pos.x] == "." and main.hero_hp == 992, "Low-loss (<5%%) monster must skip duel animation and deduct actual net_loss (got modal='%s', hp=%d)" % [main.modal_mode, main.hero_hp])
	# If hero_hp is 120 (5% = 6, loss = 8 >= 6), must NOT skip duel unless Burning Blood heals it back to 0!
	main.hero_hp = 120
	main.floors[0][slime_pos.y][slime_pos.x] = "1"
	_assert(not main._can_instant_knockback_monster(GameData.MONSTERS["1"], slime_pos), "Monster with worst_loss >= 5% current HP must NOT skip duel")
	main.relics.append("rel_burning_blood")
	_assert(main._can_instant_knockback_monster(GameData.MONSTERS["1"], slime_pos), "Monster whose damage is fully recovered by Burning Blood (worst_loss == 0) must qualify for instant knockback")
	# Boss Grok must NEVER skip duel even with overwhelming stats
	main.hero_hp = 99999
	main.base_atk = 9999
	main.base_def = 9999
	_assert(not main._can_instant_knockback_monster(GameData.BOSS_GROK, Vector2i(4, 1)), "Final Boss Grok must NEVER qualify for instant knockback")

	# Clean up
	main.queue_free()
	await process_frame
	SaveManager.save_dir_override = ""
	_cleanup_dir(_temp_save_dir)

	_pass("Main integration tests (DeepSeek, Hextech, Qwen/Warmog, 5F O/=, 6F P/p warp, Kimi, GLM, worst_timeout, ^/~ hazards, V2->V3 migration, Claude, 20F Grok Victory, R-confirm, 500 procedural floors) passed")

func _find_d_in_grid(grid: Array) -> Vector2i:
	for y in range(GameData.GRID_SIZE):
		for x in range(GameData.GRID_SIZE):
			if grid[y][x] == "D":
				return Vector2i(x, y)
	return Vector2i(-1, -1)

func _cleanup_dir(dir_path: String) -> void:
	if dir_path.is_empty() or not DirAccess.dir_exists_absolute(dir_path):
		return
	var da := DirAccess.open(dir_path)
	if da:
		da.list_dir_begin()
		var fn := da.get_next()
		while fn != "":
			if not da.current_is_dir():
				da.remove(fn)
			fn = da.get_next()
		da.list_dir_end()
	DirAccess.remove_absolute(dir_path)

func _run_sub_script(res_script: String) -> void:
	var exe := OS.get_executable_path()
	var proj := ProjectSettings.globalize_path("res://")
	var out: Array = []
	var code := OS.execute(exe, ["--headless", "--path", proj, "--script", res_script], out, true)
	for line in out:
		print(line)
	_assert(code == 0, "Sub-script %s exited with code %d" % [res_script, code])
	if code == 0:
		_pass("Sub-script %s exited 0" % res_script)

func _run_all() -> void:
	print("=== GeminiTower V3.0 Full Verification Suite (tests/run_all_tests.gd) ===")
	_audit_sprites_and_pipeline()
	await _test_main_integration()
	_run_sub_script("res://tests/test_maps.gd")
	_run_sub_script("res://tests/sim_balance.gd")
	_run_sub_script("res://tests/test_challenger_regressions.gd")

	if _failures.is_empty():
		print("\n=== ALL GATE 1 TESTS PASSED ===")
		quit(0)
	else:
		printerr("\n=== GATE 1 TESTS FAILED (%d failures) ===" % _failures.size())
		quit(1)

func _init() -> void:
	call_deferred("_run_all")
