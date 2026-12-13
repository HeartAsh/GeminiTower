extends RefCounted
## Procedural Roguelike Floor Generator (V3.1)
##
## Generates fresh 11x11 layouts for all 20 floors on every new run while preserving
## the exact monster/item/key/door/NPC inventory of GameData.FLOOR_MAPS[f], so the
## calibrated 20-floor economy and balance remain intact.
##
## Anti-Softlock / Unblockable Guarantees (independently verified by validate()):
##   1. Exact inventory preservation (no lost keys, quest items, NPCs or monsters).
##   2. Zero-gate mainline reachability: from floor arrival tile, the player can reach
##      or interact with Up-stairs (U), Large NPCs/Boss, Shops (Q/K), Switch (O),
##      Quest item (q), and Warp entry (P) WITHOUT opening any door (Y/B/R/G), crossing
##      any barrier (=), stepping on any hazard (^/~), or crossing warp/NPC obstacles.
##   3. Zero key-lock deadlock: all keys (y/b/r) on a floor are obtainable without
##      opening ANY colored/secret door (may use O->= or P<->p since both are free).
##   4. Non-blocking pass-through hazards: permanent blockers (Q, K, U, D, large entities)
##      and teleporters (P/p, which warp immediately on step) NEVER bisect a corridor.
##   5. Zero orphan tiles: once doors/switches/warps are used, 100% of non-wall tiles
##      are reachable/interactable.

const GameData = preload("res://scripts/game_data.gd")

const N := 11
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const ALL_DOORS: Array[String] = ["Y", "B", "R", "G", "="]
const COLOR_DOORS: Array[String] = ["Y", "B", "R", "G"]
const HAZARDS: Array[String] = ["^", "~"]
const KEY_CHARS: Array[String] = ["y", "b", "r"]
const PERMANENT_NPCS: Array[String] = ["Q", "K"]
const PRISONER_DOOR: Dictionary = {"L": "B", "C": "R"}
const COMPASS_FLOOR_MIN := 6  # 7F
const COMPASS_FLOOR_MAX := 9  # 10F
const COMPASS_GUARDS: Array[String] = ["f", "g"]  # Post-10F Act 3 monsters (11F+ Fire Mage / Heavy Knight)
const VALUABLES: Array[String] = ["X", "Z", "W", "A", "?", "J", "M", "v", "c", "a", "d", "H", "h"]
const MAX_ATTEMPTS := 90

# ==============================================================================
# PUBLIC API
# ==============================================================================

