extends SceneTree

const SPRITE_DIR := "res://assets/sprites/"
const PREVIEW_PATH := "res://assets/tiles_expansion_preview.png"

func _c(hex: String) -> Color:
	return Color(hex)

func _blend(a: Color, b: Color, t: float) -> Color:
	return a.lerp(b, clampf(t, 0.0, 1.0))

func _make_brick_wall(
	base_dark: Color,
	base_mid: Color,
	base_hi: Color,
	mortar: Color,
	accent: Color,
	accent_hi: Color,
	style: String
) -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(mortar)

	# 3 rows of staggered bricks: rows [1..6], [8..14], [16..22]
	var row_defs := [
		{"y0": 1, "y1": 6, "splits": [0, 11, 24]},
		{"y0": 8, "y1": 14, "splits": [0, 5, 17, 24]},
		{"y0": 16, "y1": 22, "splits": [0, 12, 24]},
	]

	for r_idx in range(row_defs.size()):
		var rd: Dictionary = row_defs[r_idx]
		var y0: int = rd["y0"]
		var y1: int = rd["y1"]
		var splits: Array = rd["splits"]
		for b_idx in range(splits.size() - 1):
			var x0: int = int(splits[b_idx]) + (1 if b_idx > 0 else 0)
			var x1: int = int(splits[b_idx + 1]) - 1
			if x1 < x0:
				continue
			for y in range(y0, y1 + 1):
				for x in range(x0, x1 + 1):
					var col := base_mid
					# Subtle per-brick & noise variation
					var h := ((x * 37 + y * 91 + r_idx * 17 + b_idx * 53) % 11)
					if y == y0:
						col = base_hi
					elif y == y1:
						col = base_dark
					elif x == x0:
						col = _blend(base_mid, base_hi, 0.35)
					elif x == x1:
						col = base_dark
					elif h <= 2:
						col = _blend(base_mid, base_dark, 0.35)
					elif h == 9:
						col = _blend(base_mid, base_hi, 0.25)
					img.set_pixel(x, y, col)

	# Top cap & bottom deep shadow for crisp 3D wall silhouette
	for x in range(24):
		img.set_pixel(x, 0, mortar)
		img.set_pixel(x, 23, mortar)
		if x % 6 != 0:
			img.set_pixel(x, 1, _blend(base_hi, accent, 0.22))

	# Theme-specific decorative details
	match style:
		"act1_deep":
			# Subtle cold stone rivets & dark stone depth cracks
			for pt in [Vector2i(4, 3), Vector2i(18, 4), Vector2i(10, 11), Vector2i(20, 19), Vector2i(6, 19)]:
				img.set_pixel(pt.x, pt.y, mortar)
			for pt in [Vector2i(2, 2), Vector2i(14, 2), Vector2i(8, 9), Vector2i(15, 17)]:
				img.set_pixel(pt.x, pt.y, accent)
		"moss":
			# Hanging emerald moss & vine flecks
			var vine_pts := [
				Vector2i(3, 1), Vector2i(3, 2), Vector2i(4, 2), Vector2i(4, 3), Vector2i(4, 4),
				Vector2i(15, 7), Vector2i(16, 7), Vector2i(16, 8), Vector2i(16, 9), Vector2i(17, 9),
				Vector2i(8, 15), Vector2i(9, 15), Vector2i(9, 16), Vector2i(10, 16),
				Vector2i(20, 14), Vector2i(20, 15), Vector2i(21, 15),
			]
			for pt in vine_pts:
				img.set_pixel(pt.x, pt.y, accent)
			for pt in [Vector2i(3, 2), Vector2i(16, 8), Vector2i(9, 15), Vector2i(20, 15)]:
				img.set_pixel(pt.x, pt.y, accent_hi)
		"frost":
			# Crystalline ice facets & glints
			var crystal_pts := [
				Vector2i(5, 3), Vector2i(6, 2), Vector2i(7, 3),
				Vector2i(17, 10), Vector2i(18, 9), Vector2i(19, 10), Vector2i(18, 11),
				Vector2i(9, 18), Vector2i(10, 17), Vector2i(11, 18),
			]
			for pt in crystal_pts:
				img.set_pixel(pt.x, pt.y, accent)
			for pt in [Vector2i(6, 2), Vector2i(18, 9), Vector2i(10, 17)]:
				img.set_pixel(pt.x, pt.y, accent_hi)
		"desert":
			# Golden temple frieze band across top & hieroglyph dots
			for x in range(1, 23):
				if x % 3 != 0:
					img.set_pixel(x, 2, accent)
				if x % 6 == 2:
					img.set_pixel(x, 2, accent_hi)
			for pt in [Vector2i(8, 11), Vector2i(9, 11), Vector2i(13, 11), Vector2i(14, 11), Vector2i(6, 19), Vector2i(17, 19)]:
				img.set_pixel(pt.x, pt.y, accent)
		"void":
			# Glowing arcane star-rune etched in center obsidian brick
			var rune_pts := [
				Vector2i(11, 9), Vector2i(11, 10), Vector2i(11, 11), Vector2i(11, 12), Vector2i(11, 13),
				Vector2i(9, 11), Vector2i(10, 11), Vector2i(12, 11), Vector2i(13, 11),
				Vector2i(4, 4), Vector2i(19, 19),
			]
			for pt in rune_pts:
				img.set_pixel(pt.x, pt.y, accent)
			for pt in [Vector2i(11, 11), Vector2i(4, 4), Vector2i(19, 19)]:
				img.set_pixel(pt.x, pt.y, accent_hi)

	return img

