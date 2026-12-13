extends RefCounted

const RoguelikeData = preload("res://scripts/roguelike_data.gd")
const CharacterData = preload("res://scripts/character_data.gd")

const CRIT_SOFT_CAP := 50.0
const MAX_CRIT_RATE := 75.0
const CRIT_RAW_FOR_MAX := 100.0
const CDMG_SOFT_CAP := 200.0
const MAX_CRIT_DMG := 235.0
const CDMG_RAW_FOR_MAX := 270.0
const MAX_ARMOR_PIERCE := 0.35
const MAX_PRE_SHIELD := 180
const MAX_VAMP_PCT := 0.10
const MAX_OVERFLOW_ATK := 45
const INFINITY_SURGE_MAX_OVERFLOW_ATK := 70
const VULNERABLE_MULT := 1.5

static func get_effective_stats(state: Dictionary) -> Dictionary:
	var atk := int(state.get("base_atk", 15))
	var def_v := int(state.get("base_def", 10))
	var raw_crit := float(state.get("base_crit", 8.0))
	var raw_crit_dmg := float(state.get("base_crit_dmg", 150.0))

	var augments: Array = state.get("augments", [])
	var equips: Array = state.get("equips", [])
	var relics: Array = state.get("relics", [])
	var char_id := str(state.get("character_id", CharacterData.DEFAULT_CHARACTER_ID))
	var has_meow_claw := (char_id == "gemini_cat")
	var meow_claw_threshold := 2 if ("rel_google_pigeon" in relics) else 3
	var has_whale_block := (char_id == "deepseek_whale")
	var whale_block_threshold := 2 if ("rel_deepseek_logo" in relics) else 3
	var whale_block_heal := 15 if ("rel_deepseek_logo" in relics) else 0
	var has_claude_insight := (char_id == "claude_cube")
	var claude_insight_start := (1 if has_claude_insight else 0) + (1 if ("rel_constitution_book" in relics) else 0)
	var claude_insight_max := 8 if ("rel_claude_logo" in relics) else 6
	var claude_insight_dmg_pct := 0.10 if ("rel_claude_logo" in relics) else 0.06
	var claude_insight_pierce_pct := 0.06 if ("rel_claude_logo" in relics) else 0.05

	var max_hp_bonus := 0
	var flat_dr := 0
	var post_heal := 0
	var pre_shield := 0
	var thorns_pct := 0.0
	var exec_pct := 0.0
	var opener_pct := 0.0
	var opener_boss_cap := 300
	var first_crit := false
	var first_crit_bonus := 0.0
	var armor_pierce := 0.0
	var crit_heal := 0
	var vamp_pct := 0.0
	var gold_mult := 1.0
	var kill_gold_flat := 0
	var true_star := false
	var has_metronome := false
	var enemy_def_down := 0

	for aid in augments:
		var a := RoguelikeData.get_augment(str(aid))
		if a.is_empty():
			continue
		atk += int(a.get("atk", 0))
		def_v += int(a.get("def", 0))
		raw_crit += float(a.get("crit", 0))
		raw_crit_dmg += float(a.get("crit_dmg", 0))
		match str(aid):
			"hex_bounty":
				gold_mult += 0.25
			"hex_armor_pierce":
				armor_pierce += 0.14
			"hex_collector":
				exec_pct = maxf(exec_pct, 0.12)
				kill_gold_flat += 6
			"hex_heartsteel":
				post_heal += 10
			"hex_crit_heal":
				crit_heal += 22
			"hex_thorns":
				thorns_pct += 0.35
			"hex_first_strike":
				first_crit = true
				first_crit_bonus += 0.15
			"hex_vamp_scepter":
				vamp_pct += 0.07
			"hex_true_star":
				true_star = true
			"hex_iron_wall":
				flat_dr += 3
			"hex_key_hoarder":
				var kdict: Dictionary = state.get("keys", {})
				var total_keys := int(kdict.get("yellow", 0)) + int(kdict.get("blue", 0)) + int(kdict.get("red", 0))
				atk += mini(25, maxi(0, total_keys))
			"hex_shield_bash":
				pre_shield += 40
				thorns_pct += 0.20
			"hex_gold_power":
				var g_amt := maxi(0, int(state.get("hero_gold", 0)))
				atk += mini(24, (g_amt / 100) * 3)
			"hex_sunder_blade":
				enemy_def_down += 8
				armor_pierce += 0.10
			"hex_battle_frenzy":
				post_heal += 18
			"hex_prism_bastion":
				flat_dr += 8
			"hex_phantom_barrage":
				first_crit = true
				first_crit_bonus += 0.35
			"hex_star_reaper":
				armor_pierce += 0.18
				exec_pct = maxf(exec_pct, 0.16)
				kill_gold_flat += 10

	for eid in equips:
		if not RoguelikeData.EQUIP_ITEMS.has(eid):
			continue
		var eq: Dictionary = RoguelikeData.EQUIP_ITEMS[eid]
		atk += int(eq.get("atk", 0))
		def_v += int(eq.get("def", 0))
		raw_crit += float(eq.get("crit", 0))
		raw_crit_dmg += float(eq.get("crit_dmg", 0))
		max_hp_bonus += int(eq.get("max_hp_bonus", 0))
		flat_dr += int(eq.get("flat_dr", 0))
		post_heal += int(eq.get("post_heal", 0))
		pre_shield += int(eq.get("shield", 0))
		thorns_pct += float(eq.get("thorns_pct", 0.0))
		exec_pct = maxf(exec_pct, float(eq.get("exec_pct", 0.0)))
		opener_pct = maxf(opener_pct, float(eq.get("opener_pct", 0.0)))
		if eq.get("first_crit", false):
			first_crit = true

	for rid in relics:
		if not RoguelikeData.RELICS.has(rid):
			continue
		var rel: Dictionary = RoguelikeData.RELICS[rid]
		atk += int(rel.get("atk", 0))
		def_v += int(rel.get("def", 0))
		raw_crit += float(rel.get("crit", 0))
		raw_crit_dmg += float(rel.get("crit_dmg", 0))
		pre_shield += int(rel.get("shield", 0))
		max_hp_bonus += int(rel.get("max_hp_bonus", 0))
		flat_dr += int(rel.get("flat_dr", 0))
		post_heal += int(rel.get("post_heal", 0))
		armor_pierce += float(rel.get("armor_pierce", 0.0))
		thorns_pct += float(rel.get("thorns_pct", 0.0))
		vamp_pct += float(rel.get("vamp_pct", 0.0))
		kill_gold_flat += int(rel.get("kill_gold_flat", 0))
		enemy_def_down += int(rel.get("enemy_def_down", 0))
		if rel.get("first_crit", false):
			first_crit = true
		first_crit_bonus += float(rel.get("first_crit_bonus", 0.0))
		var rel_op := float(rel.get("opener_pct", 0.0))
		if rel_op > opener_pct:
			opener_pct = rel_op
			opener_boss_cap = 200
		match str(rid):
			"rel_burning_blood":
				post_heal += 16
			"rel_metronome":
				has_metronome = true
			"rel_marbles":
				enemy_def_down += 6
			"rel_golden_idol":
				gold_mult += 0.25
			"rel_lucky_clover":
				gold_mult += 0.15

	def_v = maxi(0, def_v)

	if "hex_titan_shield" in augments:
		pre_shield += mini(90, int(round(float(def_v) * 1.2)))

	var scaled_crit := raw_crit if raw_crit <= CRIT_SOFT_CAP else (CRIT_SOFT_CAP + (raw_crit - CRIT_SOFT_CAP) * 0.5)
	var crit_rate := clampf(scaled_crit, 0.0, MAX_CRIT_RATE)
	var scaled_cdmg := raw_crit_dmg if raw_crit_dmg <= CDMG_SOFT_CAP else (CDMG_SOFT_CAP + (raw_crit_dmg - CDMG_SOFT_CAP) * 0.5)
	var crit_dmg := clampf(scaled_cdmg, 100.0, MAX_CRIT_DMG)

	var overflow_crit := maxf(0.0, raw_crit - crit_rate)
	var overflow_cdmg := maxf(0.0, raw_crit_dmg - crit_dmg)
	var base_overflow_atk := overflow_crit + (overflow_cdmg / 3.0)
	var overflow_atk := 0
	if "hex_infinity_surge" in augments:
		overflow_atk = mini(INFINITY_SURGE_MAX_OVERFLOW_ATK, int(floor(base_overflow_atk * 1.5)))
	else:
		overflow_atk = mini(MAX_OVERFLOW_ATK, int(floor(base_overflow_atk)))
	atk += overflow_atk

	armor_pierce = clampf(armor_pierce, 0.0, MAX_ARMOR_PIERCE)
	pre_shield = clampi(pre_shield, 0, MAX_PRE_SHIELD)
	vamp_pct = clampf(vamp_pct, 0.0, MAX_VAMP_PCT)

	var true_star_dmg := int(round(crit_rate * 0.35)) if true_star else 0

	return {
		"atk": atk,
		"def": def_v,
		"raw_crit": raw_crit,
		"crit_rate": crit_rate,
		"raw_crit_dmg": raw_crit_dmg,
		"crit_dmg": crit_dmg,
		"overflow_atk": overflow_atk,
		"max_hp_bonus": max_hp_bonus,
		"flat_dr": flat_dr,
		"post_heal": post_heal,
		"pre_shield": pre_shield,
		"thorns_pct": thorns_pct,
		"exec_pct": exec_pct,
		"opener_pct": opener_pct,
		"opener_boss_cap": opener_boss_cap,
		"first_crit": first_crit,
		"first_crit_bonus": first_crit_bonus,
		"armor_pierce": armor_pierce,
		"crit_heal": crit_heal,
		"vamp_pct": vamp_pct,
		"gold_mult": gold_mult,
		"kill_gold_flat": kill_gold_flat,
		"true_star": true_star,
		"true_star_dmg": true_star_dmg,
		"has_metronome": has_metronome,
		"enemy_def_down": enemy_def_down,
		"character_id": char_id,
		"has_meow_claw": has_meow_claw,
		"meow_claw_threshold": meow_claw_threshold,
		"has_whale_block": has_whale_block,
		"whale_block_threshold": whale_block_threshold,
		"whale_block_heal": whale_block_heal,
		"has_claude_insight": has_claude_insight,
		"claude_insight_start": claude_insight_start,
		"claude_insight_max": claude_insight_max,
		"claude_insight_dmg_pct": claude_insight_dmg_pct,
		"claude_insight_pierce_pct": claude_insight_pierce_pct,
	}

