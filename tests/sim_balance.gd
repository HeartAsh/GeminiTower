extends SceneTree

const GameData = preload("res://scripts/game_data.gd")
const CombatEngine = preload("res://scripts/combat_engine.gd")
const RoguelikeData = preload("res://scripts/roguelike_data.gd")

var _failures: Array[String] = []

func _fail(msg: String) -> void:
	_failures.append(msg)
	printerr("[FAIL] ", msg)

func _pass(msg: String) -> void:
	print("[PASS] ", msg)

func _assert_true(cond: bool, msg: String) -> void:
	if not cond:
		_fail(msg)

func _make_base_state() -> Dictionary:
	return {
		"character_id": "gemini_cat",
		"base_atk": 15,
		"base_def": 10,
		"base_crit": 8.0,
		"base_crit_dmg": 150.0,
		"max_hp": 600,
		"augments": [],
		"equips": [],
		"relics": [],
		"metronome_count": 0,
		"meow_claw_count": 0,
		"claude_rescued": false,
	}

func _test_combat_engine_caps_and_invariants() -> void:
	# 1. Hard caps: crit_rate <= 75, crit_dmg <= 235, armor_pierce <= 0.35, pre_shield <= 180, vamp_pct <= 0.10
	var st := {
		"base_atk": 50,
		"base_def": 80,
		"base_crit": 90.0,
		"base_crit_dmg": 220.0,
		"max_hp": 600,
		"augments": ["hex_claw", "hex_crit_heal", "hex_infinity_surge", "hex_glass_cannon", "hex_titan_shield", "hex_vamp_scepter", "hex_armor_pierce", "hex_true_star"],
		"equips": ["eq_phantom", "eq_infinity", "eq_warmog"],
		"relics": ["rel_kimi_tome", "rel_gpt_scale", "rel_claude_glow"],
		"metronome_count": 0,
		"claude_rescued": true,
	}
	var eff := CombatEngine.get_effective_stats(st)
	_assert_true(float(eff["crit_rate"]) == 75.0, "crit_rate cap expected 75.0, got %.2f" % float(eff["crit_rate"]))
	_assert_true(float(eff["crit_dmg"]) == 235.0, "crit_dmg cap expected 235.0, got %.2f" % float(eff["crit_dmg"]))
	_assert_true(float(eff["armor_pierce"]) <= 0.35, "armor_pierce cap <= 0.35, got %.3f" % float(eff["armor_pierce"]))
	_assert_true(int(eff["pre_shield"]) == 180, "pre_shield cap expected 180, got %d" % int(eff["pre_shield"]))
	_assert_true(float(eff["vamp_pct"]) <= 0.10, "vamp_pct cap <= 0.10, got %.3f" % float(eff["vamp_pct"]))
	_assert_true(int(eff["max_hp_bonus"]) == 120, "eq_warmog max_hp_bonus expected 120, got %d" % int(eff["max_hp_bonus"]))
	# Diminishing returns + overflow conversion (+70 cap with hex_infinity_surge):
	# base 50 + 5(claw) + 20(glass) + 8(phantom) + 20(infinity) + 70(surge overflow cap) = 173
	_assert_true(int(eff["overflow_atk"]) == 70, "Expected Infinity Surge +70 overflow_atk cap, got %d" % int(eff["overflow_atk"]))
	_assert_true(int(eff["atk"]) == 173, "Expected total ATK 173 with +70 overflow cap, got %d" % int(eff["atk"]))
	# true_star_dmg uses capped crit_rate (75 * 0.35 = 26)
	_assert_true(int(eff["true_star_dmg"]) == 26, "Expected true_star_dmg == 26, got %d" % int(eff["true_star_dmg"]))

	# Verify exact diminishing curve & non-surge overflow conversion (+45 cap)
	var dr_st := _make_base_state()
	dr_st["base_atk"] = 100
	dr_st["base_crit"] = 50.0
	dr_st["base_crit_dmg"] = 200.0
	var dr_e0 := CombatEngine.get_effective_stats(dr_st)
	_assert_true(absf(float(dr_e0["crit_rate"]) - 50.0) < 0.01 and int(dr_e0["overflow_atk"]) == 0, "At 50%/200% soft cap expected 0 diminishing & 0 overflow_atk")
	dr_st["base_crit"] = 76.0 # 50 + 26*0.5 = 63% eff, 13 overflow -> +13 ATK
	dr_st["base_crit_dmg"] = 230.0 # 200 + 30*0.5 = 215% eff, 15/3 = +5 ATK -> total +18 ATK
	var dr_e1 := CombatEngine.get_effective_stats(dr_st)
	_assert_true(absf(float(dr_e1["crit_rate"]) - 63.0) < 0.01 and absf(float(dr_e1["crit_dmg"]) - 215.0) < 0.01, "Expected diminishing 63%%/215%%, got %.1f%%/%.1f%%" % [float(dr_e1["crit_rate"]), float(dr_e1["crit_dmg"])])
	_assert_true(int(dr_e1["overflow_atk"]) == 18 and int(dr_e1["atk"]) == 118, "Expected +18 overflow_atk (total 118), got +%d (%d)" % [int(dr_e1["overflow_atk"]), int(dr_e1["atk"])])
	dr_st["base_crit"] = 160.0
	var dr_e2 := CombatEngine.get_effective_stats(dr_st)
	_assert_true(float(dr_e2["crit_rate"]) == 75.0 and int(dr_e2["overflow_atk"]) == 45, "Expected base overflow_atk cap +45 at 160%% raw crit, got +%d" % int(dr_e2["overflow_atk"]))

	# DEF >= 0 even with glass cannon (-12) when base_def is small
	var gc_st := _make_base_state()
	gc_st["base_def"] = 4
	gc_st["augments"] = ["hex_glass_cannon"]
	var gc_eff := CombatEngine.get_effective_stats(gc_st)
	_assert_true(int(gc_eff["def"]) == 0, "Expected DEF clamped >= 0 with glass cannon, got %d" % int(gc_eff["def"]))

	# 2. net_loss >= 0 invariant even with max healing & shield vs weak slime
	var sustain_st := {
		"base_atk": 80,
		"base_def": 40,
		"base_crit": 75.0,
		"base_crit_dmg": 235.0,
		"max_hp": 600,
		"augments": ["hex_heartsteel", "hex_crit_heal", "hex_vamp_scepter", "hex_titan_shield"],
		"equips": ["eq_vamp", "eq_bloodthirster", "eq_warmog"],
		"relics": ["rel_burning_blood", "rel_gpt_scale"],
		"metronome_count": 0,
		"claude_rescued": true,
	}
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for mkey in ["1", "2", "3", "4"]:
		var res := CombatEngine.execute_combat(sustain_st, GameData.MONSTERS[mkey], rng)
		_assert_true(int(res["net_loss"]) >= 0, "net_loss < 0 on monster %s: %d" % [mkey, int(res["net_loss"])])
		_assert_true(int(res["total_healed"]) <= int(res["raw_taken"]), "total_healed > raw_taken on monster %s" % mkey)

	# 3. worst_timeout on regen high-crit case
	var regen_st := _make_base_state()
	regen_st["base_atk"] = 30
	regen_st["base_def"] = 5
	regen_st["base_crit"] = 50.0
	regen_st["base_crit_dmg"] = 200.0
	var regen_mon := {"name": "TestRegen", "hp": 120, "atk": 12, "def": 20, "gold": 10, "traits": ["regen"], "regen_hp": 15}
	var prev := CombatEngine.preview_combat(regen_st, regen_mon)
	_assert_true(bool(prev["can_damage"]) == true, "regen high-crit preview must have can_damage == true")
	_assert_true(bool(prev["worst_timeout"]) == true, "regen high-crit preview must set worst_timeout == true")
	_assert_true(int(prev["worst_loss"]) == 9999999, "regen high-crit preview must set worst_loss == 9999999")
	_assert_true(int(prev["best_loss"]) >= 0 and int(prev["best_loss"]) < 9999999, "regen high-crit preview best_loss must be finite")

	_pass("CombatEngine caps, max_hp_bonus, net_loss >= 0, and regen worst_timeout checks passed")

