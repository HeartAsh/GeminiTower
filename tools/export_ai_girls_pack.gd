extends SceneTree

# Unified AI-Girls Pixel Sprite Pack Exporter
# Specs:
#   - 24x24: Classic Magic Tower / Pico Roguelike / Minimap Icon tier
#   - 48x48: Modern Indie RPG / RPG Maker MZ / Tactics Grid standard tier
#   - 96x96: HD-2D / Portrait / Battle Standee / High-Detail Sprite tier
#
# Uses border BFS background keying + outline-preserving majority/medoid pixel-art resampling
# so all 8 characters share identical silhouette crispness, 1px dark outline, and baseline alignment.

const BASE_DIR := "res://assets/references/ai_generated/"
const WORK_DIR := "res://assets/references/ai_generated/_style_work/"
const PACK_DIR := "res://assets/references/ai_generated/ai_girls_pixel_pack/"

func _load_rgba(abs_path: String) -> Image:
	if not FileAccess.file_exists(abs_path):
		return null
	var im := Image.load_from_file(abs_path)
	if im:
		im.convert(Image.FORMAT_RGBA8)
	return im

func _key_neutral_bg(src: Image, tol: float = 0.13) -> Image:
	var w := src.get_width()
	var h := src.get_height()
	var out := src.duplicate() as Image
	out.convert(Image.FORMAT_RGBA8)

	# Estimate neutral gray background from 4 corners
	var c0 := out.get_pixel(1, 1)
	var c1 := out.get_pixel(w - 2, 1)
	var c2 := out.get_pixel(1, h - 2)
	var c3 := out.get_pixel(w - 2, h - 2)
	var bg := Color((c0.r + c1.r + c2.r + c3.r) * 0.25, (c0.g + c1.g + c2.g + c3.g) * 0.25, (c0.b + c1.b + c2.b + c3.b) * 0.25, 1.0)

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
		return dist <= tol and sat < 0.12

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

	# Despill 2px neutral anti-aliased fringe adjacent to background (never eating dark outlines)
	for _pass in range(2):
		var to_kill: Array[int] = []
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
					if dist <= tol * 1.45 and sat < 0.13 and luma > 0.28:
						to_kill.append(idx)
		if to_kill.is_empty():
			break
		for k in to_kill:
			bg_mask[k] = 1

	# Also remove isolated tiny background pockets (e.g. between arms and skirt)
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
			if dist <= 0.045 and sat < 0.04:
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

func _pick_pixel_color(src: Image, x0: int, y0: int, x1: int, y1: int, is_edge: bool) -> Color:
	var dark_r := 0.0
	var dark_g := 0.0
	var dark_b := 0.0
	var dark_n := 0
	var total_n := 0
	var vivid_cols: Array[Color] = []
	var non_dark_cols: Array[Color] = []

	for y in range(y0, y1):
		for x in range(x0, x1):
			var p := src.get_pixel(x, y)
			if p.a < 0.5:
				continue
			total_n += 1
			var luma := 0.299 * p.r + 0.587 * p.g + 0.114 * p.b
			if luma < 0.17:
				dark_r += p.r
				dark_g += p.g
				dark_b += p.b
				dark_n += 1
			else:
				non_dark_cols.append(p)
				var sat := maxf(p.r, maxf(p.g, p.b)) - minf(p.r, minf(p.g, p.b))
				if sat > 0.36:
					vivid_cols.append(p)

	if total_n == 0:
		return Color(0, 0, 0, 0)

	var dark_ratio := float(dark_n) / float(total_n)
	if dark_ratio >= 0.42 or (is_edge and dark_ratio >= 0.24):
		return Color(dark_r / float(dark_n), dark_g / float(dark_n), dark_b / float(dark_n), 1.0)

	var pool: Array[Color] = non_dark_cols
	if pool.is_empty():
		return Color(dark_r / float(dark_n), dark_g / float(dark_n), dark_b / float(dark_n), 1.0)
	if vivid_cols.size() >= maxi(2, int(pool.size() * 0.30)):
		pool = vivid_cols

	# Dominant color bucket median for crisp non-muddy pixel art
	var buckets: Dictionary = {}
	var best_key := ""
	var best_cnt := 0
	for c in pool:
		var k := "%d,%d,%d" % [int(c.r * 10.0), int(c.g * 10.0), int(c.b * 10.0)]
		if not buckets.has(k):
			buckets[k] = []
		buckets[k].append(c)
		if buckets[k].size() > best_cnt:
			best_cnt = buckets[k].size()
			best_key = k

	var win: Array = buckets[best_key]
	var sr := 0.0
	var sg := 0.0
	var sb := 0.0
	for c: Color in win:
		sr += c.r
		sg += c.g
		sb += c.b
	var inv := 1.0 / float(win.size())
	return Color(sr * inv, sg * inv, sb * inv, 1.0)

