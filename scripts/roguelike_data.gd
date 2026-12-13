extends RefCounted

const QWEN_STAT_BASE_COST := 40
const QWEN_STAT_COST_STEP := 30
const QWEN_STAT_GAINS: Dictionary = {
	1: {"stat": 4, "hp": 180},
	2: {"stat": 7, "hp": 280},
	3: {"stat": 10, "hp": 400},
}

const KIMI_ENCHANT_BASE_COST := 60
const KIMI_ENCHANT_COST_STEP := 40
const KIMI_CRIT_GAIN := 3.0
const KIMI_CDMG_GAIN := 8.0
const KIMI_TOME_PRICE := 180

const HEXTECH_AUGMENTS: Array[Dictionary] = [
	# === SILVER ===
	{"id": "hex_claw", "tier": "silver", "name": "锋利星爪", "desc": "攻击 +5，暴击率 +6%", "atk": 5, "crit": 6},
	{"id": "hex_locksmith", "tier": "silver", "name": "万能开锁匠", "desc": "立刻获得黄钥匙×2、蓝钥匙×1；以后每次开门额外 +12 金币"},
	{"id": "hex_bounty", "tier": "silver", "name": "赏金猎猫", "desc": "击杀怪物获得的金币 +25%"},
	{"id": "hex_armor_pierce", "tier": "silver", "name": "穿甲星刺", "desc": "战斗中无视怪物 14% 防御力"},
	{"id": "hex_vitality", "tier": "silver", "name": "星光活力", "desc": "生命上限 +180，立刻回复 300 生命；以后拾取血瓶回复量 +20%"},
	{"id": "hex_iron_wall", "tier": "silver", "name": "星铁壁垒", "desc": "防御 +6，每次受击额外减伤 3 点", "def": 6},
	{"id": "hex_lucky_dice", "tier": "silver", "name": "星运骰子", "desc": "暴击率 +8%，暴击倍率 +12%，立刻获得 100 金币", "crit": 8, "crit_dmg": 12},
	{"id": "hex_key_hoarder", "tier": "silver", "name": "密钥囤积者", "desc": "立刻获得黄/蓝/红钥匙各 ×1；每持有 1 把钥匙，攻击 +1（上限 +25）"},
	# === GOLD ===
	{"id": "hex_collector", "tier": "gold", "name": "收集者（处决）", "desc": "怪物血量 ≤12% 时直接处决，且每次击杀额外 +6 金币"},
	{"id": "hex_heartsteel", "tier": "gold", "name": "钢化之心", "desc": "每击杀 1 只怪战后回复 10 生命（不超过本战损血）；每累计击杀 4 只永久攻击 +2"},
	{"id": "hex_crit_heal", "tier": "gold", "name": "暴击汲取", "desc": "暴击率 +10%，战斗中每次触发暴击回复 22 生命（受本战损血上限约束）", "crit": 10},
	{"id": "hex_thorns", "tier": "gold", "name": "荆棘反甲", "desc": "每次受击反弹等同于你防御力 35% 的真实伤害"},
	{"id": "hex_first_strike", "tier": "gold", "name": "先攻偷袭", "desc": "每场战斗第一刀必定暴击，且首刀伤害额外 +15%"},
	{"id": "hex_shield_bash", "tier": "gold", "name": "盾击震荡", "desc": "防御 +8，每战开战护盾 +40，受击反弹防御 20% 真实伤害", "def": 8},
	{"id": "hex_gold_power", "tier": "gold", "name": "金辉铸锋", "desc": "立刻获得 120 金币；每持有 100 金币，攻击 +3（上限 +24）"},
	{"id": "hex_sunder_blade", "tier": "gold", "name": "裂甲星刃", "desc": "攻击 +8，开战时敌人防御临时 -8，并额外无视 10% 防御力", "atk": 8},
	{"id": "hex_battle_frenzy", "tier": "gold", "name": "战意沸腾", "desc": "攻击 +7，暴击倍率 +22%，战后回复 18 生命（不超过本战损血）", "atk": 7, "crit_dmg": 22},
	# === PRISMATIC ===
	{"id": "hex_infinity_surge", "tier": "prismatic", "name": "无尽狂潮", "desc": "暴击率 +10%，暴击倍率 +35%；递减/溢出暴击与爆伤转攻效率提升至 1.5 倍（上限提升至 +70 攻击）", "crit": 10, "crit_dmg": 35},
	{"id": "hex_titan_shield", "tier": "prismatic", "name": "泰坦星盾", "desc": "每场战斗获得 min(90, 防御 × 1.2) 的开战护盾，优先抵扣伤害"},
	{"id": "hex_vamp_scepter", "tier": "prismatic", "name": "血魔之拥", "desc": "造成实际血量伤害的 7% 转化为生命回复（不超过本战损血）"},
	{"id": "hex_glass_cannon", "tier": "prismatic", "name": "终极暴走", "desc": "攻击 +20，暴击率 +12%，暴击倍率 +25%；代价：防御 -12", "atk": 20, "def": -12, "crit": 12, "crit_dmg": 25},
	{"id": "hex_true_star", "tier": "prismatic", "name": "四色真实星伤", "desc": "每次攻击额外附带「有效暴击率 × 0.35」的真实伤害（计入限伤上限）"},
	{"id": "hex_prism_bastion", "tier": "prismatic", "name": "棱彩圣盾", "desc": "防御 +18，生命上限 +260，立刻回复 350 生命，每次受击减伤 8 点", "def": 18},
	{"id": "hex_phantom_barrage", "tier": "prismatic", "name": "幻影连斩", "desc": "攻击 +12，暴击率 +14%，每战首刀必定暴击且首刀伤害额外 +35%", "atk": 12, "crit": 14},
	{"id": "hex_star_reaper", "tier": "prismatic", "name": "星穹收割者", "desc": "攻击 +14，无视 18% 防御，敌血 ≤16% 直接处决，且击杀额外 +10 金币", "atk": 14},
]