static func _get_effective_monster(state: Dictionary, monster: Dictionary) -> Dictionary:
	var m := monster.duplicate(true)
	var relics: Array = state.get("relics", [])
	var claude_calm := bool(state.get("claude_rescued", false)) or ("rel_claude_glow" in relics)
	if m.get("is_boss", false) and not claude_calm:
		m["atk"] = int(m["atk"]) + int(m.get("enrage_atk_bonus", 0))
		m["def"] = int(m["def"]) + int(m.get("enrage_def_bonus", 0))
		m["barrier_hp"] = int(m.get("barrier_hp", 0)) + int(m.get("enrage_barrier_bonus", 1200))
		m["is_enraged"] = true
	else:
		m["is_enraged"] = false
	return m

static func create_battle(state: Dictionary, monster: Dictionary, hero_hp_start: int, monster_override := {}) -> Dictionary:
	var eff := get_effective_stats(state)
	var m := _get_effective_monster(state, monster)
	var traits: Array = m.get("traits", [])
	var is_boss := bool(m.get("is_boss", false))
	var has_boss_phase := ("boss_phase" in traits) or is_boss
	var has_ambush := ("ambush" in traits)
	var is_multi := ("multi_hit" in traits)
	var magic_pierce := clampf(float(m.get("magic_pierce", 0.40 if ("magic" in traits) else 0.0)), 0.0, 1.0)
	var m_thorns_pct := maxf(0.0, float(m.get("thorns_pct", 0.15 if ("thorns" in traits) else 0.0)))
	var regen_hp := maxi(0, int(m.get("regen_hp", 10 if ("regen" in traits) else 0)))
	var crit_resist := clampf(float(m.get("crit_resist", 0.40 if ("crit_resist" in traits) else 0.0)), 0.0, 1.0)
	var max_hit_pct := maxf(0.0, float(m.get("max_hit_pct", 0.35 if ("damage_cap" in traits) else 0.0)))

	var m_max_hp := int(m["hp"])
	var m_max_barrier := maxi(0, int(m.get("barrier_hp", 100 if ("barrier" in traits and not m.has("barrier_hp")) else 0)))
	var engaged_before := bool(monster_override.get("engaged_before", false))
	var m_hp := clampi(int(monster_override.get("hp", m_max_hp)), 1, m_max_hp)
	var m_barrier := clampi(int(monster_override.get("barrier", m_max_barrier)), 0, m_max_barrier)
	var m_vuln := maxi(0, int(monster_override.get("vuln", 0)))
	var phase2 := bool(monster_override.get("phase2", false))

	var m_atk := int(m["atk"])
	if phase2:
		m_atk = int(round(float(m_atk) * 1.15))
		m_thorns_pct = maxf(m_thorns_pct, 0.12)

	var raw_m_def := maxi(0, int(m["def"]) - int(eff["enemy_def_down"]))
	var m_def := maxi(0, int(round(float(raw_m_def) * (1.0 - float(eff["armor_pierce"])))))

	var base_hit := int(eff["atk"]) - m_def
	var true_dmg := int(eff.get("true_star_dmg", 0))
	var thorns_dmg := int(round(float(eff["def"]) * float(eff["thorns_pct"])))
	var opener_active := (not engaged_before) and (float(eff["opener_pct"]) > 0.0)
	var claude_can_pierce := false
	if bool(eff.get("has_claude_insight", false)):
		var max_p := minf(0.80, float(eff["armor_pierce"]) + float(int(eff.get("claude_insight_max", 6))) * float(eff.get("claude_insight_pierce_pct", 0.05)))
		var min_m_def := maxi(0, int(round(float(raw_m_def) * (1.0 - max_p))))
		claude_can_pierce = (int(eff["atk"]) - min_m_def) > 0
	var can_damage := (base_hit > 0 or true_dmg > 0 or opener_active or claude_can_pierce or (thorns_dmg > 0 and m_atk > 0))
	var shield_init := 0 if engaged_before else int(eff["pre_shield"])
	var gold := int(round(float(int(monster["gold"])) * float(eff["gold_mult"]))) + int(eff["kill_gold_flat"])

	return {
		"eff": eff,
		"monster": m,
		"traits": traits,
		"is_boss": is_boss,
		"is_enraged": bool(m["is_enraged"]),
		"has_boss_phase": has_boss_phase,
		"has_ambush": has_ambush,
		"is_multi": is_multi,
		"magic_pierce": magic_pierce,
		"m_thorns_pct": m_thorns_pct,
		"regen_hp": regen_hp,
		"crit_resist": crit_resist,
		"max_hit_pct": max_hit_pct,
		"m_max_hp": m_max_hp,
		"m_hp": m_hp,
		"m_max_barrier": m_max_barrier,
		"m_barrier": m_barrier,
		"m_vuln": m_vuln,
		"m_atk": m_atk,
		"raw_m_def": raw_m_def,
		"m_def": m_def,
		"base_hit": base_hit,
		"true_dmg": true_dmg,
		"thorns_dmg": thorns_dmg,
		"engaged_before": engaged_before,
		"turn0_done": engaged_before,
		"phase2": phase2,
		"hero_hp_start": hero_hp_start,
		"hero_hp": hero_hp_start,
		"shield_max": shield_init,
		"shield": shield_init,
		"total_taken": 0,
		"raw_on_hit_heal": 0,
		"effective_healed": 0,
		"crit_count": 0,
		"turns": 0,
		"metro": int(state.get("metronome_count", 0)),
		"has_meow_claw": bool(eff.get("has_meow_claw", false)),
		"meow_threshold": int(eff.get("meow_claw_threshold", 3)),
		"meow_count": int(state.get("meow_claw_count", 0)),
		"has_whale_block": bool(eff.get("has_whale_block", false)),
		"whale_threshold": int(eff.get("whale_block_threshold", 3)),
		"whale_block_heal": int(eff.get("whale_block_heal", 0)),
		"whale_hit_count": int(state.get("whale_hit_count", 0)),
		"has_claude_insight": bool(eff.get("has_claude_insight", false)),
		"insight_stacks": int(eff.get("claude_insight_start", 0)),
		"insight_max": int(eff.get("claude_insight_max", 6)),
		"insight_dmg_pct": float(eff.get("claude_insight_dmg_pct", 0.06)),
		"insight_pierce_pct": float(eff.get("claude_insight_pierce_pct", 0.05)),
		"executed": false,
		"can_damage": can_damage,
		"finished": false,
		"victory": false,
		"hero_dead": false,
		"gold_gained": gold,
	}

