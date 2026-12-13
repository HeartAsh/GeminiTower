extends SceneTree

# Integrates 24x24 AI Girls pack sprites (with crisp 1px idle breath frame _1)
# and generates 24x24 pixel-art icons for:
#   - rel_google_pigeon (Google 4-color G icon)
#   - rel_steel_bowl (Stainless steel rice bowl)

const PACK_DIR := "res://assets/references/ai_generated/ai_girls_pixel_pack/24x24/"
const OUT_DIR := "res://assets/sprites/"

const SPRITE_MAP := {
	"kimi_24.png": "npc_kimi",
	"glm_24.png": "npc_glm",
	"qwen_24.png": "npc_qwen",
	"claude_24.png": "npc_claude",
	"gemini_24.png": "hero_human",
	"deepseek_24.png": "npc_deepseek_human",
	"gpt_24.png": "npc_gpt_human",
	"grok_24.png": "npc_grok_unarmed",
}

func _make_breath_frame(src: Image) -> Image:
	var w := src.get_width()
	var h := src.get_height()
	var dst := Image.create(w, h, false, Image.FORMAT_RGBA8)
	dst.fill(Color(0, 0, 0, 0))

	# Find bottom-most opaque row (feet)
	var bottom_y := h - 1
	var found := false
	for y in range(h - 1, -1, -1):
		for x in range(w):
			if src.get_pixel(x, y).a > 0.1:
				bottom_y = y
				found = true
				break
		if found:
			break

	# Keep bottom 3 rows anchored as feet; shift torso/head down by 1px for classic pixel idle bob
	var anchor_start := maxi(0, bottom_y - 2)
	for y in range(h):
		for x in range(w):
			var c := src.get_pixel(x, y)
			if c.a <= 0.01:
				continue
			if y >= anchor_start:
				dst.set_pixel(x, y, c)
			else:
				var ny := mini(anchor_start, y + 1)
				if ny < anchor_start or dst.get_pixel(x, ny).a <= 0.01:
					dst.set_pixel(x, ny, c)
	return dst

func _draw_google_pigeon_icon() -> Image:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var cx := 11.5
	var cy := 11.5
	var col_red := Color("#ea4335")
	var col_yellow := Color("#fbbc05")
	var col_green := Color("#34a853")
	var col_blue := Color("#4285f4")
	var col_outline := Color("#111827")
	var col_bg := Color("#f8fafc")

	# Circular white badge background with dark pixel outline so Google G pops on dark HUD
	for y in range(24):
		for x in range(24):
			var dx := float(x) - cx
			var dy := float(y) - cy
			var r := sqrt(dx * dx + dy * dy)
			if r <= 10.6 and r > 9.6:
				img.set_pixel(x, y, col_outline)
			elif r <= 9.6:
				img.set_pixel(x, y, col_bg)

	# Draw crisp 4-color Google 'G' ring inside badge (radius 4.6..8.2)
	for y in range(24):
		for x in range(24):
			var dx := float(x) - cx
			var dy := float(y) - cy
			var r := sqrt(dx * dx + dy * dy)
			var ang := rad_to_deg(atan2(dy, dx)) # -180..180, 0=right, -90=top, 90=bottom
			if r >= 4.4 and r <= 8.2:
				# Gap on upper-right for 'G' opening (-42 deg to -4 deg)
				if ang > -42.0 and ang < -4.0:
					continue
				if ang >= -142.0 and ang <= -42.0:
					img.set_pixel(x, y, col_red)
				elif ang > -180.0 and ang < -142.0 or ang >= 142.0:
					img.set_pixel(x, y, col_yellow)
				elif ang >= 38.0 and ang < 142.0:
					img.set_pixel(x, y, col_green)
				else:
					img.set_pixel(x, y, col_blue)

	# Horizontal blue bar of 'G'
	for y in range(11, 14):
		for x in range(12, 20):
			var dx := float(x) - cx
			var dy := float(y) - cy
			if sqrt(dx * dx + dy * dy) <= 8.2:
				img.set_pixel(x, y, col_blue)

	# Subtle glossy pixel highlight on top-left of badge
	img.set_pixel(6, 5, Color("#ffffff"))
	img.set_pixel(5, 6, Color("#ffffff"))
	return img

