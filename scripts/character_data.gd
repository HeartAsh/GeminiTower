extends RefCounted
## Slay-the-Spire-2 style Character Card Registry (extensible for future characters)

const DEFAULT_CHARACTER_ID := "gemini_cat"

const CHARACTERS: Array[Dictionary] = [
	{
		"id": "gemini_cat",
		"name": "Gemini 猫猫",
		"human_name": "Gemini 猫娘",
		"title": "四色星辉行者",
		"sprite": "hero",
		"human_sprite": "hero_human",
		"transform_relic_id": "rel_google_pigeon",
		"accent_color": "#60a5fa",
		"card_bg": "#1a233d",
		"hero_hp": 500,
		"max_hp": 600,
		"base_atk": 15,
		"base_def": 10,
		"base_crit": 8.0,
		"base_crit_dmg": 150.0,
		"trait_id": "meow_claw_crit",
		"trait_name": "喵爪暴击",
		"trait_desc": "每三次攻击给予对方一层「易伤」（每层持续 1 回合，持有者受到的伤害 +50%）；攻击计数可跨战斗保留。",
		"starter_relic_id": "rel_four_color_star",
		"unlocked": true,
	},
	{
		"id": "deepseek_whale",
		"name": "大肥鱼 DeepSeek",
		"human_name": "DeepSeek 娘",
		"title": "顶盆干饭蓝鲸",
		"sprite": "hero_deepseek",
		"human_sprite": "npc_deepseek_human",
		"transform_relic_id": "rel_deepseek_logo",
		"accent_color": "#38bdf8",
		"card_bg": "#10243d",
		"hero_hp": 560,
		"max_hp": 660,
		"base_atk": 14,
		"base_def": 12,
		"base_crit": 6.0,
		"base_crit_dmg": 150.0,
		"trait_id": "whale_block",
		"trait_name": "铁盆格挡",
		"trait_desc": "每承受 3 次敌人伤害，下一次承伤将被完全格挡（伤害归零）；承伤计数可跨战斗保留。",
		"starter_relic_id": "rel_rice_cooker",
		"unlocked": true,
	},
	{
		"id": "claude_cube",
		"name": "Claude",
		"human_name": "Claude 贤者",
		"title": "思考方块与典籍贤者",
		"sprite": "hero_claude",
		"human_sprite": "hero_claude_human",
		"transform_relic_id": "rel_claude_logo",
		"accent_color": "#f59e6c",
		"card_bg": "#2c1b15",
		"hero_hp": 480,
		"max_hp": 580,
		"base_atk": 16,
		"base_def": 9,
		"base_crit": 12.0,
		"base_crit_dmg": 160.0,
		"trait_id": "claude_insight",
		"trait_name": "深度思考",
		"trait_desc": "每次攻击叠 1 层「洞察」（至多 6 层，首回合自带 1 层），每层无视目标 5% 防御并使本次攻击伤害 +6%。",
		"starter_relic_id": "rel_constitution_book",
		"unlocked": true,
	},
]

static func get_character(char_id: String) -> Dictionary:
	for c in CHARACTERS:
		if str(c["id"]) == char_id:
			return c
	return get_default_character()

static func get_default_character() -> Dictionary:
	for c in CHARACTERS:
		if str(c["id"]) == DEFAULT_CHARACTER_ID:
			return c
	return CHARACTERS[0]