static func generate_run(seed_val: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var floors: Array = []
	var larges: Dictionary = {}
	var floor0_start := Vector2i(5, 9)
	var fallbacks: Array = []
	var prev_style := -1

	var compass_floor := rng.randi_range(COMPASS_FLOOR_MIN, COMPASS_FLOOR_MAX)
	var compass_guard: String = COMPASS_GUARDS[rng.randi_range(0, COMPASS_GUARDS.size() - 1)]

	for f in range(GameData.FLOOR_MAPS.size()):
		var extra_guarded := {"item": "T", "guard": compass_guard} if f == compass_floor else {}
		var res := generate_floor(f, rng, prev_style, extra_guarded)
		if res.get("fallback", false):
			fallbacks.append(f)
		floors.append(res["grid"])
		if not res["large"].is_empty():
			larges[f] = res["large"]
		if f == 0:
			floor0_start = res["start"]
		prev_style = int(res.get("style", -1))

	return {
		"floors": floors,
		"large": larges,
		"start": floor0_start,
		"fallbacks": fallbacks,
		"seed": seed_val,
		"compass_floor": compass_floor,
		"compass_guard": compass_guard,
	}

static func generate_floor(f: int, rng: RandomNumberGenerator, avoid_style := -1, extra_guarded := {}) -> Dictionary:
	var content := _extract_content(GameData.FLOOR_MAPS[f])
	if not extra_guarded.is_empty():
		var gi := str(extra_guarded["item"])
		var gm := str(extra_guarded["guard"])
		content[gi] = int(content.get(gi, 0)) + 1
		content[gm] = int(content.get(gm, 0)) + 1
	for attempt in range(MAX_ATTEMPTS):
		var style := _pick_style(f, rng, avoid_style, attempt)
		var r := _try_generate(f, content, rng, style, attempt, extra_guarded)
		if not r.is_empty():
			r["style"] = style
			return r
	return _fallback(f, extra_guarded)

## Independent graph-theoretic validator. Returns "" if valid, or a diagnostic reason.
static func validate(f: int, grid: Array, large: Array, start: Vector2i, extra_guarded := {}) -> String:
	if grid.size() != N:
		return "bad row count"
	for y in range(N):
		if grid[y].size() != N:
			return "bad col count"
		for x in range(N):
			if (x == 0 or y == 0 or x == N - 1 or y == N - 1) and grid[y][x] != "#":
				return "border breach at (%d,%d)" % [x, y]

	# 1. Exact inventory preservation check
	var expected := _extract_content(GameData.FLOOR_MAPS[f])
	if f == 0:
		expected.erase("S")
	if not extra_guarded.is_empty():
		var gi := str(extra_guarded["item"])
		var gm := str(extra_guarded["guard"])
		expected[gi] = int(expected.get(gi, 0)) + 1
		expected[gm] = int(expected.get(gm, 0)) + 1
	var actual := {}
	for y in range(N):
		for x in range(N):
			var ch: String = grid[y][x]
			if ch == "#" or ch == ".":
				continue
			actual[ch] = int(actual.get(ch, 0)) + 1
	if actual.size() != expected.size():
		return "inventory key mismatch"
	for k in expected.keys():
		if int(actual.get(k, 0)) != int(expected[k]):
			return "inventory count mismatch for '%s'" % k

	# 2. Large entity footprint check
	var blocked := _large_tiles(large)
	for p in blocked.keys():
		if not _inner(p) or grid[p.y][p.x] != ".":
			return "large entity footprint invalid at %s" % p
	if not _inner(start) or grid[start.y][start.x] == "#" or blocked.has(start):
		return "invalid start %s" % start
	if f > 0 and grid[start.y][start.x] != "D":
		return "start must be 'D' on floor %d" % (f + 1)

	# 3. Free mainline reachability (no doors, no barriers, no hazards, no warps)
	var free_reach := _flood_reach(grid, start, blocked, false, false, false, false)
	# Must have at least 1 free walkable neighbor from start
	var start_exits := 0
	for d in DIRS:
		var nb := start + d
		if free_reach.has(nb) and nb != start:
			start_exits += 1
	if start_exits == 0:
		return "start trapped with 0 free exits"

	var has_up := false
	var pos_P := Vector2i(-1, -1)
	var pos_p := Vector2i(-1, -1)
	for y in range(1, N - 1):
		for x in range(1, N - 1):
			var p := Vector2i(x, y)
			var ch: String = grid[y][x]
			if ch == "U":
				has_up = true
				if not _touches(free_reach, p):
					return "up stairs U not freely reachable"
			elif ch in PERMANENT_NPCS or ch == "O" or ch == "q":
				if not _touches(free_reach, p):
					return "essential '%s' at %s not freely reachable" % [ch, p]
			elif ch == "P":
				pos_P = p
			elif ch == "p":
				pos_p = p

	if f < GameData.FLOOR_MAPS.size() - 1 and not has_up:
		return "missing up stairs"

	if pos_P.x >= 0 or pos_p.x >= 0:
		if pos_P.x < 0 or pos_p.x < 0:
			return "unpaired warp pad"
		if not _touches(free_reach, pos_P) and not _touches(free_reach, pos_p):
			return "neither warp pad freely reachable"

	for ent in large:
		var ok := false
		for t in _rect_tiles(ent):
			if _touches(free_reach, t):
				ok = true
				break
		if not ok:
			return "large entity %s not freely reachable" % ent.get("id", "?")

	# 4. Zero key-lock deadlock: all y/b/r keys reachable without opening Y/B/R/G doors
	#    (allowing O->= unlock, hazards, and P<->p warp, because O and warp entry are free)
	var has_switch := _find_tile(grid, "O").x >= 0
	var key_reach := _flood_reach(grid, start, blocked, false, has_switch, true, true)
	for y in range(1, N - 1):
		for x in range(1, N - 1):
			var ch: String = grid[y][x]
			if ch in KEY_CHARS:
				if not key_reach.has(Vector2i(x, y)):
					return "key '%s' at (%d,%d) locked behind a door" % [ch, x, y]

	# 5. Full reachability (zero orphan tiles; U/D/Q/K/large & P/p cannot be walked THROUGH)
	var full_reach := _flood_reach(grid, start, blocked, true, has_switch, true, true)
	for y in range(1, N - 1):
		for x in range(1, N - 1):
			var p := Vector2i(x, y)
			var ch: String = grid[y][x]
			if ch == "#" or blocked.has(p) or p == start:
				continue
			if ch == "U" or ch == "D" or ch in PERMANENT_NPCS or ch == "P" or ch == "p":
				if not _touches(full_reach, p):
					return "interactable '%s' at %s unreachable" % [ch, p]
			else:
				if not full_reach.has(p):
					return "orphan tile '%s' at %s" % [ch, p]

	# 6. Guarded special treasure invariant (Tower Compass 'T' guarded by post-10F monster)
	if not extra_guarded.is_empty():
		var gi := str(extra_guarded["item"])
		var gm := str(extra_guarded["guard"])
		var item_p := _find_tile(grid, gi)
		var guard_p := _find_tile(grid, gm)
		if item_p.x < 0 or guard_p.x < 0:
			return "missing guarded item '%s' or guard '%s'" % [gi, gm]
		var blocked_g := blocked.duplicate()
		blocked_g[guard_p] = true
		var reach_without_guard := _flood_reach(grid, start, blocked_g, true, has_switch, true, true)
		if reach_without_guard.has(item_p):
			return "guarded item '%s' reachable without defeating guard '%s'" % [gi, gm]
		var free_without_guard := _flood_reach(grid, start, blocked_g, false, false, false, false)
		var keys_without_guard := _flood_reach(grid, start, blocked_g, false, has_switch, true, true)
		for y in range(1, N - 1):
			for x in range(1, N - 1):
				var p := Vector2i(x, y)
				var ch: String = grid[y][x]
				if ch == "U" or ch in PERMANENT_NPCS or ch == "O" or ch == "q":
					if not _touches(free_without_guard, p):
						return "post-10F guard blocks mainline '%s'" % ch
				elif ch in KEY_CHARS:
					if not keys_without_guard.has(p):
						return "post-10F guard blocks key '%s'" % ch
				elif ch in PRISONER_DOOR.keys():
					if not reach_without_guard.has(p):
						return "post-10F guard blocks prisoner '%s'" % ch

	return ""

# ==============================================================================
# GENERATION PIPELINE
# ==============================================================================

static func _pick_style(f: int, rng: RandomNumberGenerator, avoid_style: int, attempt: int) -> int:
	# 0: Rooms & Corridors, 1: Braided Maze + Room, 2: Central Sanctum Ring, 3: Twin Halls
	if attempt >= 50:
		# Fallback to open room-corridor style which always has abundant space & pockets
		return 0 if attempt % 2 == 0 else 2
	var pool: Array[int] = [0, 1, 2, 3]
	if GameData.LARGE_ENTITIES.has(f):
		pool = [0, 2, 3]
	if avoid_style in pool and pool.size() > 1:
		pool.erase(avoid_style)
	return pool[rng.randi_range(0, pool.size() - 1)]

static func _try_generate(f: int, content: Dictionary, rng: RandomNumberGenerator, style: int, attempt: int, extra_guarded := {}) -> Dictionary:
	var total_items := 0
	for k in content.keys():
		if k != "S":
			total_items += int(content[k])
	var has_warp := int(content.get("P", 0)) == 1 and int(content.get("p", 0)) == 1

	# --- 1. Carve Base Dungeon Skeleton ---
	var grid := _carve_skeleton(style, rng)

	# --- 2. Carve Large Entity Chambers (1F Whale, 4F GPT, 20F Grok) ---
	var large: Array = []
	for tmpl_ent in GameData.LARGE_ENTITIES.get(f, []):
		var ent: Dictionary = tmpl_ent.duplicate(true)
		var w := int(ent["w"])
		var h := int(ent["h"])
		var ex := rng.randi_range(1, N - 1 - w)
		var ey := rng.randi_range(1, N - 1 - h)
		if ent.get("kind", "") == "boss":
			ey = rng.randi_range(1, 2)
			ex = rng.randi_range(2, N - 2 - w)
		ent["x"] = ex
		ent["y"] = ey
		ent["alive"] = true
		# Carve footprint + 1-tile breathing ring inside bounds so it never splits the map
		for yy in range(maxi(1, ey - 1), mini(N - 1, ey + h + 1)):
			for xx in range(maxi(1, ex - 1), mini(N - 1, ex + w + 1)):
				grid[yy][xx] = "."
		large.append(ent)
	var blocked := _large_tiles(large)

	# --- 3. Optional Sealed Warp Vault (for P/p floors: 6F, 13F, 19F) ---
	var vault_tiles: Array[Vector2i] = []
	var vault_p := Vector2i(-1, -1)
	if has_warp and blocked.is_empty() and attempt < 55 and rng.randf() < 0.70:
		var vres := _try_carve_warp_vault(grid, rng)
		if not vres.is_empty():
			vault_tiles = vres["tiles"]
			vault_p = vres["pad"]

	# Ensure main area (outside vault & large) is a single connected component with enough space
	var vault_set := {}
	for vt in vault_tiles:
		vault_set[vt] = true
	var main_walk: Array[Vector2i] = []
	for y in range(1, N - 1):
		for x in range(1, N - 1):
			var p := Vector2i(x, y)
			if grid[y][x] == "." and not blocked.has(p) and not vault_set.has(p):
				main_walk.append(p)
	if main_walk.size() < total_items + 10:
		return {}
	if not _is_connected_set(main_walk):
		# Try connecting components by punching minimal bridge walls
		if not _connect_components(grid, blocked, vault_set):
			return {}
		main_walk.clear()
		for y in range(1, N - 1):
			for x in range(1, N - 1):
				var p := Vector2i(x, y)
				if grid[y][x] == "." and not blocked.has(p) and not vault_set.has(p):
					main_walk.append(p)
		if main_walk.size() < total_items + 10 or not _is_connected_set(main_walk):
			return {}

	var main_set := {}
	for p in main_walk:
		main_set[p] = true

	# --- 4. Place Start (S on 1F, D on 2F-20F) & Up Stairs (U) on Non-Cut Vertices ---
	var non_cut := _non_cut_vertices(main_walk, main_set)
	if non_cut.size() < 4:
		return {}

	var start_cands: Array[Vector2i] = []
	for p in non_cut:
		# For 20F Boss floor, prefer bottom half for entrance D
		if f == 19 and p.y < 6:
			continue
		if not _adjacent_to(blocked, p):
			start_cands.append(p)
	if start_cands.is_empty():
		start_cands = non_cut.duplicate()
	var start: Vector2i = start_cands[rng.randi_range(0, start_cands.size() - 1)]

	var used := {start: true}
	var blockers := blocked.duplicate()
	if f > 0:
		grid[start.y][start.x] = "D"
		blockers[start] = true  # D cannot be walked through

	var counts: Dictionary = content.duplicate()
	counts.erase("S")
	counts.erase("D")

	# Place Up Stairs 'U' far from start on a non-cut vertex
	if int(counts.get("U", 0)) > 0:
		var dist := _bfs_dist(main_set, start)
		var u_cands: Array[Vector2i] = []
		for p in non_cut:
			if not used.has(p) and dist.has(p):
				u_cands.append(p)
		if u_cands.is_empty():
			return {}
		u_cands.sort_custom(func(a, b): return int(dist[a]) > int(dist[b]))
		var top_n := maxi(1, int(ceil(u_cands.size() * 0.35)))
		var up: Vector2i = u_cands[rng.randi_range(0, top_n - 1)]
		grid[up.y][up.x] = "U"
		used[up] = true
		blockers[up] = true
		counts.erase("U")

	# --- 5. Place Permanent Non-Passable Essentials (Q, K, P, p) on Non-Cut Tiles ---
	for npc_ch in PERMANENT_NPCS:
		if int(counts.get(npc_ch, 0)) <= 0:
			continue
		var p_npc := _pick_safe_non_cut(main_walk, main_set, used, blockers, start, rng, true)
		if p_npc.x < 0:
			return {}
		grid[p_npc.y][p_npc.x] = npc_ch
		used[p_npc] = true
		blockers[p_npc] = true
		counts[npc_ch] = int(counts[npc_ch]) - 1

	if has_warp:
		if vault_p.x >= 0:
			grid[vault_p.y][vault_p.x] = "p"
			used[vault_p] = true
			var p_entry := _pick_safe_non_cut(main_walk, main_set, used, blockers, start, rng, false)
			if p_entry.x < 0:
				return {}
			grid[p_entry.y][p_entry.x] = "P"
			used[p_entry] = true
			blockers[p_entry] = true
		else:
			var p1 := _pick_safe_non_cut(main_walk, main_set, used, blockers, start, rng, false)
			if p1.x < 0:
				return {}
			grid[p1.y][p1.x] = "P"
			used[p1] = true
			blockers[p1] = true
			var p2 := _pick_safe_non_cut(main_walk, main_set, used, blockers, start, rng, false, p1, 4)
			if p2.x < 0:
				p2 = _pick_safe_non_cut(main_walk, main_set, used, blockers, start, rng, false)
			if p2.x < 0:
				return {}
			grid[p2.y][p2.x] = "p"
			used[p2] = true
			blockers[p2] = true
		counts.erase("P")
		counts.erase("p")

	# Track essential positions that MUST remain freely reachable (without doors/hazards)
	var must_touch: Array[Vector2i] = []
	for p in used.keys():
		if p != start and not vault_set.has(p):
			must_touch.append(p)
	for ent in large:
		must_touch.append(Vector2i(int(ent["x"]), int(ent["y"])))

	# --- 6. Place Doors, Barriers (=), and Prisoners (L behind B, C behind R) ---
	var gated_pockets := {}  # tile -> true (inside any door / barrier pocket)

	# 6a. Prisoners first (7F GLM 'L' behind 'B'; 12F Claude 'C' behind 'R')
	for pr in PRISONER_DOOR.keys():
		if int(counts.get(pr, 0)) <= 0:
			continue
		var dch: String = PRISONER_DOOR[pr]
		if int(counts.get(dch, 0)) <= 0:
			return {}
		var pk := _find_best_pocket(grid, start, main_walk, blockers, used, gated_pockets, large, rng, 1, 5)
		if pk.is_empty():
			# Fallback: put prisoner on a safe dead-end/non-cut tile, door on adjacent non-blocking tile if possible
			var p_pr := _pick_safe_non_cut(main_walk, main_set, used, blockers, start, rng, false)
			if p_pr.x < 0:
				return {}
			grid[p_pr.y][p_pr.x] = pr
			used[p_pr] = true
			counts[pr] = int(counts[pr]) - 1
			var p_dr := _pick_safe_gate_tile(grid, start, main_walk, blockers, used, gated_pockets, large, rng)
			if p_dr.x < 0:
				return {}
			grid[p_dr.y][p_dr.x] = dch
			used[p_dr] = true
			blockers[p_dr] = true
			counts[dch] = int(counts[dch]) - 1
		else:
			var e: Vector2i = pk["entrance"]
			var deep: Vector2i = _deepest_in_set(pk["tiles"], e)
			grid[e.y][e.x] = dch
			used[e] = true
			blockers[e] = true
			counts[dch] = int(counts[dch]) - 1
			grid[deep.y][deep.x] = pr
			used[deep] = true
			counts[pr] = int(counts[pr]) - 1
			for t in pk["tiles"]:
				gated_pockets[t] = true

	# 6a2. Guarded Special Relic Pocket (Tower Compass 'T' behind post-10F monster 'f'/'g')
	if not extra_guarded.is_empty():
		var gi := str(extra_guarded["item"])
		var gm := str(extra_guarded["guard"])
		var gpk := _find_best_pocket(grid, start, main_walk, blockers, used, gated_pockets, large, rng, 1, 2)
		if gpk.is_empty():
			gpk = _find_best_pocket(grid, start, main_walk, blockers, used, gated_pockets, large, rng, 1, 4)
		if gpk.is_empty():
			return {}
		var ge: Vector2i = gpk["entrance"]
		var gdeep: Vector2i = _deepest_in_set(gpk["tiles"], ge)
		grid[ge.y][ge.x] = gm
		used[ge] = true
		blockers[ge] = true
		counts[gm] = int(counts.get(gm, 1)) - 1
		grid[gdeep.y][gdeep.x] = gi
		used[gdeep] = true
		counts[gi] = int(counts.get(gi, 1)) - 1
		for t in gpk["tiles"]:
			gated_pockets[t] = true

	# 6b. Remaining Doors & Energy Barriers (priority: '=', 'G', 'R', 'B', 'Y')
	var door_queue: Array[String] = []
	for dch in ["=", "G", "R", "B", "Y"]:
		for _i in range(int(counts.get(dch, 0))):
			door_queue.append(dch)
		counts.erase(dch)

	var barrier_pockets: Array[Vector2i] = []
	var secret_pockets: Array[Vector2i] = []
	for dch in door_queue:
		var pk := _find_best_pocket(grid, start, main_walk, blockers, used, gated_pockets, large, rng, 1, 6)
		if not pk.is_empty():
			var e: Vector2i = pk["entrance"]
			grid[e.y][e.x] = dch
			used[e] = true
			blockers[e] = true
			for t in pk["tiles"]:
				gated_pockets[t] = true
				if dch == "=":
					barrier_pockets.append(t)
				elif dch == "G":
					secret_pockets.append(t)
		else:
			# Place door on a safe tile that doesn't sever mainline or leave orphans
			var e2 := _pick_safe_gate_tile(grid, start, main_walk, blockers, used, gated_pockets, large, rng)
			if e2.x < 0:
				return {}
			grid[e2.y][e2.x] = dch
			used[e2] = true
			blockers[e2] = true

	# --- 7. Place Free-Area Essentials: Switch 'O', Quest 'q', and ALL Keys (y/b/r) ---
	var free_now := _flood_reach(grid, start, blocked, false, false, false, false)
	var free_open: Array[Vector2i] = []
	for p in free_now.keys():
		if not used.has(p) and not gated_pockets.has(p) and not vault_set.has(p):
			free_open.append(p)
	free_open.shuffle()

	for ech in ["O", "q"]:
		var cnt := int(counts.get(ech, 0))
		counts.erase(ech)
		for _i in range(cnt):
			if free_open.is_empty():
				return {}
			var pos: Vector2i = free_open.pop_back()
			grid[pos.y][pos.x] = ech
			used[pos] = true

	# Keys (y, b, r) MUST be obtainable without opening any colored door.
	# For 19F warp vault, 1 red key may optionally go into the warp vault (still door-free!).
	for kch in KEY_CHARS:
		var cnt := int(counts.get(kch, 0))
		counts.erase(kch)
		for _i in range(cnt):
			if kch == "r" and not vault_tiles.is_empty() and rng.randf() < 0.6:
				var v_free := _unused_in(vault_tiles, used)
				if not v_free.is_empty():
					var vp: Vector2i = v_free[rng.randi_range(0, v_free.size() - 1)]
					grid[vp.y][vp.x] = kch
					used[vp] = true
					continue
			if free_open.is_empty():
				return {}
			var kp: Vector2i = free_open.pop_back()
			grid[kp.y][kp.x] = kch
			used[kp] = true

	# --- 8. Place Hazards (^ / ~) WITHOUT Breaking Free Mainline ---
	var haz_queue: Array[String] = []
	for hz in HAZARDS:
		for _i in range(int(counts.get(hz, 0))):
			haz_queue.append(hz)
		counts.erase(hz)

	for hz in haz_queue:
		var hz_pos := _pick_safe_hazard_tile(grid, start, main_walk, blocked, used, large, rng)
		if hz_pos.x < 0:
			return {}
		grid[hz_pos.y][hz_pos.x] = hz
		used[hz_pos] = true
		free_open.erase(hz_pos)

	# --- 9. Place Valuables in Vaults / Pockets First, Rest Everywhere ---
	var vals: Array[String] = []
	var mobs_and_rest: Array[String] = []
	for ch in counts.keys():
		var cnt := int(counts[ch])
		for _i in range(cnt):
			if ch in VALUABLES:
				vals.append(ch)
			else:
				mobs_and_rest.append(ch)
	# Sort valuables so top loot (X/Z/W/A/?/J) enters secret/vault/barrier pockets first
	vals.sort_custom(func(a, b): return VALUABLES.find(a) < VALUABLES.find(b))

	var priority_slots: Array[Vector2i] = []
	for t in vault_tiles:
		if not used.has(t): priority_slots.append(t)
	for t in secret_pockets:
		if not used.has(t) and not priority_slots.has(t): priority_slots.append(t)
	for t in barrier_pockets:
		if not used.has(t) and not priority_slots.has(t): priority_slots.append(t)
	var other_pockets: Array[Vector2i] = []
	for t in gated_pockets.keys():
		if not used.has(t) and not priority_slots.has(t):
			other_pockets.append(t)
	other_pockets.shuffle()
	priority_slots.append_array(other_pockets)

	var rem_walk: Array[Vector2i] = []
	for p in main_walk:
		if not used.has(p) and not priority_slots.has(p):
			rem_walk.append(p)
	rem_walk.shuffle()

	for ch in vals:
		var slot := Vector2i(-1, -1)
		if not priority_slots.is_empty():
			slot = priority_slots.pop_front()
		elif not rem_walk.is_empty():
			slot = rem_walk.pop_back()
		else:
			return {}
		grid[slot.y][slot.x] = ch
		used[slot] = true

	# Place monsters & any remaining items
	var left_slots: Array[Vector2i] = []
	left_slots.append_array(priority_slots)
	left_slots.append_array(rem_walk)
	left_slots.shuffle()
	if left_slots.size() < mobs_and_rest.size():
		return {}

	# Avoid surrounding start with elites on turn 1 when possible
	mobs_and_rest.sort_custom(func(a, b):
		var ea := GameData.MONSTERS.has(a) and bool(GameData.MONSTERS[a].get("is_elite", false))
		var eb := GameData.MONSTERS.has(b) and bool(GameData.MONSTERS[b].get("is_elite", false))
		return int(ea) > int(eb)
	)
	for ch in mobs_and_rest:
		var is_el := GameData.MONSTERS.has(ch) and bool(GameData.MONSTERS[ch].get("is_elite", false))
		var chosen_idx := 0
		if is_el:
			for i in range(left_slots.size()):
				var p: Vector2i = left_slots[i]
				if absi(p.x - start.x) + absi(p.y - start.y) >= 2:
					chosen_idx = i
					break
		var pos: Vector2i = left_slots[chosen_idx]
		left_slots.remove_at(chosen_idx)
		grid[pos.y][pos.x] = ch
		used[pos] = true

	# --- 10. Final Independent Graph Validation ---
	if validate(f, grid, large, start, extra_guarded) != "":
		return {}

	return {"grid": grid, "large": large, "start": start, "fallback": false}

# ==============================================================================
# SKELETON CARVERS (4 ROGUELIKE ARCHITECTURES)
# ==============================================================================

static func _blank_grid() -> Array:
	var grid: Array = []
	for y in range(N):
		var row: Array = []
		for x in range(N):
			row.append("#")
		grid.append(row)
	return grid

static func _carve_skeleton(style: int, rng: RandomNumberGenerator) -> Array:
	match style:
		0: return _carve_rooms_and_corridors(rng)
		1: return _carve_braided_maze(rng)
		2: return _carve_central_sanctum(rng)
		_: return _carve_twin_halls(rng)

static func _carve_rooms_and_corridors(rng: RandomNumberGenerator) -> Array:
	var grid := _blank_grid()
	var centers: Array[Vector2i] = []
	var quads: Array[Array] = [[1, 3, 1, 3], [5, 7, 1, 3], [1, 3, 5, 7], [5, 7, 5, 7]]
	quads.shuffle()
	var room_count := rng.randi_range(3, 4)
	for i in range(room_count):
		var q: Array = quads[i]
		var rw := rng.randi_range(2, 3)
		var rh := rng.randi_range(2, 3)
		var rx := clampi(rng.randi_range(int(q[0]), int(q[1])), 1, N - 1 - rw)
		var ry := clampi(rng.randi_range(int(q[2]), int(q[3])), 1, N - 1 - rh)
		for yy in range(ry, ry + rh):
			for xx in range(rx, rx + rw):
				grid[yy][xx] = "."
		centers.append(Vector2i(rx + rw / 2, ry + rh / 2))

	# Connect rooms via L-corridors + 1 extra loop
	for i in range(centers.size() - 1):
		_carve_l_corridor(grid, centers[i], centers[i + 1], rng.randf() < 0.5)
	if centers.size() >= 3:
		_carve_l_corridor(grid, centers[0], centers[centers.size() - 1], rng.randf() < 0.5)

	# Add 4-6 dead-end treasure alcoves off existing floor tiles
	_carve_alcoves(grid, rng, rng.randi_range(5, 8))
	_ensure_min_walkable(grid, rng, 50)
	return grid

static func _carve_braided_maze(rng: RandomNumberGenerator) -> Array:
	var grid := _blank_grid()
	var cells: Array[Vector2i] = []
	for cy in range(1, N, 2):
		for cx in range(1, N, 2):
			cells.append(Vector2i(cx, cy))
	var seen := {}
	var start_c: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
	var stack: Array[Vector2i] = [start_c]
	seen[start_c] = true
	grid[start_c.y][start_c.x] = "."
	while not stack.is_empty():
		var c: Vector2i = stack.back()
		var opts: Array[Vector2i] = []
		for d in DIRS:
			var n := c + d * 2
			if _inner(n) and not seen.has(n):
				opts.append(n)
		if opts.is_empty():
			stack.pop_back()
			continue
		var n2: Vector2i = opts[rng.randi_range(0, opts.size() - 1)]
		var mid := (c + n2) / 2
		grid[mid.y][mid.x] = "."
		grid[n2.y][n2.x] = "."
		seen[n2] = true
		stack.append(n2)

	# Braid 18%-32% of inner separating walls for tactical routing
	var braid := rng.randf_range(0.18, 0.32)
	for y in range(1, N - 1):
		for x in range(1, N - 1):
			if grid[y][x] != "#": continue
			if ((x % 2 == 0 and y % 2 == 1) or (x % 2 == 1 and y % 2 == 0)) and rng.randf() < braid:
				grid[y][x] = "."

	# Carve 1 open 3x3 room for visual variety
	var rx := 1 + 2 * rng.randi_range(0, 3)
	var ry := 1 + 2 * rng.randi_range(0, 3)
	for yy in range(ry, ry + 3):
		for xx in range(rx, rx + 3):
			grid[yy][xx] = "."
	return grid

static func _carve_central_sanctum(rng: RandomNumberGenerator) -> Array:
	var grid := _blank_grid()
	# Outer ring or partial ring at x=1,9 / y=1,9
	for i in range(1, N - 1):
		grid[1][i] = "."
		grid[N - 2][i] = "."
		grid[i][1] = "."
		grid[i][N - 2] = "."
	# Break 2-4 segments of the ring with wall pillars to create pockets & twists
	var ring_breaks := rng.randi_range(2, 4)
	for _i in range(ring_breaks):
		var side := rng.randi_range(0, 3)
		var pos := rng.randi_range(2, N - 3)
		match side:
			0: grid[1][pos] = "#"
			1: grid[N - 2][pos] = "#"
			2: grid[pos][1] = "#"
			3: grid[pos][N - 2] = "#"
	# Central hall (3x3 or 5x3 shifted slightly)
	var cx := rng.randi_range(3, 4)
	var cy := rng.randi_range(3, 4)
	var cw := rng.randi_range(3, 4)
	var ch := rng.randi_range(3, 4)
	for yy in range(cy, mini(N - 2, cy + ch)):
		for xx in range(cx, mini(N - 2, cx + cw)):
			grid[yy][xx] = "."
	# 4 spoke corridors connecting center to ring
	var mx := mini(N - 3, cx + cw / 2)
	var my := mini(N - 3, cy + ch / 2)
	for x in range(1, N - 1):
		grid[my][x] = "."
	for y in range(1, N - 1):
		grid[y][mx] = "."
	# Add random interior pillars & dead-end pockets
	_carve_alcoves(grid, rng, rng.randi_range(3, 5))
	return grid

static func _carve_twin_halls(rng: RandomNumberGenerator) -> Array:
	var grid := _blank_grid()
	var horizontal_split := rng.randf() < 0.5
	if horizontal_split:
		# Top & bottom halls
		for yy in range(1, 4):
			for xx in range(1, N - 1):
				if rng.randf() < 0.88: grid[yy][xx] = "."
		for yy in range(7, N - 1):
			for xx in range(1, N - 1):
				if rng.randf() < 0.88: grid[yy][xx] = "."
		# 2-3 vertical bridges
		var bridges := [rng.randi_range(1, 3), rng.randi_range(4, 6), rng.randi_range(7, 9)]
		for bx in bridges:
			for yy in range(1, N - 1):
				grid[yy][bx] = "."
		# Side pockets in middle band (y=4..6)
		for _i in range(3):
			var px := rng.randi_range(1, N - 2)
			grid[5][px] = "."
	else:
		# Left & right halls
		for xx in range(1, 4):
			for yy in range(1, N - 1):
				if rng.randf() < 0.88: grid[yy][xx] = "."
		for xx in range(7, N - 1):
			for yy in range(1, N - 1):
				if rng.randf() < 0.88: grid[yy][xx] = "."
		var bridges := [rng.randi_range(1, 3), rng.randi_range(4, 6), rng.randi_range(7, 9)]
		for by in bridges:
			for xx in range(1, N - 1):
				grid[by][xx] = "."
		for _i in range(3):
			var py := rng.randi_range(1, N - 2)
			grid[py][5] = "."
	_carve_alcoves(grid, rng, rng.randi_range(3, 6))
	return grid

static func _carve_l_corridor(grid: Array, a: Vector2i, b: Vector2i, horiz_first: bool) -> void:
	var cur := a
	if horiz_first:
		while cur.x != b.x:
			grid[cur.y][cur.x] = "."
			cur.x += signi(b.x - cur.x)
		while cur.y != b.y:
			grid[cur.y][cur.x] = "."
			cur.y += signi(b.y - cur.y)
	else:
		while cur.y != b.y:
			grid[cur.y][cur.x] = "."
			cur.y += signi(b.y - cur.y)
		while cur.x != b.x:
			grid[cur.y][cur.x] = "."
			cur.x += signi(b.x - cur.x)
	grid[b.y][b.x] = "."

static func _carve_alcoves(grid: Array, rng: RandomNumberGenerator, count: int) -> void:
	for _i in range(count):
		var cands: Array[Vector2i] = []
		for y in range(1, N - 1):
			for x in range(1, N - 1):
				if grid[y][x] != "#": continue
				var adj_floor := 0
				for d in DIRS:
					if grid[y + d.y][x + d.x] == ".":
						adj_floor += 1
				if adj_floor == 1:
					cands.append(Vector2i(x, y))
		if cands.is_empty():
			break
		var pick: Vector2i = cands[rng.randi_range(0, cands.size() - 1)]
		grid[pick.y][pick.x] = "."

static func _ensure_min_walkable(grid: Array, rng: RandomNumberGenerator, target: int) -> void:
	var cur := 0
	for y in range(1, N - 1):
		for x in range(1, N - 1):
			if grid[y][x] == ".": cur += 1
	var guard := 0
	while cur < target and guard < 80:
		guard += 1
		var cands: Array[Vector2i] = []
		for y in range(1, N - 1):
			for x in range(1, N - 1):
				if grid[y][x] != "#": continue
				for d in DIRS:
					if grid[y + d.y][x + d.x] == ".":
						cands.append(Vector2i(x, y))
						break
		if cands.is_empty(): break
		var p: Vector2i = cands[rng.randi_range(0, cands.size() - 1)]
		grid[p.y][p.x] = "."
		cur += 1

static func _try_carve_warp_vault(grid: Array, rng: RandomNumberGenerator) -> Dictionary:
	# Carve a sealed 2x1 or 2x2 corner vault separated by 1-tile solid wall
	var corners := [
		{"tiles": [Vector2i(1, 1), Vector2i(2, 1)], "wall": [Vector2i(3, 1), Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2)]},
		{"tiles": [Vector2i(8, 1), Vector2i(9, 1)], "wall": [Vector2i(7, 1), Vector2i(7, 2), Vector2i(8, 2), Vector2i(9, 2)]},
		{"tiles": [Vector2i(1, 9), Vector2i(2, 9)], "wall": [Vector2i(3, 9), Vector2i(1, 8), Vector2i(2, 8), Vector2i(3, 8)]},
		{"tiles": [Vector2i(8, 9), Vector2i(9, 9)], "wall": [Vector2i(7, 9), Vector2i(7, 8), Vector2i(8, 8), Vector2i(9, 8)]},
		{"tiles": [Vector2i(1, 1), Vector2i(1, 2)], "wall": [Vector2i(2, 1), Vector2i(2, 2), Vector2i(1, 3), Vector2i(2, 3)]},
		{"tiles": [Vector2i(9, 8), Vector2i(9, 9)], "wall": [Vector2i(8, 8), Vector2i(8, 9), Vector2i(8, 7), Vector2i(9, 7)]},
	]
	corners.shuffle()
	var pick: Dictionary = corners[0]
	for wp in pick["wall"]:
		grid[wp.y][wp.x] = "#"
	var vtiles: Array[Vector2i] = []
	for tp in pick["tiles"]:
		grid[tp.y][tp.x] = "."
		vtiles.append(tp)
	var pad: Vector2i = vtiles[rng.randi_range(0, vtiles.size() - 1)]
	return {"tiles": vtiles, "pad": pad}

