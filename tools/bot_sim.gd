extends SceneTree
## AI helper: compute the game's own combat previews for a given state.
## Usage: godot --headless --path <proj> --script res://tools/bot_sim.gd -- <state.json>
## The JSON is {"state": {...}, "monsters": ["1","2",...], "boss": true}

const CombatEngine = preload("res://scripts/combat_engine.gd")
const GameData = preload("res://scripts/game_data.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1:
		print("NOARG")
		quit()
		return
	var txt := FileAccess.get_file_as_string(args[0])
	if txt == "":
		print("NOFILE " + str(args[0]))
		quit()
		return
	var job = JSON.parse_string(txt)
	if typeof(job) != TYPE_DICTIONARY:
		print("BADJSON")
		quit()
		return
	var state: Dictionary = job.get("state", {})
	var out := {}
	if job.has("states"):
		var list: Array = job["states"]
		var res: Array = []
		for st in list:
			var one := {}
			one["hero"] = CombatEngine.get_effective_stats(st)
			one["boss"] = CombatEngine.preview_combat(st, GameData.BOSS_GROK)
			if job.has("monsters"):
				var ms := {}
				for c in job["monsters"]:
					if GameData.MONSTERS.has(str(c)):
						ms[str(c)] = CombatEngine.preview_combat(st, GameData.MONSTERS[str(c)])
				one["monsters"] = ms
			res.append(one)
		print("RESULT " + JSON.stringify(res))
		quit()
		return
	var codes: Array = job.get("monsters", [])
	for c in codes:
		var key := str(c)
		if not GameData.MONSTERS.has(key):
			continue
		var m: Dictionary = GameData.MONSTERS[key]
		out[key] = _preview(state, m)
	if bool(job.get("boss", false)):
		out["BOSS"] = _preview(state, GameData.BOSS_GROK)
	print("RESULT " + JSON.stringify(out))
	quit()


func _preview(state: Dictionary, m: Dictionary) -> Dictionary:
	return CombatEngine.preview_combat(state, m)
