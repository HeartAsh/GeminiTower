extends SceneTree

# Retired V2 procedural pixel-art generator.
# V3.0 sprites are generated via Bilibili references -> AI drafts -> tools/process_sprites.py.
# This script now acts solely as a non-drawing character/monster manifest & audit helper.

const SPRITE_DIR := "res://assets/sprites/"

const REQUIRED_ACTORS := {
	"npc_qwen_0": Vector2i(48, 48),
	"npc_qwen_1": Vector2i(48, 48),
	"npc_kimi_0": Vector2i(48, 48),
	"npc_kimi_1": Vector2i(48, 48),
	"npc_glm_0": Vector2i(48, 48),
	"npc_glm_1": Vector2i(48, 48),
	"npc_claude_0": Vector2i(48, 48),
	"npc_claude_1": Vector2i(48, 48),
	"npc_deepseek_0": Vector2i(48, 48),
	"npc_deepseek_1": Vector2i(48, 48),
	"npc_deepseek_human_0": Vector2i(48, 48),
	"npc_deepseek_human_1": Vector2i(48, 48),
	"npc_gpt_0": Vector2i(72, 48),
	"npc_gpt_1": Vector2i(72, 48),
	"npc_gpt_human_0": Vector2i(48, 48),
	"npc_gpt_human_1": Vector2i(48, 48),
	"boss_grok_0": Vector2i(72, 48),
	"boss_grok_1": Vector2i(72, 48),
	"npc_grok_unarmed_0": Vector2i(48, 48),
	"npc_grok_unarmed_1": Vector2i(48, 48),
	"slime_green_0": Vector2i(24, 24),
	"slime_green_1": Vector2i(24, 24),
	"slime_red_0": Vector2i(24, 24),
	"slime_red_1": Vector2i(24, 24),
	"bat_0": Vector2i(24, 24),
	"bat_1": Vector2i(24, 24),
	"shadow_bat_0": Vector2i(24, 24),
	"shadow_bat_1": Vector2i(24, 24),
	"skeleton_0": Vector2i(24, 24),
	"skeleton_1": Vector2i(24, 24),
	"skeleton_cap_0": Vector2i(24, 24),
	"skeleton_cap_1": Vector2i(24, 24),
	"mage_0": Vector2i(24, 24),
	"mage_1": Vector2i(24, 24),
	"fire_mage_0": Vector2i(24, 24),
	"fire_mage_1": Vector2i(24, 24),
	"knight_0": Vector2i(24, 24),
	"knight_1": Vector2i(24, 24),
	"black_knight_0": Vector2i(24, 24),
	"black_knight_1": Vector2i(24, 24),
	"mecha_guard_0": Vector2i(24, 24),
	"mecha_guard_1": Vector2i(24, 24),
	"heavy_knight_0": Vector2i(24, 24),
	"heavy_knight_1": Vector2i(24, 24),
	"abyss_soul_0": Vector2i(24, 24),
	"abyss_soul_1": Vector2i(24, 24),
	"gold_guard_0": Vector2i(24, 24),
	"gold_guard_1": Vector2i(24, 24),
	"abyss_knight_0": Vector2i(24, 24),
	"abyss_knight_1": Vector2i(24, 24),
	"axe_guard_0": Vector2i(24, 24),
	"axe_guard_1": Vector2i(24, 24),
}

func _init() -> void:
	var missing := 0
	var bad_size := 0
	for key in REQUIRED_ACTORS:
		var path := ProjectSettings.globalize_path(SPRITE_DIR + key + ".png")
		if not FileAccess.file_exists(path):
			push_error("Missing V3 actor sprite: " + key)
			missing += 1
			continue
		var img := Image.load_from_file(path)
		var expected: Vector2i = REQUIRED_ACTORS[key]
		if img == null or Vector2i(img.get_width(), img.get_height()) != expected:
			push_error("Unexpected actor dimensions for %s" % key)
			bad_size += 1
	print("V3 actor sprite manifest audit: checked=%d missing=%d bad_size=%d" % [REQUIRED_ACTORS.size(), missing, bad_size])
	quit(0 if (missing == 0 and bad_size == 0) else 1)