static func _connect_components(grid: Array, blocked: Dictionary, vault_set: Dictionary) -> bool:
	for _iter in range(12):
		var walk: Array[Vector2i] = []
		for y in range(1, N - 1):
			for x in range(1, N - 1):
				var p := Vector2i(x, y)
				if grid[y][x] == "." and not blocked.has(p) and not vault_set.has(p):
					walk.append(p)
		if walk.is_empty(): return false
		var wset := {}
		for p in walk: wset[p] = true
		var comp := _bfs_dist(wset, walk[0])
		if comp.size() == walk.size():
			return true
		# Find a wall separating comp from walk\comp
		var bridged := false
		for y in range(1, N - 1):
			for x in range(1, N - 1):
				var p := Vector2i(x, y)
				if grid[y][x] != "#" or vault_set.has(p): continue
				# Never breach vault wall
				var adj_v := false
				for d in DIRS:
					if vault_set.has(p + d): adj_v = true
				if adj_v: continue
				var touches_a := false
				var touches_b := false
				for d in DIRS:
					var nb := p + d
					if comp.has(nb): touches_a = true
					elif wset.has(nb): touches_b = true
				if touches_a and touches_b:
					grid[y][x] = "."
					bridged = true
					break
			if bridged: break
		if not bridged:
			# Carve L-corridor between closest pair
			var other := Vector2i(-1, -1)
			for p in walk:
				if not comp.has(p):
					other = p
					break
			if other.x < 0: return false
			var cur := other
			var target: Vector2i = walk[0]
			var step_guard := 0
			while cur != target and step_guard < 30:
				step_guard += 1
				var nxt := cur
				if cur.x != target.x: nxt.x += signi(target.x - cur.x)
				else: nxt.y += signi(target.y - cur.y)
				if vault_set.has(nxt) or blocked.has(nxt):
					return false
				grid[nxt.y][nxt.x] = "."
				cur = nxt
	return false

