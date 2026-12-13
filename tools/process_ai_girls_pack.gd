extends SceneTree

# Extracts the 5 newly generated characters from the 3 Round-1 2x2 sheets,
# aligns all 8 AI Girls (GLM, Qwen, Claude, Kimi, GPT, DeepSeek, Gemini, Grok)
# to identical logical pixel density (~64px master), identical outline weight,
# identical baseline & height ratio, and exports 3 game-ready pixel tiers:
#   - 24x24 (Magic Tower / Pico Roguelike)
#   - 48x48 (Modern Indie RPG / RPG Maker MZ standard)
#   - 96x96 (HD-2D / Portrait / High-detail Battle Sprite)

const AI_DIR := "res://assets/references/ai_generated/"
const WORK_DIR := "res://assets/references/ai_generated/_style_work/"
const PACK_DIR := "res://assets/references/ai_generated/ai_girls_pixel_pack/"

func _load_rgba(abs_path: String) -> Image:
	if not FileAccess.file_exists(abs_path):
		push_error("Missing file: " + abs_path)
		return null
	var im := Image.load_from_file(abs_path)
	if im:
		im.convert(Image.FORMAT_RGBA8)
	return im

func _key_neutral_bg(src: Image, tol: float = 0.125) -> Image:
	var w := src.get_width()
	var h := src.get_height()
	var out := src.duplicate() as Image
	out.convert(Image.FORMAT_RGBA8)

	# Sample neutral gray from 4 corners
	var corners := [
		out.get_pixel(2, 2), out.get_pixel(w - 3, 2),
		out.get_pixel(2, h - 3), out.get_pixel(w - 3, h - 3),
	]
	var bg := Color(0, 0, 0, 1)
	for c: Color in corners:
		bg.r += c.r * 0.25
		bg.g += c.g * 0.25
		bg.b += c.b * 0.25

	var bg_mask := PackedByteArray()
	bg_mask.resize(w * h)
	var q: Array[int] = []

	var is_bg := func(x: int, y: int) -> bool:
		var p := out.get_pixel(x, y)
		var dr := p.r - bg.r
		var dg := p.g - bg.g
		var db := p.b - bg.b
		var dist := sqrt(dr * dr + dg * dg + db * db)
		var sat := maxf(p.r, maxf(p.g, p.b)) - minf(p.r, minf(p.g, p.b))
		return dist <= tol and sat < 0.11

	for x in range(w):
		for y: int in [0, h - 1]:
			var idx: int = y * w + x
			if bg_mask[idx] == 0 and is_bg.call(x, y):
				bg_mask[idx] = 1
				q.append(idx)
	for y in range(1, h - 1):
		for x: int in [0, w - 1]:
			var idx: int = y * w + x
			if bg_mask[idx] == 0 and is_bg.call(x, y):
				bg_mask[idx] = 1
				q.append(idx)

	var head := 0
	while head < q.size():
		var cur := q[head]
		head += 1
		var cx := cur % w
		var cy := cur / w
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx := cx + d.x
			var ny := cy + d.y
			if nx >= 0 and nx < w and ny >= 0 and ny < h:
				var nidx := ny * w + nx
				if bg_mask[nidx] == 0 and is_bg.call(nx, ny):
					bg_mask[nidx] = 1
					q.append(nidx)

	# Despill 2px gray anti-aliased fringe without eating dark outlines or white clothes
	for _pass in range(2):
		var kill: Array[int] = []
		for y in range(1, h - 1):
			for x in range(1, w - 1):
				var idx := y * w + x
				if bg_mask[idx] == 1:
					continue
				if bg_mask[idx - 1] == 1 or bg_mask[idx + 1] == 1 or bg_mask[idx - w] == 1 or bg_mask[idx + w] == 1:
					var p := out.get_pixel(x, y)
					var luma := 0.299 * p.r + 0.587 * p.g + 0.114 * p.b
					var sat := maxf(p.r, maxf(p.g, p.b)) - minf(p.r, minf(p.g, p.b))
					var dr := p.r - bg.r
					var dg := p.g - bg.g
					var db := p.b - bg.b
					var dist := sqrt(dr * dr + dg * dg + db * db)
					if dist <= tol * 1.45 and sat < 0.12 and luma > 0.28 and luma < 0.72:
						kill.append(idx)
		if kill.is_empty():
			break
		for k in kill:
			bg_mask[k] = 1

	# Clear trapped exact-gray pockets between arms/legs/wings/tail
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var idx := y * w + x
			if bg_mask[idx] == 1:
				continue
			var p := out.get_pixel(x, y)
			var dr := p.r - bg.r
			var dg := p.g - bg.g
			var db := p.b - bg.b
			var dist := sqrt(dr * dr + dg * dg + db * db)
			var sat := maxf(p.r, maxf(p.g, p.b)) - minf(p.r, minf(p.g, p.b))
			if dist <= 0.055 and sat < 0.045:
				bg_mask[idx] = 1

	for y in range(h):
		for x in range(w):
			if bg_mask[y * w + x] == 1:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
	return out