func _make_floor_tile(
	slab: Color,
	slab_hi: Color,
	slab_lo: Color,
	groove: Color,
	detail: Color,
	style: String
) -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(slab)

	# Outer recessed stone slab border (matching floor.png / floor_act2..4 aesthetic)
	for i in range(24):
		img.set_pixel(i, 1, groove)
		img.set_pixel(i, 22, groove)
		img.set_pixel(1, i, groove)
		img.set_pixel(22, i, groove)
	# Outer rim
	for i in range(24):
		img.set_pixel(i, 0, slab_lo)
		img.set_pixel(i, 23, slab_lo)
		img.set_pixel(0, i, slab_lo)
		img.set_pixel(23, i, slab_lo)
	# Subtle inner highlight on top/left edge
	for i in range(2, 22):
		img.set_pixel(i, 2, slab_hi)
		img.set_pixel(2, i, slab_hi)
		img.set_pixel(i, 21, slab_lo)
		img.set_pixel(21, i, slab_lo)

	# Soft surface speckle (low contrast, organic non-diagonal noise so entities always pop clearly)
	for y in range(3, 21):
		for x in range(3, 21):
			var h := (((x * 73) ^ (y * 151)) + (x * y * 13)) % 23
			if h == 0 or h == 7:
				img.set_pixel(x, y, slab_lo)
			elif h == 13:
				img.set_pixel(x, y, slab_hi)

	match style:
		"moss":
			# Subtle moss tufts in corners
			for pt in [Vector2i(3, 3), Vector2i(4, 3), Vector2i(3, 4), Vector2i(19, 19), Vector2i(20, 19), Vector2i(20, 18), Vector2i(18, 4)]:
				img.set_pixel(pt.x, pt.y, detail)
		"frost":
			# Fine diagonal ice sheen
			for d in range(5):
				img.set_pixel(5 + d, 5 + d, detail)
				img.set_pixel(14 + d, 13 + d, detail)
			for pt in [Vector2i(18, 5), Vector2i(6, 17)]:
				img.set_pixel(pt.x, pt.y, detail)
		"desert":
			# Sandstone tile inner square motif
			for i in range(6, 18):
				if i % 2 == 0:
					img.set_pixel(i, 6, detail)
					img.set_pixel(i, 17, detail)
					img.set_pixel(6, i, detail)
					img.set_pixel(17, i, detail)
		"void":
			# Faint cosmic stardust specks
			for pt in [Vector2i(5, 6), Vector2i(17, 5), Vector2i(11, 11), Vector2i(12, 12), Vector2i(6, 18), Vector2i(18, 16)]:
				img.set_pixel(pt.x, pt.y, detail)

	return img

func _save_sprite(name: String, img: Image) -> void:
	var path := ProjectSettings.globalize_path(SPRITE_DIR + name + ".png")
	var err := img.save_png(path)
	if err != OK:
		push_error("Failed to save %s: err=%d" % [path, err])
	else:
		print("[OK] Saved %s.png (24x24)" % name)

