extends SceneTree

const SPRITE_DIR := "res://assets/sprites/"
const PREVIEW_PATH := "res://assets/icons_expansion_preview.png"

const OUTLINE := Color("#0c1020")

func _c(hex: String) -> Color:
	return Color(hex)

func _px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and x < 24 and y >= 0 and y < 24:
		img.set_pixel(x, y, col)

func _rect(img: Image, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			_px(img, x, y, col)

func _line(img: Image, x0: int, y0: int, x1: int, y1: int, col: Color) -> void:
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	var x := x0
	var y := y0
	while true:
		_px(img, x, y, col)
		if x == x1 and y == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy

func _circle(img: Image, cx: float, cy: float, r: float, col: Color) -> void:
	for y in range(24):
		for x in range(24):
			var dx := float(x) + 0.5 - cx
			var dy := float(y) + 0.5 - cy
			if dx * dx + dy * dy <= r * r:
				img.set_pixel(x, y, col)

func _add_outline(img: Image, col: Color = OUTLINE) -> void:
	var copy := img.duplicate() as Image
	for y in range(24):
		for x in range(24):
			if copy.get_pixel(x, y).a > 0.5:
				continue
			var adj := false
			for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and nx < 24 and ny >= 0 and ny < 24 and copy.get_pixel(nx, ny).a > 0.5:
					adj = true
					break
			if adj:
				img.set_pixel(x, y, col)

func _make_hex_base(tier: String) -> Image:
	# Copy the authentic hexagon frame directly from existing tier icons so frames match 100%!
	var ref_name := "hex_claw" if tier == "silver" else ("hex_collector" if tier == "gold" else "hex_infinity_surge")
	var base := Image.load_from_file(ProjectSettings.globalize_path(SPRITE_DIR + ref_name + ".png"))
	if base == null:
		base = Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	var bg_col := _c("#0e1526") if tier == "silver" else (_c("#1f170c") if tier == "gold" else _c("#171029"))
	# Clear the interior hexagon cavity cleanly while keeping the outer 3px metallic rim untouched
	for y in range(5, 20):
		for x in range(5, 19):
			if y == 5 or y == 18:
				if x >= 9 and x <= 14:
					base.set_pixel(x, y, bg_col)
			elif y == 6 or y == 17:
				if x >= 7 and x <= 16:
					base.set_pixel(x, y, bg_col)
			elif y == 7 or y == 16:
				if x >= 6 and x <= 17:
					base.set_pixel(x, y, bg_col)
			elif y >= 8 and y <= 15:
				base.set_pixel(x, y, bg_col)
	return base

func _draw_hex_iron_wall() -> Image:
	var img := _make_hex_base("silver")
	# Steel kite shield in center
	_rect(img, 7, 7, 10, 6, _c("#94a3b8"))
	_rect(img, 8, 13, 8, 2, _c("#64748b"))
	_rect(img, 9, 15, 6, 2, _c("#475569"))
	_rect(img, 11, 17, 2, 1, _c("#334155"))
	# Highlight left & cross band
	_rect(img, 8, 8, 4, 5, _c("#e2e8f0"))
	_rect(img, 11, 7, 2, 10, _c("#38bdf8"))
	_rect(img, 7, 10, 10, 2, _c("#38bdf8"))
	_px(img, 11, 10, _c("#ffffff"))
	_px(img, 12, 10, _c("#bae6fd"))
	return img

func _draw_hex_lucky_dice() -> Image:
	var img := _make_hex_base("silver")
	# Crisp white-ivory die with red/gold pips
	_rect(img, 7, 7, 10, 10, _c("#f8fafc"))
	_rect(img, 7, 15, 10, 2, _c("#cbd5e1"))
	_rect(img, 15, 7, 2, 10, _c("#cbd5e1"))
	# Corner bevels
	_px(img, 7, 7, _c("#0e1526"))
	_px(img, 16, 7, _c("#0e1526"))
	_px(img, 7, 16, _c("#0e1526"))
	_px(img, 16, 16, _c("#0e1526"))
	# 5 pips (red center, dark blue corners)
	_rect(img, 9, 9, 2, 2, _c("#1e293b"))
	_rect(img, 13, 9, 2, 2, _c("#1e293b"))
	_rect(img, 9, 13, 2, 2, _c("#1e293b"))
	_rect(img, 13, 13, 2, 2, _c("#1e293b"))
	_rect(img, 11, 11, 2, 2, _c("#ef4444"))
	return img

func _draw_hex_key_hoarder() -> Image:
	var img := _make_hex_base("silver")
	# Three keys fanned: yellow (left), blue (center), red (right)
	# Yellow key
	_rect(img, 6, 8, 3, 3, _c("#fde047"))
	_px(img, 7, 9, _c("#0e1526"))
	_rect(img, 7, 11, 1, 5, _c("#eab308"))
	_px(img, 8, 14, _c("#fde047"))
	# Blue key (tall center)
	_rect(img, 10, 7, 4, 3, _c("#38bdf8"))
	_rect(img, 11, 8, 2, 1, _c("#0e1526"))
	_rect(img, 11, 10, 2, 7, _c("#0284c7"))
	_px(img, 13, 14, _c("#7dd3fc"))
	_px(img, 13, 16, _c("#7dd3fc"))
	# Red key
	_rect(img, 15, 8, 3, 3, _c("#f87171"))
	_px(img, 16, 9, _c("#0e1526"))
	_rect(img, 16, 11, 1, 5, _c("#dc2626"))
	_px(img, 15, 14, _c("#fca5a5"))
	return img

func _draw_hex_shield_bash() -> Image:
	var img := _make_hex_base("gold")
	# Spiked golden shield + cyan shockwave arcs
	_rect(img, 8, 8, 8, 7, _c("#f59e0b"))
	_rect(img, 9, 9, 6, 5, _c("#fde047"))
	_rect(img, 9, 15, 6, 2, _c("#b45309"))
	_rect(img, 11, 11, 2, 2, _c("#ffffff"))
	# Shockwave sparks on sides
	_line(img, 6, 9, 6, 14, _c("#38bdf8"))
	_line(img, 17, 9, 17, 14, _c("#38bdf8"))
	_px(img, 7, 8, _c("#bae6fd"))
	_px(img, 16, 8, _c("#bae6fd"))
	return img

func _draw_hex_gold_power() -> Image:
	var img := _make_hex_base("gold")
	# Gleaming golden coin forged into an upward sword blade
	_circle(img, 12.0, 14.0, 3.6, _c("#f59e0b"))
	_circle(img, 12.0, 14.0, 2.2, _c("#fef08a"))
	_rect(img, 11, 6, 2, 8, _c("#ffffff"))
	_line(img, 10, 8, 10, 12, _c("#fde047"))
	_line(img, 13, 8, 13, 12, _c("#f59e0b"))
	_rect(img, 8, 12, 8, 2, _c("#d97706"))
	return img

func _draw_hex_sunder_blade() -> Image:
	var img := _make_hex_base("gold")
	# Cleaved armor plate with diagonal glowing orange-white slash
	_rect(img, 7, 8, 4, 8, _c("#64748b"))
	_rect(img, 13, 8, 4, 8, _c("#475569"))
	_line(img, 7, 16, 16, 7, _c("#fb923c"))
	_line(img, 8, 16, 17, 7, _c("#fef08a"))
	_line(img, 9, 15, 16, 8, _c("#ffffff"))
	return img

func _draw_hex_battle_frenzy() -> Image:
	var img := _make_hex_base("gold")
	# Blazing crimson-gold flame aura around crossed axes/blades
	_circle(img, 12.0, 13.0, 4.5, _c("#dc2626"))
	_circle(img, 12.0, 12.0, 3.2, _c("#f97316"))
	_circle(img, 12.0, 11.0, 1.8, _c("#fef08a"))
	_line(img, 7, 7, 16, 16, _c("#f8fafc"))
	_line(img, 16, 7, 7, 16, _c("#fde047"))
	return img

func _draw_hex_prism_bastion() -> Image:
	var img := _make_hex_base("prismatic")
	# Radiant prismatic fortress shield with 4-color Gemini star core
	_rect(img, 7, 7, 10, 7, _c("#e2e8f0"))
	_rect(img, 8, 14, 8, 2, _c("#c084fc"))
	_rect(img, 10, 16, 4, 2, _c("#818cf8"))
	_rect(img, 8, 8, 8, 5, _c("#1e1b4b"))
	# 4-color star emblem
	_rect(img, 11, 8, 2, 2, _c("#60a5fa")) # top blue
	_rect(img, 11, 12, 2, 2, _c("#4ade80")) # bottom green
	_rect(img, 9, 10, 2, 2, _c("#f87171")) # left red
	_rect(img, 13, 10, 2, 2, _c("#facc15")) # right yellow
	_rect(img, 11, 10, 2, 2, _c("#ffffff"))
	return img

func _draw_hex_phantom_barrage() -> Image:
	var img := _make_hex_base("prismatic")
	# Triple parallel neon phantom slashes
	_line(img, 6, 11, 13, 6, _c("#38bdf8"))
	_line(img, 7, 11, 14, 6, _c("#e0f2fe"))
	_line(img, 7, 15, 16, 7, _c("#e879f9"))
	_line(img, 8, 15, 17, 7, _c("#ffffff"))
	_line(img, 10, 17, 17, 11, _c("#facc15"))
	_line(img, 11, 17, 18, 11, _c("#fef9c3"))
	return img

func _draw_hex_star_reaper() -> Image:
	var img := _make_hex_base("prismatic")
	# Crescent cosmic scythe
	_line(img, 8, 17, 15, 7, _c("#a855f7"))
	_line(img, 9, 17, 16, 7, _c("#e9d5ff"))
	# Curved scythe blade
	_rect(img, 8, 7, 7, 2, _c("#f472b6"))
	_rect(img, 7, 8, 4, 2, _c("#fbcfe8"))
	_rect(img, 6, 10, 2, 2, _c("#ffffff"))
	_px(img, 15, 7, _c("#facc15"))
	return img

# === 10 NEW RELICS (24x24 independent pixel silhouettes with crisp 1px dark outline) ===

func _draw_rel_star_lantern() -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	# Top ring & cap
	_rect(img, 10, 3, 4, 2, _c("#d97706"))
	_rect(img, 8, 5, 8, 2, _c("#f59e0b"))
	# Glowing glass body
	_rect(img, 7, 7, 10, 11, _c("#fef08a"))
	_rect(img, 9, 9, 6, 7, _c("#ffffff"))
	# Lantern vertical brass bars
	_rect(img, 7, 7, 2, 11, _c("#b45309"))
	_rect(img, 15, 7, 2, 11, _c("#b45309"))
	# Star flame inside
	_rect(img, 11, 10, 2, 5, _c("#38bdf8"))
	_rect(img, 10, 12, 4, 1, _c("#38bdf8"))
	_px(img, 11, 12, _c("#ffffff"))
	# Base
	_rect(img, 7, 18, 10, 2, _c("#d97706"))
	_rect(img, 9, 20, 6, 1, _c("#92400e"))
	_add_outline(img)
	return img

func _draw_rel_obsidian_fang() -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	# Curved sharp obsidian fang with glowing purple vein
	var pts := [
		[7, 4, 6], [7, 5, 7], [8, 6, 7], [8, 7, 7], [9, 8, 7],
		[9, 9, 6], [10, 10, 6], [10, 11, 6], [11, 12, 5], [11, 13, 5],
		[12, 14, 5], [12, 15, 4], [13, 16, 4], [14, 17, 3], [15, 18, 2], [16, 19, 1],
	]
	for p in pts:
		var x0: int = p[0]
		var y: int = p[1]
		var w: int = p[2]
		_rect(img, x0, y, w, 1, _c("#2e1065"))
		_px(img, x0, y, _c("#6b21a8"))
		if w >= 3:
			_px(img, x0 + 1, y, _c("#a855f7"))
	# Bright violet energy crack
	_line(img, 10, 7, 13, 14, _c("#e879f9"))
	_px(img, 11, 9, _c("#ffffff"))
	_add_outline(img)
	return img

func _draw_rel_amber_heart() -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	# Warm glowing amber heart
	_circle(img, 8.5, 9.5, 4.2, _c("#f59e0b"))
	_circle(img, 15.5, 9.5, 4.2, _c("#f59e0b"))
	for i in range(9):
		_rect(img, 5 + i, 12 + i, 14 - i * 2, 1, _c("#d97706"))
	# Inner bright honey glow
	_circle(img, 9.0, 9.5, 2.5, _c("#fbbf24"))
	_circle(img, 15.0, 9.5, 2.5, _c("#fbbf24"))
	_rect(img, 9, 11, 6, 4, _c("#fbbf24"))
	# Specular highlight
	_rect(img, 7, 8, 2, 2, _c("#fef9c3"))
	_px(img, 7, 8, _c("#ffffff"))
	_add_outline(img)
	return img

func _draw_rel_lucky_clover() -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	# Four lush emerald leaves
	_circle(img, 12.0, 7.0, 3.6, _c("#22c55e"))
	_circle(img, 12.0, 15.0, 3.6, _c("#16a34a"))
	_circle(img, 7.5, 11.0, 3.6, _c("#22c55e"))
	_circle(img, 16.5, 11.0, 3.6, _c("#16a34a"))
	# Leaf highlights
	_rect(img, 11, 5, 2, 2, _c("#86efac"))
	_rect(img, 6, 10, 2, 2, _c("#86efac"))
	# Golden star center
	_rect(img, 11, 10, 2, 2, _c("#fde047"))
	# Curved stem
	_line(img, 12, 17, 10, 21, _c("#15803d"))
	_line(img, 13, 17, 11, 21, _c("#22c55e"))
	_add_outline(img)
	return img

func _draw_rel_frost_mirror() -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	# Ornate octagonal ice-silver frame
	_circle(img, 12.0, 10.5, 7.0, _c("#94a3b8"))
	_circle(img, 12.0, 10.5, 5.5, _c("#0284c7"))
	_circle(img, 12.0, 10.5, 4.5, _c("#38bdf8"))
	# Diagonal glass sheen
	_line(img, 9, 8, 12, 11, _c("#e0f2fe"))
	_line(img, 10, 7, 14, 11, _c("#ffffff"))
	_line(img, 11, 13, 14, 10, _c("#bae6fd"))
	# Mirror handle
	_rect(img, 10, 17, 4, 4, _c("#64748b"))
	_rect(img, 11, 17, 2, 4, _c("#cbd5e1"))
	_add_outline(img)
	return img

func _draw_rel_crimson_chalice() -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	# Crimson wine brimming at top
	_rect(img, 7, 5, 10, 3, _c("#ef4444"))
	_rect(img, 9, 5, 5, 1, _c("#fca5a5"))
	# Golden goblet cup
	_rect(img, 6, 7, 12, 5, _c("#f59e0b"))
	_rect(img, 8, 12, 8, 2, _c("#d97706"))
	_rect(img, 7, 8, 3, 4, _c("#fde047"))
	# Ruby gem on cup
	_rect(img, 11, 9, 2, 2, _c("#dc2626"))
	# Stem & base
	_rect(img, 11, 14, 2, 4, _c("#d97706"))
	_rect(img, 8, 18, 8, 2, _c("#f59e0b"))
	_rect(img, 9, 18, 4, 1, _c("#fef08a"))
	_add_outline(img)
	return img

func _draw_rel_hourglass() -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	# Top & bottom brass plates
	_rect(img, 6, 4, 12, 2, _c("#d97706"))
	_rect(img, 6, 18, 12, 2, _c("#d97706"))
	_rect(img, 7, 4, 8, 1, _c("#fde047"))
	# Glass bulbs
	_rect(img, 7, 6, 10, 3, _c("#bae6fd"))
	_rect(img, 9, 9, 6, 2, _c("#7dd3fc"))
	_rect(img, 11, 11, 2, 2, _c("#e0f2fe"))
	_rect(img, 9, 13, 6, 2, _c("#7dd3fc"))
	_rect(img, 7, 15, 10, 3, _c("#bae6fd"))
	# Golden star-sand
	_rect(img, 8, 7, 8, 2, _c("#facc15"))
	_rect(img, 10, 9, 4, 1, _c("#eab308"))
	_px(img, 11, 12, _c("#fef08a"))
	_rect(img, 9, 16, 6, 2, _c("#facc15"))
	_rect(img, 10, 15, 4, 1, _c("#fef08a"))
	_add_outline(img)
	return img

func _draw_rel_ancient_coin() -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	_circle(img, 12.0, 12.0, 7.5, _c("#d97706"))
	_circle(img, 12.0, 12.0, 6.2, _c("#facc15"))
	_circle(img, 12.0, 12.0, 4.8, _c("#eab308"))
	# Embossed 4-point star in center
	_rect(img, 11, 8, 2, 8, _c("#fef08a"))
	_rect(img, 8, 11, 8, 2, _c("#fef08a"))
	_rect(img, 11, 11, 2, 2, _c("#ffffff"))
	# Top-left rim gleam
	_rect(img, 8, 6, 3, 1, _c("#ffffff"))
	_add_outline(img)
	return img

func _draw_rel_dragon_tooth() -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	# Jade-white dragon fang wrapped with emerald collar at root
	_rect(img, 8, 4, 7, 3, _c("#10b981"))
	_rect(img, 9, 5, 5, 1, _c("#6ee7b7"))
	var pts := [
		[8, 7, 7], [8, 8, 7], [9, 9, 6], [9, 10, 6], [10, 11, 5],
		[10, 12, 5], [11, 13, 4], [11, 14, 4], [12, 15, 3],
		[12, 16, 3], [13, 17, 2], [14, 18, 2], [15, 19, 1],
	]
	for p in pts:
		var x0: int = p[0]
		var y: int = p[1]
		var w: int = p[2]
		_rect(img, x0, y, w, 1, _c("#d1fae5"))
		_px(img, x0, y, _c("#ffffff"))
		if w >= 2:
			_px(img, x0 + w - 1, y, _c("#34d399"))
	_add_outline(img)
	return img

func _draw_rel_void_crystal() -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	# Main tall violet crystal shard
	for y in range(4, 20):
		var half := 1 if (y < 6 or y > 17) else (2 if (y < 8 or y > 15) else 3)
		_rect(img, 12 - half, y, half * 2, 1, _c("#7c3aed"))
		_rect(img, 12 - half, y, half, 1, _c("#c084fc"))
	# Side crystal shards
	_rect(img, 6, 11, 3, 6, _c("#9333ea"))
	_px(img, 7, 10, _c("#d8b4fe"))
	_rect(img, 15, 10, 3, 7, _c("#6d28d9"))
	_px(img, 16, 9, _c("#c084fc"))
	# Core star gleam
	_rect(img, 11, 9, 2, 4, _c("#ffffff"))
	_px(img, 10, 11, _c("#f5d0fe"))
	_px(img, 13, 11, _c("#f5d0fe"))
	_add_outline(img)
	return img

func _save(name: String, img: Image) -> void:
	var path := ProjectSettings.globalize_path(SPRITE_DIR + name + ".png")
	var err := img.save_png(path)
	if err != OK:
		push_error("Failed to save %s: %d" % [name, err])
	else:
		print("[OK] Saved %s.png (24x24)" % name)

func _build_preview(names: Array[String]) -> void:
	var scale := 4
	var cell := 24 * scale + 12 # 108px
	var cols := 5
	var rows := 4
	var pad := 14
	var cw := pad + cols * (cell + pad)
	var ch := pad + rows * (cell + pad)
	var canvas := Image.create_empty(cw, ch, false, Image.FORMAT_RGBA8)
	canvas.fill(_c("#141926"))

	for i in range(names.size()):
		var im := Image.load_from_file(ProjectSettings.globalize_path(SPRITE_DIR + names[i] + ".png"))
		if im == null:
			continue
		im.resize(24 * scale, 24 * scale, Image.INTERPOLATE_NEAREST)
		var ox := pad + (i % cols) * (cell + pad)
		var oy := pad + (i / cols) * (cell + pad)
		# Card background
		for y in range(oy, oy + cell):
			for x in range(ox, ox + cell):
				var is_b := (x == ox or y == oy or x == ox + cell - 1 or y == oy + cell - 1)
				canvas.set_pixel(x, y, _c("#475569") if is_b else _c("#1e263b"))
		canvas.blend_rect(im, Rect2i(0, 0, 24 * scale, 24 * scale), Vector2i(ox + 6, oy + 6))

	canvas.save_png(ProjectSettings.globalize_path(PREVIEW_PATH))
	print("[OK] Saved icons preview -> %s" % PREVIEW_PATH)

func _init() -> void:
	var hex_icons := {
		"hex_iron_wall": _draw_hex_iron_wall(),
		"hex_lucky_dice": _draw_hex_lucky_dice(),
		"hex_key_hoarder": _draw_hex_key_hoarder(),
		"hex_shield_bash": _draw_hex_shield_bash(),
		"hex_gold_power": _draw_hex_gold_power(),
		"hex_sunder_blade": _draw_hex_sunder_blade(),
		"hex_battle_frenzy": _draw_hex_battle_frenzy(),
		"hex_prism_bastion": _draw_hex_prism_bastion(),
		"hex_phantom_barrage": _draw_hex_phantom_barrage(),
		"hex_star_reaper": _draw_hex_star_reaper(),
	}
	var rel_icons := {
		"rel_star_lantern": _draw_rel_star_lantern(),
		"rel_obsidian_fang": _draw_rel_obsidian_fang(),
		"rel_amber_heart": _draw_rel_amber_heart(),
		"rel_lucky_clover": _draw_rel_lucky_clover(),
		"rel_frost_mirror": _draw_rel_frost_mirror(),
		"rel_crimson_chalice": _draw_rel_crimson_chalice(),
		"rel_hourglass": _draw_rel_hourglass(),
		"rel_ancient_coin": _draw_rel_ancient_coin(),
		"rel_dragon_tooth": _draw_rel_dragon_tooth(),
		"rel_void_crystal": _draw_rel_void_crystal(),
	}

	var all_names: Array[String] = []
	for k in hex_icons.keys():
		_save(k, hex_icons[k])
		all_names.append(k)
	for k in rel_icons.keys():
		_save(k, rel_icons[k])
		all_names.append(k)

	_build_preview(all_names)
	quit(0)