func _test_all_9_monster_traits() -> void:
	var rng := RandomNumberGenerator.new()

	# 1. ambush: 1-shot hero takes 0 from baseline, >0 from ambush
	var st_amb := _make_base_state()
	st_amb["base_atk"] = 200
	st_amb["base_def"] = 10
	st_amb["base_crit"] = 0.0
	var base_amb := {"name": "Base", "hp": 100, "atk": 40, "def": 0, "gold": 1, "traits": []}
	var trait_amb := {"name": "Ambush", "hp": 100, "atk": 40, "def": 0, "gold": 1, "traits": ["ambush"]}
	rng.seed = 1
	var r_b1 := CombatEngine.execute_combat(st_amb, base_amb, rng)
	rng.seed = 1
	var r_t1 := CombatEngine.execute_combat(st_amb, trait_amb, rng)
	_assert_true(int(r_b1["raw_taken"]) == 0 and int(r_t1["raw_taken"]) > 0, "Trait 'ambush' failed: base=%d, trait=%d" % [int(r_b1["raw_taken"]), int(r_t1["raw_taken"])])

	# 2. magic: high DEF hero blocks baseline (0 dmg), takes magic-pierced dmg
	var st_mag := _make_base_state()
	st_mag["base_atk"] = 40
	st_mag["base_def"] = 50
	st_mag["base_crit"] = 0.0
	var base_mag := {"name": "Base", "hp": 120, "atk": 50, "def": 0, "gold": 1, "traits": []}
	var trait_mag := {"name": "Magic", "hp": 120, "atk": 50, "def": 0, "gold": 1, "traits": ["magic"], "magic_pierce": 0.40}
	rng.seed = 2
	var r_b2 := CombatEngine.execute_combat(st_mag, base_mag, rng)
	rng.seed = 2
	var r_t2 := CombatEngine.execute_combat(st_mag, trait_mag, rng)
	_assert_true(int(r_b2["raw_taken"]) == 0 and int(r_t2["raw_taken"]) > 0, "Trait 'magic' failed: base=%d, trait=%d" % [int(r_b2["raw_taken"]), int(r_t2["raw_taken"])])

	# 3. thorns: 1-shot hero takes 0 from baseline, >0 from thorns (even on killing blow)
	var st_th := _make_base_state()
	st_th["base_atk"] = 200
	st_th["base_def"] = 10
	st_th["base_crit"] = 0.0
	var base_th := {"name": "Base", "hp": 100, "atk": 50, "def": 0, "gold": 1, "traits": []}
	var trait_th := {"name": "Thorns", "hp": 100, "atk": 50, "def": 0, "gold": 1, "traits": ["thorns"], "thorns_pct": 0.25}
	rng.seed = 3
	var r_b3 := CombatEngine.execute_combat(st_th, base_th, rng)
	rng.seed = 3
	var r_t3 := CombatEngine.execute_combat(st_th, trait_th, rng)
	_assert_true(int(r_b3["raw_taken"]) == 0 and int(r_t3["raw_taken"]) > 0, "Trait 'thorns' failed: base=%d, trait=%d" % [int(r_b3["raw_taken"]), int(r_t3["raw_taken"])])

	# 4. regen: extends fight turns & increases damage taken
	var st_reg := _make_base_state()
	st_reg["base_atk"] = 30
	st_reg["base_def"] = 10
	st_reg["base_crit"] = 0.0
	var base_reg := {"name": "Base", "hp": 120, "atk": 30, "def": 0, "gold": 1, "traits": []}
	var trait_reg := {"name": "Regen", "hp": 120, "atk": 30, "def": 0, "gold": 1, "traits": ["regen"], "regen_hp": 10}
	rng.seed = 4
	var r_b4 := CombatEngine.execute_combat(st_reg, base_reg, rng)
	rng.seed = 4
	var r_t4 := CombatEngine.execute_combat(st_reg, trait_reg, rng)
	_assert_true(int(r_t4["turns"]) > int(r_b4["turns"]) and int(r_t4["raw_taken"]) > int(r_b4["raw_taken"]), "Trait 'regen' failed: base turns=%d, trait turns=%d" % [int(r_b4["turns"]), int(r_t4["turns"])])

	# 5. crit_resist: reduces crit burst so fight takes more turns / more damage
	var st_cr := _make_base_state()
	st_cr["base_atk"] = 50
	st_cr["base_def"] = 10
	st_cr["base_crit"] = 50.0
	st_cr["base_crit_dmg"] = 200.0
	st_cr["augments"] = ["hex_first_strike"]
	var base_cr := {"name": "Base", "hp": 310, "atk": 40, "def": 0, "gold": 1, "traits": []}
	var trait_cr := {"name": "CritRes", "hp": 310, "atk": 40, "def": 0, "gold": 1, "traits": ["crit_resist"], "crit_resist": 0.50}
	rng.seed = 5
	var r_b5 := CombatEngine.execute_combat(st_cr, base_cr, rng)
	rng.seed = 5
	var r_t5 := CombatEngine.execute_combat(st_cr, trait_cr, rng)
	_assert_true(int(r_t5["turns"]) > int(r_b5["turns"]) and int(r_t5["raw_taken"]) > int(r_b5["raw_taken"]), "Trait 'crit_resist' failed: base turns=%d, trait turns=%d" % [int(r_b5["turns"]), int(r_t5["turns"])])

	# 6. barrier: absorbs hits before HP, extending turns & damage
	var st_bar := _make_base_state()
	st_bar["base_atk"] = 60
	st_bar["base_def"] = 10
	st_bar["base_crit"] = 0.0
	var base_bar := {"name": "Base", "hp": 120, "atk": 40, "def": 0, "gold": 1, "traits": []}
	var trait_bar := {"name": "Barrier", "hp": 120, "atk": 40, "def": 0, "gold": 1, "traits": ["barrier"], "barrier_hp": 180}
	rng.seed = 6
	var r_b6 := CombatEngine.execute_combat(st_bar, base_bar, rng)
	rng.seed = 6
	var r_t6 := CombatEngine.execute_combat(st_bar, trait_bar, rng)
	_assert_true(int(r_t6["turns"]) > int(r_b6["turns"]) and int(r_t6["raw_taken"]) > int(r_b6["raw_taken"]), "Trait 'barrier' failed: base turns=%d, trait turns=%d" % [int(r_b6["turns"]), int(r_t6["turns"])])

	# 7. multi_hit: guaranteed 1+1 chip vs high-DEF hero (baseline=0, multi_hit>0) AND double hero thorns
	var st_mh := _make_base_state()
	st_mh["base_atk"] = 40
	st_mh["base_def"] = 90
	st_mh["base_crit"] = 0.0
	var base_mh := {"name": "Base", "hp": 200, "atk": 80, "def": 0, "gold": 1, "traits": []}
	var trait_mh := {"name": "MultiHit", "hp": 200, "atk": 80, "def": 0, "gold": 1, "traits": ["multi_hit"]}
	rng.seed = 7
	var r_b7 := CombatEngine.execute_combat(st_mh, base_mh, rng)
	rng.seed = 7
	var r_t7 := CombatEngine.execute_combat(st_mh, trait_mh, rng)
	_assert_true(int(r_b7["raw_taken"]) == 0 and int(r_t7["raw_taken"]) >= 8, "Trait 'multi_hit' failed: base=%d, trait=%d" % [int(r_b7["raw_taken"]), int(r_t7["raw_taken"])])

	# 8. damage_cap: prevents burst 1-2 shot, forcing more turns
	var st_dc := _make_base_state()
	st_dc["base_atk"] = 300
	st_dc["base_def"] = 10
	st_dc["base_crit"] = 0.0
	var base_dc := {"name": "Base", "hp": 400, "atk": 50, "def": 0, "gold": 1, "traits": []}
	var trait_dc := {"name": "DmgCap", "hp": 400, "atk": 50, "def": 0, "gold": 1, "traits": ["damage_cap"], "max_hit_pct": 0.25}
	rng.seed = 8
	var r_b8 := CombatEngine.execute_combat(st_dc, base_dc, rng)
	rng.seed = 8
	var r_t8 := CombatEngine.execute_combat(st_dc, trait_dc, rng)
	_assert_true(int(r_b8["turns"]) == 2 and int(r_t8["turns"]) == 4 and int(r_t8["raw_taken"]) > int(r_b8["raw_taken"]), "Trait 'damage_cap' failed: base turns=%d, trait turns=%d" % [int(r_b8["turns"]), int(r_t8["turns"])])

	# 9. boss_phase: boosts ATK +15% & adds 12% thorns below 50% HP
	var st_bp := _make_base_state()
	st_bp["base_atk"] = 100
	st_bp["base_def"] = 60
	st_bp["base_crit"] = 0.0
	var base_bp := {"name": "Base", "hp": 1000, "atk": 100, "def": 0, "gold": 1, "traits": []}
	var trait_bp := {"name": "BossPhase", "hp": 1000, "atk": 100, "def": 0, "gold": 1, "traits": ["boss_phase"]}
	rng.seed = 9
	var r_b9 := CombatEngine.execute_combat(st_bp, base_bp, rng)
	rng.seed = 9
	var r_t9 := CombatEngine.execute_combat(st_bp, trait_bp, rng)
	_assert_true(int(r_t9["raw_taken"]) > int(r_b9["raw_taken"]), "Trait 'boss_phase' failed: base=%d, trait=%d" % [int(r_b9["raw_taken"]), int(r_t9["raw_taken"])])

	_pass("All 9 monster traits (ambush, magic, thorns, regen, crit_resist, barrier, multi_hit, damage_cap, boss_phase) verified empirically")

