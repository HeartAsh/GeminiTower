extends SceneTree

const GameData = preload("res://scripts/game_data.gd")

var _failures: Array[String] = []

func _fail(msg: String) -> void:
	_failures.append(msg)
	printerr("[FAIL] ", msg)

func _pass(msg: String) -> void:
	print("[PASS] ", msg)

func _large_entity_cells(floor_idx: int) -> Dictionary:
	var cells := {}
	if GameData.LARGE_ENTITIES.has(floor_idx):
		for ent in GameData.LARGE_ENTITIES[floor_idx]:
			for dy in range(int(ent["h"])):
				for dx in range(int(ent["w"])):
					cells[Vector2i(int(ent["x"]) + dx, int(ent["y"]) + dy)] = ent
	return cells

func _validate_floor_structure() -> void:
	assert(GameData.FLOOR_MAPS.size() == 20, "Expected 20 floors")
	if GameData.FLOOR_MAPS.size() != 20:
		_fail("FLOOR_MAPS size is %d, expected 20" % GameData.FLOOR_MAPS.size())
		return

	var total_hazards := 0
	var total_switches := 0
	var total_barriers := 0
	var total_warps := 0

	var valid_chars := {
		"#": true, ".": true, "S": true, "U": true, "D": true,
		"y": true, "b": true, "r": true, "Y": true, "B": true, "R": true, "G": true,
		"^": true, "~": true, "P": true, "p": true, "O": true, "=": true,
		"a": true, "d": true, "c": true, "v": true, "M": true,
		"h": true, "H": true, "J": true, "W": true, "A": true, "X": true, "Z": true, "q": true, "?": true,
		"Q": true, "K": true, "L": true, "C": true,
	}
	for mk in GameData.MONSTERS.keys():
		valid_chars[str(mk)] = true

	for f in range(20):
		var rows: Array = GameData.FLOOR_MAPS[f]
		if rows.size() != GameData.GRID_SIZE:
			_fail("Floor %dF row count is %d (expected 11)" % [f + 1, rows.size()])
			continue

		var s_count := 0
		var d_count := 0
		var u_count := 0
		var p_upper := 0
		var p_lower := 0
		var o_count := 0
		var eq_count := 0

		for y in range(GameData.GRID_SIZE):
			var row: String = rows[y]
			if row.length() != GameData.GRID_SIZE:
				_fail("Floor %dF row %d length is %d (expected 11)" % [f + 1, y, row.length()])
				continue
			for x in range(GameData.GRID_SIZE):
				var ch := row[x]
				if not valid_chars.has(ch):
					_fail("Floor %dF (%d,%d) has unknown tile '%s'" % [f + 1, x, y, ch])
				if (x == 0 or x == GameData.GRID_SIZE - 1 or y == 0 or y == GameData.GRID_SIZE - 1) and ch != "#":
					_fail("Floor %dF border (%d,%d) is '%s', expected '#'" % [f + 1, x, y, ch])
				match ch:
					"S": s_count += 1
					"D": d_count += 1
					"U": u_count += 1
					"P": p_upper += 1
					"p": p_lower += 1
					"O":
						o_count += 1
						total_switches += 1
					"=":
						eq_count += 1
						total_barriers += 1
					"^", "~":
						total_hazards += 1

		if f == 0:
			if s_count != 1: _fail("1F must have exactly 1 'S', found %d" % s_count)
			if d_count != 0: _fail("1F must have 0 'D', found %d" % d_count)
		else:
			if s_count != 0: _fail("%dF must have 0 'S', found %d" % [f + 1, s_count])
			if d_count != 1: _fail("%dF must have exactly 1 'D', found %d" % [f + 1, d_count])

		if f < 19:
			if u_count != 1: _fail("%dF must have exactly 1 'U', found %d" % [f + 1, u_count])
		else:
			if u_count != 0: _fail("20F must have 0 'U', found %d" % u_count)

		if p_upper > 1 or p_lower > 1 or (p_upper != p_lower):
			_fail("%dF invalid warp pair count: P=%d, p=%d (must be 0/0 or 1/1)" % [f + 1, p_upper, p_lower])
		total_warps += p_upper

		if eq_count > 0 and o_count < 1:
			_fail("%dF has '=' barrier(s) without 'O' switch" % [f + 1])

		# Large entity footprints must all be '.'
		var large_cells := _large_entity_cells(f)
		for pos in large_cells.keys():
			var p: Vector2i = pos
			var ch: String = rows[p.y][p.x]
			if ch != ".":
				_fail("%dF large entity cell (%d,%d) is '%s', expected '.'" % [f + 1, p.x, p.y, ch])

	if total_hazards < 4:
		_fail("Expected >= 4 hazard tiles ('^'/'~') across tower, found %d" % total_hazards)
	if total_switches < 3 or total_barriers < 3:
		_fail("Expected >= 3 switch/barrier puzzles across tower, found O=%d, ==%d" % [total_switches, total_barriers])
	if total_warps < 2:
		_fail("Expected >= 2 twin-warp floors, found %d" % total_warps)

	_pass("Structure check: 20 floors 11x11, borders, S/D/U, LARGE_ENTITIES='.', hazards=%d, switches=%d, warps=%d" % [total_hazards, total_switches, total_warps])

