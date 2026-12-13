extends RefCounted

const GRID_SIZE := 11

const FLOOR_NAMES: Array[String] = [
	"1F 深海苏醒大厅",
	"2F 史莱姆长廊",
	"3F 商人集市",
	"4F 龙息石窟",
	"5F 浅层守门厅",
	"6F 星月法堂",
	"7F 暗影地牢",
	"8F 龙药秘库",
	"9F 中层商站",
	"10F 暗道守门厅",
	"11F 绯红熔壕",
	"12F 橙光禁室",
	"13F 秘宝迷宫",
	"14F 月影祭坛",
	"15F 巅峰黑市",
	"16F 狐影密道",
	"17F 战斧试炼场",
	"18F 棱彩圣殿",
	"19F 魔王前厅",
	"20F 终焉王座",
]

# Floor index (0-based) -> Hextech tier pool triggered on first entry
const HEXTECH_FLOORS: Dictionary = {
	1: "silver",          # 2F
	5: "silver_gold",     # 6F
	9: "gold",            # 10F
	13: "gold_prismatic", # 14F
	17: "prismatic",      # 18F
}

# Tile Legend:
# '#' Wall, '.' Floor, 'S' Hero Start, 'U' Stairs Up, 'D' Stairs Down
# Keys: 'y' Yellow, 'b' Blue, 'r' Red
# Doors: 'Y' Yellow, 'B' Blue, 'R' Red, 'G' GLM Secret Door (opened after rescuing GLM on 7F)
# Hazards & Interactive Terrain:
# '^' Spike Trap (permanent passable, deals DEF-reduced dmg)
# '~' Abyss/Lava Hazard (permanent passable, deals high dmg, halved by rel_gpt_scale)
# 'P' / 'p' Twin Warp Pads (at most 1 pair per floor, teleports without ping-pong)
# 'O' Rune Switch (opens all '=' barriers on current floor)
# '=' Energy Barrier (impassable until 'O' is stepped on)
# Gems & Potions: 'a' ATK+3, 'd' DEF+3, 'c' CRIT+2%, 'v' CRIT_DMG+6%, 'M' MaxHP+70 & HP+70
#                 'h' Small Potion +120, 'H' Large Potion +280, 'J' Holy Elixir MaxHP+45 & HP+520
# Special pickups: 'W' Star Sword (+9 ATK), 'A' Star Shield (+9 DEF), 'X' Holy Blade (+18 ATK, +4% CRIT)
#                  'Z' Dragon Shield (+18 DEF, +4% CRIT), 'q' Dragon Heart Elixir (Quest item for 4F GPT)
#                  '?' Mystery Relic/Loot Chest
# Monsters (single-char keys):
# '1' 绿史莱姆, '2' 红史莱姆, '3' 洞穴蝙蝠, '4' 骷髅兵, '5' 骷髅队长
# '6' 蓝袍法师, '7' 暗影蝙蝠, '8' 铁甲卫士, '9' 黑甲骑士, 'e' 红钳先锋
# 'f' 赤炎法师, 'g' 重装骑士, 'i' 深渊战魂, 'j' 暗金守卫, 'k' 深渊骑士, 'l' 狂斧亲卫
# Single-tile NPCs on grid:
# 'Q' Qwen 商人 (3F/9F/15F), 'K' Kimi 魔法师 (6F/14F), 'L' 狐狸小偷 GLM (7F), 'C' 橙色妖精 Claude (12F)
# Large multi-tile entities (defined separately in LARGE_ENTITIES; their cells are '.' on base map):
# 1F (0): DeepSeek Whale 2x2 at (2, 5)
# 4F (3): White Dragon GPT 3x2 at (4, 3)
# 20F (19): Grok Twin-Tail Axe Demon Queen 3x2 at (4, 1)

const LARGE_ENTITIES: Dictionary = {
	0: [{"id": "npc_deepseek", "name": "DeepSeek 小鲸鱼", "x": 2, "y": 5, "w": 2, "h": 2, "sprite": "npc_deepseek", "kind": "npc"}],
	3: [{"id": "npc_gpt", "name": "白龙 GPT", "x": 4, "y": 3, "w": 3, "h": 2, "sprite": "npc_gpt", "kind": "npc"}],
	19: [{"id": "boss_grok", "name": "魔王 · Grok", "x": 4, "y": 1, "w": 3, "h": 2, "sprite": "boss_grok", "kind": "boss"}],
}