func _test_gemini_meow_claw_and_step_round() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var st := _make_base_state()
	st["base_atk"] = 100
	st["base_def"] = 50
	st["base_crit"] = 0.0
	st["meow_claw_count"] = 0
	var mon := {"name": "Dummy", "hp": 1000, "atk": 60, "def": 0, "gold": 10, "traits": []}

	# Step 4 rounds manually:
	# R1: hit 100, meow 0->1, vuln=0
	# R2: hit 100, meow 1->2, vuln=0
	# R3: hit 100, meow 2->0, inflicts vuln=1 (persists for R4!)
	# R4: hit 150 (+50% vuln!), meow 0->1, vuln decays 1->0!
	var b := CombatEngine.create_battle(st, mon, 500)
	var e1 := CombatEngine.step_round(b, "real", rng, true)
	_assert_true(int(e1["hero_hit"]) == 100 and int(b["meow_count"]) == 1 and int(b["m_vuln"]) == 0, "R1 meow claw mismatch: hit=%d mc=%d v=%d" % [int(e1["hero_hit"]), int(b["meow_count"]), int(b["m_vuln"])])
	var e2 := CombatEngine.step_round(b, "real", rng, true)
	_assert_true(int(e2["hero_hit"]) == 100 and int(b["meow_count"]) == 2 and int(b["m_vuln"]) == 0, "R2 meow claw mismatch")
	var e3 := CombatEngine.step_round(b, "real", rng, true)
	_assert_true(int(e3["hero_hit"]) == 100 and int(b["meow_count"]) == 0 and bool(e3["vuln_applied"]) and int(b["m_vuln"]) == 1, "R3 must inflict 1 stack of Vulnerable")
	var e4 := CombatEngine.step_round(b, "real", rng, true)
	_assert_true(int(e4["hero_hit"]) == 150 and bool(e4["vuln_boosted"]) and int(b["m_vuln"]) == 0 and int(b["meow_count"]) == 1, "R4 must deal +50%% (150) & expire Vulnerable, got hit=%d v=%d" % [int(e4["hero_hit"]), int(b["m_vuln"])])

	# Cross-battle carryover + retreat anti-cheese check (pre_shield & opener disabled on engaged_before=true)
	st["meow_claw_count"] = 2
	st["equips"] = ["eq_bork", "eq_warmog"]
	var b_fresh := CombatEngine.create_battle(st, mon, 500, {})
	_assert_true(int(b_fresh["shield"]) == 75, "Fresh battle should grant eq_warmog pre_shield 75")
	var e_carry := CombatEngine.step_round(b_fresh, "real", rng, true)
	_assert_true(bool(e_carry["vuln_applied"]) and int(b_fresh["m_vuln"]) == 1, "Carryover meow_claw_count=2 must apply Vulnerable on hit 1 of next battle")

	var ov := {"hp": int(b_fresh["m_hp"]), "barrier": 0, "vuln": int(b_fresh["m_vuln"]), "phase2": false, "engaged_before": true}
	var b_resume := CombatEngine.create_battle(st, mon, int(b_fresh["hero_hp"]), ov)
	_assert_true(int(b_resume["shield"]) == 0 and bool(b_resume["turn0_done"]), "Resumed battle after retreat must NOT refresh pre_shield or opener")
	var e_res := CombatEngine.step_round(b_resume, "real", rng, true)
	_assert_true(int(e_res["opener_dmg"]) == 0 and bool(e_res["vuln_boosted"]), "Resumed battle must keep Vulnerable & skip opener")

	# Verify rel_claude_glow alone calms Boss Grok even when claude_rescued is false
	var st_cg := _make_base_state()
	st_cg["claude_rescued"] = false
	st_cg["relics"] = ["rel_claude_glow"]
	var m_cg := CombatEngine._get_effective_monster(st_cg, GameData.BOSS_GROK)
	_assert_true(not bool(m_cg["is_enraged"]), "rel_claude_glow must calm Boss Grok enrage")

	_pass("Gemini Meow Claw (3-hit -> Vulnerable +50%), cross-battle carryover, Q-retreat anti-cheese, and Claude Glow verified")