const EQUIP_ITEMS: Dictionary = {
	# Tier 1 (3F Qwen)
	"eq_cloak": {"id": "eq_cloak", "tier": 1, "price": 100, "name": "灵巧星披", "desc": "暴击率 +8%", "crit": 8},
	"eq_doran_shield": {"id": "eq_doran_shield", "tier": 1, "price": 115, "name": "多兰星盾", "desc": "防御 +7，每次受击减伤 4 点", "def": 7, "flat_dr": 4},
	"eq_vamp": {"id": "eq_vamp", "tier": 1, "price": 130, "name": "吸血鬼星杖", "desc": "攻击 +7，战后回复 14 生命（不超过本战损血）", "atk": 7, "post_heal": 14},
	# Tier 2 (9F Qwen)
	"eq_phantom": {"id": "eq_phantom", "tier": 2, "price": 250, "name": "幻影星舞", "desc": "攻击 +8，暴击率 +14%，每战首刀必暴", "atk": 8, "crit": 14, "first_crit": true},
	"eq_collector_blade": {"id": "eq_collector_blade", "tier": 2, "price": 270, "name": "收集者短刃", "desc": "攻击 +13，暴击率 +8%，敌血 ≤10% 处决", "atk": 13, "crit": 8, "exec_pct": 0.10},
	"eq_thornmail": {"id": "eq_thornmail", "tier": 2, "price": 260, "name": "反伤棘甲", "desc": "防御 +16，受击反弹防御 30% 真实伤害", "def": 16, "thorns_pct": 0.30},
	"eq_bloodthirster": {"id": "eq_bloodthirster", "tier": 2, "price": 280, "name": "饮血星刃", "desc": "攻击 +15，战后回复 28 生命（不超过本战损血）", "atk": 15, "post_heal": 28},
	# Tier 3 (15F Qwen)
	"eq_infinity": {"id": "eq_infinity", "tier": 3, "price": 480, "name": "星光无尽之刃", "desc": "攻击 +20，暴击率 +14%，暴击倍率 +35%", "atk": 20, "crit": 14, "crit_dmg": 35},
	"eq_bork": {"id": "eq_bork", "tier": 3, "price": 460, "name": "破败星剑", "desc": "攻击 +15，进战先手削减目标 12% 生命（对 Boss 至多 300）", "atk": 15, "opener_pct": 0.12},
	"eq_warmog": {"id": "eq_warmog", "tier": 3, "price": 440, "name": "狂徒星铠", "desc": "防御 +22，生命上限 +120，每战开战护盾 +75", "def": 22, "shield": 75, "max_hp_bonus": 120},
}