static func _pick_is_crit(battle: Dictionary, mode: String, rng: RandomNumberGenerator) -> bool:
	var eff: Dictionary = battle["eff"]
	var turns: int = int(battle["turns"])
	var is_first := (turns == 1) and (not bool(battle["engaged_before"]))
	if is_first and bool(eff["first_crit"]):
		return true
	var crit_prob := float(eff["crit_rate"]) / 100.0
	var m_hp: int = int(battle["m_hp"])
	var m_max_hp: int = int(battle["m_max_hp"])
	var m_barrier: int = int(battle["m_barrier"])
	var phase2: bool = bool(battle["phase2"])
	var metro: int = int(battle["metro"])
	var m_vuln: int = int(battle["m_vuln"])

	match mode:
		"worst": return crit_prob >= 1.0
		"best": return crit_prob > 0.0
		"phase_rush": return (crit_prob > 0.0) and (not phase2 and float(m_hp) > float(m_max_hp) * 0.50)
		"phase_delay": return (crit_prob > 0.0) and (phase2 or float(m_hp) <= float(m_max_hp) * 0.50)
		"crit_first_only": return (crit_prob > 0.0) and (turns == 1)
		"nocrit_first_only": return (crit_prob > 0.0) and (turns > 1)
		"crit_after_barrier": return (crit_prob > 0.0) and m_barrier <= 0
		"crit_on_barrier": return (crit_prob > 0.0) and m_barrier > 0
		"alt_even": return (crit_prob > 0.0) and (turns % 2 == 0)
		"alt_odd": return (crit_prob > 0.0) and (turns % 2 == 1)
		"late_nocrit": return (crit_prob > 0.0) and float(m_hp) > float(m_max_hp) * 0.30
		"late_crit": return (crit_prob > 0.0) and float(m_hp) <= float(m_max_hp) * 0.30
		"metro_only": return (crit_prob > 0.0) and (metro == 3)
		"metro_avoid": return (crit_prob > 0.0) and (metro != 3)
		"vuln_crit": return (crit_prob > 0.0) and (m_vuln > 0)
		"vuln_nocrit": return (crit_prob > 0.0) and (m_vuln == 0)
		_: return rng.randf() < crit_prob