func _count_floor_entities(floor_idx: int) -> Dictionary:
	var pickups := {}
	var monsters := {}
	var rows: Array = GameData.FLOOR_MAPS[floor_idx]
	for y in range(GameData.GRID_SIZE):
		var row: String = rows[y]
		for x in range(GameData.GRID_SIZE):
			var ch: String = row[x]
			if GameData.ITEMS.has(ch):
				pickups[ch] = int(pickups.get(ch, 0)) + 1
			elif GameData.MONSTERS.has(ch):
				monsters[ch] = int(monsters.get(ch, 0)) + 1
	return {"pickups": pickups, "monsters": monsters}

func _pick_build_augment(build_name: String, pool_mode: String, owned: Array, rng: RandomNumberGenerator) -> Dictionary:
	var choices := RoguelikeData.roll_hextech_choices(pool_mode, owned, rng)
	if choices.is_empty():
		return {}
	var prefs := {
		"Crit/Burst": ["hex_infinity_surge", "hex_first_strike", "hex_true_star", "hex_crit_heal", "hex_claw", "hex_glass_cannon", "hex_armor_pierce", "hex_collector"],
		"Tank/Thorns": ["hex_titan_shield", "hex_thorns", "hex_vitality", "hex_heartsteel", "hex_vamp_scepter", "hex_armor_pierce", "hex_bounty"],
		"Balanced/Economy": ["hex_bounty", "hex_armor_pierce", "hex_collector", "hex_vamp_scepter", "hex_vitality", "hex_heartsteel", "hex_claw", "hex_first_strike"],
	}
	var order: Array = prefs[build_name]
	var best_idx := 0
	var best_score := -1
	for i in range(choices.size()):
		var cid: String = choices[i]["id"]
		var idx := order.find(cid)
		var score := (100 - idx) if idx >= 0 else 1
		if score > best_score:
			best_score = score
			best_idx = i
	return choices[best_idx]