const FLOOR_MAPS: Array = [
	# 1F (0) - Act 1: DeepSeek 2x2 pool hall at (2,5)-(3,6), S at (5,9), U at (9,1)
	[
		"###########",
		"#a.1.y.2.U#",
		"#..#####Y##",
		"#h.1...1.d#",
		"###..##..##",
		"#....#a.h.#",
		"#....#1.c.#",
		"#..2.#..#.#",
		"#....#..d.#",
		"#M...S..1.#",
		"###########",
	],
	# 2F (1) - Act 1: Twin-Wing Vertical Colonnades, D at (9,1), U at (1,9), Star Sword W at (1,1)
	[
		"###########",
		"#W#a.3#y.D#",
		"#Y#...#...#",
		"#1.2.h#2#1#",
		"#.#...#.#.#",
		"#c.3#..3#d#",
		"#.#.#...#.#",
		"#.#4#M.2#h#",
		"#...#...#Y#",
		"#U.3#a.b.2#",
		"###########",
	],
	# 3F (2) - Act 1: Qwen Bazaar Courtyard, D at (1,9), U at (9,1), Qwen Q at (5,5)
	[
		"###########",
		"#..4#y#3.U#",
		"#a..3.4..c#",
		"##.......##",
		"#..#...#..#",
		"#h.3.Q.4.d#",
		"#..#...#..#",
		"##.......##",
		"#...2.2..?#",
		"#D.2#M#3.v#",
		"###########",
	],
	# 4F (3) - Act 1: GPT Dragon Cavern w/ spike-guarded '^' cache, GPT 3x2 at (4,3)-(6,4)
	[
		"###########",
		"#v.4.y.3.D#",
		"#.#######.#",
		"#a#.....#M#",
		"#^#.....#.#",
		"#c#..4..#d#",
		"#Y#.###.#.#",
		"#h.3...4..#",
		"#.###.###.#",
		"#U.4.a.3.h#",
		"###########",
	],
	# 5F (4) - Act 1 Gate: Stepped Gatekeeper Bastion w/ 'O' switch & '=' barrier, Skeleton Captain '5'
	[
		"###########",
		"#A.d#5=y.U#",
		"#Y#..B..###",
		"#H.4.#.4.c#",
		"#.#..#..#.#",
		"#O.a#3#v.M#",
		"#4..#.#.#.#",
		"#..#..4.#?#",
		"#b#.....#.#",
		"#D.3...4..#",
		"###########",
	],
	# 6F (5) - Act 2: Kimi Observatory w/ 'P'/'p' warp room, K at (5,5)
	[
		"###########",
		"#c.6.4#p.D#",
		"#.....#v#.#",
		"#M#4#.#a#.#",
		"#...#.#.#.#",
		"#H.6.K.4.y#",
		"#.#.#...#.#",
		"#P#..6#d.h#",
		"#Y#...###.#",
		"#U.7...?.6#",
		"###########",
	],
	# 7F (6) - Act 2: Shadow Prison w/ GLM 'L' behind 'B' & spike '^' shortcut vs 'Y' gate
	[
		"###########",
		"#y.6#L#c.U#",
		"#.#.#B#.#.#",
		"#7..6.6..7#",
		"##^##Y##.##",
		"#H.a.7.d.M#",
		"##.#####.##",
		"#6.b.v.6.h#",
		"#....#....#",
		"#D.6.#.7.a#",
		"###########",
	],
	# 8F (7) - Act 2: Concentric Elixir Vault w/ 'q' guarded by '9'
	[
		"###########",
		"#a.7.M.8.D#",
		"#.#######.#",
		"#H#c.8.v#d#",
		"#.#.#9#.#.#",
		"#y.8#q#8..#",
		"#.#..Y..#.#",
		"#8#?#.#7#H#",
		"#.#.....#.#",
		"#U.8...7.a#",
		"###########",
	],
	# 9F (8) - Act 2: Mid-Tower Crossroad, Qwen Q at (5,5)
	[
		"###########",
		"#v.8#r#7.b#",
		"#a..#B#..c#",
		"#..8...8..#",
		"##..###..##",
		"#H.7.Q.8.M#",
		"##..###..##",
		"#..y#?#8..#",
		"#7..#Y#..H#",
		"#D.7.8.8.U#",
		"###########",
	],
	# 10F (9) - Act 2 Citadel: 'O' switch, '=' barrier, GLM secret 'G', Mecha Guard 'e'
	[
		"###########",
		"#U=e#a.c.O#",
		"###B#####.#",
		"#H.9.8.v.8#",
		"#.#G#######",
		"#y#M.d#?#H#",
		"#.#...#.#.#",
		"#8.9.8.8.b#",
		"#..###....#",
		"#..8.9...D#",
		"###########",
	],
	# 11F (10) - Act 3: Crimson Lava Trench ('~' shortcut vs outer bridge)
	[
		"###########",
		"#D.f.y.9.c#",
		"#..##~##..#",
		"#a#H.f.v#.#",
		"#.~..f..~.#",
		"#g..#?#..f#",
		"#.~..M..~.#",
		"#d#..g.H#a#",
		"#..##~##..#",
		"#..g.f.g.U#",
		"###########",
	],
	# 12F (11) - Act 3: Claude's Cathedral Prison ('R' + 'C')
	[
		"###########",
		"#U.g#C#H.a#",
		"#...#R#...#",
		"#c.f#g#f.v#",
		"#.#.....#.#",
		"#H.a.M.d.y#",
		"#.#.###.#.#",
		"#f.b#?#g..#",
		"#Y..#B#..Y#",
		"#d.g.f.g.D#",
		"###########",
	],
	# 13F (12) - Act 3: Warp-Puzzle Maze ('P'/'p' + Holy Blade 'X')
	[
		"###########",
		"#D.g#p.X#.#",
		"#...#####.#",
		"###a.g.d#H#",
		"#c.g.B....#",
		"###.###.###",
		"#H#?#M#g.v#",
		"#.#P###.#.#",
		"#b.i.f.g.a#",
		"#..###...U#",
		"###########",
	],
	# 14F (13) - Act 3: Moonshadow Diamond Altar ('~' lava corners, K at 5,5)
	[
		"###########",
		"#U.i#a#g.c#",
		"#.~.....~.#",
		"#v.g...i.a#",
		"#.###.###.#",
		"#H.d.K.c.y#",
		"#.###.###.#",
		"#g.....i.H#",
		"#.~.#?#.~.#",
		"#d.i#M#g.D#",
		"###########",
	],
	# 15F (14) - Act 3: Peak Black Market ('O'/'=' vault for 'r', Q at 5,5)
	[
		"###########",
		"#D.i.g.a.O#",
		"#.#######.#",
		"#H.i...i.c#",
		"##.......##",
		"#v#a.Q.d#H#",
		"##.......##",
		"#i..=.#M.j#",
		"#Y###j#####",
		"#y.i.i...U#",
		"###########",
	],
	# 16F (15) - Act 4: Fox Secret Passage ('G' -> 'Z' Dragon Shield)
	[
		"###########",
		"#U.j.i.v.a#",
		"###B###...#",
		"#J.i.j#.#c#",
		"#....#G##.#",
		"#M#J#Z....#",
		"#.#.#.###.#",
		"#j..#?#..j#",
		"#Y###Y#...#",
		"#..j.i.b.D#",
		"###########",
	],
	# 17F (16) - Act 4: Battle-Axe 4-Corner Arena ('O'/'=', '^' spikes)
	[
		"###########",
		"#D.j#k#c.O#",
		"#...#.#...#",
		"#J.k...k.v#",
		"##^##.##^##",
		"#a.k=.#M..#",
		"##.##.##.##",
		"#H.j#?#k.a#",
		"#...#B#...#",
		"#b.k.j.k.U#",
		"###########",
	],
	# 18F (17) - Act 4: Prismatic Sanctum (faceted crystal chambers + twin elites 'l')
	[
		"###########",
		"#U.k#?#k.v#",
		"#.##...##.#",
		"#J#k.c.k#c#",
		"#.#.###.#.#",
		"#a.c.l.v..#",
		"#.#.###.#.#",
		"#k#M.J.l#k#",
		"#.##...##.#",
		"#c.k...k.D#",
		"###########",
	],
	# 19F (18) - Act 4: Demon Antechamber ('P'/'p' warp vault for 'r' & 'J')
	[
		"###########",
		"#D.k.l.a.J#",
		"#####Y###.#",
		"#p.r#l.l.c#",
		"#J###.....#",
		"#.#a.l..#v#",
		"#.#.....#.#",
		"#l..#M#P.l#",
		"###B###.###",
		"#J.l.k...U#",
		"###########",
	],
	# 20F (19) - Act 4: Grok's Final Throne, 3x2 Grok at (4,1)-(6,2), 'R' at (5,4)
	[
		"###########",
		"#a.J...J..#",
		"###.....###",
		"#c..l.l..v#",
		"#####R#####",
		"#a.d.M.c.v#",
		"###Y###B###",
		"#k..J.J..k#",
		"#.........#",
		"#J.l.D.l.J#",
		"###########",
	],
]