# ==============================================================================
# GRAPH / POCKET / PLACEMENT HELPERS
# ==============================================================================

static func _extract_content(tmpl: Array) -> Dictionary:
	var counts := {}
	for y in range(N):
		var row: String = tmpl[y]
		for x in range(N):
			var ch := row[x]
			if ch == "#" or ch == ".": continue
			counts[ch] = int(counts.get(ch, 0)) + 1
	return counts

static func _fallback(f: int, extra_guarded := {}) -> Dictionary:
	var tmpl: Array = GameData.FLOOR_MAPS[f]
	var grid: Array = []
	var start := Vector2i(5, 9)
	for y in range(N):
		var row: Array = []
		for x in range(N):
			var ch: String = tmpl[y][x]
			if ch == "S":
				start = Vector2i(x, y)
				ch = "."
			elif ch == "D":
				start = Vector2i(x, y)
			row.append(ch)
		grid.append(row)
	if not extra_guarded.is_empty():
		# Carve a safe dead-end pocket fallback if ever reached
		var gi := str(extra_guarded["item"])
		var gm := str(extra_guarded["guard"])
		for y in range(1, N - 1):
			var placed := false
			for x in range(1, N - 2):
				if grid[y][x] == "." and grid[y][x + 1] == ".":
					grid[y][x] = gm
					grid[y][x + 1] = gi
					placed = true
					break
			if placed: break
	var large: Array = []
	for ent in GameData.LARGE_ENTITIES.get(f, []):
		var c: Dictionary = ent.duplicate(true)
		c["alive"] = true
		large.append(c)
	return {"grid": grid, "large": large, "start": start, "fallback": true, "style": -1}