func _crop_fg(im: Image) -> Image:
	var w := im.get_width()
	var h := im.get_height()
	var min_x := w
	var max_x := 0
	var min_y := h
	var max_y := 0
	for y in range(h):
		for x in range(w):
			if im.get_pixel(x, y).a > 0.5:
				if x < min_x: min_x = x
				if x > max_x: max_x = x
				if y < min_y: min_y = y
				if y > max_y: max_y = y
	if max_x < min_x or max_y < min_y:
		return im
	return im.get_region(Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1))

func _pick_color(src: Image, x0: int, y0: int, x1: int, y1: int, is_edge: bool, preserve_dark_thresh: float) -> Color:
	var dark_r := 0.0
	var dark_g := 0.0
	var dark_b := 0.0
	var dark_n := 0
	var total_n := 0
	var vivid: Array[Color] = []
	var non_dark: Array[Color] = []

	for y in range(y0, y1):
		for x in range(x0, x1):
			var p := src.get_pixel(x, y)
			if p.a < 0.5:
				continue
			total_n += 1
			var luma := 0.299 * p.r + 0.587 * p.g + 0.114 * p.b
			if luma < 0.18:
				dark_r += p.r
				dark_g += p.g
				dark_b += p.b
				dark_n += 1
			else:
				non_dark.append(p)
				var sat := maxf(p.r, maxf(p.g, p.b)) - minf(p.r, minf(p.g, p.b))
				if sat > 0.34:
					vivid.append(p)

	if total_n == 0:
		return Color(0, 0, 0, 0)

	var dark_ratio := float(dark_n) / float(total_n)
	if dark_ratio >= preserve_dark_thresh or (is_edge and dark_ratio >= 0.22):
		return Color(dark_r / float(dark_n), dark_g / float(dark_n), dark_b / float(dark_n), 1.0)

	var pool: Array[Color] = non_dark if not non_dark.is_empty() else []
	if pool.is_empty():
		return Color(dark_r / float(dark_n), dark_g / float(dark_n), dark_b / float(dark_n), 1.0)
	if vivid.size() >= maxi(2, int(pool.size() * 0.28)):
		pool = vivid

	# Quantize-bucket mode average for crisp pixel color selection
	var buckets: Dictionary = {}
	var best_k := ""
	var best_cnt := 0
	for c in pool:
		var k := "%d,%d,%d" % [int(c.r * 12.0), int(c.g * 12.0), int(c.b * 12.0)]
		if not buckets.has(k):
			buckets[k] = []
		buckets[k].append(c)
		if buckets[k].size() > best_cnt:
			best_cnt = buckets[k].size()
			best_k = k

	var win: Array = buckets[best_k]
	var sr := 0.0
	var sg := 0.0
	var sb := 0.0
	for c: Color in win:
		sr += c.r
		sg += c.g
		sb += c.b
	var inv := 1.0 / float(win.size())
	return Color(sr * inv, sg * inv, sb * inv, 1.0)