const TRAIT_INFO: Dictionary = {
	"ambush": {"name": "先攻", "short": "先", "color": "#a855f7", "desc": "开战瞬间先手发动一次攻击（英雄反伤生效）"},
	"magic": {"name": "魔伤", "short": "魔", "color": "#38bdf8", "desc": "攻击无视英雄部分防御力"},
	"thorns": {"name": "荆棘", "short": "棘", "color": "#4ade80", "desc": "每次受击反弹部分攻击力的真实伤害（击杀回合亦触发）"},
	"regen": {"name": "再生", "short": "再", "color": "#10b981", "desc": "每回合结束回复固定生命值"},
	"crit_resist": {"name": "韧性", "short": "韧", "color": "#f59e0b", "desc": "大幅降低受到的暴击额外伤害"},
	"barrier": {"name": "护壁", "short": "盾", "color": "#fbbf24", "desc": "开战自带额外护盾，需先击破后才伤及本体"},
	"multi_hit": {"name": "连击", "short": "连", "color": "#ef4444", "desc": "每回合发动 2 次 62% 攻击力的打击（每次至少造成 1 点伤害）"},
	"damage_cap": {"name": "限伤", "short": "限", "color": "#f97316", "desc": "单次攻击最高只能造成最大生命的一定比例伤害"},
	"boss_phase": {"name": "二阶段", "short": "怒", "color": "#dc2626", "desc": "生命降至 50% 以下时攻击 +15% 并获得 12% 荆棘反伤"},
}