## Executes exactly ONE round of combat and mutates `battle` in place.
## Returns a rich per-round event summary for the Samurai Duel overlay.
static func step_round(battle: Dictionary, mode: String, rng: RandomNumberGenerator, check_hero_death := true) -> Dictionary:
	if bool(battle["finished"]):
		return {"already_finished": true}

	var eff: Dictionary = battle["eff"]
	var m_max_hp: int = int(battle["m_max_hp"])
	var m_hp: int = int(battle["m_hp"])
	var m_barrier: int = int(battle["m_barrier"])
	var m_vuln: int = int(battle["m_vuln"])
	var m_atk: int = int(battle["m_atk"])
	var m_thorns_pct: float = float(battle["m_thorns_pct"])
	var regen_hp: int = int(battle["regen_hp"])
	var crit_resist: float = float(battle["crit_resist"])
	var max_hit_pct: float = float(battle["max_hit_pct"])
	var magic_pierce: float = float(battle["magic_pierce"])
	var base_hit: int = int(battle["base_hit"])
	var true_dmg: int = int(battle["true_dmg"])
	var thorns_dmg: int = int(battle["thorns_dmg"])
	var exec_pct := float(eff["exec_pct"])
	var crit_mult := float(eff["crit_dmg"]) / 100.0

	var shield: int = int(battle["shield"])
	var total_taken: int = int(battle["total_taken"])
	var raw_on_hit_heal: int = int(battle["raw_on_hit_heal"])
	var hero_hp_start: int = int(battle["hero_hp_start"])
	var prev_hero_hp: int = int(battle["hero_hp"])
	var prev_m_hp: int = m_hp
	var prev_m_barrier: int = m_barrier
	var metro: int = int(battle["metro"])
	var meow_count: int = int(battle["meow_count"])
	var has_meow_claw: bool = bool(battle["has_meow_claw"])
	var meow_threshold: int = maxi(1, int(battle.get("meow_threshold", 3)))
	var has_whale_block: bool = bool(battle.get("has_whale_block", false))
	var whale_threshold: int = maxi(1, int(battle.get("whale_threshold", 3)))
	var whale_block_heal: int = int(battle.get("whale_block_heal", 0))
	var whale_hit_count: int = int(battle.get("whale_hit_count", 0))
	var has_claude_insight: bool = bool(battle.get("has_claude_insight", false))
	var insight_stacks: int = int(battle.get("insight_stacks", 0))
	var insight_max: int = int(battle.get("insight_max", 6))
	var insight_dmg_pct: float = float(battle.get("insight_dmg_pct", 0.06))
	var insight_pierce_pct: float = float(battle.get("insight_pierce_pct", 0.05))
	var raw_m_def: int = int(battle.get("raw_m_def", int(battle["m_def"])))
	var phase2: bool = bool(battle["phase2"])
	var executed: bool = bool(battle["executed"])

	var ev := {
		"turn": int(battle["turns"]) + 1,
		"opener_dmg": 0,
		"ambush_dmg": 0,
		"hero_hit": 0,
		"hero_hp_dmg": 0,
		"is_crit": false,
		"metro_proc": false,
		"vuln_boosted": false,
		"vuln_applied": false,
		"whale_blocked": false,
		"insight_stacks": insight_stacks,
		"barrier_broken": false,
		"executed": false,
		"no_pierce": false,
		"monster_dmg_raw": 0,
		"shield_blocked": 0,
		"hero_net_delta": 0,
		"m_thorns_dmg": 0,
		"hero_thorns_dmg": 0,
		"m_regen": 0,
		"phase2_triggered": false,
		"m_hp_after": m_hp,
		"m_barrier_after": m_barrier,
		"m_vuln_after": m_vuln,
		"hero_hp_after": prev_hero_hp,
		"shield_after": shield,
		"victory": false,
		"hero_dead": false,
		"timeout": false,
	}

	# Turn 0A & 0B — executed once at the start of Round 1 on a fresh engagement
	if not bool(battle["turn0_done"]):
		battle["turn0_done"] = true
		if float(eff["opener_pct"]) > 0.0:
			var opener_dmg := maxi(1, int(round(float(m_max_hp) * float(eff["opener_pct"]))))
			if bool(battle["is_boss"]):
				opener_dmg = mini(int(eff.get("opener_boss_cap", 300)), opener_dmg)
			ev["opener_dmg"] = opener_dmg
			var rem_op := opener_dmg
			if m_barrier > 0:
				var abs_b := mini(m_barrier, rem_op)
				m_barrier -= abs_b
				rem_op -= abs_b
				if prev_m_barrier > 0 and m_barrier == 0:
					ev["barrier_broken"] = true
			m_hp = maxi(0, m_hp - rem_op)

		if bool(battle["has_ambush"]) and m_hp > 0:
			var eff_hero_def_0 := int(round(float(eff["def"]) * (1.0 - magic_pierce)))
			var ambush_dmg := maxi(0, m_atk - eff_hero_def_0 - int(eff["flat_dr"]))
			if has_whale_block and ambush_dmg > 0:
				if whale_hit_count >= whale_threshold:
					ambush_dmg = 0
					whale_hit_count = 0
					ev["whale_blocked"] = true
					if whale_block_heal > 0:
						raw_on_hit_heal += whale_block_heal
				else:
					whale_hit_count += 1
			if shield > 0 and ambush_dmg > 0:
				var abs_s0 := mini(shield, ambush_dmg)
				shield -= abs_s0
				ambush_dmg -= abs_s0
				ev["shield_blocked"] = int(ev["shield_blocked"]) + abs_s0
			ev["ambush_dmg"] = ambush_dmg
			total_taken += ambush_dmg

			if thorns_dmg > 0:
				var td0 := int(round(float(thorns_dmg) * VULNERABLE_MULT)) if m_vuln > 0 else thorns_dmg
				ev["hero_thorns_dmg"] = int(ev["hero_thorns_dmg"]) + td0
				if m_barrier > 0:
					var abs_tb0 := mini(m_barrier, td0)
					m_barrier -= abs_tb0
					td0 -= abs_tb0
				m_hp = maxi(0, m_hp - td0)
				if m_hp > 0 and exec_pct > 0.0 and float(m_hp) <= float(m_max_hp) * exec_pct:
					m_hp = 0
					executed = true
					ev["executed"] = true

	var turns := int(battle["turns"]) + 1
	battle["turns"] = turns
	var had_vuln_start := (m_vuln > 0)

	# Step A — Hero Attack (only if monster survived Turn 0)
	if m_hp > 0:
		var is_first_attack := (turns == 1) and (not bool(battle["engaged_before"]))
		var is_crit := _pick_is_crit(battle, mode, rng)
		var hit := maxi(0, base_hit)
		if has_claude_insight and insight_stacks > 0:
			var total_pierce := minf(0.80, float(eff["armor_pierce"]) + float(insight_stacks) * insight_pierce_pct)
			var cur_m_def := maxi(0, int(round(float(raw_m_def) * (1.0 - total_pierce))))
			hit = maxi(0, int(eff["atk"]) - cur_m_def)
		if is_crit:
			battle["crit_count"] = int(battle["crit_count"]) + 1
			ev["is_crit"] = true
			var cm := crit_mult + (float(eff["first_crit_bonus"]) if is_first_attack else 0.0)
			var eff_cm := 1.0 + (cm - 1.0) * (1.0 - crit_resist)
			hit = int(round(float(hit) * eff_cm))

		if bool(eff["has_metronome"]):
			metro += 1
			if metro >= 4:
				metro = 0
				hit *= 2
				ev["metro_proc"] = true

		if has_claude_insight and insight_stacks > 0 and hit > 0:
			hit = int(round(float(hit) * (1.0 + float(insight_stacks) * insight_dmg_pct)))

		hit += true_dmg

		# Vulnerable (+50% damage received by enemy)
		if m_vuln > 0 and hit > 0:
			hit = int(round(float(hit) * VULNERABLE_MULT))
			ev["vuln_boosted"] = true

		if max_hit_pct > 0.0 and hit > 0:
			var cap_dmg := maxi(1, int(round(float(m_max_hp) * max_hit_pct)))
			hit = mini(hit, cap_dmg)

		# Gemini Cat Trait: Meow Claw Crit — every 3rd (or 2nd with rel_google_pigeon) attack inflicts 1 stack of Vulnerable (persists across battles)
		if has_meow_claw:
			meow_count += 1
			if meow_count >= meow_threshold:
				meow_count = 0
				m_vuln += 1
				ev["vuln_applied"] = true

		# Claude Trait: Deep Thinking — stack +1 Insight on each attack up to insight_max
		if has_claude_insight:
			insight_stacks = mini(insight_max, insight_stacks + 1)
			ev["insight_stacks"] = insight_stacks

		ev["hero_hit"] = hit
		if hit <= 0:
			ev["no_pierce"] = true
		else:
			var hp_dmg := hit
			if m_barrier > 0:
				var b_before := m_barrier
				var abs_b := mini(m_barrier, hit)
				m_barrier -= abs_b
				hp_dmg = hit - abs_b
				if b_before > 0 and m_barrier == 0:
					ev["barrier_broken"] = true
			m_hp = maxi(0, m_hp - hp_dmg)
			ev["hero_hp_dmg"] = hp_dmg

			# Monster thorns triggers on every hero attack (even on barrier or killing blow)
			if m_thorns_pct > 0.0:
				var refl := maxi(1, int(round(float(m_atk) * m_thorns_pct)) - int(eff["flat_dr"]))
				if shield > 0 and refl > 0:
					var abs_rs := mini(shield, refl)
					shield -= abs_rs
					refl -= abs_rs
					ev["shield_blocked"] = int(ev["shield_blocked"]) + abs_rs
				ev["m_thorns_dmg"] = refl
				total_taken += refl

			# Hero on-hit heals
			if is_crit and int(eff["crit_heal"]) > 0:
				raw_on_hit_heal += int(eff["crit_heal"])
			if float(eff["vamp_pct"]) > 0.0 and hp_dmg > 0:
				raw_on_hit_heal += int(round(float(hp_dmg) * float(eff["vamp_pct"])))

		# Collector execute check
		if m_hp > 0 and exec_pct > 0.0 and float(m_hp) <= float(m_max_hp) * exec_pct:
			m_hp = 0
			executed = true
			ev["executed"] = true

	# Step B — Monster Counter-Attack(s) (if monster still alive)
	if m_hp > 0:
		if bool(battle["has_boss_phase"]) and not phase2 and float(m_hp) <= float(m_max_hp) * 0.50:
			phase2 = true
			m_atk = int(round(float(m_atk) * 1.15))
			m_thorns_pct = maxf(m_thorns_pct, 0.12)
			ev["phase2_triggered"] = true

		var eff_hero_def := int(round(float(eff["def"]) * (1.0 - magic_pierce)))
		var is_multi := bool(battle["is_multi"])
		var strike_count := 2 if is_multi else 1
		var strike_atk := int(round(float(m_atk) * 0.62)) if is_multi else m_atk
		var strike_dmg := maxi(1, strike_atk - eff_hero_def - int(eff["flat_dr"])) if is_multi else maxi(0, strike_atk - eff_hero_def - int(eff["flat_dr"]))

		for _s in range(strike_count):
			var dmg := strike_dmg
			if has_whale_block and dmg > 0:
				if whale_hit_count >= whale_threshold:
					dmg = 0
					whale_hit_count = 0
					ev["whale_blocked"] = true
					if whale_block_heal > 0:
						raw_on_hit_heal += whale_block_heal
				else:
					whale_hit_count += 1
			if shield > 0 and dmg > 0:
				var abs_s := mini(shield, dmg)
				shield -= abs_s
				dmg -= abs_s
				ev["shield_blocked"] = int(ev["shield_blocked"]) + abs_s
			ev["monster_dmg_raw"] = int(ev["monster_dmg_raw"]) + dmg
			total_taken += dmg

			if thorns_dmg > 0:
				var td := int(round(float(thorns_dmg) * VULNERABLE_MULT)) if m_vuln > 0 else thorns_dmg
				ev["hero_thorns_dmg"] = int(ev["hero_thorns_dmg"]) + td
				if m_barrier > 0:
					var b_before2 := m_barrier
					var abs_tb := mini(m_barrier, td)
					m_barrier -= abs_tb
					td -= abs_tb
					if b_before2 > 0 and m_barrier == 0:
						ev["barrier_broken"] = true
				m_hp = maxi(0, m_hp - td)
				if m_hp > 0 and exec_pct > 0.0 and float(m_hp) <= float(m_max_hp) * exec_pct:
					m_hp = 0
					executed = true
					ev["executed"] = true
				if m_hp <= 0:
					break

	# Step C — End of Round: Regen, Vulnerable decay, Hero HP settle
	if m_hp > 0 and regen_hp > 0:
		var before_reg := m_hp
		m_hp = mini(m_max_hp, m_hp + regen_hp)
		ev["m_regen"] = m_hp - before_reg

	if had_vuln_start and m_vuln > 0:
		m_vuln -= 1

	var eff_heal_now := mini(raw_on_hit_heal, total_taken)
	var cur_hero_hp := hero_hp_start - (total_taken - eff_heal_now)

	# Check completion
	if m_hp <= 0:
		var full_heal := mini(raw_on_hit_heal + int(eff["post_heal"]), total_taken)
		var net_loss := maxi(0, total_taken - full_heal)
		cur_hero_hp = hero_hp_start - net_loss
		battle["effective_healed"] = full_heal
		battle["finished"] = true
		if check_hero_death and cur_hero_hp <= 0:
			cur_hero_hp = 0
			battle["hero_dead"] = true
			battle["victory"] = false
			ev["hero_dead"] = true
		else:
			battle["victory"] = true
			ev["victory"] = true
	else:
		battle["effective_healed"] = eff_heal_now
		if check_hero_death and cur_hero_hp <= 0:
			cur_hero_hp = 0
			battle["finished"] = true
			battle["hero_dead"] = true
			ev["hero_dead"] = true
		elif (int(ev["hero_hit"]) <= 0 and (thorns_dmg <= 0 or m_atk <= 0)) and not check_hero_death:
			# In preview/sim mode, stop immediately when unable to deal any damage
			battle["finished"] = true
			battle["can_damage"] = false
			ev["timeout"] = true
		elif turns >= 300:
			battle["finished"] = true
			battle["can_damage"] = false
			ev["timeout"] = true

	# Persist back to battle state
	battle["m_hp"] = m_hp
	battle["m_barrier"] = m_barrier
	battle["m_vuln"] = m_vuln
	battle["m_atk"] = m_atk
	battle["m_thorns_pct"] = m_thorns_pct
	battle["phase2"] = phase2
	battle["shield"] = shield
	battle["total_taken"] = total_taken
	battle["raw_on_hit_heal"] = raw_on_hit_heal
	battle["hero_hp"] = cur_hero_hp
	battle["metro"] = metro
	battle["meow_count"] = meow_count
	battle["whale_hit_count"] = whale_hit_count
	battle["insight_stacks"] = insight_stacks
	battle["executed"] = executed

	ev["hero_net_delta"] = cur_hero_hp - prev_hero_hp
	ev["m_hp_after"] = m_hp
	ev["m_hp_delta"] = m_hp - prev_m_hp
	ev["m_barrier_after"] = m_barrier
	ev["m_vuln_after"] = m_vuln
	ev["hero_hp_after"] = cur_hero_hp
	ev["shield_after"] = shield
	return ev