const RELICS: Dictionary = {
	"rel_four_color_star": {"id": "rel_four_color_star", "name": "四色星", "tag": "✦", "color": "#60a5fa", "desc": "四色星运：暴击率 +5%，神秘宝箱开出遗物概率提升至 55%，击杀金币有 25% 概率触发「星运暴击」额外 +50%！", "crit": 5, "lucky_star": true, "starter_only": true},
	"rel_rice_cooker": {"id": "rel_rice_cooker", "name": "电饭煲", "tag": "♨", "color": "#e2e8f0", "desc": "热腾腾大白饭：生命上限 +80，每战胜利后回复 22 生命（不超过本战损血），拾取血瓶回复量 +15%", "max_hp_bonus": 80, "post_heal": 22, "starter_only": true},
	"rel_constitution_book": {"id": "rel_constitution_book", "name": "思维典籍", "tag": "📖", "color": "#f59e6c", "desc": "深度知识：暴击倍率 +15%，进战额外携带 1 层「洞察」，且无需望远镜即可直接洞察怪物战损预测", "crit_dmg": 15, "starter_only": true},
	"rel_spyglass": {"id": "rel_spyglass", "name": "星辰望远镜", "tag": "◎", "color": "#38bdf8", "desc": "洞察战局：解锁悬停怪物与怪物手册的精准预期损血预测，并在迎战高危怪物前自动预警"},
	"rel_compass": {"id": "rel_compass", "name": "塔之罗盘", "tag": "⊕", "color": "#f59e0b", "desc": "跨层秘宝：解锁楼层传送功能（按 F 随时传送至任意已探索楼层）"},
	"rel_gemini_core": {"id": "rel_gemini_core", "name": "四色星核", "tag": "✦", "color": "#60a5fa", "desc": "星海馈赠：每击杀 3 只怪，随机永久获得 攻+2 / 防+2 / 暴击+2% / 生命上限与生命+45"},
	"rel_burning_blood": {"id": "rel_burning_blood", "name": "燃烧之血", "tag": "♥", "color": "#f87171", "desc": "每场战斗胜利后回复 16 生命（不超过本战损血）"},
	"rel_metronome": {"id": "rel_metronome", "name": "星辰节拍器", "tag": "♫", "color": "#facc15", "desc": "跨战斗计数：累计攻击每第 4 刀造成 200% 伤害"},
	"rel_marbles": {"id": "rel_marbles", "name": "星光弹珠袋", "tag": "◎", "color": "#a78bfa", "desc": "开战时敌人防御临时 -6"},
	"rel_golden_idol": {"id": "rel_golden_idol", "name": "黄金神像", "tag": "◈", "color": "#fbbf24", "desc": "所有击杀金币收益 +25%"},
	"rel_kimi_tome": {"id": "rel_kimi_tome", "name": "月之魔典", "tag": "☾", "color": "#38bdf8", "desc": "Kimi 秘传：暴击率 +6%，暴击倍率 +15%", "crit": 6, "crit_dmg": 15},
	"rel_glm_lockpick": {"id": "rel_glm_lockpick", "name": "狐狸撬锁器", "tag": "⚷", "color": "#22d3ee", "desc": "GLM 赠礼：每次开门回复 25 生命，并自动开启 10F/16F 隐藏密室"},
	"rel_gpt_scale": {"id": "rel_gpt_scale", "name": "白龙逆鳞", "tag": "❖", "color": "#34d399", "desc": "白龙 GPT 祝福：开战护盾 +45，暴击倍率 +15%，熔岩裂隙伤害减半", "crit_dmg": 15, "shield": 45},
	"rel_claude_glow": {"id": "rel_claude_glow", "name": "橙妖精微光", "tag": "✿", "color": "#fb923c", "desc": "Claude 祝福：暴击倍率 +20%，并彻底破除 20F 魔王 Grok 的「狂斧霸体」", "crit_dmg": 20},
	"rel_star_lantern": {"id": "rel_star_lantern", "name": "星辉提灯", "tag": "☀", "color": "#fbbf24", "desc": "星塔微光：每场战斗开战护盾 +35，每次受击额外减伤 2 点", "shield": 35, "flat_dr": 2},
	"rel_obsidian_fang": {"id": "rel_obsidian_fang", "name": "黑曜魔牙", "tag": "❖", "color": "#a855f7", "desc": "锐利黑曜：攻击 +6，战斗中无视怪物 10% 防御力", "atk": 6, "armor_pierce": 0.10},
	"rel_amber_heart": {"id": "rel_amber_heart", "name": "琥珀之心", "tag": "♥", "color": "#f59e0b", "desc": "温润古珀：生命上限 +160，拾取血瓶与圣水回复量 +20%", "max_hp_bonus": 160},
	"rel_lucky_clover": {"id": "rel_lucky_clover", "name": "四叶星草", "tag": "♣", "color": "#4ade80", "desc": "星运垂青：暴击率 +7%，所有击杀金币收益 +15%", "crit": 7},
	"rel_frost_mirror": {"id": "rel_frost_mirror", "name": "寒霜魔镜", "tag": "❄", "color": "#38bdf8", "desc": "镜面反折：防御 +6，受击反弹等同于防御 25% 的真实伤害", "def": 6, "thorns_pct": 0.25},
	"rel_crimson_chalice": {"id": "rel_crimson_chalice", "name": "绯红圣杯", "tag": "✦", "color": "#ef4444", "desc": "血月汲取：造成实际血量伤害的 4% 转化为生命回复（不超过本战损血）", "vamp_pct": 0.04},
	"rel_hourglass": {"id": "rel_hourglass", "name": "星沙漏斗", "tag": "⌛", "color": "#eab308", "desc": "先手时隙：每场战斗首刀必定暴击，且首刀伤害额外 +12%", "first_crit": true, "first_crit_bonus": 0.12},
	"rel_ancient_coin": {"id": "rel_ancient_coin", "name": "古塔金币", "tag": "◈", "color": "#fde047", "desc": "商旅旧币：每次击杀怪物额外获得 +8 金币", "kill_gold_flat": 8},
	"rel_dragon_tooth": {"id": "rel_dragon_tooth", "name": "苍龙之牙", "tag": "⚔", "color": "#34d399", "desc": "龙威破阵：攻击 +5，进战先手削减目标 8% 最大生命（对 Boss 至多 200）", "atk": 5, "opener_pct": 0.08},
	"rel_void_crystal": {"id": "rel_void_crystal", "name": "虚空晶石", "tag": "◆", "color": "#c084fc", "desc": "裂隙折射：暴击倍率 +22%，开战时敌人防御临时 -5", "crit_dmg": 22, "enemy_def_down": 5},
	"rel_google_pigeon": {"id": "rel_google_pigeon", "name": "谷谷鸽鸽", "tag": "G", "color": "#4285f4", "desc": "四色星印信物：强化「喵爪暴击」为每 2 次攻击施加「易伤」，并令 Gemini 猫猫切换为人形态！", "char_only": "gemini_cat"},
	"rel_deepseek_logo": {"id": "rel_deepseek_logo", "name": "深度求索鲸印", "tag": "🐋", "color": "#3b82f6", "desc": "DeepSeek 蓝鲸信物：强化「铁盆格挡」为每 2 次承伤完全格挡下一次伤害（格挡时额外回复 15 生命），并切换为人形态 DeepSeek 娘！", "char_only": "deepseek_whale"},
	"rel_claude_logo": {"id": "rel_claude_logo", "name": "星芒徽印", "tag": "✳", "color": "#d97757", "desc": "Claude 星芒信物：强化「深度思考」每层洞察伤害 +10% / 无视 6% 防御（上限 8 层），并切换为无翼人形态 Claude！", "char_only": "claude_cube"},
	"rel_steel_bowl": {"id": "rel_steel_bowl", "name": "不锈钢饭盆", "tag": "⛨", "color": "#cbd5e1", "desc": "DeepSeek 娘的护身饭盆：防御 +10，每次受击额外减伤 3 点", "def": 10, "flat_dr": 3, "starter_only": true},
}