func _build_preview() -> void:
	# Render 8 acts (Act 1..8), each as a 3x3 mini-room (walls around floor) at 3x zoom
	var tile_zoom := 3
	var tpx := 24 * tile_zoom # 72px per tile
	var room_px := tpx * 3    # 216px per act room
	var pad := 16
	var cols := 4
	var rows := 2
	var cw := pad + cols * (room_px + pad)
	var ch := pad + rows * (room_px + pad)
	var canvas := Image.create_empty(cw, ch, false, Image.FORMAT_RGBA8)
	canvas.fill(_c("#0b0f1a"))

	var acts := [
		["floor", "wall"],
		["floor_act2", "wall_act2"],
		["floor_act3", "wall_act3"],
		["floor_act4", "wall_act4"],
		["floor_act5", "wall_act5"],
		["floor_act6", "wall_act6"],
		["floor_act7", "wall_act7"],
		["floor_act8", "wall_act8"],
	]

	for idx in range(acts.size()):
		var fl := Image.load_from_file(ProjectSettings.globalize_path(SPRITE_DIR + acts[idx][0] + ".png"))
		var wl := Image.load_from_file(ProjectSettings.globalize_path(SPRITE_DIR + acts[idx][1] + ".png"))
		if fl == null or wl == null:
			continue
		fl.resize(tpx, tpx, Image.INTERPOLATE_NEAREST)
		wl.resize(tpx, tpx, Image.INTERPOLATE_NEAREST)
		var ox := pad + (idx % cols) * (room_px + pad)
		var oy := pad + (idx / cols) * (room_px + pad)
		# Pattern: wall border on top/left/bottom-left, floor in center & corridors
		var pat := [
			[1, 1, 1],
			[1, 0, 0],
			[1, 0, 1],
		]
		for gy in range(3):
			for gx in range(3):
				var src := wl if pat[gy][gx] == 1 else fl
				canvas.blit_rect(src, Rect2i(0, 0, tpx, tpx), Vector2i(ox + gx * tpx, oy + gy * tpx))

	canvas.save_png(ProjectSettings.globalize_path(PREVIEW_PATH))
	print("[OK] Saved tile preview -> %s" % PREVIEW_PATH)

func _init() -> void:
	# 1. Deepen Act 1 (1-5F) wall so it stands out sharply from floor.png
	var wall_act1 := _make_brick_wall(
		_c("#0d1422"), # base_dark
		_c("#141e33"), # base_mid (much darker than floor.png's ~#2c3a4c)
		_c("#223252"), # base_hi (subtle crisp edge)
		_c("#060912"), # mortar
		_c("#2c4268"), # accent
		_c("#3b5a8c"), # accent_hi
		"act1_deep"
	)
	_save_sprite("wall", wall_act1)

	# 2. Act 5: Emerald Ancient Ruins (翡翠古林)
	_save_sprite("floor_act5", _make_floor_tile(
		_c("#374b44"), _c("#445d54"), _c("#2b3c36"), _c("#1e2b27"), _c("#4c7a5c"), "moss"
	))
	_save_sprite("wall_act5", _make_brick_wall(
		_c("#0e1d17"), _c("#152a21"), _c("#214032"), _c("#060e0b"), _c("#2d6a4f"), _c("#52b788"), "moss"
	))

	# 3. Act 6: Frost Star Sanctum (冰霜星殿)
	_save_sprite("floor_act6", _make_floor_tile(
		_c("#435d78"), _c("#557596"), _c("#364c63"), _c("#26374a"), _c("#7aa3cc"), "frost"
	))
	_save_sprite("wall_act6", _make_brick_wall(
		_c("#0c182b"), _c("#132540"), _c("#1e3b63"), _c("#050b14"), _c("#38bdf8"), _c("#bae6fd"), "frost"
	))

	# 4. Act 7: Eclipse Sand Temple (日蚀金沙)
	_save_sprite("floor_act7", _make_floor_tile(
		_c("#5e4f3d"), _c("#705f4a"), _c("#4d4031"), _c("#362c21"), _c("#826e53"), "desert"
	))
	_save_sprite("wall_act7", _make_brick_wall(
		_c("#1d140e"), _c("#2b1e15"), _c("#3f2c1f"), _c("#0e0906"), _c("#a1792f"), _c("#e5c158"), "desert"
	))

	# 5. Act 8: Cosmic Void Citadel (星穹虚空)
	_save_sprite("floor_act8", _make_floor_tile(
		_c("#3f3a54"), _c("#4f4969"), _c("#322e45"), _c("#211e2e"), _c("#7c72a6"), "void"
	))
	_save_sprite("wall_act8", _make_brick_wall(
		_c("#0e0a1a"), _c("#171129"), _c("#261c42"), _c("#06040d"), _c("#7c3aed"), _c("#d8b4fe"), "void"
	))

	_build_preview()
	quit(0)