const SPECIAL_TILES: Dictionary = {
	"^": {"name": "尖刺地板", "sprite": "hazard_spikes", "type": "spikes", "desc": "可通行陷阱：踩过造成尖刺伤害（受防御减免）"},
	"~": {"name": "熔岩裂隙", "sprite": "hazard_lava", "type": "lava", "desc": "可通行熔岩：踩过造成灼烧伤害（白龙逆鳞减半）"},
	"P": {"name": "星辰传送阵", "sprite": "warp_pad", "type": "warp", "pair": "p", "desc": "踩上后传送至配对星辰传送阵"},
	"p": {"name": "星辰传送阵", "sprite": "warp_pad", "type": "warp", "pair": "P", "desc": "踩上后传送至配对星辰传送阵"},
	"O": {"name": "符文机关", "sprite": "switch_off", "type": "switch", "desc": "踩下后解除本层所有机关光墙"},
	"=": {"name": "机关光墙", "sprite": "barrier_gate", "type": "barrier", "desc": "需先踩下本层符文机关方可通行"},
}

# Calibrated Monster Progression Table (1F-20F)
const MONSTERS: Dictionary = {
	"1": {"name": "绿史莱姆", "hp": 60, "atk": 23, "def": 3, "gold": 6, "sprite": "slime_green", "traits": ["regen"], "regen_hp": 4},
	"2": {"name": "红史莱姆", "hp": 92, "atk": 29, "def": 6, "gold": 9, "sprite": "slime_red", "traits": ["thorns"], "thorns_pct": 0.18},
	"3": {"name": "洞穴蝙蝠", "hp": 88, "atk": 38, "def": 9, "gold": 12, "sprite": "bat", "traits": ["ambush"]},
	"4": {"name": "骷髅兵", "hp": 158, "atk": 55, "def": 16, "gold": 18, "sprite": "skeleton", "traits": []},
	"5": {"name": "骷髅队长", "hp": 420, "atk": 76, "def": 26, "gold": 55, "sprite": "skeleton_cap", "is_elite": true, "traits": ["multi_hit", "damage_cap"], "max_hit_pct": 0.40},
	"6": {"name": "蓝袍法师", "hp": 192, "atk": 78, "def": 26, "gold": 24, "sprite": "mage", "traits": ["magic", "barrier"], "magic_pierce": 0.38, "barrier_hp": 48},
	"7": {"name": "暗影蝙蝠", "hp": 214, "atk": 91, "def": 31, "gold": 28, "sprite": "shadow_bat", "traits": ["ambush", "magic"], "magic_pierce": 0.21},
	"8": {"name": "铁甲卫士", "hp": 360, "atk": 115, "def": 49, "gold": 38, "sprite": "knight", "traits": ["crit_resist"], "crit_resist": 0.40},
	"9": {"name": "黑甲骑士", "hp": 545, "atk": 135, "def": 61, "gold": 58, "sprite": "black_knight", "is_elite": true, "traits": ["crit_resist", "damage_cap"], "crit_resist": 0.45, "max_hit_pct": 0.38},
	"e": {"name": "红钳先锋", "hp": 960, "atk": 162, "def": 75, "gold": 110, "sprite": "mecha_guard", "is_elite": true, "traits": ["barrier", "thorns", "damage_cap"], "barrier_hp": 215, "thorns_pct": 0.16, "max_hit_pct": 0.35},
	"f": {"name": "赤炎法师", "hp": 420, "atk": 150, "def": 67, "gold": 56, "sprite": "fire_mage", "traits": ["magic", "barrier"], "magic_pierce": 0.42, "barrier_hp": 102},
	"g": {"name": "重装骑士", "hp": 570, "atk": 171, "def": 78, "gold": 70, "sprite": "heavy_knight", "traits": ["crit_resist", "damage_cap", "magic"], "crit_resist": 0.42, "max_hit_pct": 0.45, "magic_pierce": 0.28},
	"i": {"name": "深渊战魂", "hp": 660, "atk": 218, "def": 86, "gold": 86, "sprite": "abyss_soul", "traits": ["ambush", "magic"], "magic_pierce": 0.58},
	"j": {"name": "暗金守卫", "hp": 865, "atk": 216, "def": 102, "gold": 96, "sprite": "gold_guard", "traits": ["barrier", "thorns", "crit_resist", "magic"], "barrier_hp": 175, "thorns_pct": 0.15, "crit_resist": 0.28, "magic_pierce": 0.58},
	"k": {"name": "深渊骑士", "hp": 1045, "atk": 237, "def": 118, "gold": 115, "sprite": "abyss_knight", "traits": ["regen", "crit_resist", "damage_cap", "magic"], "regen_hp": 36, "crit_resist": 0.24, "max_hit_pct": 0.42, "magic_pierce": 0.66},
	"l": {"name": "狂斧亲卫", "hp": 1430, "atk": 276, "def": 134, "gold": 145, "sprite": "axe_guard", "is_elite": true, "traits": ["multi_hit", "thorns", "damage_cap", "magic"], "thorns_pct": 0.16, "max_hit_pct": 0.38, "magic_pierce": 0.70},
}