func _resample_pixel_sprite(fg_crop: Image, target_size: int, box_h: int, box_w: int, bottom_margin: int, add_crisp_outline: bool) -> Image:
	var sw := fg_crop.get_width()
	var sh := fg_crop.get_height()
	var scale := minf(float(box_w) / float(maxi(1, sw)), float(box_h) / float(maxi(1, sh)))
	var dw := clampi(int(round(float(sw) * scale)), 1, target_size)
	var dh := clampi(int(round(float(sh) * scale)), 1, target_size)
	var ox := (target_size - dw) / 2
	var oy := maxi(0, target_size - bottom_margin - dh)

	var alpha_grid := PackedByteArray()
	alpha_grid.resize(dw * dh)
	for dy in range(dh):
		var sy0 := int(floor(float(dy) * float(sh) / float(dh)))
		var sy1 := maxi(sy0 + 1, int(ceil(float(dy + 1) * float(sh) / float(dh))))
		for dx in range(dw):
			var sx0 := int(floor(float(dx) * float(sw) / float(dw)))
			var sx1 := maxi(sx0 + 1, int(ceil(float(dx + 1) * float(sw) / float(dw))))
			var fg_cnt := 0
			var tot := 0
			for y in range(sy0, mini(sh, sy1)):
				for x in range(sx0, mini(sw, sx1)):
					tot += 1
					if fg_crop.get_pixel(x, y).a > 0.5:
						fg_cnt += 1
			if float(fg_cnt) / float(maxi(1, tot)) >= 0.34:
				alpha_grid[dy * dw + dx] = 1

	var out := Image.create_empty(target_size, target_size, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	for dy in range(dh):
		var sy0 := int(floor(float(dy) * float(sh) / float(dh)))
		var sy1 := maxi(sy0 + 1, int(ceil(float(dy + 1) * float(sh) / float(dh))))
		for dx in range(dw):
			if alpha_grid[dy * dw + dx] == 0:
				continue
			var is_edge := (dx == 0 or dx == dw - 1 or dy == 0 or dy == dh - 1)
			if not is_edge:
				if alpha_grid[dy * dw + dx - 1] == 0 or alpha_grid[dy * dw + dx + 1] == 0 or alpha_grid[(dy - 1) * dw + dx] == 0 or alpha_grid[(dy + 1) * dw + dx] == 0:
					is_edge = true
			var sx0 := int(floor(float(dx) * float(sw) / float(dw)))
			var sx1 := maxi(sx0 + 1, int(ceil(float(dx + 1) * float(sw) / float(dw))))
			var col := _pick_pixel_color(fg_crop, sx0, sy0, mini(sw, sx1), mini(sh, sy1), is_edge)
			out.set_pixel(ox + dx, oy + dy, col)

	# Ensure crisp 1px dark outer outline for unified RPG sprite readability
	if add_crisp_outline:
		var cp := out.duplicate() as Image
		var ol := Color("#161524")
		for y in range(target_size):
			for x in range(target_size):
				if cp.get_pixel(x, y).a > 0.5:
					continue
				var adj := false
				for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
					var nx := x + d.x
					var ny := y + d.y
					if nx >= 0 and nx < target_size and ny >= 0 and ny < target_size and cp.get_pixel(nx, ny).a > 0.5:
						adj = true
						break
				if adj:
					out.set_pixel(x, y, ol)
	return out

func _init() -> void:
	print("[PACK] Exporter ready. Call via run_export_pack.gd once all 8 character drafts are ready.")
	quit(0)