func _draw_steel_bowl_icon() -> Image:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var outline := Color("#1e293b")
	var steel_dark := Color("#64748b")
	var steel_mid := Color("#94a3b8")
	var steel_light := Color("#cbd5e1")
	var steel_hi := Color("#f8fafc")
	var inner_dark := Color("#475569")
	var inner_mid := Color("#64748b")
	var steam := Color(0.95, 0.98, 1.0, 0.85)

	# Bowl body (curved trapezoid / hemisphere y=9..19)
	for y in range(9, 20):
		var t := float(y - 9) / 10.0
		var half_w := int(round(lerpf(9.5, 5.5, t * t)))
		var x0 := 12 - half_w
		var x1 := 11 + half_w
		for x in range(x0, x1 + 1):
			if x == x0 or x == x1 or y == 19:
				img.set_pixel(x, y, outline)
			else:
				# Metallic cylindrical shading across X
				var nx := float(x - x0) / maxf(1.0, float(x1 - x0))
				var col := steel_mid
				if nx < 0.18:
					col = steel_dark
				elif nx < 0.36:
					col = steel_hi
				elif nx < 0.55:
					col = steel_light
				elif nx < 0.80:
					col = steel_mid
				else:
					col = steel_dark
				if y == 18:
					col = steel_dark
				img.set_pixel(x, y, col)

	# Bowl foot ring (y=20)
	for x in range(7, 17):
		img.set_pixel(x, 20, outline)
	for x in range(8, 16):
		img.set_pixel(x, 19, steel_dark)

	# Rolled metallic rim (ellipse centered at 11.5, 9.0, rx=10, ry=2.6)
	for y in range(6, 13):
		for x in range(1, 23):
			var dx := (float(x) - 11.5) / 10.0
			var dy := (float(y) - 9.0) / 2.6
			var d := dx * dx + dy * dy
			if d <= 1.18 and d > 0.88:
				img.set_pixel(x, y, outline)
			elif d <= 0.88 and d > 0.58:
				img.set_pixel(x, y, steel_hi if y <= 9 else steel_light)
			elif d <= 0.58:
				img.set_pixel(x, y, inner_dark if y < 9 else inner_mid)

	# Cute little hot-rice steam wisps above the bowl (y=2..5)
	for pt: Vector2i in [Vector2i(8, 5), Vector2i(9, 4), Vector2i(8, 3), Vector2i(12, 4), Vector2i(13, 3), Vector2i(12, 2), Vector2i(16, 5), Vector2i(15, 4)]:
		img.set_pixel(pt.x, pt.y, steam)

	return img

func _init() -> void:
	var preview_items: Array[Image] = []

	for fname in SPRITE_MAP.keys():
		var src_path := ProjectSettings.globalize_path(PACK_DIR + fname)
		var img := Image.load_from_file(src_path)
		if img == null:
			push_error("Failed to load " + src_path)
			quit(1)
			return
		img.convert(Image.FORMAT_RGBA8)
		var base_name: String = SPRITE_MAP[fname]
		var out0 := ProjectSettings.globalize_path(OUT_DIR + base_name + "_0.png")
		var out1 := ProjectSettings.globalize_path(OUT_DIR + base_name + "_1.png")
		img.save_png(out0)
		var img1 := _make_breath_frame(img)
		img1.save_png(out1)
		preview_items.append(img)
		print("Integrated %s -> %s_0.png & %s_1.png (%dx%d)" % [fname, base_name, base_name, img.get_width(), img.get_height()])

	var g_icon := _draw_google_pigeon_icon()
	g_icon.save_png(ProjectSettings.globalize_path(OUT_DIR + "rel_google_pigeon.png"))
	preview_items.append(g_icon)
	print("Generated rel_google_pigeon.png (24x24)")

	var b_icon := _draw_steel_bowl_icon()
	b_icon.save_png(ProjectSettings.globalize_path(OUT_DIR + "rel_steel_bowl.png"))
	preview_items.append(b_icon)
	print("Generated rel_steel_bowl.png (24x24)")

	# Build 4x upscaled preview strip for visual verification
	var scale := 4
	var pad := 8
	var cell := 24 * scale
	var pw := preview_items.size() * (cell + pad) + pad
	var ph := cell + pad * 2
	var pv := Image.create(pw, ph, false, Image.FORMAT_RGBA8)
	pv.fill(Color("#1e293b"))
	for i in range(preview_items.size()):
		var up: Image = preview_items[i].duplicate()
		up.resize(cell, cell, Image.INTERPOLATE_NEAREST)
		pv.blit_rect(up, Rect2i(0, 0, cell, cell), Vector2i(pad + i * (cell + pad), pad))
	var pv_path := ProjectSettings.globalize_path("res://assets/references/ai_generated/integrated_24_preview.png")
	pv.save_png(pv_path)
	print("Saved preview: " + pv_path)
	quit(0)
