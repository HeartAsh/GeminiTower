extends SceneTree

const GameData = preload("res://scripts/game_data.gd")
const CombatEngine = preload("res://scripts/combat_engine.gd")

var _failures: Array[String] = []

func _assert_true(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("[FAIL] ", msg)

func _test_thorns_only_can_damage() -> void:
	# Hero with base_hit <= 0, true_dmg == 0, opener_pct == 0, but lethal thorns_dmg > 0
	var st := {
		"base_atk": 10,
		"base_def": 60,
		"base_crit": 0.0,
		"base_crit_dmg": 150.0,
		"max_hp": 600,
		"augments": ["hex_thorns"],
		"equips": ["eq_thornmail"],
		"relics": [],
		"metronome_count": 0,
		"claude_rescued": false,
	}
	var mon := {"name": "ThornsTarget", "hp": 50, "atk": 30, "def": 20, "gold": 5, "traits": []}
	var pv := CombatEngine.preview_combat(st, mon)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var ex := CombatEngine.execute_combat(st, mon, rng)
	_assert_true(bool(pv["can_damage"]), "Pure-thorns hero (39 true dmg/hit vs 50 HP) preview_combat must report can_damage=true")
	_assert_true(bool(ex["can_damage"]), "Pure-thorns hero (39 true dmg/hit vs 50 HP) execute_combat must report can_damage=true")

func _test_preview_brackets_execute() -> void:
	var cases := [
		{
			"label": "Boss Grok damage_cap + boss_phase (execute > worst)",
			"seed": 2,
			"mon": GameData.BOSS_GROK,
			"st": {
				"base_atk": 329, "base_def": 206, "base_crit": 4.0, "base_crit_dmg": 215.0,
				"max_hp": 1000, "augments": ["hex_vamp_scepter", "hex_titan_shield"],
				"equips": ["eq_bork"], "relics": [], "metronome_count": 3, "claude_rescued": false,
			},
		},
		{
			"label": "Heavy Knight vamp_scepter + thorns + collector_blade (execute > worst)",
			"seed": 3,
			"mon": GameData.MONSTERS["g"],
			"st": {
				"base_atk": 96, "base_def": 46, "base_crit": 19.0, "base_crit_dmg": 199.0,
				"max_hp": 1000, "augments": ["hex_vamp_scepter", "hex_thorns"],
				"equips": ["eq_collector_blade"], "relics": [], "metronome_count": 1, "claude_rescued": true,
			},
		},
		{
			"label": "Boss Grok boss_phase early-crit penalty (execute < best)",
			"seed": 2,
			"mon": GameData.BOSS_GROK,
			"st": {
				"base_atk": 430, "base_def": 277, "base_crit": 86.0, "base_crit_dmg": 237.0,
				"max_hp": 1000, "augments": [], "equips": [], "relics": [],
				"metronome_count": 2, "claude_rescued": true,
			},
		},
	]

	for c in cases:
		var pv := CombatEngine.preview_combat(c["st"], c["mon"])
		_assert_true(bool(pv["can_damage"]) and not bool(pv["worst_timeout"]), "%s: expected finite preview" % c["label"])
		var rng := RandomNumberGenerator.new()
		rng.seed = int(c["seed"])
		var ex := CombatEngine.execute_combat(c["st"], c["mon"], rng)
		var bl := int(pv["best_loss"])
		var wl := int(pv["worst_loss"])
		var el := int(ex["net_loss"])
		_assert_true(
			el >= bl and el <= wl,
			"%s: execute_loss (%d) outside preview [best=%d, worst=%d]" % [c["label"], el, bl, wl]
		)

func _init() -> void:
	print("=== GeminiTower V3.0 Challenger Regressions ===")
	_test_thorns_only_can_damage()
	_test_preview_brackets_execute()
	if _failures.is_empty():
		print("ALL CHALLENGER REGRESSION TESTS PASSED")
		quit(0)
	else:
		printerr("CHALLENGER REGRESSIONS REPRODUCED (%d failures)" % _failures.size())
		quit(1)