func _validate_floor_diversity() -> void:
	# Check adjacent floor structural wall/layout similarity < 0.75
	# Also check interior wall mask similarity against the classic V2.0 .###.###. pattern
	var max_adj_sim := 0.0
	var max_adj_pair := ""
	var classic_row := "#.###.###.#"
	var classic_hits := 0

	for f in range(20):
		var rows_a: Array = GameData.FLOOR_MAPS[f]
		for y in range(1, GameData.GRID_SIZE - 1):
			if rows_a[y] == classic_row:
				classic_hits += 1
		if f == 19:
			continue
		var rows_b: Array = GameData.FLOOR_MAPS[f + 1]
		var same_wall := 0
		var interior_cells := 9 * 9
		for y in range(1, GameData.GRID_SIZE - 1):
			for x in range(1, GameData.GRID_SIZE - 1):
				var row_a: String = rows_a[y]
				var row_b: String = rows_b[y]
				var wa := (row_a[x] == "#")
				var wb := (row_b[x] == "#")
				if wa == wb:
					same_wall += 1
		var sim := float(same_wall) / float(interior_cells)
		if sim > max_adj_sim:
			max_adj_sim = sim
			max_adj_pair = "%dF-%dF" % [f + 1, f + 2]
		if sim >= 0.75:
			_fail("Adjacent floors %dF and %dF wall similarity %.3f >= 0.75" % [f + 1, f + 2, sim])

	_pass("Diversity check: max adjacent wall similarity = %.3f (%s < 0.75), classic '.###.###.' rows = %d" % [max_adj_sim, max_adj_pair, classic_hits])

func _find_char(floor_idx: int, target: String) -> Array[Vector2i]:
	var res: Array[Vector2i] = []
	var rows: Array = GameData.FLOOR_MAPS[floor_idx]
	for y in range(GameData.GRID_SIZE):
		for x in range(GameData.GRID_SIZE):
			if rows[y][x] == target:
				res.append(Vector2i(x, y))
	return res