func _resample_sprite(fg: Image, target_px: int, box_w: int, box_h: int, bottom_pad: int, outline_col: Color, add_outline: bool) -> Image:
	var sw := fg.get_width()
	var sh := fg.get_height()
	var eff_bw := box_w - (2 if add_outline else 0)
	var eff_bh := box_h - (2 if add_outline else 0)
	var scale := minf(float(eff_bw) / float(maxi(1, sw)), float(eff_bh) / float(maxi(1, sh)))
	var dw := clampi(int(round(float(sw) * scale)), 1, eff_bw)
	var dh := clampi(int(round(float(sh) * scale)), 1, eff_bh)
	var ox := (target_px - dw) / 2
	var oy := maxi(1 if add_outline else 0, target_px - bottom_pad - (1 if add_outline else 0) - dh)

	var a_grid := PackedByteArray()
	a_grid.resize(dw * dh)
	for dy in range(dh):
		var sy0 := int(floor(float(dy) * float(sh) / float(dh)))
		var sy1 := maxi(sy0 + 1, int(ceil(float(dy + 1) * float(sh) / float(dh))))
		for dx in range(dw):
			var sx0 := int(floor(float(dx) * float(sw) / float(dw)))
			var sx1 := maxi(sx0 + 1, int(ceil(float(dx + 1) * float(sw) / float(dw))))
			var cnt := 0
			var tot := 0
			for y in range(sy0, mini(sh, sy1)):
				for x in range(sx0, mini(sw, sx1)):
					tot += 1
					if fg.get_pixel(x, y).a > 0.5:
						cnt += 1
			if float(cnt) / float(maxi(1, tot)) >= 0.34:
				a_grid[dy * dw + dx] = 1

	var out := Image.create_empty(target_px, target_px, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	for dy in range(dh):
		var sy0 := int(floor(float(dy) * float(sh) / float(dh)))
		var sy1 := maxi(sy0 + 1, int(ceil(float(dy + 1) * float(sh) / float(dh))))
		for dx in range(dw):
			if a_grid[dy * dw + dx] == 0:
				continue
			var is_edge := (dx == 0 or dx == dw - 1 or dy == 0 or dy == dh - 1)
			if not is_edge:
				if a_grid[dy * dw + dx - 1] == 0 or a_grid[dy * dw + dx + 1] == 0 or a_grid[(dy - 1) * dw + dx] == 0 or a_grid[(dy + 1) * dw + dx] == 0:
					is_edge = true
			var sx0 := int(floor(float(dx) * float(sw) / float(dw)))
			var sx1 := maxi(sx0 + 1, int(ceil(float(dx + 1) * float(sw) / float(dw))))
			var col := _pick_color(fg, sx0, sy0, mini(sw, sx1), mini(sh, sy1), is_edge, 0.42)
			out.set_pixel(ox + dx, oy + dy, col)

	if add_outline:
		var cp := out.duplicate() as Image
		for y in range(target_px):
			for x in range(target_px):
				if cp.get_pixel(x, y).a > 0.5:
					continue
				var adj := false
				for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
					var nx := x + d.x
					var ny := y + d.y
					if nx >= 0 and nx < target_px and ny >= 0 and ny < target_px and cp.get_pixel(nx, ny).a > 0.5:
						adj = true
						break
				if adj:
					out.set_pixel(x, y, outline_col)
	return out

func _make_gray_master_1024(pixel_64: Image, bg_col: Color) -> Image:
	# Upscale crisp 64x64 logical pixel sprite cleanly x16 (nearest-neighbor) onto 1024x1024 neutral gray matching GLM/Qwen/Claude!
	var up := pixel_64.duplicate() as Image
	up.resize(1024, 1024, Image.INTERPOLATE_NEAREST)
	var out := Image.create_empty(1024, 1024, false, Image.FORMAT_RGBA8)
	out.fill(bg_col)
	out.blend_rect(up, Rect2i(0, 0, 1024, 1024), Vector2i.ZERO)
	return out

func _init() -> void:
	var work_abs := ProjectSettings.globalize_path(WORK_DIR)
	var ai_abs := ProjectSettings.globalize_path(AI_DIR)
	var pack_abs := ProjectSettings.globalize_path(PACK_DIR)
	DirAccess.make_dir_recursive_absolute(pack_abs + "24x24")
	DirAccess.make_dir_recursive_absolute(pack_abs + "48x48")
	DirAccess.make_dir_recursive_absolute(pack_abs + "96x96")
	DirAccess.make_dir_recursive_absolute(pack_abs + "64x64_master")

	# Load the 3 anchor drafts & 3 Round-1 2x2 sheets
	var glm_raw := _load_rgba(ai_abs + "npc_glm_draft.png")
	var qwen_raw := _load_rgba(ai_abs + "npc_qwen_draft.png")
	var claude_raw := _load_rgba(ai_abs + "npc_claude_draft.png")

	var sheet_a_r1 := _load_rgba(work_abs + "quad_r1_A_kimi_gpt.jpg")
	var sheet_a_r2 := _load_rgba(work_abs + "r2_polished_A.jpg")
	var sheet_b := _load_rgba(work_abs + "quad_r1_B_ds_gemini.jpg")
	var sheet_c := _load_rgba(work_abs + "quad_r1_C_grok.jpg")
	if not (glm_raw and qwen_raw and claude_raw and sheet_a_r1 and sheet_a_r2 and sheet_b and sheet_c):
		push_error("Missing required source images!")
		quit(1)
		return

	# Use Round-2 pixel-polished Kimi & GPT for 24/48/64 (and 1024 draft) so outlines & eyes match GLM/Qwen 100%!
	# Use Round-1 high-res for 96x96 HD-2D tier (or R2 if cleaner — actually R2 polished has crisp eyes & dark lines even at 96!)
	var hw_a := sheet_a_r2.get_width() / 2
	var hh_a := sheet_a_r2.get_height() / 2
	var kimi_raw := sheet_a_r2.get_region(Rect2i(0, hh_a, hw_a, hh_a))
	var gpt_raw := sheet_a_r2.get_region(Rect2i(hw_a, hh_a, hw_a, hh_a))

	var hw_b := sheet_b.get_width() / 2
	var hh_b := sheet_b.get_height() / 2
	var ds_raw := sheet_b.get_region(Rect2i(0, hh_b, hw_b, hh_b))
	var gemini_raw := sheet_b.get_region(Rect2i(hw_b, hh_b, hw_b, hh_b))

	var hw_c := sheet_c.get_width() / 2
	var hh_c := sheet_c.get_height() / 2
	var grok_raw := sheet_c.get_region(Rect2i(hw_c, hh_c, hw_c, hh_c))

	# Character roster with per-character height ratio fine-tuning (accounts for tall hats/horns/ahoge so heads & eyes align!)
	var roster := [
		{"id": "glm", "raw": glm_raw, "is_new": false, "needs_ol": false, "h_ratio": 0.88, "ol": "#141320", "draft_name": ""},
		{"id": "qwen", "raw": qwen_raw, "is_new": false, "needs_ol": false, "h_ratio": 0.88, "ol": "#181426", "draft_name": ""},
		{"id": "claude", "raw": claude_raw, "is_new": false, "needs_ol": false, "h_ratio": 0.80, "ol": "#241410", "draft_name": ""},
		{"id": "kimi", "raw": kimi_raw, "is_new": true, "needs_ol": false, "h_ratio": 0.83, "ol": "#151424", "draft_name": "girl_kimi_v2_draft.png"},
		{"id": "gpt", "raw": gpt_raw, "is_new": true, "needs_ol": false, "h_ratio": 0.88, "ol": "#261c36", "draft_name": "girl_gpt_human_draft.png"},
		{"id": "deepseek", "raw": ds_raw, "is_new": true, "needs_ol": true, "h_ratio": 0.89, "ol": "#12182b", "draft_name": "girl_deepseek_human_draft.png"},
		{"id": "gemini", "raw": gemini_raw, "is_new": true, "needs_ol": true, "h_ratio": 0.86, "ol": "#1b142b", "draft_name": "girl_gemini_human_draft.png"},
		{"id": "grok", "raw": grok_raw, "is_new": true, "needs_ol": true, "h_ratio": 0.89, "ol": "#1c131a", "draft_name": "girl_grok_unarmed_draft.png"},
	]

	var bg_gray := Color(0.49, 0.49, 0.49, 1.0)
	var sheet_24 := Image.create_empty(24 * 8, 24, false, Image.FORMAT_RGBA8)
	var sheet_48 := Image.create_empty(48 * 8, 48, false, Image.FORMAT_RGBA8)
	var sheet_96 := Image.create_empty(96 * 8, 96, false, Image.FORMAT_RGBA8)
	var sheet_64 := Image.create_empty(64 * 8, 64, false, Image.FORMAT_RGBA8)
	sheet_24.fill(Color(0, 0, 0, 0))
	sheet_48.fill(Color(0, 0, 0, 0))
	sheet_96.fill(Color(0, 0, 0, 0))
	sheet_64.fill(Color(0, 0, 0, 0))

	# Showcase preview canvas: Row 1 = 8x 96px (x2 = 192px), Row 2 = 8x 48px (x3 = 144px), Row 3 = 8x 24px (x4 = 96px)
	var show_w := 16 + 8 * (192 + 12) + 4
	var show_h := 24 + 192 + 24 + 144 + 24 + 96 + 28
	var showcase := Image.create_empty(show_w, show_h, false, Image.FORMAT_RGBA8)
	showcase.fill(Color("#151926"))

	for idx in range(roster.size()):
		var entry: Dictionary = roster[idx]
		var cid: String = entry["id"]
		var raw: Image = entry["raw"]
		var hr: float = entry["h_ratio"]
		var ol := Color(str(entry["ol"]))
		var is_new: bool = entry["is_new"]
		var needs_ol: bool = entry["needs_ol"]

		var keyed := _key_neutral_bg(raw, 0.125)
		var fg := _crop_fg(keyed)

		# Export 64x64 logical pixel master (matching GLM/Qwen/Claude exact ~64px pixel grid!)
		var s64 := _resample_sprite(fg, 64, 60, int(round(64.0 * hr)), 2, ol, needs_ol)
		s64.save_png(pack_abs + "64x64_master/%s_64.png" % cid)
		sheet_64.blit_rect(s64, Rect2i(0, 0, 64, 64), Vector2i(idx * 64, 0))

		# Save 1024x1024 aligned gray-background pixel draft in ai_generated/ for the 5 new characters!
		if is_new and not str(entry["draft_name"]).is_empty():
			var m1024 := _make_gray_master_1024(s64, bg_gray)
			m1024.save_png(ai_abs + str(entry["draft_name"]))
			print("[DRAFT] Saved 1024x1024 aligned draft -> %s" % str(entry["draft_name"]))

		# Tier 1: 24x24 (Magic Tower / Pico Roguelike)
		var s24 := _resample_sprite(fg, 24, 22, int(round(23.0 * hr / 0.88)), 1, ol, false)
		s24.save_png(pack_abs + "24x24/%s_24.png" % cid)
		sheet_24.blit_rect(s24, Rect2i(0, 0, 24, 24), Vector2i(idx * 24, 0))

		# Tier 2: 48x48 (Modern Indie RPG / RPG Maker MZ standard)
		var s48 := _resample_sprite(fg, 48, 46, int(round(46.0 * hr)), 1, ol, needs_ol)
		s48.save_png(pack_abs + "48x48/%s_48.png" % cid)
		sheet_48.blit_rect(s48, Rect2i(0, 0, 48, 48), Vector2i(idx * 48, 0))

		# Tier 3: 96x96 (HD-2D / Portrait / High-Detail Sprite)
		var s96 := _resample_sprite(fg, 96, 92, int(round(92.0 * hr)), 2, ol, needs_ol)
		s96.save_png(pack_abs + "96x96/%s_96.png" % cid)
		sheet_96.blit_rect(s96, Rect2i(0, 0, 96, 96), Vector2i(idx * 96, 0))

		# Draw onto showcase preview cards
		var cx := 16 + idx * (192 + 12)
		# Row 1: 96px x2 = 192px
		_draw_card(showcase, cx, 24, 192, 192, s96, 2)
		# Row 2: 48px x3 = 144px (centered in 192px column)
		_draw_card(showcase, cx + 24, 24 + 192 + 24, 144, 144, s48, 3)
		# Row 3: 24px x4 = 96px (centered in 192px column)
		_draw_card(showcase, cx + 48, 24 + 192 + 24 + 144 + 24, 96, 96, s24, 4)

		print("[OK] Exported %s (24 / 48 / 64 / 96)" % cid)

	sheet_24.save_png(pack_abs + "sheet_all8_24x24.png")
	sheet_48.save_png(pack_abs + "sheet_all8_48x48.png")
	sheet_64.save_png(pack_abs + "sheet_all8_64x64_master.png")
	sheet_96.save_png(pack_abs + "sheet_all8_96x96.png")
	showcase.save_png(pack_abs + "ALL8_SHOWCASE_PREVIEW.png")

	# Also save a side-by-side 8-character lineup on the exact neutral gray background (matching ai_generated/ aesthetic)
	var lineup := Image.create_empty(256 * 4, 256 * 2, false, Image.FORMAT_RGBA8)
	lineup.fill(bg_gray)
	for i in range(8):
		var s64_i := _load_rgba(pack_abs + "64x64_master/%s_64.png" % str(roster[i]["id"]))
		s64_i.resize(256, 256, Image.INTERPOLATE_NEAREST)
		lineup.blend_rect(s64_i, Rect2i(0, 0, 256, 256), Vector2i((i % 4) * 256, (i / 4) * 256))
	lineup.save_png(pack_abs + "ALL8_64PX_LINEUP_GRAY.png")

	print("[DONE] All 8 AI Girls exported to %s" % pack_abs)
	quit(0)

func _draw_card(canvas: Image, x0: int, y0: int, w: int, h: int, spr: Image, zoom: int) -> void:
	var bg := Color("#23293d")
	var bd := Color("#475569")
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			var is_b := (x == x0 or y == y0 or x == x0 + w - 1 or y == y0 + h - 1)
			canvas.set_pixel(x, y, bd if is_b else bg)
	var zoomed := spr.duplicate() as Image
	zoomed.resize(spr.get_width() * zoom, spr.get_height() * zoom, Image.INTERPOLATE_NEAREST)
	canvas.blend_rect(zoomed, Rect2i(0, 0, zoomed.get_width(), zoomed.get_height()), Vector2i(x0, y0))