const BOSS_GROK: Dictionary = {
	"id": "boss_grok",
	"name": "魔王 · Grok",
	"hp": 5700,
	"atk": 290,
	"def": 128,
	"gold": 9999,
	"sprite": "boss_grok",
	"is_boss": true,
	"traits": ["multi_hit", "crit_resist", "damage_cap", "boss_phase", "barrier", "magic"],
	"crit_resist": 0.22,
	"max_hit_pct": 0.18,
	"barrier_hp": 290,
	"magic_pierce": 0.68,
	# If Claude fairy is NOT rescued, Grok keeps "狂斧霸体" (+85 ATK, +50 DEF, +1400 barrier)!
	"enrage_atk_bonus": 85,
	"enrage_def_bonus": 50,
	"enrage_barrier_bonus": 1400,
}

const ITEMS: Dictionary = {
	"y": {"name": "黄钥匙", "sprite": "key_yellow", "type": "key", "color": "yellow", "desc": "黄钥匙 +1"},
	"b": {"name": "蓝钥匙", "sprite": "key_blue", "type": "key", "color": "blue", "desc": "蓝钥匙 +1"},
	"r": {"name": "红钥匙", "sprite": "key_red", "type": "key", "color": "red", "desc": "红钥匙 +1"},
	"a": {"name": "红宝石", "sprite": "gem_red", "type": "atk", "value": 3, "desc": "攻击 +3"},
	"d": {"name": "蓝宝石", "sprite": "gem_blue", "type": "def", "value": 3, "desc": "防御 +3"},
	"c": {"name": "暴击黄玉", "sprite": "gem_crit", "type": "crit", "value": 2, "desc": "暴击率 +2%"},
	"v": {"name": "爆伤紫晶", "sprite": "gem_crit_dmg", "type": "crit_dmg", "value": 6, "desc": "暴击倍率 +6%"},
	"M": {"name": "翡翠晶石", "sprite": "gem_maxhp", "type": "max_hp", "value": 70, "desc": "生命上限 +70，生命 +70"},
	"h": {"name": "小红药", "sprite": "potion_red", "type": "hp", "value": 120, "desc": "生命 +120"},
	"H": {"name": "大蓝药", "sprite": "potion_blue", "type": "hp", "value": 280, "desc": "生命 +280"},
	"J": {"name": "圣光圣水", "sprite": "potion_holy", "type": "holy_elixir", "value": 520, "max_hp_gain": 45, "desc": "生命上限 +45，生命 +520"},
	"W": {"name": "星光短剑", "sprite": "sword_star", "type": "atk", "value": 9, "desc": "攻击 +9"},
	"A": {"name": "星光护盾", "sprite": "shield_star", "type": "def", "value": 9, "desc": "防御 +9"},
	"X": {"name": "圣光星刃", "sprite": "sword_holy", "type": "atk_crit", "atk": 18, "crit": 4, "desc": "攻击 +18，暴击率 +4%"},
	"Z": {"name": "龙鳞星盾", "sprite": "shield_dragon", "type": "def_crit", "def": 18, "crit": 4, "desc": "防御 +18，暴击率 +4%"},
	"q": {"name": "龙心圣药", "sprite": "dragon_elixir", "type": "quest_dragon", "desc": "任务道具：带回 4F 交给受伤的白龙 GPT"},
	"?": {"name": "星辉秘宝盒", "sprite": "mystery_chest", "type": "mystery", "desc": "主要藏有浮动数额金币，也有较高概率开出随机遗物"},
	"T": {"name": "塔之罗盘", "sprite": "rel_compass", "type": "relic_compass", "desc": "跨层秘宝：解锁按 F 传送至任意已探索楼层"},
}

const DOORS: Dictionary = {
	"Y": {"name": "黄门", "sprite": "door_yellow", "color": "yellow"},
	"B": {"name": "蓝门", "sprite": "door_blue", "color": "blue"},
	"R": {"name": "红门", "sprite": "door_red", "color": "red"},
	"G": {"name": "狐狸暗门", "sprite": "door_secret", "color": "secret"},
}

const SINGLE_NPCS: Dictionary = {
	"Q": {"name": "商人 Qwen", "sprite": "npc_qwen"},
	"K": {"name": "魔法师 Kimi", "sprite": "npc_kimi"},
	"L": {"name": "狐狸小偷 GLM", "sprite": "npc_glm"},
	"C": {"name": "橙色妖精 Claude", "sprite": "npc_claude"},
}