func _validate_bfs_and_key_economy() -> void:
	# Deterministic cross-floor solver without hex_locksmith or '?' chests.
	# Large entity cells are impassable; adjacent orthogonal cells allow interaction.
	# Uses region-based search / priority-guided DFS over door openings so key spending is proven solvable.
	var large_by_floor: Array[Dictionary] = []
	var warps_by_floor: Array[Dictionary] = []
	for f in range(20):
		large_by_floor.append(_large_entity_cells(f))
		var p1 := _find_char(f, "P")
		var p2 := _find_char(f, "p")
		var wd := {}
		if p1.size() == 1 and p2.size() == 1:
			wd[p1[0]] = p2[0]
			wd[p2[0]] = p1[0]
		warps_by_floor.append(wd)

	var start_pos := _find_char(0, "S")[0]

	# State for deterministic solvability:
	# - visited: Dictionary of Vector3i(x, y, f) -> bool (walkable floor tiles reached)
	# - opened_doors: Dictionary of Vector3i(x, y, f) -> bool
	# - switches_on: Dictionary of floor_idx -> bool
	# - keys: {yellow: 1, blue: 0, red: 0}
	# - glm_rescued: bool
	# Let's first run an optimistic flood + strict key-spending DFS/BFS.
	# Since we want to prove a valid player route exists with NO RNG and NO hex_locksmith:
	# Let's model deterministic BFS expansion from current state, and whenever we have frontier doors
	# (Y, B, R, G), we can branch/search which door to open next if greedy fails, or prioritize critical/key-positive doors.
	var mandatory_targets := {
		"npc_deepseek": false,
		"npc_gpt": false,
		"npc_qwen": false,
		"npc_kimi": false,
		"npc_glm": false,
		"npc_claude": false,
		"quest_q": false,
		"boss_grok": false,
	}

	var result := _solve_keys_search(start_pos, large_by_floor, warps_by_floor)
	if not bool(result["ok"]):
		_fail("Key economy / BFS solvability failed: %s" % str(result["reason"]))
		return

	var reached_floors: Dictionary = result["floors_reached"]
	var reached_u: Dictionary = result["u_reached"]
	var reached_targets: Dictionary = result["targets"]
	var switches_hit: Dictionary = result["switches"]

	for f in range(20):
		if not reached_floors.has(f):
			_fail("Floor %dF was not reached in deterministic BFS" % [f + 1])
		if f < 19 and not reached_u.has(f):
			_fail("Floor %dF stairs 'U' was not reached in deterministic BFS" % [f + 1])

	for t in mandatory_targets.keys():
		if not bool(reached_targets.get(t, false)):
			_fail("Mandatory target '%s' not reached in deterministic BFS" % t)

	# Verify all 'O' switches are reachable
	for f in range(20):
		var sw := _find_char(f, "O")
		if not sw.is_empty() and not switches_hit.has(f):
			_fail("Switch 'O' on %dF was not reachable" % [f + 1])

	_pass("BFS & Key Economy check: all 20 floors, 1F-19F 'U', all 6 NPCs, 'q', all 'O' switches, and Boss Grok reachable with keys remaining=%s (doors opened=%d)" % [str(result["keys"]), int(result["doors_opened"])])

func _expand_reachable(
	start: Vector3i,
	opened_doors: Dictionary,
	switches_on: Dictionary,
	large_by_floor: Array[Dictionary],
	warps_by_floor: Array[Dictionary]
) -> Dictionary:
	# Standard BFS across all currently passable tiles, stairs U/D, warps P/p, and already-opened doors.
	# Collects all reachable pickups, switches, frontier closed doors, and targets.
	var visited := {}
	var queue: Array[Vector3i] = [start]
	visited[start] = true
	var frontier_doors: Array[Vector3i] = []
	var frontier_seen := {}
	var switches_found: Array[int] = []
	var stairs_u_found := {}
	var floors_reached := {}

	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var f := cur.z
		floors_reached[f] = true
		var rows: Array = GameData.FLOOR_MAPS[f]
		var ch: String = rows[cur.y][cur.x]

		if ch == "O" and not switches_on.has(f):
			switches_found.append(f)
		if ch == "U":
			stairs_u_found[f] = true
			if f + 1 < 20:
				var d_list := _find_char(f + 1, "D")
				if not d_list.is_empty():
					var nxt := Vector3i(d_list[0].x, d_list[0].y, f + 1)
					if not visited.has(nxt):
						visited[nxt] = true
						queue.append(nxt)
		if ch == "D" and f - 1 >= 0:
			var u_list := _find_char(f - 1, "U")
			if not u_list.is_empty():
				var nxt_d := Vector3i(u_list[0].x, u_list[0].y, f - 1)
				if not visited.has(nxt_d):
					visited[nxt_d] = true
					queue.append(nxt_d)

		if warps_by_floor[f].has(Vector2i(cur.x, cur.y)):
			var wp: Vector2i = warps_by_floor[f][Vector2i(cur.x, cur.y)]
			var nxt_w := Vector3i(wp.x, wp.y, f)
			if not visited.has(nxt_w):
				visited[nxt_w] = true
				queue.append(nxt_w)

		for dir in dirs:
			var nx := cur.x + dir.x
			var ny := cur.y + dir.y
			if nx < 0 or nx >= GameData.GRID_SIZE or ny < 0 or ny >= GameData.GRID_SIZE:
				continue
			var np2 := Vector2i(nx, ny)
			if large_by_floor[f].has(np2):
				continue
			var nch: String = rows[ny][nx]
			if nch == "#":
				continue
			if nch == "=" and not switches_on.has(f):
				continue
			var np3 := Vector3i(nx, ny, f)
			if nch in ["Y", "B", "R", "G"] and not opened_doors.has(np3):
				if not frontier_seen.has(np3):
					frontier_seen[np3] = true
					frontier_doors.append(np3)
				continue
			if not visited.has(np3):
				visited[np3] = true
				queue.append(np3)

	return {
		"visited": visited,
		"frontier_doors": frontier_doors,
		"switches_found": switches_found,
		"u_reached": stairs_u_found,
		"floors_reached": floors_reached,
	}