func _visit_shops(ctx: Dictionary, build_name: String, cur_f: int) -> void:
	var st: Dictionary = ctx["st"]
	var eff_now := CombatEngine.get_effective_stats(st)
	var eff_max_now := int(st["max_hp"]) + int(eff_now["max_hp_bonus"])
	if bool(ctx["kimi_unlocked"]):
		# Prioritize Kimi once base ATK/DEF can sustain Act 2, and stop once crit/cdmg hit caps
		var eff_k := CombatEngine.get_effective_stats(st)
		var can_afford_kimi := (cur_f >= 6 and int(eff_k["atk"]) >= 90)
		if can_afford_kimi:
			if not bool(ctx["kimi_tome_bought"]) and build_name != "Tank/Thorns" and int(ctx["gold"]) >= RoguelikeData.KIMI_TOME_PRICE:
				ctx["gold"] = int(ctx["gold"]) - RoguelikeData.KIMI_TOME_PRICE
				ctx["kimi_tome_bought"] = true
				st["relics"].append("rel_kimi_tome")
			var max_k := 5 if build_name == "Crit/Burst" else (3 if build_name == "Balanced/Economy" else 1)
			while int(ctx["kimi_buys"]) < max_k:
				eff_k = CombatEngine.get_effective_stats(st)
				if float(eff_k["crit_rate"]) >= 75.0 and float(eff_k["crit_dmg"]) >= 235.0:
					break
				var kcost := RoguelikeData.KIMI_ENCHANT_BASE_COST + int(ctx["kimi_buys"]) * RoguelikeData.KIMI_ENCHANT_COST_STEP
				if int(ctx["gold"]) < kcost:
					break
				ctx["gold"] = int(ctx["gold"]) - kcost
				ctx["kimi_buys"] = int(ctx["kimi_buys"]) + 1
				if float(eff_k["crit_rate"]) < 75.0 and (int(ctx["kimi_buys"]) % 2 == 1 or float(eff_k["crit_dmg"]) >= 235.0):
					st["base_crit"] = float(st["base_crit"]) + RoguelikeData.KIMI_CRIT_GAIN
				else:
					st["base_crit_dmg"] = float(st["base_crit_dmg"]) + RoguelikeData.KIMI_CDMG_GAIN

	var q_tier := int(ctx["qwen_tier_unlocked"])
	if q_tier > 0:
		var eq_targets := {
			"Crit/Burst": ["eq_doran_shield", "eq_collector_blade", "eq_bloodthirster", "eq_infinity", "eq_bork", "eq_warmog"],
			"Tank/Thorns": ["eq_doran_shield", "eq_thornmail", "eq_warmog", "eq_bloodthirster"],
			"Balanced/Economy": ["eq_vamp", "eq_collector_blade", "eq_bloodthirster", "eq_bork", "eq_warmog"],
		}
		for eid in eq_targets[build_name]:
			var eq: Dictionary = RoguelikeData.EQUIP_ITEMS[eid]
			if int(eq["tier"]) <= q_tier and not (eid in st["equips"]) and st["equips"].size() < 6:
				var price := int(eq["price"])
				if int(ctx["gold"]) >= price:
					ctx["gold"] = int(ctx["gold"]) - price
					st["equips"].append(eid)
					if int(eq.get("max_hp_bonus", 0)) > 0:
						eff_max_now = int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"])
						ctx["hero_hp"] = mini(eff_max_now, int(ctx["hero_hp"]) + int(eq["max_hp_bonus"]))

		var gain_info: Dictionary = RoguelikeData.QWEN_STAT_GAINS[q_tier]
		while true:
			var cost := RoguelikeData.QWEN_STAT_BASE_COST + int(ctx["qwen_buys"]) * RoguelikeData.QWEN_STAT_COST_STEP
			if int(ctx["gold"]) < cost:
				break
			if (cur_f == 7 or cur_f == 13) and st["equips"].size() < 4 and int(ctx["gold"]) < 300:
				break
			ctx["gold"] = int(ctx["gold"]) - cost
			ctx["qwen_buys"] = int(ctx["qwen_buys"]) + 1
			var qb := int(ctx["qwen_buys"])
			eff_max_now = int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"])
			var hp_panic_threshold := mini(1150, int(float(eff_max_now) * (0.42 if cur_f >= 9 else 0.35)))
			if int(ctx["hero_hp"]) > 0 and int(ctx["hero_hp"]) < hp_panic_threshold:
				st["max_hp"] = int(st["max_hp"]) + int(gain_info["hp"])
				eff_max_now = int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"])
				ctx["hero_hp"] = mini(eff_max_now, int(ctx["hero_hp"]) + int(gain_info["hp"]))
			elif build_name == "Crit/Burst":
				if qb % 2 == 0 or (cur_f >= 10 and int(st["base_def"]) < int(st["base_atk"]) - 25):
					st["base_def"] = int(st["base_def"]) + int(gain_info["stat"])
				else:
					st["base_atk"] = int(st["base_atk"]) + int(gain_info["stat"])
			elif build_name == "Tank/Thorns":
				if qb % 3 == 0:
					st["base_atk"] = int(st["base_atk"]) + int(gain_info["stat"])
				else:
					st["base_def"] = int(st["base_def"]) + int(gain_info["stat"])
			else:
				if qb % 2 == 0:
					st["base_atk"] = int(st["base_atk"]) + int(gain_info["stat"])
				else:
					st["base_def"] = int(st["base_def"]) + int(gain_info["stat"])