static func _sim_once(state: Dictionary, monster: Dictionary, mode: String, rng: RandomNumberGenerator, monster_override := {}) -> Dictionary:
	var start_hp := 99999999
	var battle := create_battle(state, monster, start_hp, monster_override)
	if not bool(battle["can_damage"]):
		return {
			"can_damage": false, "net_loss": 9999999, "peak_loss": 9999999, "raw_taken": 0, "total_healed": 0,
			"crit_count": 0, "turns": -1, "metronome": int(battle["metro"]),
			"meow_claw_count": int(battle["meow_count"]), "whale_hit_count": int(battle.get("whale_hit_count", 0)), "executed": false,
		}
	var peak_loss := 0
	while not bool(battle["finished"]):
		step_round(battle, mode, rng, false)
		peak_loss = maxi(peak_loss, start_hp - int(battle["hero_hp"]))
	if not bool(battle["victory"]):
		return {
			"can_damage": false, "net_loss": 9999999, "peak_loss": 9999999, "raw_taken": int(battle["total_taken"]), "total_healed": 0,
			"crit_count": int(battle["crit_count"]), "turns": -1, "metronome": int(battle["metro"]),
			"meow_claw_count": int(battle["meow_count"]), "whale_hit_count": int(battle.get("whale_hit_count", 0)), "executed": false,
		}
	var raw_taken := int(battle["total_taken"])
	var eff_healed := int(battle["effective_healed"])
	var net_loss := maxi(0, raw_taken - eff_healed)
	return {
		"can_damage": true,
		"net_loss": net_loss,
		"peak_loss": maxi(net_loss, peak_loss),
		"raw_taken": raw_taken,
		"total_healed": eff_healed,
		"crit_count": int(battle["crit_count"]),
		"turns": int(battle["turns"]),
		"metronome": int(battle["metro"]),
		"meow_claw_count": int(battle["meow_count"]),
		"whale_hit_count": int(battle.get("whale_hit_count", 0)),
		"executed": bool(battle["executed"]),
	}