func _evaluate_state(
	visited: Dictionary,
	large_by_floor: Array[Dictionary]
) -> Dictionary:
	var keys := {"yellow": 1, "blue": 0, "red": 0}
	var glm_rescued := false
	var targets := {
		"npc_deepseek": false,
		"npc_gpt": false,
		"npc_qwen": false,
		"npc_kimi": false,
		"npc_glm": false,
		"npc_claude": false,
		"quest_q": false,
		"boss_grok": false,
	}

	for pos3 in visited.keys():
		var p: Vector3i = pos3
		var ch: String = GameData.FLOOR_MAPS[p.z][p.y][p.x]
		match ch:
			"y": keys["yellow"] += 1
			"b": keys["blue"] += 1
			"r": keys["red"] += 1
			"L":
				glm_rescued = true
				targets["npc_glm"] = true
				keys["yellow"] += 1
				keys["blue"] += 1
			"Q": targets["npc_qwen"] = true
			"K": targets["npc_kimi"] = true
			"C": targets["npc_claude"] = true
			"q": targets["quest_q"] = true

	# Check orthogonal adjacency to large entities
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for f in [0, 3, 19]:
		for cell in large_by_floor[f].keys():
			var c: Vector2i = cell
			var ent: Dictionary = large_by_floor[f][cell]
			for dir in dirs:
				var adj := Vector3i(c.x + dir.x, c.y + dir.y, f)
				if visited.has(adj):
					targets[ent["id"]] = true

	return {"keys": keys, "glm_rescued": glm_rescued, "targets": targets}

func _solve_keys_search(
	start_pos: Vector2i,
	large_by_floor: Array[Dictionary],
	warps_by_floor: Array[Dictionary]
) -> Dictionary:
	# Depth-first search with memoization over (sorted opened doors + switches)
	# First tries opening free G doors (once GLM rescued), then prioritizes doors that open paths to keys/stairs/targets.
	var start3 := Vector3i(start_pos.x, start_pos.y, 0)
	var opened_doors := {}
	var switches_on := {}
	var visited_states := {}
	var best_progress := [0]
	var solution := {}

	var ok := _dfs_solve(start3, opened_doors, switches_on, large_by_floor, warps_by_floor, visited_states, best_progress, solution)
	if ok:
		return solution
	return {"ok": false, "reason": "No valid door-opening order reached all mandatory targets without running out of keys"}

func _state_sig(opened_doors: Dictionary, switches_on: Dictionary) -> String:
	var dk := opened_doors.keys()
	dk.sort()
	var sk := switches_on.keys()
	sk.sort()
	return str(dk) + "|" + str(sk)