func _simulate_build(build_name: String, seed_val: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var ctx := {
		"st": _make_base_state(),
		"hero_hp": 500,
		"gold": 0,
		"kills": 0,
		"qwen_buys": 0,
		"kimi_buys": 0,
		"kimi_tome_bought": false,
		"q_quest_picked": false,
		"gpt_rewarded": false,
		"qwen_tier_unlocked": 0,
		"kimi_unlocked": false,
	}
	var st: Dictionary = ctx["st"]

	var act_dmg := [0, 0, 0, 0]
	var max_crit_seen := 0.0
	var max_cdmg_seen := 0.0
	var floor_logs: Array[String] = []
	var floor_stats: Array[Dictionary] = []
	var backlog: Array[String] = []

	for f in range(20):
		var act := f / 5
		var eff_pre := CombatEngine.get_effective_stats(st)
		var eff_max := int(st["max_hp"]) + int(eff_pre["max_hp_bonus"])

		if f == 0:
			st["max_hp"] = int(st["max_hp"]) + 60
			eff_max = int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"])
			ctx["hero_hp"] = mini(eff_max, int(ctx["hero_hp"]) + 100)
			st["relics"].append("rel_gemini_core")

		if GameData.HEXTECH_FLOORS.has(f):
			var chosen := _pick_build_augment(build_name, str(GameData.HEXTECH_FLOORS[f]), st["augments"], rng)
			if not chosen.is_empty():
				var cid: String = chosen["id"]
				st["augments"].append(cid)
				if cid == "hex_vitality":
					st["max_hp"] = int(st["max_hp"]) + 180
					eff_max = int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"])
					ctx["hero_hp"] = mini(eff_max, int(ctx["hero_hp"]) + 300)
				elif cid == "hex_locksmith":
					ctx["gold"] = int(ctx["gold"]) + 24

		var ents := _count_floor_entities(f)
		var pickups: Dictionary = ents["pickups"]
		var monsters: Dictionary = ents["monsters"]

		var pot_mult := 1.2 if ("hex_vitality" in st["augments"]) else 1.0
		for pk in pickups.keys():
			var cnt := int(pickups[pk])
			match str(pk):
				"a": st["base_atk"] = int(st["base_atk"]) + 3 * cnt
				"d": st["base_def"] = int(st["base_def"]) + 3 * cnt
				"c": st["base_crit"] = float(st["base_crit"]) + 2.0 * cnt
				"v": st["base_crit_dmg"] = float(st["base_crit_dmg"]) + 6.0 * cnt
				"W": st["base_atk"] = int(st["base_atk"]) + 9 * cnt
				"A": st["base_def"] = int(st["base_def"]) + 9 * cnt
				"X":
					st["base_atk"] = int(st["base_atk"]) + 18 * cnt
					st["base_crit"] = float(st["base_crit"]) + 4.0 * cnt
				"Z":
					st["base_def"] = int(st["base_def"]) + 18 * cnt
					st["base_crit"] = float(st["base_crit"]) + 4.0 * cnt
				"M":
					st["max_hp"] = int(st["max_hp"]) + 70 * cnt
					eff_max = int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"])
					ctx["hero_hp"] = mini(eff_max, int(ctx["hero_hp"]) + 70 * cnt)
				"h":
					eff_max = int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"])
					ctx["hero_hp"] = mini(eff_max, int(ctx["hero_hp"]) + int(round(120.0 * pot_mult)) * cnt)
				"H":
					eff_max = int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"])
					ctx["hero_hp"] = mini(eff_max, int(ctx["hero_hp"]) + int(round(280.0 * pot_mult)) * cnt)
				"J":
					st["max_hp"] = int(st["max_hp"]) + 45 * cnt
					eff_max = int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"])
					ctx["hero_hp"] = mini(eff_max, int(ctx["hero_hp"]) + int(round(520.0 * pot_mult)) * cnt)
				"q":
					ctx["q_quest_picked"] = true

		if f == 6:
			st["relics"].append("rel_glm_lockpick")
		if f == 7 and bool(ctx["q_quest_picked"]) and not bool(ctx["gpt_rewarded"]):
			ctx["gpt_rewarded"] = true
			st["base_crit"] = float(st["base_crit"]) + 6.0
			st["base_crit_dmg"] = float(st["base_crit_dmg"]) + 15.0
			st["relics"].append("rel_gpt_scale")
		if f == 11:
			st["claude_rescued"] = true
			st["max_hp"] = int(st["max_hp"]) + 140
			eff_max = int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"])
			ctx["hero_hp"] = mini(eff_max, int(ctx["hero_hp"]) + 350)
			st["relics"].append("rel_claude_glow")

		if "rel_glm_lockpick" in st["relics"] and f >= 7:
			eff_max = int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"])
			ctx["hero_hp"] = mini(eff_max, int(ctx["hero_hp"]) + 50)

		if f >= 2:
			ctx["qwen_tier_unlocked"] = maxi(int(ctx["qwen_tier_unlocked"]), 1)
		if f >= 8:
			ctx["qwen_tier_unlocked"] = maxi(int(ctx["qwen_tier_unlocked"]), 2)
		if f >= 14:
			ctx["qwen_tier_unlocked"] = maxi(int(ctx["qwen_tier_unlocked"]), 3)
		if f >= 5:
			ctx["kimi_unlocked"] = true

		_visit_shops(ctx, build_name, f)

		var fight_queue: Array[String] = backlog.duplicate()
		backlog.clear()
		for mk in monsters.keys():
			for _i in range(int(monsters[mk])):
				fight_queue.append(str(mk))

		var floor_dmg := 0
		var remaining := fight_queue.duplicate()
		var progress := true
		while not remaining.is_empty() and progress:
			progress = false
			remaining.sort_custom(func(a_k: String, b_k: String) -> bool:
				var pa := CombatEngine.preview_combat(st, GameData.MONSTERS[a_k])
				var pb := CombatEngine.preview_combat(st, GameData.MONSTERS[b_k])
				var la := int(pa["expected_loss"]) if bool(pa["can_damage"]) else 99999999
				var lb := int(pb["expected_loss"]) if bool(pb["can_damage"]) else 99999999
				return la < lb
			)
			var next_rem: Array[String] = []
			for mk in remaining:
				var mon: Dictionary = GameData.MONSTERS[mk]
				var pv := CombatEngine.preview_combat(st, mon)
				if not bool(pv["can_damage"]) or bool(pv["worst_timeout"]):
					next_rem.append(mk)
					continue
				var exp_l := int(pv["expected_loss"])
				if exp_l >= int(ctx["hero_hp"]) - 20:
					next_rem.append(mk)
					continue
				var res := CombatEngine.execute_combat(st, mon, rng)
				if not bool(res["can_damage"]):
					next_rem.append(mk)
					continue
				var nl := int(res["net_loss"])
				_assert_true(nl >= 0, "[%s %dF] net_loss < 0 (%d)" % [build_name, f + 1, nl])
				ctx["hero_hp"] = int(ctx["hero_hp"]) - nl
				floor_dmg += nl
				act_dmg[act] += nl
				ctx["gold"] = int(ctx["gold"]) + int(res["gold_gained"])
				st["metronome_count"] = int(res["metronome"])
				st["meow_claw_count"] = int(res.get("meow_claw_count", 0))
				ctx["kills"] = int(ctx["kills"]) + 1
				var k_now := int(ctx["kills"])
				progress = true

				if "hex_heartsteel" in st["augments"] and k_now % 4 == 0:
					st["base_atk"] = int(st["base_atk"]) + 2
				if "rel_gemini_core" in st["relics"] and k_now % 3 == 0:
					match (k_now / 3) % 4:
						0:
							st["max_hp"] = int(st["max_hp"]) + 45
							eff_max = int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"])
							ctx["hero_hp"] = mini(eff_max, int(ctx["hero_hp"]) + 45)
						1: st["base_atk"] = int(st["base_atk"]) + 2
						2: st["base_def"] = int(st["base_def"]) + 2
						3: st["base_crit"] = float(st["base_crit"]) + 2.0

				_assert_true(int(ctx["hero_hp"]) > 0, "[%s %dF] Hero died fighting '%s' (hp=%d, loss=%d)" % [build_name, f + 1, mk, int(ctx["hero_hp"]), nl])
				if int(ctx["gold"]) >= 150:
					_visit_shops(ctx, build_name, f)
			remaining = next_rem
		backlog = remaining.duplicate()

		if f in [3, 6, 16]:
			var e_now := CombatEngine.get_effective_stats(st)
			var spk := maxi(10, (24 + f * 5) - int(float(e_now["def"]) * 0.5))
			if int(ctx["hero_hp"]) > spk + 40:
				ctx["hero_hp"] = int(ctx["hero_hp"]) - spk
				floor_dmg += spk
				act_dmg[act] += spk
		elif f in [10, 13]:
			var lava := maxi(15, 30 + f * 6)
			if "rel_gpt_scale" in st["relics"]:
				lava = int(ceil(float(lava) * 0.5))
			if int(ctx["hero_hp"]) > lava + 40:
				ctx["hero_hp"] = int(ctx["hero_hp"]) - lava
				floor_dmg += lava
				act_dmg[act] += lava

		_visit_shops(ctx, build_name, f)

		var eff_post := CombatEngine.get_effective_stats(st)
		eff_max = int(st["max_hp"]) + int(eff_post["max_hp_bonus"])
		_assert_true(float(eff_post["crit_rate"]) <= 75.0, "[%s %dF] crit_rate exceeded 75%%" % [build_name, f + 1])
		_assert_true(float(eff_post["crit_dmg"]) <= 235.0, "[%s %dF] crit_dmg exceeded 235%%" % [build_name, f + 1])
		_assert_true(int(ctx["hero_hp"]) <= eff_max, "[%s %dF] hero_hp (%d) > eff_max (%d)" % [build_name, f + 1, int(ctx["hero_hp"]), eff_max])
		max_crit_seen = maxf(max_crit_seen, float(eff_post["crit_rate"]))
		max_cdmg_seen = maxf(max_cdmg_seen, float(eff_post["crit_dmg"]))

		floor_stats.append({"floor": f + 1, "dmg": floor_dmg, "eff_max": eff_max})
		floor_logs.append("  %2dF | HP %4d/%4d | ATK %3d DEF %3d CRIT %4.1f%% CDMG %5.1f%% | Gold %4d | FlrDmg %4d | Skipped %d" % [
			f + 1, int(ctx["hero_hp"]), eff_max, int(eff_post["atk"]), int(eff_post["def"]),
			float(eff_post["crit_rate"]), float(eff_post["crit_dmg"]), int(ctx["gold"]), floor_dmg, remaining.size()
		])

	# Fight 20F Boss Grok (Calm vs Enraged comparison)
	var enraged_st := st.duplicate(true)
	enraged_st["claude_rescued"] = false
	enraged_st["relics"].erase("rel_claude_glow")
	var enraged_pv := CombatEngine.preview_combat(enraged_st, GameData.BOSS_GROK)
	var calm_pv := CombatEngine.preview_combat(st, GameData.BOSS_GROK)
	var boss_res := CombatEngine.execute_combat(st, GameData.BOSS_GROK, rng)
	var enraged_res := CombatEngine.execute_combat(enraged_st, GameData.BOSS_GROK, rng)

	var boss_loss := int(boss_res["net_loss"])
	var boss_turns := int(boss_res["turns"])
	var enraged_loss := int(enraged_res["net_loss"]) if bool(enraged_res["can_damage"]) else 9999999

	act_dmg[3] += boss_loss
	if floor_stats.size() == 20:
		floor_stats[19]["dmg"] = int(floor_stats[19]["dmg"]) + boss_loss
	var final_hp := int(ctx["hero_hp"]) - boss_loss

	return {
		"build": build_name,
		"final_hp": final_hp,
		"backlog_left": backlog.size(),
		"eff_max": int(st["max_hp"]) + int(CombatEngine.get_effective_stats(st)["max_hp_bonus"]),
		"eff": CombatEngine.get_effective_stats(st),
		"act_dmg": act_dmg,
		"floor_stats": floor_stats,
		"boss_loss": boss_loss,
		"boss_turns": boss_turns,
		"boss_can_dmg": bool(boss_res["can_damage"]),
		"enraged_loss": enraged_loss,
		"enraged_expected": int(enraged_pv["expected_loss"]),
		"calm_expected": int(calm_pv["expected_loss"]),
		"max_crit": max_crit_seen,
		"max_cdmg": max_cdmg_seen,
		"augments": st["augments"],
		"equips": st["equips"],
		"floor_logs": floor_logs,
	}

func _init() -> void:
	print("=== GeminiTower V3.0 Numerical & Combat Simulation (tests/sim_balance.gd) ===")
	_test_combat_engine_caps_and_invariants()
	_test_all_9_monster_traits()
	_test_gemini_meow_claw_and_step_round()

	var builds := [
		{"name": "Crit/Burst", "seed": 1001},
		{"name": "Tank/Thorns", "seed": 2002},
		{"name": "Balanced/Economy", "seed": 3003},
	]

	for b in builds:
		var sim := _simulate_build(str(b["name"]), int(b["seed"]))
		print("\n--- Build Simulation: %s ---" % sim["build"])
		print("Augments: %s" % str(sim["augments"]))
		print("Equips:   %s" % str(sim["equips"]))
		for line in sim["floor_logs"]:
			print(line)
		var eff: Dictionary = sim["eff"]
		var act_dmg: Array = sim["act_dmg"]
		print("Summary [%s]: EndHP=%d/%d | ATK=%d DEF=%d CRIT=%.1f%% CDMG=%.1f%% | ActDmg=[%d, %d, %d, %d] | BossLoss=%d (%d turns) | EnragedLoss=%d (CalmExp=%d, EnragedExp=%d)" % [
			sim["build"], int(sim["final_hp"]), int(sim["eff_max"]),
			int(eff["atk"]), int(eff["def"]), float(eff["crit_rate"]), float(eff["crit_dmg"]),
			int(act_dmg[0]), int(act_dmg[1]), int(act_dmg[2]), int(act_dmg[3]),
			int(sim["boss_loss"]), int(sim["boss_turns"]), int(sim["enraged_loss"]),
			int(sim["calm_expected"]), int(sim["enraged_expected"])
		])

		_assert_true(float(sim["max_crit"]) <= 75.0, "[%s] max_crit %.1f > 75.0" % [sim["build"], float(sim["max_crit"])])
		_assert_true(float(sim["max_cdmg"]) <= 235.0, "[%s] max_cdmg %.1f > 235.0" % [sim["build"], float(sim["max_cdmg"])])
		for a_i in range(4):
			_assert_true(int(act_dmg[a_i]) > 0, "[%s] Act %d damage taken must be > 0 (got %d)" % [sim["build"], a_i + 1, int(act_dmg[a_i])])
		_assert_true(bool(sim["boss_can_dmg"]), "[%s] Could not damage Boss Grok" % sim["build"])
		_assert_true(int(sim["backlog_left"]) == 0, "[%s] Expected 0 skipped monsters by 20F, got %d" % [sim["build"], int(sim["backlog_left"])])
		_assert_true(int(sim["final_hp"]) > 0, "[%s] Hero did not survive Boss Grok (EndHP=%d)" % [sim["build"], int(sim["final_hp"])])
		_assert_true(int(sim["boss_turns"]) >= 6, "[%s] Boss Grok turns (%d) < 6" % [sim["build"], int(sim["boss_turns"])])
		_assert_true(int(sim["boss_loss"]) >= 300, "[%s] Boss Grok net loss (%d) < 300" % [sim["build"], int(sim["boss_loss"])])
		_assert_true(int(sim["enraged_expected"]) > int(sim["calm_expected"]), "[%s] Enraged Grok (%d) must be strictly harder than Calm Grok (%d)" % [sim["build"], int(sim["enraged_expected"]), int(sim["calm_expected"])])

		# Hard late-game gatekeeper: Tank/Thorns must take >= 15% of eff_max damage on EVERY floor from 13F to 20F
		if str(sim["build"]) == "Tank/Thorns":
			var fstats: Array = sim["floor_stats"]
			for fi in range(12, 20):
				var fdmg := int(fstats[fi]["dmg"])
				var fmax := int(fstats[fi]["eff_max"])
				var min_req := int(ceil(float(fmax) * 0.15))
				_assert_true(fdmg >= min_req, "[Tank/Thorns %dF] Late-game dmg %d < 15%% eff_max (%d/%d)" % [fi + 1, fdmg, min_req, fmax])

	if _failures.is_empty():
		print("\nALL BALANCE & COMBAT TESTS PASSED")
		quit(0)
	else:
		printerr("\nBALANCE TESTS FAILED (%d failures)" % _failures.size())
		quit(1)