static func _inner(p: Vector2i) -> bool:
	return p.x >= 1 and p.y >= 1 and p.x <= N - 2 and p.y <= N - 2

static func _rect_tiles(ent: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for yy in range(int(ent["y"]), int(ent["y"]) + int(ent["h"])):
		for xx in range(int(ent["x"]), int(ent["x"]) + int(ent["w"])):
			out.append(Vector2i(xx, yy))
	return out

static func _large_tiles(large: Array) -> Dictionary:
	var d := {}
	for ent in large:
		for t in _rect_tiles(ent):
			d[t] = true
	return d

static func _adjacent_to(set_d: Dictionary, p: Vector2i) -> bool:
	for d in DIRS:
		if set_d.has(p + d):
			return true
	return false

static func _touches(reach: Dictionary, p: Vector2i) -> bool:
	if reach.has(p):
		return true
	for d in DIRS:
		if reach.has(p + d):
			return true
	return false

static func _find_tile(grid: Array, target: String) -> Vector2i:
	for y in range(N):
		for x in range(N):
			if grid[y][x] == target:
				return Vector2i(x, y)
	return Vector2i(-1, -1)

static func _unused_in(arr: Array[Vector2i], used: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for p in arr:
		if not used.has(p):
			out.append(p)
	return out

static func _bfs_dist(walk_set: Dictionary, start: Vector2i) -> Dictionary:
	var dist := {start: 0}
	var q: Array[Vector2i] = [start]
	while not q.is_empty():
		var p: Vector2i = q.pop_front()
		for d in DIRS:
			var nb := p + d
			if walk_set.has(nb) and not dist.has(nb):
				dist[nb] = int(dist[p]) + 1
				q.append(nb)
	return dist

static func _is_connected_set(walk: Array[Vector2i]) -> bool:
	if walk.is_empty(): return false
	var wset := {}
	for p in walk: wset[p] = true
	return _bfs_dist(wset, walk[0]).size() == walk.size()

static func _non_cut_vertices(walk: Array[Vector2i], wset: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for p in walk:
		var seed_p := walk[0] if walk[0] != p else (walk[1] if walk.size() > 1 else Vector2i(-1, -1))
		if seed_p.x < 0: continue
		var seen := {seed_p: true}
		var q: Array[Vector2i] = [seed_p]
		while not q.is_empty():
			var c: Vector2i = q.pop_front()
			for d in DIRS:
				var nb := c + d
				if nb != p and wset.has(nb) and not seen.has(nb):
					seen[nb] = true
					q.append(nb)
		if seen.size() == walk.size() - 1:
			out.append(p)
	return out

static func _pick_safe_non_cut(main_walk: Array[Vector2i], main_set: Dictionary, used: Dictionary, blockers: Dictionary, start: Vector2i, rng: RandomNumberGenerator, prefer_center: bool, far_from := Vector2i(-1, -1), min_dist := 0) -> Vector2i:
	# Candidate p must not be in used/blockers, and after adding p to blockers,
	# all remaining unblocked tiles in main_walk must stay connected from start.
	var unblocked: Array[Vector2i] = []
	var ub_set := {}
	for p in main_walk:
		if not blockers.has(p) or p == start:
			unblocked.append(p)
			ub_set[p] = true
	var cands: Array[Vector2i] = []
	for p in main_walk:
		if used.has(p) or blockers.has(p): continue
		if far_from.x >= 0 and absi(p.x - far_from.x) + absi(p.y - far_from.y) < min_dist:
			continue
		# Check connectivity of ub_set \ {p} starting from start
		var seen := {start: true}
		var q: Array[Vector2i] = [start]
		while not q.is_empty():
			var c: Vector2i = q.pop_front()
			for d in DIRS:
				var nb := c + d
				if nb != p and ub_set.has(nb) and not seen.has(nb):
					seen[nb] = true
					q.append(nb)
		if seen.size() == unblocked.size() - 1:
			# Also verify every existing blocker (U, Q, K, etc.) still touches seen
			var ok := true
			for bk in used.keys():
				if bk != start and main_set.has(bk) and not _touches(seen, bk):
					ok = false
					break
			if ok:
				cands.append(p)
	if cands.is_empty():
		return Vector2i(-1, -1)
	if prefer_center:
		cands.sort_custom(func(a, b):
			var da := absi(a.x - 5) + absi(a.y - 5)
			var db := absi(b.x - 5) + absi(b.y - 5)
			return da < db
		)
		var top := mini(cands.size(), 5)
		return cands[rng.randi_range(0, top - 1)]
	return cands[rng.randi_range(0, cands.size() - 1)]

static func _find_best_pocket(grid: Array, start: Vector2i, main_walk: Array[Vector2i], blockers: Dictionary, used: Dictionary, gated_pockets: Dictionary, large: Array, rng: RandomNumberGenerator, min_sz: int, max_sz: int) -> Dictionary:
	# Find a tile e (not used/blocked/gated) whose blocking cuts off a pocket of size [min_sz, max_sz]
	# that contains NO essential targets (no used tiles, no large entity approaches).
	var ub_set := {}
	for p in main_walk:
		if not blockers.has(p) and not gated_pockets.has(p):
			ub_set[p] = true
	ub_set[start] = true

	var pockets: Array = []
	for e in main_walk:
		if used.has(e) or blockers.has(e) or gated_pockets.has(e):
			continue
		var seen := {start: true}
		var q: Array[Vector2i] = [start]
		while not q.is_empty():
			var c: Vector2i = q.pop_front()
			for d in DIRS:
				var nb := c + d
				if nb != e and ub_set.has(nb) and not seen.has(nb):
					seen[nb] = true
					q.append(nb)
		var cut: Array[Vector2i] = []
		var bad := false
		for p in ub_set.keys():
			if p == e or seen.has(p): continue
			if used.has(p):
				bad = true
				break
			cut.append(p)
		if bad or cut.size() < min_sz or cut.size() > max_sz:
			continue
		# Ensure all previously placed essentials (U, Q, K, P, etc.) & large entities stay touchable
		for u in used.keys():
			if u != start and not gated_pockets.has(u) and not blockers.has(u):
				continue
			if u != start and not gated_pockets.has(u):
				var ch: String = grid[u.y][u.x]
				if ch in ["U", "Q", "K", "P", "p"] and not _touches(seen, u):
					bad = true
					break
		if bad: continue
		for ent in large:
			var l_ok := false
			for t in _rect_tiles(ent):
				if _touches(seen, t):
					l_ok = true
					break
			if not l_ok:
				bad = true
				break
		if bad: continue
		pockets.append({"entrance": e, "tiles": cut})

	if pockets.is_empty():
		return {}
	pockets.shuffle()
	pockets.sort_custom(func(a, b):
		var sa: int = a["tiles"].size()
		var sb: int = b["tiles"].size()
		var ra := 0 if (sa >= 2 and sa <= 4) else (1 if sa == 1 else 2)
		var rb := 0 if (sb >= 2 and sb <= 4) else (1 if sb == 1 else 2)
		return ra < rb
	)
	var pick_range := mini(pockets.size(), 3)
	return pockets[rng.randi_range(0, pick_range - 1)]

static func _pick_safe_gate_tile(grid: Array, start: Vector2i, main_walk: Array[Vector2i], blockers: Dictionary, used: Dictionary, gated_pockets: Dictionary, large: Array, rng: RandomNumberGenerator) -> Vector2i:
	# Fallback when no ideal pocket exists: pick a non-blocking tile so the door never locks the mainline
	var ub_set := {}
	for p in main_walk:
		if not blockers.has(p) and not gated_pockets.has(p):
			ub_set[p] = true
	ub_set[start] = true

	var cands: Array[Vector2i] = []
	for e in main_walk:
		if used.has(e) or blockers.has(e) or gated_pockets.has(e):
			continue
		var seen := {start: true}
		var q: Array[Vector2i] = [start]
		while not q.is_empty():
			var c: Vector2i = q.pop_front()
			for d in DIRS:
				var nb := c + d
				if nb != e and ub_set.has(nb) and not seen.has(nb):
					seen[nb] = true
					q.append(nb)
		# Require zero cut-off of ub_set (pure non-cut) or cut-off containing no essentials
		var bad := false
		for u in used.keys():
			if u != start and not gated_pockets.has(u):
				var ch: String = grid[u.y][u.x]
				if ch in ["U", "Q", "K", "P", "p"] and not _touches(seen, u):
					bad = true
					break
		if bad: continue
		for ent in large:
			var l_ok := false
			for t in _rect_tiles(ent):
				if _touches(seen, t):
					l_ok = true
					break
			if not l_ok:
				bad = true
				break
		if not bad and seen.size() >= ub_set.size() - 2:
			cands.append(e)
	if cands.is_empty():
		return Vector2i(-1, -1)
	return cands[rng.randi_range(0, cands.size() - 1)]

static func _pick_safe_hazard_tile(grid: Array, start: Vector2i, main_walk: Array[Vector2i], blocked: Dictionary, used: Dictionary, large: Array, rng: RandomNumberGenerator) -> Vector2i:
	# Try placing hazard on an unused tile such that free mainline reachability stays intact
	var cands: Array[Vector2i] = []
	for p in main_walk:
		if not used.has(p):
			cands.append(p)
	cands.shuffle()
	for p in cands:
		grid[p.y][p.x] = "^"  # test as hazard
		var reach := _flood_reach(grid, start, blocked, false, false, false, false)
		grid[p.y][p.x] = "."
		if reach.size() < 4:
			continue
		var ok := true
		for y in range(1, N - 1):
			for x in range(1, N - 1):
				var ch: String = grid[y][x]
				if ch in ["U", "Q", "K", "O", "q", "y", "b", "r"]:
					if ch in KEY_CHARS:
						if not reach.has(Vector2i(x, y)):
							ok = false; break
					else:
						if not _touches(reach, Vector2i(x, y)):
							ok = false; break
			if not ok: break
		if ok:
			for ent in large:
				var l_ok := false
				for t in _rect_tiles(ent):
					if _touches(reach, t):
						l_ok = true; break
				if not l_ok:
					ok = false; break
		if ok:
			return p
	return Vector2i(-1, -1)

static func _deepest_in_set(tiles: Array, origin: Vector2i) -> Vector2i:
	var tset := {}
	for t in tiles: tset[t] = true
	var dist := {origin: 0}
	var q: Array[Vector2i] = [origin]
	var best: Vector2i = tiles[0]
	var bd := -1
	while not q.is_empty():
		var p: Vector2i = q.pop_front()
		for d in DIRS:
			var nb := p + d
			if tset.has(nb) and not dist.has(nb):
				dist[nb] = int(dist[p]) + 1
				if int(dist[nb]) > bd:
					bd = int(dist[nb])
					best = nb
				q.append(nb)
	return best

## Exact movement-semantics BFS:
## - Cannot step THROUGH '#', large entities, 'U', 'D', 'Q', 'K', 'P', 'p'.
## - If allow_warps is true, touching 'P' teleports player to 'p' (and vice versa),
##   allowing exploration of tiles adjacent to the destination pad!
static func _flood_reach(grid: Array, start: Vector2i, blocked: Dictionary, allow_doors: bool, allow_barriers: bool, allow_hazards: bool, allow_warps: bool) -> Dictionary:
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	var pos_P := _find_tile(grid, "P")
	var pos_p := _find_tile(grid, "p")
	var warped_P := false
	var warped_p := false

	while not q.is_empty():
		var p: Vector2i = q.pop_front()
		for d in DIRS:
			var nb := p + d
			if not _inner(nb) or blocked.has(nb):
				continue
			var ch: String = grid[nb.y][nb.x]
			if ch == "#":
				continue
			# Warp pads trigger teleportation on step (cannot walk through pad itself,
			# instead player lands on the partner pad and can walk out to its neighbors!)
			if allow_warps and ch == "P" and pos_p.x >= 0 and not warped_P:
				warped_P = true
				if not seen.has(pos_p):
					seen[pos_p] = true
					q.append(pos_p)
				continue
			if allow_warps and ch == "p" and pos_P.x >= 0 and not warped_p:
				warped_p = true
				if not seen.has(pos_P):
					seen[pos_P] = true
					q.append(pos_P)
				continue
			# Permanent non-passthrough tiles
			if ch == "U" or ch == "D" or ch in PERMANENT_NPCS or ch == "P" or ch == "p":
				continue
			if ch in COLOR_DOORS and not allow_doors:
				continue
			if ch == "=" and not allow_barriers:
				continue
			if ch in HAZARDS and not allow_hazards:
				continue
			if not seen.has(nb):
				seen[nb] = true
				q.append(nb)
	return seen