const MYSTERY_RELIC_POOL: Array[String] = [
	"rel_spyglass",
	"rel_gemini_core",
	"rel_burning_blood",
	"rel_metronome",
	"rel_marbles",
	"rel_golden_idol",
	"rel_star_lantern",
	"rel_obsidian_fang",
	"rel_amber_heart",
	"rel_lucky_clover",
	"rel_frost_mirror",
	"rel_crimson_chalice",
	"rel_hourglass",
	"rel_ancient_coin",
	"rel_dragon_tooth",
	"rel_void_crystal",
	"rel_google_pigeon",
	"rel_deepseek_logo",
	"rel_claude_logo",
]

static func get_augment(aug_id: String) -> Dictionary:
	for a in HEXTECH_AUGMENTS:
		if a["id"] == aug_id:
			return a
	return {}

static func get_augment_by_id(aug_id: String) -> Dictionary:
	return get_augment(aug_id)

static func get_equip_by_id(eq_id: String) -> Dictionary:
	if EQUIP_ITEMS.has(eq_id):
		return EQUIP_ITEMS[eq_id]
	return {}

static func get_relic_by_id(rel_id: String) -> Dictionary:
	if RELICS.has(rel_id):
		return RELICS[rel_id]
	return {}

static func roll_hextech_choices(pool_mode: String, owned_ids: Array, rng: RandomNumberGenerator, exclude_ids: Array = []) -> Array[Dictionary]:
	var allowed_tiers: Array[String] = []
	match pool_mode:
		"silver":
			allowed_tiers = ["silver"]
		"silver_gold":
			allowed_tiers = ["silver", "gold"]
		"gold":
			allowed_tiers = ["gold"]
		"gold_prismatic":
			allowed_tiers = ["gold", "prismatic"]
		"prismatic":
			allowed_tiers = ["prismatic"]
		_:
			allowed_tiers = ["silver", "gold", "prismatic"]

	# Prefer unowned & not-just-shown candidates in allowed tiers first
	var primary: Array[Dictionary] = []
	var fallback_tier: Array[Dictionary] = []
	var fallback_any: Array[Dictionary] = []
	for a in HEXTECH_AUGMENTS:
		var aid := str(a["id"])
		if aid in owned_ids:
			continue
		if a["tier"] in allowed_tiers:
			if aid in exclude_ids:
				fallback_tier.append(a)
			else:
				primary.append(a)
		else:
			if not (aid in exclude_ids):
				fallback_any.append(a)

	var picked: Array[Dictionary] = []
	for bucket in [primary, fallback_tier, fallback_any]:
		var temp: Array = bucket.duplicate()
		while picked.size() < 3 and not temp.is_empty():
			var idx := rng.randi_range(0, temp.size() - 1)
			picked.append(temp[idx])
			temp.remove_at(idx)
		if picked.size() >= 3:
			break
	return picked

static func roll_relic_choices(owned_ids: Array, rng: RandomNumberGenerator, count := 3, exclude_ids: Array = [], char_id := "") -> Array[Dictionary]:
	var primary: Array[Dictionary] = []
	var fallback: Array[Dictionary] = []
	for rid in RELICS.keys():
		var rel: Dictionary = RELICS[rid]
		if bool(rel.get("starter_only", false)):
			continue
		var co := str(rel.get("char_only", ""))
		if not co.is_empty() and not char_id.is_empty() and co != char_id:
			continue
		var rid_str := str(rid)
		if rid_str in owned_ids:
			continue
		if rid_str in exclude_ids:
			fallback.append(rel)
		else:
			primary.append(rel)
	var picked: Array[Dictionary] = []
	for bucket in [primary, fallback]:
		var temp: Array = bucket.duplicate()
		while picked.size() < count and not temp.is_empty():
			var idx := rng.randi_range(0, temp.size() - 1)
			picked.append(temp[idx])
			temp.remove_at(idx)
		if picked.size() >= count:
			break
	return picked