func _dfs_solve(
	start3: Vector3i,
	opened_doors: Dictionary,
	switches_on: Dictionary,
	large_by_floor: Array[Dictionary],
	warps_by_floor: Array[Dictionary],
	visited_states: Dictionary,
	best_progress: Array,
	solution: Dictionary
) -> bool:
	# Activate any free switches and free 'G' doors (if GLM rescued) until fixed point
	var cur_doors := opened_doors.duplicate()
	var cur_switches := switches_on.duplicate()
	var exp := {}
	var ev := {}
	while true:
		exp = _expand_reachable(start3, cur_doors, cur_switches, large_by_floor, warps_by_floor)
		ev = _evaluate_state(exp["visited"], large_by_floor)
		var changed := false
		for sf in exp["switches_found"]:
			if not cur_switches.has(sf):
				cur_switches[sf] = true
				changed = true
		if bool(ev["glm_rescued"]):
			for d3 in exp["frontier_doors"]:
				var d: Vector3i = d3
				if GameData.FLOOR_MAPS[d.z][d.y][d.x] == "G" and not cur_doors.has(d):
					cur_doors[d] = true
					changed = true
		if not changed:
			break

	var sig := _state_sig(cur_doors, cur_switches)
	if visited_states.has(sig):
		return false
	visited_states[sig] = true
	if visited_states.size() > 6000:
		return false

	# Count spent keys
	var spent := {"yellow": 0, "blue": 0, "red": 0}
	for d3 in cur_doors.keys():
		var d: Vector3i = d3
		match GameData.FLOOR_MAPS[d.z][d.y][d.x]:
			"Y": spent["yellow"] += 1
			"B": spent["blue"] += 1
			"R": spent["red"] += 1

	var rem := {
		"yellow": int(ev["keys"]["yellow"]) - int(spent["yellow"]),
		"blue": int(ev["keys"]["blue"]) - int(spent["blue"]),
		"red": int(ev["keys"]["red"]) - int(spent["red"]),
	}
	if rem["yellow"] < 0 or rem["blue"] < 0 or rem["red"] < 0:
		return false

	var targets: Dictionary = ev["targets"]
	var all_targets := true
	for k in targets.keys():
		if not bool(targets[k]):
			all_targets = false
			break
	var all_floors: bool = (exp["floors_reached"].size() == 20)
	var all_u: bool = (exp["u_reached"].size() == 19)
	if all_targets and all_floors and all_u:
		# Also check all 'O' switches hit
		var all_sw := true
		for f in range(20):
			if not _find_char(f, "O").is_empty() and not cur_switches.has(f):
				all_sw = false
				break
		if all_sw:
			solution["ok"] = true
			solution["floors_reached"] = exp["floors_reached"]
			solution["u_reached"] = exp["u_reached"]
			solution["targets"] = targets
			solution["switches"] = cur_switches
			solution["keys"] = rem
			solution["doors_opened"] = cur_doors.size()
			return true

	# Try opening available doors (sorted heuristic: R/B/Y to newly reachable areas)
	var candidates: Array[Vector3i] = []
	for d3 in exp["frontier_doors"]:
		var d: Vector3i = d3
		var dch: String = GameData.FLOOR_MAPS[d.z][d.y][d.x]
		if dch == "Y" and rem["yellow"] > 0:
			candidates.append(d)
		elif dch == "B" and rem["blue"] > 0:
			candidates.append(d)
		elif dch == "R" and rem["red"] > 0:
			candidates.append(d)

	# Prioritize higher floor or progression-likely doors (or simply try each)
	for cand in candidates:
		var next_doors := cur_doors.duplicate()
		next_doors[cand] = true
		if _dfs_solve(start3, next_doors, cur_switches, large_by_floor, warps_by_floor, visited_states, best_progress, solution):
			return true
	return false

func _init() -> void:
	print("=== GeminiTower V3.0 Map Validation (tests/test_maps.gd) ===")
	_validate_floor_structure()
	_validate_floor_diversity()
	_validate_bfs_and_key_economy()

	if _failures.is_empty():
		print("ALL MAP TESTS PASSED")
		quit(0)
	else:
		printerr("MAP TESTS FAILED (%d failures)" % _failures.size())
		quit(1)
