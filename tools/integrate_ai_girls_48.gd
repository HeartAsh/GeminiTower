extends SceneTree

# Integrates 48x48 AI Girls pack sprites (with crisp 1px idle breath frame _1)
# while leaving all other 24x24 tiles, monsters, items, icons, and cat hero untouched.

const PACK_DIR := "res://assets/references/ai_generated/ai_girls_pixel_pack/48x48/"
const OUT_DIR := "res://assets/sprites/"

const SPRITE_MAP := {
	"kimi_48.png": "npc_kimi",
	"glm_48.png": "npc_glm",
	"qwen_48.png": "npc_qwen",
	"claude_48.png": "npc_claude",
	"gemini_48.png": "hero_human",
	"deepseek_48.png": "npc_deepseek_human",
	"gpt_48.png": "npc_gpt_human",
	"grok_48.png": "npc_grok_unarmed",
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

	# Keep bottom 5 rows anchored as feet on 48x48; shift torso/head down by 1px for crisp idle bob
	var anchor_start := maxi(0, bottom_y - 4)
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

func _init() -> void:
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
		print("Integrated 48x48 %s -> %s_0.png & %s_1.png (%dx%d)" % [fname, base_name, base_name, img.get_width(), img.get_height()])
	quit(0)