static func preview_combat(state: Dictionary, monster: Dictionary, monster_override := {}) -> Dictionary:
	var eff := get_effective_stats(state)
	var m := _get_effective_monster(state, monster)
	var dummy_rng := RandomNumberGenerator.new()

	var traits_out: Array[String] = []
	for t in m.get("traits", []):
		traits_out.append(str(t))

	var best := _sim_once(state, monster, "best", dummy_rng, monster_override)
	if not bool(best["can_damage"]):
		return {
			"can_damage": false,
			"worst_loss": -1,
			"worst_peak_loss": -1,
			"worst_timeout": false,
			"expected_loss": -1,
			"best_loss": -1,
			"expected_turns": -1,
			"is_enraged": m["is_enraged"],
			"eff_atk": m["atk"],
			"eff_def": m["def"],
			"traits": traits_out,
		}

	var worst := _sim_once(state, monster, "worst", dummy_rng, monster_override)
	var worst_timeout := not bool(worst["can_damage"])
	var worst_loss := 9999999 if worst_timeout else maxi(0, int(worst["net_loss"]))
	var worst_peak_loss := 9999999 if worst_timeout else maxi(worst_loss, int(worst.get("peak_loss", worst_loss)))
	var best_loss := maxi(0, int(best["net_loss"]))

	var expected_loss := worst_loss
	var expected_turns := int(best["turns"]) if worst_timeout else int(worst["turns"])

	if float(eff["crit_rate"]) > 0.0 and float(eff["crit_rate"]) < 100.0:
		var adv_modes := [
			"phase_rush", "phase_delay", "crit_first_only", "nocrit_first_only",
			"crit_after_barrier", "crit_on_barrier", "alt_even", "alt_odd",
			"late_nocrit", "late_crit", "metro_only", "metro_avoid",
			"vuln_crit", "vuln_nocrit",
		]
		for am in adv_modes:
			var ar := _sim_once(state, monster, am, dummy_rng, monster_override)
			if bool(ar["can_damage"]):
				var al := maxi(0, int(ar["net_loss"]))
				best_loss = mini(best_loss, al)
				if not worst_timeout:
					worst_loss = maxi(worst_loss, al)
					worst_peak_loss = maxi(worst_peak_loss, int(ar.get("peak_loss", al)))

		var det_rng := RandomNumberGenerator.new()
		det_rng.seed = 20261205
		var sum_loss := 0
		var sum_turns := 0
		var win_count := 0
		var samples := 64
		for _i in range(samples):
			var r := _sim_once(state, monster, "real", det_rng, monster_override)
			if bool(r["can_damage"]):
				win_count += 1
				var rl := maxi(0, int(r["net_loss"]))
				sum_loss += rl
				sum_turns += int(r["turns"])
				best_loss = mini(best_loss, rl)
				if not worst_timeout:
					worst_loss = maxi(worst_loss, rl)
					worst_peak_loss = maxi(worst_peak_loss, int(r.get("peak_loss", rl)))
		var timeout_count := samples - win_count
		if timeout_count > samples / 2 or win_count == 0:
			expected_loss = 9999999
			expected_turns = int(best["turns"])
		else:
			expected_loss = maxi(0, int(round(float(sum_loss) / float(win_count))))
			expected_turns = int(round(float(sum_turns) / float(win_count)))

	return {
		"can_damage": true,
		"worst_loss": worst_loss,
		"worst_peak_loss": worst_peak_loss,
		"worst_timeout": worst_timeout,
		"expected_loss": expected_loss,
		"best_loss": best_loss,
		"expected_turns": expected_turns,
		"is_enraged": m["is_enraged"],
		"eff_atk": m["atk"],
		"eff_def": m["def"],
		"traits": traits_out,
	}

static func execute_combat(state: Dictionary, monster: Dictionary, rng: RandomNumberGenerator, monster_override := {}) -> Dictionary:
	var eff := get_effective_stats(state)
	var m := _get_effective_monster(state, monster)
	var res := _sim_once(state, monster, "real", rng, monster_override)
	var gold := int(round(float(int(monster["gold"])) * float(eff["gold_mult"]))) + int(eff["kill_gold_flat"])
	res["gold_gained"] = gold
	res["is_enraged"] = m["is_enraged"]
	return res
