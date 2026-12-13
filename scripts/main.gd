extends Control

const GameData = preload("res://scripts/game_data.gd")
const RoguelikeData = preload("res://scripts/roguelike_data.gd")
const CombatEngine = preload("res://scripts/combat_engine.gd")
const RetroSFX = preload("res://scripts/sfx.gd")
const BoardView = preload("res://scripts/board_view.gd")
const SaveManager = preload("res://scripts/save_manager.gd")
const MapGenerator = preload("res://scripts/map_generator.gd")
const CharacterData = preload("res://scripts/character_data.gd")
const CombatDuelView = preload("res://scripts/combat_duel_view.gd")

const MAX_EQUIPS := 6

var sfx
var board
var ui_font: SystemFont
var textures: Dictionary = {}
var rng := RandomNumberGenerator.new()

# === GAME STATE ===
var floors: Array = []
var large_entities_by_floor: Dictionary = {}
var floor_relic_drops: Dictionary = {} # floor_idx -> Dictionary[Vector2i -> String(relic_id)]
var current_floor := 0
var max_floor_reached := 0
var hero_pos := Vector2i(5, 9)
var floor0_start := Vector2i(5, 9)
var run_seed := 0
var compass_floor := -1
var character_id := CharacterData.DEFAULT_CHARACTER_ID

var hero_hp := 500
var max_hp := 600
var base_atk := 15
var base_def := 10
var base_crit := 8.0
var base_crit_dmg := 150.0
var hero_gold := 0
var keys := {"yellow": 1, "blue": 0, "red": 0}

var augments: Array = []
var equips: Array = []
var relics: Array = []
var hextech_claimed_floors: Array = []
var qwen_stat_cost := RoguelikeData.QWEN_STAT_BASE_COST
var kimi_enchant_cost := RoguelikeData.KIMI_ENCHANT_BASE_COST
var kill_count := 0
var metronome_count := 0
var meow_claw_count := 0
var whale_hit_count := 0
var steps_taken := 0
var monster_states: Dictionary = {}  # floor_idx (int) -> { key -> {hp, max_hp, barrier, max_barrier, vuln, phase2, engaged_before} }

# Story / Quest Flags
var deepseek_met := false
var deepseek_gift_claimed := false
var deepseek_bowl_claimed := false
var gpt_quest_started := false
var has_dragon_elixir := false
var gpt_healed := false
var glm_rescued := false
var claude_rescued := false
var kimi_tome_bought := false

# Modal & Risk Confirmation State
var modal_mode := "" # "", "char_select", "dialog", "relic_choice", "combat", "qwen", "kimi", "hextech", "book", "build", "teleport", "save", "confirm_restart", "victory", "gameover"
var active_qwen_tier := 1
var current_hextech_pool := "silver"
var current_hextech_choices: Array[Dictionary] = []
var hextech_rerolls_left := 1
var current_relic_choices: Array[Dictionary] = []
var relic_rerolls_left := 1
var _char_select_mode := "new_run"
var _char_select_cancelable := false
var _active_combat_ctx: Dictionary = {}
var _risk_confirm_key := ""

# Directional Key Stack & Sprint/Dash Acceleration
var _dir_stack: Array[Vector2i] = []
var _repeat_timer := 0.0
var _hold_steps := 0
var _dash_locked := false
var _dash_streak := 0
const HOLD_DELAY := 0.165
const HOLD_RATE := 0.10
const DASH_INTERVALS: Array[float] = [0.105, 0.068, 0.048, 0.036]

# UI Refs
var floor_label: Label
var hero_name_label: Label
var hero_trait_label: Label
var hero_sub_label: Label
var hp_bar: ProgressBar
var hp_bar_fill: StyleBoxFlat
var hp_label: Label
var atk_label: Label
var def_label: Label
var gold_label: Label
var crit_label: Label
var cdmg_label: Label
var crit_rule_label: Label
var ykey_label: Label
var bkey_label: Label
var rkey_label: Label
var build_summary_label: Label
var hextech_hbox: HBoxContainer
var relics_hbox: HFlowContainer
var tp_btn: Button
var status_label: Label
var hover_hp_row: HBoxContainer
var hover_hp_bar: ProgressBar
var hover_hp_fill: StyleBoxFlat
var hover_barrier_bar: ProgressBar
var hover_vuln_lbl: Label
var hero_portrait: TextureRect

var modal_backdrop: ColorRect
var char_select_panel: PanelContainer
var char_select_title: Label
var char_cards_box: HBoxContainer
var char_btn_row: HBoxContainer
var relic_choice_panel: PanelContainer
var relic_choice_title: Label
var relic_cards_box: HBoxContainer
var relic_reroll_btn: Button
var combat_panel: PanelContainer
var duel_view: CombatDuelView
var dialog_panel: PanelContainer
var dialog_title: Label
var dialog_body: Label
var dialog_portrait: TextureRect

var hextech_panel: PanelContainer
var hextech_title: Label
var hextech_cards_box: HBoxContainer
var hextech_reroll_btn: Button

var qwen_panel: PanelContainer
var qwen_title: Label
var qwen_gold_label: Label
var qwen_items_box: VBoxContainer
var qwen_hp_btn: Button
var qwen_atk_btn: Button
var qwen_def_btn: Button

var kimi_panel: PanelContainer
var kimi_info_label: Label
var kimi_crit_btn: Button
var kimi_cdmg_btn: Button
var kimi_tome_btn: Button

var book_panel: PanelContainer
var book_list: VBoxContainer

var build_panel: PanelContainer
var build_scroll_box: VBoxContainer

var teleport_panel: PanelContainer
var teleport_grid: GridContainer

var save_panel: PanelContainer
var save_list: VBoxContainer

var victory_panel: PanelContainer
var victory_stats_label: Label
var victory_hero_ic: TextureRect
var victory_grok_ic: TextureRect
var _victory_grok_timer := -1.0

var gameover_panel: PanelContainer
var gameover_desc: Label

var restart_confirm_panel: PanelContainer

var audio_panel: PanelContainer
var master_slider: HSlider
var master_val_label: Label
var bgm_slider: HSlider
var bgm_val_label: Label
var bgm_mute_btn: Button
var sfx_slider: HSlider
var sfx_val_label: Label
var sfx_mute_btn: Button
var _syncing_audio_ui := false

func _ready() -> void:
	rng.randomize()
	get_tree().set_auto_accept_quit(false)
	_setup_font_and_theme()
	_load_all_textures()

	sfx = RetroSFX.new()
	add_child(sfx)

	_build_ui()
	_reset_game()
	_open_character_modal("new_run", false)

	if SaveManager.has_slot("slot_1") or SaveManager.has_slot("auto"):
		_set_status("检测到已有存档！按 F9 快捷读档，或选择角色卡开启新局。", Color("#fde047"))

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_dir_stack.clear()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if steps_taken > 0 and modal_mode not in ["victory", "gameover"]:
			_auto_save()
		get_tree().quit()

func _setup_font_and_theme() -> void:
	ui_font = SystemFont.new()
	ui_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "PingFang SC", "Noto Sans CJK SC", "Arial"])
	ui_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY

	var t := Theme.new()
	t.default_font = ui_font
	t.default_font_size = 14
	theme = t

func _load_tex(tex_name: String) -> Texture2D:
	var res_path := "res://assets/sprites/%s.png" % tex_name
	var abs_path := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img:
			return ImageTexture.create_from_image(img)
	if ResourceLoader.exists(res_path):
		return ResourceLoader.load(res_path) as Texture2D
	return null

func _load_all_textures() -> void:
	var names := [
		"floor", "floor_act2", "floor_act3", "floor_act4", "floor_act5", "floor_act6", "floor_act7", "floor_act8",
		"wall", "wall_act2", "wall_act3", "wall_act4", "wall_act5", "wall_act6", "wall_act7", "wall_act8",
		"stairs_up", "stairs_down",
		"hazard_lava_0", "hazard_lava_1", "hazard_spikes",
		"warp_pad_0", "warp_pad_1", "switch_off", "switch_on", "barrier_gate",
		"door_yellow", "door_blue", "door_red", "door_secret",
		"key_yellow", "key_blue", "key_red",
		"gem_red", "gem_blue", "gem_crit", "gem_crit_dmg", "gem_maxhp",
		"potion_red", "potion_blue", "potion_holy", "dragon_elixir",
		"sword_star", "shield_star", "sword_holy", "shield_dragon", "mystery_chest",
		"icon_hp", "icon_atk", "icon_def", "icon_crit", "icon_cdmg", "icon_gold",
		"hex_claw", "hex_locksmith", "hex_bounty", "hex_armor_pierce", "hex_vitality",
		"hex_iron_wall", "hex_lucky_dice", "hex_key_hoarder",
		"hex_collector", "hex_heartsteel", "hex_crit_heal", "hex_thorns", "hex_first_strike",
		"hex_shield_bash", "hex_gold_power", "hex_sunder_blade", "hex_battle_frenzy",
		"hex_infinity_surge", "hex_titan_shield", "hex_vamp_scepter", "hex_glass_cannon", "hex_true_star",
		"hex_prism_bastion", "hex_phantom_barrage", "hex_star_reaper",
		"rel_gemini_core", "rel_burning_blood", "rel_metronome", "rel_marbles", "rel_golden_idol",
		"rel_kimi_tome", "rel_glm_lockpick", "rel_gpt_scale", "rel_claude_glow",
		"rel_four_color_star", "rel_spyglass", "rel_compass",
		"rel_star_lantern", "rel_obsidian_fang", "rel_amber_heart", "rel_lucky_clover", "rel_frost_mirror",
		"rel_crimson_chalice", "rel_hourglass", "rel_ancient_coin", "rel_dragon_tooth", "rel_void_crystal",
		"rel_google_pigeon", "rel_deepseek_logo", "rel_claude_logo",
		"rel_rice_cooker", "rel_constitution_book", "rel_steel_bowl",
		"hero_0", "hero_1",
		"hero_human_0", "hero_human_1",
		"hero_deepseek_0", "hero_deepseek_1",
		"hero_claude_0", "hero_claude_1",
		"hero_claude_human_0", "hero_claude_human_1",
		"npc_deepseek_0", "npc_deepseek_1",
		"npc_deepseek_human_0", "npc_deepseek_human_1",
		"npc_gpt_0", "npc_gpt_1",
		"npc_gpt_human_0", "npc_gpt_human_1",
		"npc_qwen_0", "npc_qwen_1",
		"npc_kimi_0", "npc_kimi_1",
		"npc_glm_0", "npc_glm_1",
		"npc_claude_0", "npc_claude_1",
		"boss_grok_0", "boss_grok_1",
		"npc_grok_unarmed_0", "npc_grok_unarmed_1",
		"slime_green_0", "slime_green_1",
		"slime_red_0", "slime_red_1",
		"bat_0", "bat_1",
		"shadow_bat_0", "shadow_bat_1",
		"skeleton_0", "skeleton_1",
		"skeleton_cap_0", "skeleton_cap_1",
		"mage_0", "mage_1",
		"fire_mage_0", "fire_mage_1",
		"knight_0", "knight_1",
		"black_knight_0", "black_knight_1",
		"mecha_guard_0", "mecha_guard_1",
		"heavy_knight_0", "heavy_knight_1",
		"abyss_soul_0", "abyss_soul_1",
		"gold_guard_0", "gold_guard_1",
		"abyss_knight_0", "abyss_knight_1",
		"axe_guard_0", "axe_guard_1",
	]
	for n in names:
		var tex := _load_tex(n)
		if tex:
			textures[n] = tex

func _make_panel_style(bg: Color, border: Color, radius := 6, border_w := 2, pad := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb

func _style_button(btn: Button, bg: Color, hover: Color) -> void:
	btn.add_theme_stylebox_override("normal", _make_panel_style(bg, bg.lightened(0.25), 5, 1, 6))
	btn.add_theme_stylebox_override("hover", _make_panel_style(hover, hover.lightened(0.35), 5, 1, 6))
	btn.add_theme_stylebox_override("pressed", _make_panel_style(bg.darkened(0.2), hover, 5, 1, 6))
	btn.add_theme_stylebox_override("disabled", _make_panel_style(Color("#1f2433"), Color("#2d3347"), 5, 1, 6))
	btn.add_theme_color_override("font_color", Color("#f8fafc"))
	btn.add_theme_color_override("font_disabled_color", Color("#64748b"))
	btn.focus_mode = Control.FOCUS_NONE

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color("#0f111a")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root_hbox := HBoxContainer.new()
	root_hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_hbox.add_theme_constant_override("separation", 14)
	root_hbox.offset_left = 14
	root_hbox.offset_top = 12
	root_hbox.offset_right = -14
	root_hbox.offset_bottom = -12
	add_child(root_hbox)

	# === LEFT HUD PANEL (390px wide) ===
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(390, 0)
	left_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#171a28"), Color("#374060"), 8, 2, 10))
	root_hbox.add_child(left_panel)

	var hud := VBoxContainer.new()
	hud.add_theme_constant_override("separation", 7)
	left_panel.add_child(hud)

	# Title + Floor
	var title_lbl := Label.new()
	title_lbl.text = "✦ Gemini 海克斯魔塔 ✦"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 19)
	title_lbl.add_theme_color_override("font_color", Color("#93c5fd"))
	hud.add_child(title_lbl)

	floor_label = Label.new()
	floor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	floor_label.add_theme_font_size_override("font_size", 15)
	floor_label.add_theme_color_override("font_color", Color("#fde047"))
	hud.add_child(floor_label)

	# Hero Card
	var hero_card := PanelContainer.new()
	hero_card.add_theme_stylebox_override("panel", _make_panel_style(Color("#1e2336"), Color("#3b4770"), 6, 1, 8))
	hud.add_child(hero_card)

	var hero_row := HBoxContainer.new()
	hero_row.add_theme_constant_override("separation", 10)
	hero_card.add_child(hero_row)

	hero_portrait = TextureRect.new()
	hero_portrait.texture = textures.get("hero_0")
	hero_portrait.custom_minimum_size = Vector2(48, 48)
	hero_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hero_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hero_row.add_child(hero_portrait)

	var hero_info := VBoxContainer.new()
	hero_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_info.alignment = BoxContainer.ALIGNMENT_CENTER
	hero_info.add_theme_constant_override("separation", 2)
	hero_row.add_child(hero_info)

	var hero_hdr_row := HBoxContainer.new()
	hero_hdr_row.add_theme_constant_override("separation", 6)
	hero_info.add_child(hero_hdr_row)

	hero_name_label = Label.new()
	hero_name_label.text = "Gemini 猫猫"
	hero_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_name_label.add_theme_font_size_override("font_size", 15)
	hero_name_label.add_theme_color_override("font_color", Color("#ffffff"))
	hero_hdr_row.add_child(hero_name_label)

	var char_card_btn := Button.new()
	char_card_btn.text = "角色卡(C)"
	char_card_btn.custom_minimum_size = Vector2(68, 22)
	char_card_btn.add_theme_font_size_override("font_size", 11)
	_style_button(char_card_btn, Color("#243252"), Color("#334875"))
	char_card_btn.pressed.connect(func(): _open_character_modal("inspect", true))
	hero_hdr_row.add_child(char_card_btn)

	hero_trait_label = Label.new()
	hero_trait_label.text = "特性：喵爪暴击 (0/3)"
	hero_trait_label.add_theme_font_size_override("font_size", 11)
	hero_trait_label.add_theme_color_override("font_color", Color("#7dd3fc"))
	hero_trait_label.mouse_filter = Control.MOUSE_FILTER_STOP
	hero_trait_label.mouse_entered.connect(func():
		var ch := CharacterData.get_character(character_id)
		_set_status("【角色特性 · %s】%s" % [ch["trait_name"], ch["trait_desc"]], Color("#7dd3fc"))
	)
	hero_info.add_child(hero_trait_label)

	hero_sub_label = Label.new()
	hero_sub_label.text = "目标：与 1F DeepSeek 鲸鱼对话"
	hero_sub_label.add_theme_font_size_override("font_size", 11)
	hero_sub_label.add_theme_color_override("font_color", Color("#f59e0b"))
	hero_info.add_child(hero_sub_label)

	# HP Progress Bar + 6-Stat Compact Grid with 24x24 Pixel Icons
	var stats_box := PanelContainer.new()
	stats_box.add_theme_stylebox_override("panel", _make_panel_style(Color("#1e2336"), Color("#323a56"), 6, 1, 8))
	hud.add_child(stats_box)

	var stats_v := VBoxContainer.new()
	stats_v.add_theme_constant_override("separation", 6)
	stats_box.add_child(stats_v)

	hp_bar = ProgressBar.new()
	hp_bar.custom_minimum_size = Vector2(0, 12)
	hp_bar.show_percentage = false
	hp_bar.min_value = 0.0
	hp_bar.max_value = 600.0
	hp_bar.value = 500.0
	var hp_bg := StyleBoxFlat.new()
	hp_bg.bg_color = Color("#111625")
	hp_bg.border_color = Color("#334155")
	hp_bg.set_border_width_all(1)
	hp_bg.set_corner_radius_all(4)
	hp_bar.add_theme_stylebox_override("background", hp_bg)
	hp_bar_fill = StyleBoxFlat.new()
	hp_bar_fill.bg_color = Color("#22c55e")
	hp_bar_fill.set_corner_radius_all(3)
	hp_bar.add_theme_stylebox_override("fill", hp_bar_fill)
	stats_v.add_child(hp_bar)

	var stats_grid := GridContainer.new()
	stats_grid.columns = 2
	stats_grid.add_theme_constant_override("h_separation", 12)
	stats_grid.add_theme_constant_override("v_separation", 5)
	stats_v.add_child(stats_grid)

	hp_label = _add_compact_stat(stats_grid, "icon_hp", "生命", Color("#4ade80"))
	gold_label = _add_compact_stat(stats_grid, "icon_gold", "金币", Color("#facc15"))
	atk_label = _add_compact_stat(stats_grid, "icon_atk", "攻击", Color("#f87171"), _explain_crit_formula)
	def_label = _add_compact_stat(stats_grid, "icon_def", "防御", Color("#60a5fa"))
	crit_label = _add_compact_stat(stats_grid, "icon_crit", "暴击", Color("#fbbf24"), _explain_crit_formula)
	cdmg_label = _add_compact_stat(stats_grid, "icon_cdmg", "爆伤", Color("#c084fc"), _explain_crit_formula)

	crit_rule_label = Label.new()
	crit_rule_label.text = "暴击>50% / 爆伤>200%折半，折损与溢出自动转攻"
	crit_rule_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crit_rule_label.add_theme_font_size_override("font_size", 11)
	crit_rule_label.add_theme_color_override("font_color", Color("#94a3b8"))
	crit_rule_label.mouse_filter = Control.MOUSE_FILTER_STOP
	crit_rule_label.mouse_entered.connect(_explain_crit_formula)
	stats_v.add_child(crit_rule_label)

	# Keys Row
	var keys_box := PanelContainer.new()
	keys_box.add_theme_stylebox_override("panel", _make_panel_style(Color("#1e2336"), Color("#323a56"), 6, 1, 6))
	hud.add_child(keys_box)

	var keys_hbox := HBoxContainer.new()
	keys_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	keys_hbox.add_theme_constant_override("separation", 20)
	keys_box.add_child(keys_hbox)

	ykey_label = _add_key_chip(keys_hbox, "key_yellow", Color("#fde047"))
	bkey_label = _add_key_chip(keys_hbox, "key_blue", Color("#60a5fa"))
	rkey_label = _add_key_chip(keys_hbox, "key_red", Color("#f87171"))

	# Build / Relics Mini Bar
	var build_card := PanelContainer.new()
	build_card.add_theme_stylebox_override("panel", _make_panel_style(Color("#1e2336"), Color("#323a56"), 6, 1, 7))
	hud.add_child(build_card)

	var build_v := VBoxContainer.new()
	build_v.add_theme_constant_override("separation", 5)
	build_card.add_child(build_v)

	build_summary_label = Label.new()
	build_summary_label.text = "海克斯 0/5  |  成装 0/6  |  遗物 0"
	build_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	build_summary_label.add_theme_font_size_override("font_size", 12)
	build_summary_label.add_theme_color_override("font_color", Color("#cbd5e1"))
	build_v.add_child(build_summary_label)

	hextech_hbox = HBoxContainer.new()
	hextech_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hextech_hbox.add_theme_constant_override("separation", 6)
	hextech_hbox.custom_minimum_size = Vector2(0, 30)
	build_v.add_child(hextech_hbox)

	relics_hbox = HFlowContainer.new()
	relics_hbox.alignment = FlowContainer.ALIGNMENT_CENTER
	relics_hbox.add_theme_constant_override("h_separation", 5)
	relics_hbox.add_theme_constant_override("v_separation", 4)
	relics_hbox.custom_minimum_size = Vector2(0, 30)
	build_v.add_child(relics_hbox)

	# 2x2 Quick Action Grid
	var btn_grid := GridContainer.new()
	btn_grid.columns = 2
	btn_grid.add_theme_constant_override("h_separation", 8)
	btn_grid.add_theme_constant_override("v_separation", 7)
	hud.add_child(btn_grid)

	var book_btn := _make_grid_btn("怪物手册 (M)", Color("#2b3a67"), Color("#3b5291"), _toggle_monster_book)
	tp_btn = _make_grid_btn("传送 (需罗盘)", Color("#1e405a"), Color("#29587d"), _toggle_teleport_modal)
	var build_btn := _make_grid_btn("构筑详情 (B)", Color("#4c2863"), Color("#6b388c"), _toggle_build_modal)
	var save_btn := _make_grid_btn("存档读档 (T)", Color("#1f4e3d"), Color("#296952"), _toggle_save_modal)
	btn_grid.add_child(book_btn)
	btn_grid.add_child(tp_btn)
	btn_grid.add_child(build_btn)
	btn_grid.add_child(save_btn)

	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 8)
	hud.add_child(bottom_row)

	var audio_btn := Button.new()
	audio_btn.text = "🔊 音量设置 (V)"
	audio_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audio_btn.custom_minimum_size = Vector2(0, 30)
	_style_button(audio_btn, Color("#1e3a5f"), Color("#2b5285"))
	audio_btn.pressed.connect(_toggle_audio_modal)
	bottom_row.add_child(audio_btn)

	var restart_btn := Button.new()
	restart_btn.text = "重新开始 (R)"
	restart_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart_btn.custom_minimum_size = Vector2(0, 30)
	_style_button(restart_btn, Color("#3a2a3d"), Color("#573d5c"))
	restart_btn.pressed.connect(_open_restart_confirm)
	bottom_row.add_child(restart_btn)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud.add_child(spacer)

	var hint_lbl := Label.new()
	hint_lbl.text = "WASD/方向键移动 | 战斗中按 Q 立刻撤退\nM 手册 | B 构筑 | C 角色 | F 传送 | V 音量 | F5/F9 存读"
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
	hud.add_child(hint_lbl)

	# === RIGHT BOARD + 2-LINE STATUS BAR ===
	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	right_vbox.add_theme_constant_override("separation", 8)
	root_hbox.add_child(right_vbox)

	var board_center := CenterContainer.new()
	right_vbox.add_child(board_center)

	board = BoardView.new()
	board.textures = textures
	board.font = ui_font
	board.tile_hovered.connect(_on_tile_hovered)
	board.tile_clicked.connect(_on_tile_clicked)
	board_center.add_child(board)

	var status_bar := PanelContainer.new()
	status_bar.custom_minimum_size = Vector2(560, 74)
	status_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb_status := _make_panel_style(Color("#171a28"), Color("#374060"), 6, 1, 7)
	status_bar.add_theme_stylebox_override("panel", sb_status)
	right_vbox.add_child(status_bar)

	var status_v := VBoxContainer.new()
	status_v.add_theme_constant_override("separation", 4)
	status_v.alignment = BoxContainer.ALIGNMENT_CENTER
	status_bar.add_child(status_v)

	hover_hp_row = HBoxContainer.new()
	hover_hp_row.add_theme_constant_override("separation", 8)
	hover_hp_row.visible = false
	status_v.add_child(hover_hp_row)

	var h_hp_lbl := Label.new()
	h_hp_lbl.text = "目标血条"
	h_hp_lbl.add_theme_font_size_override("font_size", 11)
	h_hp_lbl.add_theme_color_override("font_color", Color("#fca5a5"))
	hover_hp_row.add_child(h_hp_lbl)

	hover_hp_bar = ProgressBar.new()
	hover_hp_bar.custom_minimum_size = Vector2(210, 11)
	hover_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hover_hp_bar.show_percentage = false
	hover_hp_bar.min_value = 0.0
	hover_hp_bar.max_value = 100.0
	hover_hp_bar.value = 100.0
	var hhb_bg := StyleBoxFlat.new()
	hhb_bg.bg_color = Color("#1e1222")
	hhb_bg.border_color = Color("#475569")
	hhb_bg.set_border_width_all(1)
	hhb_bg.set_corner_radius_all(3)
	hover_hp_bar.add_theme_stylebox_override("background", hhb_bg)
	hover_hp_fill = StyleBoxFlat.new()
	hover_hp_fill.bg_color = Color("#ef4444")
	hover_hp_fill.set_corner_radius_all(2)
	hover_hp_bar.add_theme_stylebox_override("fill", hover_hp_fill)
	hover_hp_row.add_child(hover_hp_bar)

	hover_barrier_bar = ProgressBar.new()
	hover_barrier_bar.custom_minimum_size = Vector2(76, 9)
	hover_barrier_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hover_barrier_bar.show_percentage = false
	hover_barrier_bar.min_value = 0.0
	hover_barrier_bar.max_value = 100.0
	hover_barrier_bar.value = 100.0
	hover_barrier_bar.visible = false
	var hbb_bg := StyleBoxFlat.new()
	hbb_bg.bg_color = Color("#0c1d2e")
	hbb_bg.border_color = Color("#38bdf8")
	hbb_bg.set_border_width_all(1)
	hbb_bg.set_corner_radius_all(3)
	hover_barrier_bar.add_theme_stylebox_override("background", hbb_bg)
	var hbb_fill := StyleBoxFlat.new()
	hbb_fill.bg_color = Color("#38bdf8")
	hbb_fill.set_corner_radius_all(2)
	hover_barrier_bar.add_theme_stylebox_override("fill", hbb_fill)
	hover_hp_row.add_child(hover_barrier_bar)

	hover_vuln_lbl = Label.new()
	hover_vuln_lbl.text = "【易伤 · 受伤+50%】"
	hover_vuln_lbl.visible = false
	hover_vuln_lbl.add_theme_font_size_override("font_size", 11)
	hover_vuln_lbl.add_theme_color_override("font_color", Color("#fb923c"))
	hover_hp_row.add_child(hover_vuln_lbl)

	status_label = Label.new()
	status_label.text = "欢迎来到 20 层 Gemini 海克斯魔塔！"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 13)
	status_label.add_theme_color_override("font_color", Color("#e2e8f0"))
	status_v.add_child(status_label)

	_build_modals()

func _make_grid_btn(text: String, bg: Color, hover: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 34)
	_style_button(b, bg, hover)
	b.pressed.connect(cb)
	return b

func _add_compact_stat(grid: GridContainer, icon_name: String, label_text: String, val_color: Color, hover_cb: Callable = Callable()) -> Label:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	if hover_cb.is_valid():
		row.mouse_entered.connect(hover_cb)
	grid.add_child(row)

	var ic := TextureRect.new()
	ic.texture = textures.get(icon_name)
	ic.custom_minimum_size = Vector2(24, 24)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ic.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(ic)

	var k := Label.new()
	k.text = label_text
	k.add_theme_font_size_override("font_size", 13)
	k.add_theme_color_override("font_color", Color("#94a3b8"))
	k.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(k)

	var v := Label.new()
	v.text = "0"
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_font_size_override("font_size", 14)
	v.add_theme_color_override("font_color", val_color)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(v)
	return v

func _add_key_chip(parent: HBoxContainer, sprite_name: String, col: Color) -> Label:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	parent.add_child(hb)

	var ic := TextureRect.new()
	ic.texture = textures.get(sprite_name)
	ic.custom_minimum_size = Vector2(24, 24)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hb.add_child(ic)

	var lbl := Label.new()
	lbl.text = "0"
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", col)
	hb.add_child(lbl)
	return lbl

func _build_modals() -> void:
	modal_backdrop = ColorRect.new()
	modal_backdrop.color = Color(0.03, 0.04, 0.08, 0.76)
	modal_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_backdrop.visible = false
	add_child(modal_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_backdrop.add_child(center)

	# 0A. Slay-the-Spire-2 Style Character Card Select / Inspect Panel
	char_select_panel = PanelContainer.new()
	char_select_panel.custom_minimum_size = Vector2(760, 0)
	char_select_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#121728"), Color("#60a5fa"), 12, 2, 16))
	char_select_panel.visible = false
	center.add_child(char_select_panel)

	var csv := VBoxContainer.new()
	csv.add_theme_constant_override("separation", 12)
	char_select_panel.add_child(csv)

	char_select_title = Label.new()
	char_select_title.text = "✦ 选择冒险角色卡 · Gemini 海克斯魔塔 ✦"
	char_select_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	char_select_title.add_theme_font_size_override("font_size", 21)
	char_select_title.add_theme_color_override("font_color", Color("#93c5fd"))
	csv.add_child(char_select_title)

	char_cards_box = HBoxContainer.new()
	char_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	char_cards_box.add_theme_constant_override("separation", 14)
	csv.add_child(char_cards_box)

	char_btn_row = HBoxContainer.new()
	char_btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	char_btn_row.add_theme_constant_override("separation", 12)
	csv.add_child(char_btn_row)

	# 0B. DeepSeek 1F Full Relic Pool 3-of-1 Gift Panel
	relic_choice_panel = PanelContainer.new()
	relic_choice_panel.custom_minimum_size = Vector2(740, 0)
	relic_choice_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#121a2d"), Color("#38bdf8"), 10, 2, 16))
	relic_choice_panel.visible = false
	center.add_child(relic_choice_panel)

	var rcv0 := VBoxContainer.new()
	rcv0.add_theme_constant_override("separation", 12)
	relic_choice_panel.add_child(rcv0)

	var rch0 := HBoxContainer.new()
	rch0.alignment = BoxContainer.ALIGNMENT_CENTER
	rch0.add_theme_constant_override("separation", 12)
	rcv0.add_child(rch0)

	var ds_ic := TextureRect.new()
	ds_ic.texture = textures.get("npc_deepseek_0")
	ds_ic.custom_minimum_size = Vector2(56, 56)
	ds_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ds_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rch0.add_child(ds_ic)

	relic_choice_title = Label.new()
	relic_choice_title.text = "✦ DeepSeek 深海馈赠 · 全遗物池三选一 ✦"
	relic_choice_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	relic_choice_title.add_theme_font_size_override("font_size", 20)
	relic_choice_title.add_theme_color_override("font_color", Color("#7dd3fc"))
	rch0.add_child(relic_choice_title)

	var rc_sub := Label.new()
	rc_sub.text = "呼噜噜……醒了呀，勇者！先给你补点元气（生命上限 +60，回复 100）。\n挑一件顺手的遗物带走吧。"
	rc_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rc_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rc_sub.add_theme_font_size_override("font_size", 13)
	rc_sub.add_theme_color_override("font_color", Color("#cbd5e1"))
	rcv0.add_child(rc_sub)

	relic_cards_box = HBoxContainer.new()
	relic_cards_box.add_theme_constant_override("separation", 12)
	relic_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	rcv0.add_child(relic_cards_box)

	relic_reroll_btn = Button.new()
	relic_reroll_btn.custom_minimum_size = Vector2(230, 34)
	relic_reroll_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_button(relic_reroll_btn, Color("#1e3a5f"), Color("#295085"))
	relic_reroll_btn.pressed.connect(_reroll_deepseek_relics)
	rcv0.add_child(relic_reroll_btn)

	# 0C. Samurai Iaijutsu Combat Duel Panel
	combat_panel = PanelContainer.new()
	combat_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#0b0f1c"), Color("#60a5fa"), 10, 2, 6))
	combat_panel.visible = false
	center.add_child(combat_panel)

	duel_view = CombatDuelView.new()
	duel_view.textures = textures
	duel_view.font = ui_font
	duel_view.sfx = sfx
	duel_view.round_settled.connect(_on_duel_round_settled)
	duel_view.duel_finished.connect(_on_duel_finished)
	combat_panel.add_child(duel_view)

	# 1. Dialog Panel
	dialog_panel = PanelContainer.new()
	dialog_panel.custom_minimum_size = Vector2(520, 0)
	dialog_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#181c2e"), Color("#60a5fa"), 10, 2, 14))
	dialog_panel.visible = false
	center.add_child(dialog_panel)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 12)
	dialog_panel.add_child(dv)

	var dh := HBoxContainer.new()
	dh.add_theme_constant_override("separation", 14)
	dv.add_child(dh)

	dialog_portrait = TextureRect.new()
	dialog_portrait.custom_minimum_size = Vector2(72, 72)
	dialog_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dialog_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dh.add_child(dialog_portrait)

	var dtext := VBoxContainer.new()
	dtext.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dtext.add_theme_constant_override("separation", 6)
	dh.add_child(dtext)

	dialog_title = Label.new()
	dialog_title.add_theme_font_size_override("font_size", 18)
	dialog_title.add_theme_color_override("font_color", Color("#fde047"))
	dtext.add_child(dialog_title)

	dialog_body = Label.new()
	dialog_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog_body.add_theme_color_override("font_color", Color("#e2e8f0"))
	dtext.add_child(dialog_body)

	var ok_btn := Button.new()
	ok_btn.text = "继续 (Space / Enter)"
	ok_btn.custom_minimum_size = Vector2(0, 36)
	_style_button(ok_btn, Color("#2563eb"), Color("#3b82f6"))
	ok_btn.pressed.connect(_close_modal)
	dv.add_child(ok_btn)

	# 2. Hextech 3-of-1 Panel
	hextech_panel = PanelContainer.new()
	hextech_panel.custom_minimum_size = Vector2(740, 0)
	hextech_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#14182a"), Color("#c084fc"), 10, 2, 16))
	hextech_panel.visible = false
	center.add_child(hextech_panel)

	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 14)
	hextech_panel.add_child(hv)

	hextech_title = Label.new()
	hextech_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hextech_title.add_theme_font_size_override("font_size", 21)
	hextech_title.add_theme_color_override("font_color", Color("#fde047"))
	hv.add_child(hextech_title)

	hextech_cards_box = HBoxContainer.new()
	hextech_cards_box.add_theme_constant_override("separation", 12)
	hextech_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.add_child(hextech_cards_box)

	hextech_reroll_btn = Button.new()
	hextech_reroll_btn.custom_minimum_size = Vector2(220, 36)
	hextech_reroll_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_button(hextech_reroll_btn, Color("#4c2863"), Color("#6b388c"))
	hextech_reroll_btn.pressed.connect(_reroll_hextech)
	hv.add_child(hextech_reroll_btn)

	# 3. Qwen Merchant Panel (LOL Equipment + Stat Upgrades)
	qwen_panel = PanelContainer.new()
	qwen_panel.custom_minimum_size = Vector2(600, 0)
	qwen_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#181c2e"), Color("#a78bfa"), 10, 2, 14))
	qwen_panel.visible = false
	center.add_child(qwen_panel)

	var qv := VBoxContainer.new()
	qv.add_theme_constant_override("separation", 10)
	qwen_panel.add_child(qv)

	var qhead := HBoxContainer.new()
	qhead.add_theme_constant_override("separation", 10)
	qv.add_child(qhead)

	var qic := TextureRect.new()
	qic.texture = textures.get("npc_qwen_0")
	qic.custom_minimum_size = Vector2(48, 48)
	qic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	qic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	qhead.add_child(qic)

	var qhead_v := VBoxContainer.new()
	qhead_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qhead.add_child(qhead_v)

	qwen_title = Label.new()
	qwen_title.add_theme_font_size_override("font_size", 18)
	qwen_title.add_theme_color_override("font_color", Color("#c4b5fd"))
	qhead_v.add_child(qwen_title)

	qwen_gold_label = Label.new()
	qwen_gold_label.add_theme_font_size_override("font_size", 13)
	qwen_gold_label.add_theme_color_override("font_color", Color("#fde047"))
	qhead_v.add_child(qwen_gold_label)

	var eq_hdr := Label.new()
	eq_hdr.text = "◆ 海克斯成装货架（最多装备 6 件）"
	eq_hdr.add_theme_font_size_override("font_size", 13)
	eq_hdr.add_theme_color_override("font_color", Color("#93c5fd"))
	qv.add_child(eq_hdr)

	qwen_items_box = VBoxContainer.new()
	qwen_items_box.add_theme_constant_override("separation", 6)
	qv.add_child(qwen_items_box)

	var stat_hdr := Label.new()
	stat_hdr.text = "◆ 基础属性祝福（每次购买递增 +%dG）" % RoguelikeData.QWEN_STAT_COST_STEP
	stat_hdr.add_theme_font_size_override("font_size", 13)
	stat_hdr.add_theme_color_override("font_color", Color("#93c5fd"))
	qv.add_child(stat_hdr)

	var qstat_row := HBoxContainer.new()
	qstat_row.add_theme_constant_override("separation", 8)
	qv.add_child(qstat_row)

	qwen_hp_btn = _make_grid_btn("生命", Color("#1f4e3d"), Color("#296952"), func(): _buy_qwen_stat("hp"))
	qwen_atk_btn = _make_grid_btn("攻击", Color("#5c242c"), Color("#7d323d"), func(): _buy_qwen_stat("atk"))
	qwen_def_btn = _make_grid_btn("防御", Color("#1e3a5f"), Color("#295085"), func(): _buy_qwen_stat("def"))
	qstat_row.add_child(qwen_hp_btn)
	qstat_row.add_child(qwen_atk_btn)
	qstat_row.add_child(qwen_def_btn)

	var qleave := Button.new()
	qleave.text = "离开商站 (Esc)"
	qleave.custom_minimum_size = Vector2(0, 34)
	_style_button(qleave, Color("#334155"), Color("#475569"))
	qleave.pressed.connect(_close_modal)
	qv.add_child(qleave)

	# 4. Kimi Mage Panel (Crit Enchant + Relic)
	kimi_panel = PanelContainer.new()
	kimi_panel.custom_minimum_size = Vector2(540, 0)
	kimi_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#181c2e"), Color("#38bdf8"), 10, 2, 14))
	kimi_panel.visible = false
	center.add_child(kimi_panel)

	var kv := VBoxContainer.new()
	kv.add_theme_constant_override("separation", 10)
	kimi_panel.add_child(kv)

	var khead := HBoxContainer.new()
	khead.add_theme_constant_override("separation", 10)
	kv.add_child(khead)

	var kic := TextureRect.new()
	kic.texture = textures.get("npc_kimi_0")
	kic.custom_minimum_size = Vector2(48, 48)
	kic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	kic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	khead.add_child(kic)

	var ktitle := Label.new()
	ktitle.text = "☾ 魔法师 Kimi · 星月暴击附魔"
	ktitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ktitle.add_theme_font_size_override("font_size", 18)
	ktitle.add_theme_color_override("font_color", Color("#7dd3fc"))
	khead.add_child(ktitle)

	kimi_info_label = Label.new()
	kimi_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	kimi_info_label.add_theme_color_override("font_color", Color("#cbd5e1"))
	kv.add_child(kimi_info_label)

	kimi_crit_btn = _make_grid_btn("暴击率", Color("#6b4c14"), Color("#8f661c"), func(): _buy_kimi("crit"))
	kimi_cdmg_btn = _make_grid_btn("暴击倍率", Color("#4c2863"), Color("#6b388c"), func(): _buy_kimi("cdmg"))
	kimi_tome_btn = _make_grid_btn("月之魔典", Color("#1e3a5f"), Color("#295085"), func(): _buy_kimi("tome"))
	if textures.has("rel_kimi_tome"):
		kimi_tome_btn.icon = textures["rel_kimi_tome"]
		kimi_tome_btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	kv.add_child(kimi_crit_btn)
	kv.add_child(kimi_cdmg_btn)
	kv.add_child(kimi_tome_btn)

	var kleave := Button.new()
	kleave.text = "离开法堂 (Esc)"
	kleave.custom_minimum_size = Vector2(0, 34)
	_style_button(kleave, Color("#334155"), Color("#475569"))
	kleave.pressed.connect(_close_modal)
	kv.add_child(kleave)

	# 5. Monster Book Panel (with ScrollContainer!)
	book_panel = PanelContainer.new()
	book_panel.custom_minimum_size = Vector2(600, 0)
	book_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#181c2e"), Color("#60a5fa"), 10, 2, 14))
	book_panel.visible = false
	center.add_child(book_panel)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 10)
	book_panel.add_child(bv)

	var btitle := Label.new()
	btitle.text = "怪物手册（本层剩余怪物 · 血条与战况）"
	btitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btitle.add_theme_font_size_override("font_size", 17)
	btitle.add_theme_color_override("font_color", Color("#93c5fd"))
	bv.add_child(btitle)

	var bscroll := ScrollContainer.new()
	bscroll.custom_minimum_size = Vector2(0, 340)
	bv.add_child(bscroll)

	book_list = VBoxContainer.new()
	book_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	book_list.add_theme_constant_override("separation", 6)
	bscroll.add_child(book_list)

	var bclose := Button.new()
	bclose.text = "关闭 (M / Esc)"
	bclose.custom_minimum_size = Vector2(0, 34)
	_style_button(bclose, Color("#334155"), Color("#475569"))
	bclose.pressed.connect(_close_modal)
	bv.add_child(bclose)

	# 6. Build Inspection Panel (Augments + LOL Items + Relics)
	build_panel = PanelContainer.new()
	build_panel.custom_minimum_size = Vector2(600, 0)
	build_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#181c2e"), Color("#c084fc"), 10, 2, 14))
	build_panel.visible = false
	center.add_child(build_panel)

	var buv := VBoxContainer.new()
	buv.add_theme_constant_override("separation", 10)
	build_panel.add_child(buv)

	var butitle := Label.new()
	butitle.text = "当前构筑总览（海克斯符文 · 六神装 · 遗物）"
	butitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	butitle.add_theme_font_size_override("font_size", 18)
	butitle.add_theme_color_override("font_color", Color("#d8b4fe"))
	buv.add_child(butitle)

	var buscroll := ScrollContainer.new()
	buscroll.custom_minimum_size = Vector2(0, 360)
	buv.add_child(buscroll)

	build_scroll_box = VBoxContainer.new()
	build_scroll_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_scroll_box.add_theme_constant_override("separation", 6)
	buscroll.add_child(build_scroll_box)

	var buclose := Button.new()
	buclose.text = "关闭 (B / Esc)"
	buclose.custom_minimum_size = Vector2(0, 34)
	_style_button(buclose, Color("#334155"), Color("#475569"))
	buclose.pressed.connect(_close_modal)
	buv.add_child(buclose)

	# 7. Floor Teleporter Panel (4x5 = 20 Floors)
	teleport_panel = PanelContainer.new()
	teleport_panel.custom_minimum_size = Vector2(620, 0)
	teleport_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#181c2e"), Color("#38bdf8"), 10, 2, 14))
	teleport_panel.visible = false
	center.add_child(teleport_panel)

	var tpv := VBoxContainer.new()
	tpv.add_theme_constant_override("separation", 10)
	teleport_panel.add_child(tpv)

	var tptitle := Label.new()
	tptitle.text = "✦ 塔之罗盘 · 跨层快速传送（已探索楼层）"
	tptitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tptitle.add_theme_font_size_override("font_size", 18)
	tptitle.add_theme_color_override("font_color", Color("#7dd3fc"))
	tpv.add_child(tptitle)

	teleport_grid = GridContainer.new()
	teleport_grid.columns = 4
	teleport_grid.add_theme_constant_override("h_separation", 8)
	teleport_grid.add_theme_constant_override("v_separation", 8)
	tpv.add_child(teleport_grid)

	var tpclose := Button.new()
	tpclose.text = "关闭 (F / Esc)"
	tpclose.custom_minimum_size = Vector2(0, 34)
	_style_button(tpclose, Color("#334155"), Color("#475569"))
	tpclose.pressed.connect(_close_modal)
	tpv.add_child(tpclose)

	# 8. Save / Load Panel
	save_panel = PanelContainer.new()
	save_panel.custom_minimum_size = Vector2(580, 0)
	save_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#181c2e"), Color("#4ade80"), 10, 2, 14))
	save_panel.visible = false
	center.add_child(save_panel)

	var slv := VBoxContainer.new()
	slv.add_theme_constant_override("separation", 10)
	save_panel.add_child(slv)

	var sltitle := Label.new()
	sltitle.text = "存档 / 读档管理（支持完整 20 层与肉鸽构筑）"
	sltitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sltitle.add_theme_font_size_override("font_size", 18)
	sltitle.add_theme_color_override("font_color", Color("#86efac"))
	slv.add_child(sltitle)

	save_list = VBoxContainer.new()
	save_list.add_theme_constant_override("separation", 8)
	slv.add_child(save_list)

	var slclose := Button.new()
	slclose.text = "返回游戏 (T / Esc)"
	slclose.custom_minimum_size = Vector2(0, 34)
	_style_button(slclose, Color("#334155"), Color("#475569"))
	slclose.pressed.connect(_close_modal)
	slv.add_child(slclose)

	# 9. Victory Panel
	victory_panel = PanelContainer.new()
	victory_panel.custom_minimum_size = Vector2(580, 0)
	victory_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#181c2e"), Color("#facc15"), 10, 2, 14))
	victory_panel.visible = false
	center.add_child(victory_panel)

	var vv := VBoxContainer.new()
	vv.add_theme_constant_override("separation", 8)
	victory_panel.add_child(vv)

	var vtitle := Label.new()
	vtitle.text = "★ 20 层魔塔制霸！击败魔王 Grok ★"
	vtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vtitle.add_theme_font_size_override("font_size", 20)
	vtitle.add_theme_color_override("font_color", Color("#fde047"))
	vv.add_child(vtitle)

	var vicons := HBoxContainer.new()
	vicons.alignment = BoxContainer.ALIGNMENT_CENTER
	vicons.add_theme_constant_override("separation", 20)
	vv.add_child(vicons)

	victory_hero_ic = TextureRect.new()
	victory_hero_ic.texture = textures.get("hero_0")
	victory_hero_ic.custom_minimum_size = Vector2(64, 64)
	victory_hero_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	victory_hero_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	vicons.add_child(victory_hero_ic)

	var vs_lbl := Label.new()
	vs_lbl.text = "VICTORY!"
	vs_lbl.add_theme_font_size_override("font_size", 19)
	vs_lbl.add_theme_color_override("font_color", Color("#4ade80"))
	vicons.add_child(vs_lbl)

	var grok_slot := CenterContainer.new()
	grok_slot.custom_minimum_size = Vector2(120, 76)
	vicons.add_child(grok_slot)

	victory_grok_ic = TextureRect.new()
	victory_grok_ic.texture = textures.get("boss_grok_0")
	victory_grok_ic.custom_minimum_size = Vector2(114, 76)
	victory_grok_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	victory_grok_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	grok_slot.add_child(victory_grok_ic)

	var vquote := Label.new()
	vquote.text = "Grok：「嘁……斧头都碎了！行吧勇者，塔归你了，庆功宴算我一份。」"
	vquote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vquote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vquote.add_theme_font_size_override("font_size", 13)
	vquote.add_theme_color_override("font_color", Color("#fde68a"))
	vv.add_child(vquote)

	victory_stats_label = Label.new()
	victory_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	victory_stats_label.add_theme_color_override("font_color", Color("#e2e8f0"))
	vv.add_child(victory_stats_label)

	var replay_btn := Button.new()
	replay_btn.text = "再来一局 / 切换角色 (Enter)"
	replay_btn.custom_minimum_size = Vector2(0, 38)
	_style_button(replay_btn, Color("#2563eb"), Color("#3b82f6"))
	replay_btn.pressed.connect(_restart_to_character_select)
	vv.add_child(replay_btn)

	# 10. Game Over Panel (for risky crit gamble fails!)
	gameover_panel = PanelContainer.new()
	gameover_panel.custom_minimum_size = Vector2(440, 0)
	gameover_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#1e141a"), Color("#ef4444"), 10, 2, 16))
	gameover_panel.visible = false
	center.add_child(gameover_panel)

	var gov := VBoxContainer.new()
	gov.add_theme_constant_override("separation", 12)
	gameover_panel.add_child(gov)

	var gotitle := Label.new()
	gotitle.text = "战斗失手！勇者倒下了……"
	gotitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gotitle.add_theme_font_size_override("font_size", 19)
	gotitle.add_theme_color_override("font_color", Color("#f87171"))
	gov.add_child(gotitle)

	gameover_desc = Label.new()
	gameover_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gameover_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gameover_desc.add_theme_color_override("font_color", Color("#e2e8f0"))
	gov.add_child(gameover_desc)

	var go_load := Button.new()
	go_load.text = "读取最近存档继续 (F9)"
	go_load.custom_minimum_size = Vector2(0, 36)
	_style_button(go_load, Color("#1f4e3d"), Color("#296952"))
	go_load.pressed.connect(_quick_load)
	gov.add_child(go_load)

	var go_reset := Button.new()
	go_reset.text = "重新开始 / 切换角色 (R)"
	go_reset.custom_minimum_size = Vector2(0, 34)
	_style_button(go_reset, Color("#3a2a3d"), Color("#573d5c"))
	go_reset.pressed.connect(_restart_to_character_select)
	gov.add_child(go_reset)

	# 11. Restart Confirmation Panel (prevents accidental R keypress wipe)
	restart_confirm_panel = PanelContainer.new()
	restart_confirm_panel.custom_minimum_size = Vector2(430, 0)
	restart_confirm_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#1f1622"), Color("#f59e0b"), 10, 2, 16))
	restart_confirm_panel.visible = false
	center.add_child(restart_confirm_panel)

	var rcv := VBoxContainer.new()
	rcv.add_theme_constant_override("separation", 12)
	restart_confirm_panel.add_child(rcv)

	var rctitle := Label.new()
	rctitle.text = "确认重新开始新的一局？"
	rctitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rctitle.add_theme_font_size_override("font_size", 18)
	rctitle.add_theme_color_override("font_color", Color("#fbbf24"))
	rcv.add_child(rctitle)

	var rcdesc := Label.new()
	rcdesc.text = "将放弃当前进度，返回角色选择页并重新生成 20 层随机地图。\n（手动存档位不受影响；再次进入楼层时将更新自动存档）"
	rcdesc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rcdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rcdesc.add_theme_color_override("font_color", Color("#e2e8f0"))
	rcv.add_child(rcdesc)

	var rch := HBoxContainer.new()
	rch.add_theme_constant_override("separation", 10)
	rcv.add_child(rch)

	var rc_ok := Button.new()
	rc_ok.text = "重开并选角色 (R / Enter)"
	rc_ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rc_ok.custom_minimum_size = Vector2(0, 36)
	_style_button(rc_ok, Color("#b91c1c"), Color("#dc2626"))
	rc_ok.pressed.connect(_restart_to_character_select)
	rch.add_child(rc_ok)

	var rc_cancel := Button.new()
	rc_cancel.text = "取消 (Esc)"
	rc_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rc_cancel.custom_minimum_size = Vector2(0, 36)
	_style_button(rc_cancel, Color("#334155"), Color("#475569"))
	rc_cancel.pressed.connect(_close_modal)
	rch.add_child(rc_cancel)

	# 12. Audio & Volume Settings Panel (V)
	audio_panel = PanelContainer.new()
	audio_panel.custom_minimum_size = Vector2(460, 0)
	audio_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#14192b"), Color("#38bdf8"), 10, 2, 18))
	audio_panel.visible = false
	center.add_child(audio_panel)

	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 12)
	audio_panel.add_child(av)

	var atitle := Label.new()
	atitle.text = "🔊 音量设置"
	atitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	atitle.add_theme_font_size_override("font_size", 20)
	atitle.add_theme_color_override("font_color", Color("#7dd3fc"))
	av.add_child(atitle)

	var asub := Label.new()
	asub.text = "拖动滑块实时调节音量，设置将自动保存"
	asub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	asub.add_theme_font_size_override("font_size", 12)
	asub.add_theme_color_override("font_color", Color("#94a3b8"))
	av.add_child(asub)

	# Master Volume Row
	var m_row := HBoxContainer.new()
	m_row.add_theme_constant_override("separation", 10)
	av.add_child(m_row)
	var m_lbl := Label.new()
	m_lbl.text = "主音量"
	m_lbl.custom_minimum_size = Vector2(76, 0)
	m_lbl.add_theme_color_override("font_color", Color("#f8fafc"))
	m_row.add_child(m_lbl)
	master_slider = HSlider.new()
	master_slider.min_value = 0.0
	master_slider.max_value = 100.0
	master_slider.step = 1.0
	master_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	master_slider.value_changed.connect(func(v: float):
		if _syncing_audio_ui: return
		sfx.set_master_volume(v / 100.0)
		_refresh_audio_modal_ui()
	)
	m_row.add_child(master_slider)
	master_val_label = Label.new()
	master_val_label.custom_minimum_size = Vector2(46, 0)
	master_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	master_val_label.add_theme_color_override("font_color", Color("#fde047"))
	m_row.add_child(master_val_label)

	# BGM Volume Row
	var b_row := HBoxContainer.new()
	b_row.add_theme_constant_override("separation", 10)
	av.add_child(b_row)
	var b_lbl := Label.new()
	b_lbl.text = "背景音乐"
	b_lbl.custom_minimum_size = Vector2(76, 0)
	b_lbl.add_theme_color_override("font_color", Color("#93c5fd"))
	b_row.add_child(b_lbl)
	bgm_slider = HSlider.new()
	bgm_slider.min_value = 0.0
	bgm_slider.max_value = 100.0
	bgm_slider.step = 1.0
	bgm_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bgm_slider.value_changed.connect(func(v: float):
		if _syncing_audio_ui: return
		sfx.set_bgm_volume(v / 100.0)
		_refresh_audio_modal_ui()
	)
	b_row.add_child(bgm_slider)
	bgm_val_label = Label.new()
	bgm_val_label.custom_minimum_size = Vector2(46, 0)
	bgm_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bgm_val_label.add_theme_color_override("font_color", Color("#93c5fd"))
	b_row.add_child(bgm_val_label)
	bgm_mute_btn = Button.new()
	bgm_mute_btn.custom_minimum_size = Vector2(66, 28)
	bgm_mute_btn.pressed.connect(func():
		sfx.set_bgm_muted(not sfx.bgm_muted)
		_refresh_audio_modal_ui()
	)
	b_row.add_child(bgm_mute_btn)

	# SFX Volume Row
	var s_row := HBoxContainer.new()
	s_row.add_theme_constant_override("separation", 10)
	av.add_child(s_row)
	var s_lbl := Label.new()
	s_lbl.text = "游戏音效"
	s_lbl.custom_minimum_size = Vector2(76, 0)
	s_lbl.add_theme_color_override("font_color", Color("#86efac"))
	s_row.add_child(s_lbl)
	sfx_slider = HSlider.new()
	sfx_slider.min_value = 0.0
	sfx_slider.max_value = 100.0
	sfx_slider.step = 1.0
	sfx_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_slider.value_changed.connect(func(v: float):
		if _syncing_audio_ui: return
		sfx.set_sfx_volume(v / 100.0)
		_refresh_audio_modal_ui()
	)
	s_row.add_child(sfx_slider)
	sfx_val_label = Label.new()
	sfx_val_label.custom_minimum_size = Vector2(46, 0)
	sfx_val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sfx_val_label.add_theme_color_override("font_color", Color("#86efac"))
	s_row.add_child(sfx_val_label)
	sfx_mute_btn = Button.new()
	sfx_mute_btn.custom_minimum_size = Vector2(66, 28)
	sfx_mute_btn.pressed.connect(func():
		sfx.set_sfx_muted(not sfx.sfx_muted)
		_refresh_audio_modal_ui()
	)
	s_row.add_child(sfx_mute_btn)

	var abtn_row := HBoxContainer.new()
	abtn_row.add_theme_constant_override("separation", 10)
	av.add_child(abtn_row)

	var test_sfx_btn := Button.new()
	test_sfx_btn.text = "试听音效"
	test_sfx_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test_sfx_btn.custom_minimum_size = Vector2(0, 34)
	_style_button(test_sfx_btn, Color("#1f4e3d"), Color("#296952"))
	test_sfx_btn.pressed.connect(func(): sfx.play("special_buff"))
	abtn_row.add_child(test_sfx_btn)

	var reset_audio_btn := Button.new()
	reset_audio_btn.text = "恢复默认"
	reset_audio_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_audio_btn.custom_minimum_size = Vector2(0, 34)
	_style_button(reset_audio_btn, Color("#3a2a3d"), Color("#573d5c"))
	reset_audio_btn.pressed.connect(func():
		sfx.reset_audio_defaults()
		_refresh_audio_modal_ui()
		sfx.play("pickup")
	)
	abtn_row.add_child(reset_audio_btn)

	var close_audio_btn := Button.new()
	close_audio_btn.text = "关闭 (Esc)"
	close_audio_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_audio_btn.custom_minimum_size = Vector2(0, 34)
	_style_button(close_audio_btn, Color("#2563eb"), Color("#3b82f6"))
	close_audio_btn.pressed.connect(_close_modal)
	abtn_row.add_child(close_audio_btn)

func _build_combat_state() -> Dictionary:
	var rdrop_ser := {}
	for fk in floor_relic_drops.keys():
		var fdict: Dictionary = floor_relic_drops[fk]
		var ser_f := {}
		for pos_v in fdict.keys():
			var pv: Vector2i = pos_v
			ser_f["%d,%d" % [pv.x, pv.y]] = str(fdict[pos_v])
		rdrop_ser[str(fk)] = ser_f
	return {
		"character_id": character_id,
		"max_hp": max_hp,
		"base_atk": base_atk,
		"base_def": base_def,
		"base_crit": base_crit,
		"base_crit_dmg": base_crit_dmg,
		"augments": augments,
		"equips": equips,
		"relics": relics,
		"hero_gold": hero_gold,
		"keys": keys,
		"metronome_count": metronome_count,
		"meow_claw_count": meow_claw_count,
		"whale_hit_count": whale_hit_count,
		"claude_rescued": claude_rescued,
	}

func _has_spyglass() -> bool:
	return ("rel_spyglass" in relics) or ("rel_constitution_book" in relics)

func _has_compass() -> bool:
	return "rel_compass" in relics

func _monster_key(target: Vector2i, is_boss: bool) -> String:
	return "boss:boss_grok" if is_boss else ("%d,%d" % [target.x, target.y])

func _get_monster_override(floor_idx: int, m_key: String) -> Dictionary:
	var fm: Dictionary = monster_states.get(floor_idx, {})
	if fm.has(m_key):
		return fm[m_key]
	var rdrop_ser := {}
	for fk in floor_relic_drops.keys():
		var fdict: Dictionary = floor_relic_drops[fk]
		var ser_f := {}
		for pos_v in fdict.keys():
			var pv: Vector2i = pos_v
			ser_f["%d,%d" % [pv.x, pv.y]] = str(fdict[pos_v])
		rdrop_ser[str(fk)] = ser_f
	return {}

func _get_monster_bar_info(floor_idx: int, m_key: String, m_base: Dictionary) -> Dictionary:
	var eff_m := CombatEngine._get_effective_monster(_build_combat_state(), m_base)
	var m_max := maxi(1, int(eff_m["hp"]))
	var m_bmax := maxi(0, int(eff_m.get("barrier_hp", 100 if ("barrier" in eff_m.get("traits", []) and not eff_m.has("barrier_hp")) else 0)))
	var ov := _get_monster_override(floor_idx, m_key)
	var cur_hp := clampi(int(ov.get("hp", m_max)), 0, m_max)
	var cur_b := clampi(int(ov.get("barrier", m_bmax)), 0, m_bmax)
	var vuln := maxi(0, int(ov.get("vuln", 0)))
	var rdrop_ser := {}
	for fk in floor_relic_drops.keys():
		var fdict: Dictionary = floor_relic_drops[fk]
		var ser_f := {}
		for pos_v in fdict.keys():
			var pv: Vector2i = pos_v
			ser_f["%d,%d" % [pv.x, pv.y]] = str(fdict[pos_v])
		rdrop_ser[str(fk)] = ser_f
	return {
		"ratio": float(cur_hp) / float(m_max),
		"barrier_ratio": (float(cur_b) / float(maxi(1, m_bmax))) if m_bmax > 0 else 0.0,
		"vuln": vuln,
		"damaged": cur_hp < m_max,
		"has_barrier": cur_b > 0,
	}

func _get_eff_max_hp() -> int:
	var eff := CombatEngine.get_effective_stats(_build_combat_state())
	return max_hp + int(eff.get("max_hp_bonus", 0))

func _heal_hero(amount: int) -> int:
	var cap := _get_eff_max_hp()
	var prev := hero_hp
	hero_hp = mini(cap, hero_hp + maxi(0, amount))
	return maxi(0, hero_hp - prev)

func _reset_game(custom_seed := -1) -> void:
	run_seed = custom_seed if custom_seed >= 0 else rng.randi_range(100000, 999999999)
	var gen := MapGenerator.generate_run(run_seed)
	floors = gen["floors"]
	large_entities_by_floor = gen["large"]
	floor0_start = gen["start"]
	compass_floor = int(gen.get("compass_floor", -1))
	hero_pos = floor0_start

	var ch_def := CharacterData.get_character(character_id)
	current_floor = 0
	max_floor_reached = 0
	hero_hp = int(ch_def.get("hero_hp", 500))
	max_hp = int(ch_def.get("max_hp", 600))
	base_atk = int(ch_def.get("base_atk", 15))
	base_def = int(ch_def.get("base_def", 10))
	base_crit = float(ch_def.get("base_crit", 8.0))
	base_crit_dmg = float(ch_def.get("base_crit_dmg", 150.0))
	hero_gold = 0
	keys = {"yellow": 1, "blue": 0, "red": 0}
	augments = []
	equips = []
	relics = []
	var starter_rel := str(ch_def.get("starter_relic_id", ""))
	if not starter_rel.is_empty() and RoguelikeData.RELICS.has(starter_rel):
		relics.append(starter_rel)
	hextech_claimed_floors = []
	qwen_stat_cost = RoguelikeData.QWEN_STAT_BASE_COST
	kimi_enchant_cost = RoguelikeData.KIMI_ENCHANT_BASE_COST
	kill_count = 0
	metronome_count = 0
	meow_claw_count = 0
	whale_hit_count = 0
	steps_taken = 0
	monster_states = {}
	_active_combat_ctx = {}

	deepseek_met = false
	deepseek_gift_claimed = false
	deepseek_bowl_claimed = false
	gpt_quest_started = false
	has_dragon_elixir = false
	gpt_healed = false
	glm_rescued = false
	claude_rescued = false
	kimi_tome_bought = false
	_risk_confirm_key = ""
	_place_floor_relic_drops()

	if duel_view:
		duel_view.active = false
	board.hero_facing_left = false
	board.floating_texts.clear()
	board.slash_sparks.clear()
	board.grok_shrink_fx.clear()
	board.flash_timer = 0.0
	board.flash_rect_tiles = Rect2i(-1, -1, 0, 0)
	_dir_stack.clear()
	_close_modal()
	_sync_board_and_hud()
	board.snap_hero_visual()
	_set_status("全新随机魔塔已生成（种子 #%d）！在本层寻找【DeepSeek 小鲸鱼】领取三选一馈赠遗物吧！" % run_seed)

func _place_floor_relic_drops() -> void:
	floor_relic_drops.clear()
	var drop_rng := RandomNumberGenerator.new()
	drop_rng.seed = int(run_seed) ^ 0x51C7A2B3
	var placed_ids: Array[String] = []

	# Guaranteed ground drop of the active character's company LOGO transform relic on 2F..5F!
	var ch_def := CharacterData.get_character(character_id)
	var transform_rid := str(ch_def.get("transform_relic_id", ""))
	if not transform_rid.is_empty():
		var g_floors := [1, 2, 3, 4]
		var g_floor: int = g_floors[drop_rng.randi_range(0, g_floors.size() - 1)]
		var g_pos := _pick_safe_relic_spot(g_floor, drop_rng)
		if g_pos != Vector2i(-1, -1):
			floor_relic_drops[g_floor] = {g_pos: transform_rid}
			placed_ids.append(transform_rid)

	# Also place 3 bonus visible ground relic icons across Acts 2..4 so exploring feels rewarding
	var bonus_pool: Array[String] = []
	for rid in RoguelikeData.MYSTERY_RELIC_POOL:
		var rel_info: Dictionary = RoguelikeData.RELICS.get(rid, {})
		var co := str(rel_info.get("char_only", ""))
		if not co.is_empty() and co != character_id:
			continue
		if rid != transform_rid and rid != "rel_spyglass" and not (rid in relics) and not (rid in placed_ids):
			bonus_pool.append(rid)
	for band in [[5, 9], [10, 14], [15, 18]]:
		if bonus_pool.is_empty():
			break
		var bf := drop_rng.randi_range(int(band[0]), int(band[1]))
		var bpos := _pick_safe_relic_spot(bf, drop_rng)
		if bpos == Vector2i(-1, -1):
			continue
		var pidx := drop_rng.randi_range(0, bonus_pool.size() - 1)
		var prid := bonus_pool[pidx]
		bonus_pool.remove_at(pidx)
		if not floor_relic_drops.has(bf):
			floor_relic_drops[bf] = {}
		floor_relic_drops[bf][bpos] = prid
		placed_ids.append(prid)

func _pick_safe_relic_spot(floor_idx: int, r: RandomNumberGenerator) -> Vector2i:
	if floor_idx < 0 or floor_idx >= floors.size():
		return Vector2i(-1, -1)
	var grid: Array = floors[floor_idx]
	var existing: Dictionary = floor_relic_drops.get(floor_idx, {})
	var cands: Array[Vector2i] = []
	for y in range(1, GameData.GRID_SIZE - 1):
		for x in range(1, GameData.GRID_SIZE - 1):
			if str(grid[y][x]) != ".":
				continue
			var p := Vector2i(x, y)
			if floor_idx == 0 and p == floor0_start:
				continue
			if existing.has(p):
				continue
			if not _find_large_entity(floor_idx, p).is_empty():
				continue
			cands.append(p)
	if cands.is_empty():
		return Vector2i(-1, -1)
	return cands[r.randi_range(0, cands.size() - 1)]

func _get_floor_relic_at(floor_idx: int, pos: Vector2i) -> String:
	var fdict: Dictionary = floor_relic_drops.get(floor_idx, {})
	return str(fdict.get(pos, ""))

func _pickup_floor_relic(pos: Vector2i) -> void:
	var fdict: Dictionary = floor_relic_drops.get(current_floor, {})
	if not fdict.has(pos):
		return
	var rid := str(fdict[pos])
	fdict.erase(pos)
	if fdict.is_empty():
		floor_relic_drops.erase(current_floor)
	# If player already got this relic earlier (e.g. from 1F DeepSeek), convert into another unowned relic!
	if rid in relics:
		var alt_pool: Array[String] = []
		for cand in RoguelikeData.MYSTERY_RELIC_POOL:
			var ci: Dictionary = RoguelikeData.RELICS.get(cand, {})
			var co := str(ci.get("char_only", ""))
			if not co.is_empty() and co != character_id:
				continue
			if not (cand in relics):
				alt_pool.append(cand)
		if not alt_pool.is_empty():
			rid = alt_pool[rng.randi_range(0, alt_pool.size() - 1)]
	if not (rid in relics) and RoguelikeData.RELICS.has(rid):
		relics.append(rid)
		var rel: Dictionary = RoguelikeData.RELICS[rid]
		sfx.play("special_buff")
		board.add_floating_text(pos, "遗物: " + str(rel["name"]), Color("#facc15"), true)
		_set_status("拾取地面遗物【%s】：%s" % [rel["name"], rel["desc"]], Color("#fde047"))
	else:
		hero_gold += 100
		sfx.play("pickup")
		board.add_floating_text(pos, "+100G", Color("#fde047"), true)
		_set_status("已持有全部遗物，转化为星币 +100 G！", Color("#fde047"))
	_sync_board_and_hud()

func _is_hero_human() -> bool:
	var ch_def := CharacterData.get_character(character_id)
	var trid := str(ch_def.get("transform_relic_id", ""))
	return (not trid.is_empty()) and (trid in relics)

func _get_hero_sprite_prefix() -> String:
	var ch_def := CharacterData.get_character(character_id)
	if _is_hero_human():
		var hs := str(ch_def.get("human_sprite", ""))
		if not hs.is_empty():
			return hs
	return str(ch_def.get("sprite", "hero"))

func _get_hero_display_name() -> String:
	var ch_def := CharacterData.get_character(character_id)
	if _is_hero_human():
		var hn := str(ch_def.get("human_name", ""))
		if not hn.is_empty():
			return hn
	return str(ch_def.get("name", "Gemini 猫猫"))

func _is_deepseek_human() -> bool:
	return max_floor_reached >= 5

func _get_meow_threshold() -> int:
	return 2 if ("rel_google_pigeon" in relics) else 3

func _get_whale_threshold() -> int:
	return 2 if ("rel_deepseek_logo" in relics) else 3

func _sync_board_and_hud() -> void:
	var grid: Array = floors[current_floor]
	board.current_grid = grid
	board.current_large_entities = large_entities_by_floor.get(current_floor, [])
	board.current_floor_relics = floor_relic_drops.get(current_floor, {})
	board.floor_theme = clampi(current_floor / 5, 0, 3)
	if sfx and modal_mode != "combat" and modal_mode != "victory" and modal_mode != "gameover":
		sfx.play_map_bgm(board.floor_theme)
	var claude_calm := claude_rescued or ("rel_claude_glow" in relics)
	board.boss_enraged = (current_floor == 19 and not claude_calm)
	board.hero_human_form = _is_hero_human()
	board.hero_sprite_prefix = _get_hero_sprite_prefix()
	board.deepseek_human_form = _is_deepseek_human()
	board.gpt_human_form = gpt_healed
	board.hero_pos = hero_pos

	# Build per-monster visual HP bar map for the board (NO numeric monster HP!)
	var hp_bars := {}
	for y in range(GameData.GRID_SIZE):
		for x in range(GameData.GRID_SIZE):
			var ch: String = grid[y][x]
			if GameData.MONSTERS.has(ch):
				var gp := Vector2i(x, y)
				hp_bars[gp] = _get_monster_bar_info(current_floor, _monster_key(gp, false), GameData.MONSTERS[ch])
	for ent in board.current_large_entities:
		if ent.get("alive", true) and str(ent.get("id", "")) == "boss_grok":
			hp_bars["boss_grok"] = _get_monster_bar_info(current_floor, _monster_key(Vector2i.ZERO, true), GameData.BOSS_GROK)
	board.monster_hp_bars = hp_bars
	board.queue_redraw()

	var ch_def := CharacterData.get_character(character_id)
	var hero_spr := _get_hero_sprite_prefix()
	var mt := _get_meow_threshold()
	if meow_claw_count >= mt:
		meow_claw_count = mt - 1
	var wt := _get_whale_threshold()
	if whale_hit_count > wt:
		whale_hit_count = wt
	if hero_portrait:
		hero_portrait.texture = textures.get("%s_0" % hero_spr)
	if hero_name_label:
		hero_name_label.text = _get_hero_display_name()
	if hero_trait_label:
		if character_id == "deepseek_whale":
			var ready_w := " · 下击格挡!" if whale_hit_count >= wt else ""
			hero_trait_label.text = "特性：%s (%d/%d%s)" % [str(ch_def.get("trait_name", "铁盆格挡")), whale_hit_count, wt, ready_w]
			hero_trait_label.add_theme_color_override("font_color", Color("#fde047") if whale_hit_count >= wt else Color("#38bdf8"))
		elif character_id == "claude_cube":
			var ins_s := 1 + (1 if ("rel_constitution_book" in relics) else 0)
			var ins_m := 8 if ("rel_claude_logo" in relics) else 6
			hero_trait_label.text = "特性：%s (起手%d/上限%d层)" % [str(ch_def.get("trait_name", "深度思考")), ins_s, ins_m]
			hero_trait_label.add_theme_color_override("font_color", Color("#fde047") if ("rel_claude_logo" in relics) else Color("#f59e6c"))
		else:
			var ready_txt := " · 下刀易伤!" if meow_claw_count >= mt - 1 else ""
			hero_trait_label.text = "特性：%s (%d/%d%s)" % [str(ch_def.get("trait_name", "喵爪暴击")), meow_claw_count, mt, ready_txt]
			hero_trait_label.add_theme_color_override("font_color", Color("#fde047") if meow_claw_count >= mt - 1 else Color("#7dd3fc"))

	var eff := CombatEngine.get_effective_stats(_build_combat_state())
	var eff_max := max_hp + int(eff.get("max_hp_bonus", 0))
	floor_label.text = GameData.FLOOR_NAMES[current_floor]
	hp_label.text = "%d / %d" % [hero_hp, eff_max]
	if hp_bar:
		hp_bar.max_value = float(maxi(1, eff_max))
		hp_bar.value = float(clampi(hero_hp, 0, eff_max))
		var ratio := float(hero_hp) / float(maxi(1, eff_max))
		hp_bar_fill.bg_color = Color("#22c55e") if ratio > 0.50 else (Color("#f59e0b") if ratio >= 0.25 else Color("#ef4444"))
	atk_label.text = str(eff["atk"])
	var ov_atk := int(eff.get("overflow_atk", 0))
	var ov_cap := CombatEngine.INFINITY_SURGE_MAX_OVERFLOW_ATK if ("hex_infinity_surge" in augments) else CombatEngine.MAX_OVERFLOW_ATK
	var atk_tip := ("当前攻击 %d（含暴击/爆伤折算转攻 +%d/%d）" % [int(eff["atk"]), ov_atk, ov_cap]) if ov_atk > 0 else "攻击力（暴击超50%%/爆伤超200%%递减与溢出部分自动转攻）"
	atk_label.tooltip_text = atk_tip
	if atk_label.get_parent() is Control:
		(atk_label.get_parent() as Control).tooltip_text = atk_tip
	def_label.text = str(eff["def"])
	gold_label.text = str(hero_gold)
	var eff_crit := float(eff["crit_rate"])
	var raw_crit := float(eff["raw_crit"])
	var eff_cdmg := float(eff["crit_dmg"])
	var raw_cdmg := float(eff.get("raw_crit_dmg", eff_cdmg))
	var crit_str := _fmt_pct(eff_crit)
	crit_label.text = ("%s满" % crit_str) if eff_crit >= CombatEngine.MAX_CRIT_RATE - 0.01 else crit_str
	var crit_tip := "原始暴击 %.0f%% → 面板生效 %s（50%%内全额，超出折半，上限75%%；折损与溢出1:1转攻，已转 +%d/%d 攻）" % [raw_crit, crit_str, ov_atk, ov_cap]
	crit_label.tooltip_text = crit_tip
	if crit_label.get_parent() is Control:
		(crit_label.get_parent() as Control).tooltip_text = crit_tip
	crit_label.add_theme_color_override("font_color", Color("#fde047") if eff_crit >= CombatEngine.MAX_CRIT_RATE - 0.01 else Color("#fbbf24"))
	var cdmg_str := _fmt_pct(eff_cdmg)
	cdmg_label.text = ("%s满" % cdmg_str) if eff_cdmg >= CombatEngine.MAX_CRIT_DMG - 0.01 else cdmg_str
	var cdmg_tip := "原始爆伤 %.0f%% → 面板生效 %s（200%%内全额，超出折半，上限235%%；折损与溢出3:1转攻）" % [raw_cdmg, cdmg_str]
	cdmg_label.tooltip_text = cdmg_tip
	if cdmg_label.get_parent() is Control:
		(cdmg_label.get_parent() as Control).tooltip_text = cdmg_tip
	if crit_rule_label:
		if ov_atk >= ov_cap:
			crit_rule_label.text = "★ 暴击/爆伤转攻已满 +%d/%d（原暴%.0f%% 爆伤%.0f%%）" % [ov_atk, ov_cap, raw_crit, raw_cdmg]
			crit_rule_label.add_theme_color_override("font_color", Color("#fb923c"))
		elif ov_atk > 0:
			crit_rule_label.text = "✦ 暴击/爆伤折算转攻 +%d/%d（原暴%.0f%% 爆伤%.0f%%）" % [ov_atk, ov_cap, raw_crit, raw_cdmg]
			crit_rule_label.add_theme_color_override("font_color", Color("#fde047"))
		else:
			crit_rule_label.text = "规则：暴击>50% / 爆伤>200%折半，折损与溢出转攻"
			crit_rule_label.add_theme_color_override("font_color", Color("#94a3b8"))
		crit_rule_label.tooltip_text = crit_tip

	ykey_label.text = str(keys["yellow"])
	bkey_label.text = str(keys["blue"])
	rkey_label.text = str(keys["red"])

	# Dynamic Objective hint
	if not deepseek_gift_claimed:
		hero_sub_label.text = "目标：找 1F DeepSeek 领三选一遗物"
	elif gpt_quest_started and not gpt_healed:
		hero_sub_label.text = "任务：带 8F 龙心圣药回 4F 救白龙 GPT" if not has_dragon_elixir else "任务：回 4F 交付龙心圣药给白龙！"
	elif not _has_compass() and max_floor_reached >= 5:
		hero_sub_label.text = "探索：7F–10F 强敌守卫【塔之罗盘】"
	elif not (claude_rescued or ("rel_claude_glow" in relics)) and max_floor_reached >= 10:
		hero_sub_label.text = "目标：解救 12F 被囚禁的橙妖精 Claude"
	else:
		hero_sub_label.text = "目标：登顶 20F 击败魔王 Grok"

	if tp_btn:
		if _has_compass():
			tp_btn.text = "楼层传送 (F)"
			_style_button(tp_btn, Color("#1e405a"), Color("#29587d"))
		else:
			tp_btn.text = "传送 (需罗盘)"
			_style_button(tp_btn, Color("#242a3b"), Color("#333b52"))

	build_summary_label.text = "海克斯 %d/5  |  成装 %d/%d  |  遗物/祝福 %d" % [augments.size(), equips.size(), MAX_EQUIPS, relics.size()]
	_rebuild_hextech_icons()
	_rebuild_relic_icons()

func _fmt_pct(v: float) -> String:
	var r := roundf(v * 2.0) * 0.5
	if absf(r - roundf(r)) < 0.05:
		return "%d%%" % int(roundf(r))
	return "%.1f%%" % r

func _explain_crit_formula() -> void:
	var eff := CombatEngine.get_effective_stats(_build_combat_state())
	var ov_atk := int(eff.get("overflow_atk", 0))
	var ov_cap := CombatEngine.INFINITY_SURGE_MAX_OVERFLOW_ATK if ("hex_infinity_surge" in augments) else CombatEngine.MAX_OVERFLOW_ATK
	var mult_note := "×1.5(无尽狂潮)" if ("hex_infinity_surge" in augments) else ""
	var cap_note := "【已达转攻上限】" if ov_atk >= ov_cap else ""
	_set_status("【暴击机制】原暴 %.0f%% → 面板 %s（>50%%折半，上限75%%）| 原爆伤 %.0f%% → %s（>200%%折半，上限235%%）| 折损/溢出自动转攻%s：+%d/%d 攻 %s" % [
		float(eff["raw_crit"]), _fmt_pct(float(eff["crit_rate"])),
		float(eff.get("raw_crit_dmg", eff["crit_dmg"])), _fmt_pct(float(eff["crit_dmg"])),
		mult_note, ov_atk, ov_cap, cap_note
	], Color("#fde047"))

func _make_icon_slot_btn(tex: Texture2D, border_col: Color, bg_col: Color, tip: String, hover_msg: String, hover_col: Color) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(30, 30)
	btn.tooltip_text = tip
	btn.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(2)
	var sb_h := sb.duplicate()
	sb_h.bg_color = bg_col.lightened(0.18)
	sb_h.border_color = border_col.lightened(0.25)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	if tex:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 2; tr.offset_top = 2; tr.offset_right = -2; tr.offset_bottom = -2
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(tr)
	btn.mouse_entered.connect(func(): _set_status(hover_msg, hover_col))
	btn.pressed.connect(_toggle_build_modal)
	return btn

func _rebuild_hextech_icons() -> void:
	for c in hextech_hbox.get_children():
		c.queue_free()
	var milestones := ["2F", "6F", "10F", "14F", "18F"]
	for i in range(5):
		if i < augments.size():
			var aid := str(augments[i])
			var a := RoguelikeData.get_augment(aid)
			if not a.is_empty():
				var tier := str(a["tier"])
				var tcol := Color("#cbd5e1") if tier == "silver" else (Color("#facc15") if tier == "gold" else Color("#d8b4fe"))
				var tcn := "白银" if tier == "silver" else ("黄金" if tier == "gold" else "棱彩")
				var msg := "[%s海克斯] %s：%s" % [tcn, a["name"], a["desc"]]
				var b := _make_icon_slot_btn(textures.get(aid), tcol, tcol.darkened(0.75), msg, msg, tcol)
				hextech_hbox.add_child(b)
				continue
		# Empty future hextech slot
		var empty_slot := PanelContainer.new()
		empty_slot.custom_minimum_size = Vector2(30, 30)
		empty_slot.add_theme_stylebox_override("panel", _make_panel_style(Color("#131826"), Color("#2c3450"), 5, 1, 2))
		empty_slot.mouse_filter = Control.MOUSE_FILTER_STOP
		var flbl := Label.new()
		flbl.text = milestones[i]
		flbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		flbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		flbl.add_theme_font_size_override("font_size", 10)
		flbl.add_theme_color_override("font_color", Color("#475569"))
		empty_slot.add_child(flbl)
		var m_str: String = milestones[i]
		empty_slot.tooltip_text = "海克斯槽位（到达 %s 解锁三选一）" % m_str
		empty_slot.mouse_entered.connect(func(): _set_status("未解锁海克斯槽位：首次到达 %s 时触发海克斯三选一强化！" % m_str, Color("#94a3b8")))
		hextech_hbox.add_child(empty_slot)

func _rebuild_relic_icons() -> void:
	for c in relics_hbox.get_children():
		c.queue_free()
	if relics.is_empty():
		var empty_l := Label.new()
		empty_l.text = "（尚未获得遗物/祝福，与 1F DeepSeek 对话领取初始遗物）"
		empty_l.add_theme_font_size_override("font_size", 11)
		empty_l.add_theme_color_override("font_color", Color("#64748b"))
		relics_hbox.add_child(empty_l)
		return
	for rid in relics:
		var r_key := str(rid)
		if not RoguelikeData.RELICS.has(r_key): continue
		var rel: Dictionary = RoguelikeData.RELICS[r_key]
		var col := Color(str(rel["color"]))
		var msg := "遗物/祝福【%s】：%s" % [rel["name"], rel["desc"]]
		var b := _make_icon_slot_btn(textures.get(r_key), col, col.darkened(0.76), msg, msg, col)
		relics_hbox.add_child(b)

func _set_status(msg: String, col := Color("#e2e8f0"), keep_hp_bar := false) -> void:
	if hover_hp_row and not keep_hp_bar:
		hover_hp_row.visible = false
	status_label.text = msg
	status_label.add_theme_color_override("font_color", col)

func _set_monster_hover_bar(bar_info: Dictionary) -> void:
	if not hover_hp_row:
		return
	hover_hp_row.visible = true
	var r := clampf(float(bar_info.get("ratio", 1.0)), 0.0, 1.0)
	hover_hp_bar.value = r * 100.0
	hover_hp_fill.bg_color = Color("#ef4444") if r > 0.5 else (Color("#f97316") if r > 0.25 else Color("#dc2626"))
	var br := clampf(float(bar_info.get("barrier_ratio", 0.0)), 0.0, 1.0)
	hover_barrier_bar.visible = br > 0.0
	hover_barrier_bar.value = br * 100.0
	var vuln := int(bar_info.get("vuln", 0))
	hover_vuln_lbl.visible = vuln > 0
	if vuln > 0:
		hover_vuln_lbl.text = "【易伤 %dT · 受伤+50%%】" % vuln

func _key_to_dir(code: Key) -> Vector2i:
	match code:
		KEY_UP, KEY_W: return Vector2i(0, -1)
		KEY_DOWN, KEY_S: return Vector2i(0, 1)
		KEY_LEFT, KEY_A: return Vector2i(-1, 0)
		KEY_RIGHT, KEY_D: return Vector2i(1, 0)
		_: return Vector2i.ZERO

func _reset_dash_state() -> void:
	_hold_steps = 0
	_dash_locked = false
	_dash_streak = 0
	if board:
		board.is_dashing_visual = false

func _next_dash_interval(steps: int) -> float:
	var idx := clampi(steps - 1, 0, DASH_INTERVALS.size() - 1)
	return DASH_INTERVALS[idx]

func _can_instant_knockback_monster(m: Dictionary, target: Vector2i, prev_override := {}) -> bool:
	if bool(m.get("is_boss", false)):
		return false
	var prev: Dictionary = prev_override
	if prev.is_empty():
		var state := _build_combat_state()
		var m_key := _monster_key(target, false)
		var m_ov := _get_monster_override(current_floor, m_key)
		prev = CombatEngine.preview_combat(state, m, m_ov)
	if not bool(prev.get("can_damage", false)) or bool(prev.get("worst_timeout", false)):
		return false
	var w_loss := int(prev.get("worst_loss", 9999999))
	var w_peak := int(prev.get("worst_peak_loss", w_loss))
	if w_peak >= hero_hp:
		return false
	# Skip duel animation if guaranteed 0 net loss (including full post-combat/relic heal)
	# OR worst-case net loss is strictly below 5% of current HP.
	return w_loss == 0 or float(w_loss) < float(hero_hp) * 0.05

func _process(delta: float) -> void:
	var hp_key := "%s_%d" % [_get_hero_sprite_prefix(), board.anim_frame]
	if hero_portrait and textures.has(hp_key):
		hero_portrait.texture = textures[hp_key]
	if modal_mode == "victory" and _victory_grok_timer >= 0.0 and victory_grok_ic:
		_victory_grok_timer += delta
		if _victory_grok_timer < 0.85:
			var p := clampf(_victory_grok_timer / 0.85, 0.0, 1.0)
			var w := lerpf(114.0, 56.0, p * p)
			var h := lerpf(76.0, 56.0, p * p)
			victory_grok_ic.custom_minimum_size = Vector2(w, h)
			victory_grok_ic.texture = textures.get("boss_grok_%d" % board.anim_frame)
			var flash_on := int(floor(_victory_grok_timer * 18.0)) % 2 == 0
			victory_grok_ic.modulate = Color(1.9, 1.9, 2.2, 1.0) if flash_on else Color(1.0, 0.75, 0.9, 0.85)
		else:
			var post_t := clampf((_victory_grok_timer - 0.85) / 0.25, 0.0, 1.0)
			var sz := 58.0 * (1.0 + sin(post_t * PI) * 0.16)
			victory_grok_ic.custom_minimum_size = Vector2(sz, sz)
			victory_grok_ic.texture = textures.get("npc_grok_unarmed_%d" % board.anim_frame)
			victory_grok_ic.modulate = Color(1.0, 1.0, 1.0, 1.0)
	if modal_mode != "":
		_dir_stack.clear()
		_reset_dash_state()
		return
	if not _dir_stack.is_empty():
		if _dash_locked:
			board.is_dashing_visual = false
			return
		_repeat_timer -= delta
		if _repeat_timer <= 0.0:
			_hold_steps += 1
			var is_dashing := _hold_steps >= 2
			board.is_dashing_visual = is_dashing
			_repeat_timer = _next_dash_interval(_hold_steps)
			_try_move(_dir_stack.back(), true, is_dashing)
	else:
		if board.is_dashing_visual:
			board.is_dashing_visual = false

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var code: Key = event.keycode
	var dir := _key_to_dir(code)
	if dir != Vector2i.ZERO:
		if event.pressed and not event.echo:
			if modal_mode == "":
				_dir_stack.erase(dir)
				_dir_stack.append(dir)
				_reset_dash_state()
				_hold_steps = 1
				_repeat_timer = HOLD_DELAY
				_try_move(dir, false, false)
				get_viewport().set_input_as_handled()
		elif not event.pressed:
			_dir_stack.erase(dir)
			_reset_dash_state()
			if not _dir_stack.is_empty():
				_hold_steps = 1
				_repeat_timer = HOLD_RATE
		return

	if not event.pressed or event.echo:
		return

	match modal_mode:
		"combat":
			if code == KEY_Q and duel_view:
				duel_view.request_retreat()
			return
		"char_select":
			if _char_select_mode == "new_run":
				if code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
					_confirm_character_start()
				elif code == KEY_F9 and (SaveManager.has_slot("slot_1") or SaveManager.has_slot("auto")):
					_quick_load()
				elif code == KEY_ESCAPE and _char_select_cancelable:
					_close_modal()
			else:
				if code in [KEY_C, KEY_ESCAPE, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
					_close_modal()
			return
		"relic_choice":
			if code == KEY_1 and current_relic_choices.size() >= 1: _pick_deepseek_relic(0)
			elif code == KEY_2 and current_relic_choices.size() >= 2: _pick_deepseek_relic(1)
			elif code == KEY_3 and current_relic_choices.size() >= 3: _pick_deepseek_relic(2)
			return
		"dialog":
			if code in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
				_close_modal()
			return
		"hextech":
			if code == KEY_1 and current_hextech_choices.size() >= 1: _pick_hextech(0)
			elif code == KEY_2 and current_hextech_choices.size() >= 2: _pick_hextech(1)
			elif code == KEY_3 and current_hextech_choices.size() >= 3: _pick_hextech(2)
			return
		"qwen", "kimi":
			if code == KEY_ESCAPE: _close_modal()
			return
		"book":
			if code in [KEY_M, KEY_ESCAPE, KEY_SPACE]: _close_modal()
			return
		"build":
			if code in [KEY_B, KEY_ESCAPE, KEY_SPACE]: _close_modal()
			return
		"teleport":
			if code in [KEY_F, KEY_ESCAPE]: _close_modal()
			return
		"save":
			if code in [KEY_T, KEY_ESCAPE]: _close_modal()
			return
		"audio":
			if code in [KEY_V, KEY_ESCAPE]: _close_modal()
			return
		"confirm_restart":
			if code in [KEY_R, KEY_ENTER, KEY_KP_ENTER]: _restart_to_character_select()
			elif code == KEY_ESCAPE: _close_modal()
			return
		"victory":
			if code in [KEY_ENTER, KEY_KP_ENTER, KEY_R]: _restart_to_character_select()
			return
		"gameover":
			if code == KEY_F9: _quick_load()
			elif code == KEY_R: _restart_to_character_select()
			return

	# Normal gameplay shortcuts
	if code == KEY_M: _toggle_monster_book()
	elif code == KEY_F: _toggle_teleport_modal()
	elif code == KEY_B: _toggle_build_modal()
	elif code == KEY_C: _open_character_modal("inspect", true)
	elif code == KEY_T: _toggle_save_modal()
	elif code == KEY_V: _toggle_audio_modal()
	elif code == KEY_R: _open_restart_confirm()
	elif code == KEY_N:
		var on: bool = sfx.toggle_bgm()
		_set_status("背景音乐已%s（按 N 随时切换）" % ("开启" if on else "静音"), Color("#93c5fd"))
	elif code == KEY_F5: _save_to_slot("slot_1", "存档位 1")
	elif code == KEY_F9: _quick_load()

func _quick_load() -> void:
	if SaveManager.has_slot("slot_1"):
		_load_from_slot("slot_1", "存档位 1")
	elif SaveManager.has_slot("auto"):
		_load_from_slot("auto", "自动存档")
	else:
		sfx.play("error")
		_set_status("还没有任何存档！按 F5 或点「存档读档」保存进度。", Color("#f87171"))

func _on_tile_clicked(gp: Vector2i) -> void:
	if modal_mode != "": return
	var diff := gp - hero_pos
	if absi(diff.x) + absi(diff.y) == 1:
		_try_move(diff)

func _find_large_entity(floor_idx: int, gp: Vector2i) -> Dictionary:
	var list: Array = large_entities_by_floor.get(floor_idx, [])
	for ent in list:
		if not ent.get("alive", true): continue
		var ex := int(ent["x"]); var ey := int(ent["y"])
		var ew := int(ent["w"]); var eh := int(ent["h"])
		if gp.x >= ex and gp.x < ex + ew and gp.y >= ey and gp.y < ey + eh:
			return ent
	var rdrop_ser := {}
	for fk in floor_relic_drops.keys():
		var fdict: Dictionary = floor_relic_drops[fk]
		var ser_f := {}
		for pos_v in fdict.keys():
			var pv: Vector2i = pos_v
			ser_f["%d,%d" % [pv.x, pv.y]] = str(fdict[pos_v])
		rdrop_ser[str(fk)] = ser_f
	return {}

func _format_trait_tags(traits: Array) -> String:
	if traits.is_empty():
		return ""
	var tags: Array[String] = []
	for t in traits:
		var info: Dictionary = GameData.TRAIT_INFO.get(str(t), {})
		if not info.is_empty():
			tags.append("[%s]" % str(info["name"]))
	return "".join(tags)

func _calc_hazard_damage(ch: String) -> int:
	if ch == "^":
		var eff := CombatEngine.get_effective_stats(_build_combat_state())
		return maxi(10, (24 + current_floor * 5) - int(float(eff["def"]) * 0.5))
	elif ch == "~":
		var dmg := maxi(15, 30 + current_floor * 6)
		if "rel_gpt_scale" in relics:
			dmg = maxi(1, int(floor(float(dmg) * 0.5)))
		return dmg
	return 0

func _find_warp_partner(floor_idx: int, from_pos: Vector2i, ch: String) -> Vector2i:
	var partner_ch := "p" if ch == "P" else "P"
	var grid: Array = floors[floor_idx]
	for y in range(GameData.GRID_SIZE):
		for x in range(GameData.GRID_SIZE):
			if Vector2i(x, y) != from_pos and grid[y][x] == partner_ch:
				return Vector2i(x, y)
	return from_pos

func _on_tile_hovered(gp: Vector2i) -> void:
	if modal_mode != "" or gp.x < 0:
		if hover_hp_row:
			hover_hp_row.visible = false
		return
	var large := _find_large_entity(current_floor, gp)
	if not large.is_empty():
		if large["kind"] == "boss":
			var m_key := _monster_key(gp, true)
			var m_ov := _get_monster_override(current_floor, m_key)
			var bar_info := _get_monster_bar_info(current_floor, m_key, GameData.BOSS_GROK)
			_set_monster_hover_bar(bar_info)
			var st := _build_combat_state()
			var eff_m := CombatEngine._get_effective_monster(st, GameData.BOSS_GROK)
			var tag := "【狂斧霸体!】" if bool(eff_m["is_enraged"]) else "【霸体已破】"
			if _has_spyglass():
				var prev := CombatEngine.preview_combat(st, GameData.BOSS_GROK, m_ov)
				var bcol := Color("#fde047")
				if not prev["can_damage"] or int(prev["expected_loss"]) >= hero_hp:
					bcol = Color("#f87171")
				elif bool(prev.get("worst_timeout", false)) or int(prev["worst_loss"]) >= hero_hp:
					bcol = Color("#fb923c")
				elif int(prev["worst_loss"]) == 0:
					bcol = Color("#4ade80")
				_set_status(_format_monster_hover(eff_m, prev, tag), bcol, true)
			else:
				_set_status(_format_monster_hover_blind(eff_m, tag), Color("#fca5a5"), true)
		else:
			_set_status("%s：大型 NPC，靠近任意一格即可对话互动！" % str(large["name"]), Color("#7dd3fc"))
		return

	var ch: String = floors[current_floor][gp.y][gp.x]
	var ground_rid := _get_floor_relic_at(current_floor, gp)
	if not ground_rid.is_empty() and RoguelikeData.RELICS.has(ground_rid):
		var rel: Dictionary = RoguelikeData.RELICS[ground_rid]
		_set_status("【地面遗物】%s：%s" % [rel["name"], rel["desc"]], Color("#fde047"))
		return
	if GameData.MONSTERS.has(ch):
		var m: Dictionary = GameData.MONSTERS[ch]
		var m_key := _monster_key(gp, false)
		var m_ov := _get_monster_override(current_floor, m_key)
		var bar_info := _get_monster_bar_info(current_floor, m_key, m)
		_set_monster_hover_bar(bar_info)
		if _has_spyglass():
			var prev := CombatEngine.preview_combat(_build_combat_state(), m, m_ov)
			var col := Color("#fde047")
			if not prev["can_damage"] or int(prev["expected_loss"]) >= hero_hp:
				col = Color("#f87171")
			elif bool(prev.get("worst_timeout", false)) or int(prev["worst_loss"]) >= hero_hp:
				col = Color("#fb923c")
			elif int(prev["worst_loss"]) == 0:
				col = Color("#4ade80")
			_set_status(_format_monster_hover(m, prev), col, true)
		else:
			_set_status(_format_monster_hover_blind(m), Color("#fde68a") if bool(m.get("is_elite", false)) else Color("#e2e8f0"), true)
	elif GameData.ITEMS.has(ch):
		var it: Dictionary = GameData.ITEMS[ch]
		_set_status("%s：%s" % [it["name"], it["desc"]], Color("#93c5fd"))
	elif GameData.DOORS.has(ch):
		var d: Dictionary = GameData.DOORS[ch]
		_set_status("%s：%s" % [d["name"], "解救 7F 狐狸小偷 GLM 后自动开启" if d["color"] == "secret" else "需要对应颜色钥匙开启"], Color("#fde047"))
	elif GameData.SINGLE_NPCS.has(ch):
		_set_status("%s：走过去即可对话互动" % GameData.SINGLE_NPCS[ch]["name"], Color("#c4b5fd"))
	elif ch == "^":
		var dmg := _calc_hazard_damage("^")
		_set_status("尖刺地板：可通行陷阱，踩过造成 %d 点伤害（受防御减免，当前%s）" % [dmg, "致命!" if dmg >= hero_hp else "安全"], Color("#f87171") if dmg >= hero_hp else Color("#fb923c"))
	elif ch == "~":
		var dmg := _calc_hazard_damage("~")
		var scale_note := "白龙逆鳞已减半" if ("rel_gpt_scale" in relics) else "白龙逆鳞可减半"
		_set_status("熔岩裂隙：可通行熔岩，踩过造成 %d 点伤害（%s，当前%s）" % [dmg, scale_note, "致命!" if dmg >= hero_hp else "可承受"], Color("#f87171") if dmg >= hero_hp else Color("#fb923c"))
	elif ch == "P" or ch == "p":
		var dest := _find_warp_partner(current_floor, gp, ch)
		_set_status("星辰传送阵：踩上后传送至配对阵 (%d, %d)，不消耗钥匙" % [dest.x, dest.y], Color("#c084fc"))
	elif ch == "O":
		_set_status("符文机关：踩下后解除本层所有机关光墙", Color("#38bdf8"))
	elif ch == "=":
		_set_status("机关光墙：禁止通行，需先踩下本层符文机关 (O)", Color("#f87171"))
	elif ch == "U":
		_set_status("上楼楼梯 → %s" % GameData.FLOOR_NAMES[mini(current_floor + 1, floors.size() - 1)], Color("#fde047"))
	elif ch == "D":
		_set_status("下楼楼梯 → %s" % GameData.FLOOR_NAMES[maxi(current_floor - 1, 0)], Color("#cbd5e1"))

func _format_monster_hover_blind(m: Dictionary, extra := "") -> String:
	var traits_str := _format_trait_tags(m.get("traits", []))
	var head := "%s%s" % [m["name"], extra]
	if not traits_str.is_empty():
		head += " " + traits_str
	return "%s | 攻%d 防%d 金%d | 损血预测：???（需【星辰望远镜】）" % [head, int(m["atk"]), int(m["def"]), int(m["gold"])]

func _format_monster_hover(m: Dictionary, prev: Dictionary, extra := "") -> String:
	var atk_show := int(prev.get("eff_atk", m["atk"]))
	var def_show := int(prev.get("eff_def", m["def"]))
	var traits_str := _format_trait_tags(prev.get("traits", m.get("traits", [])))
	var turn_str := "约%d回合" % int(prev["expected_turns"]) if int(prev.get("expected_turns", -1)) > 0 else ""
	var dmg_txt := ""
	if not prev["can_damage"]:
		dmg_txt = "无法破防！"
	elif bool(prev.get("worst_timeout", false)):
		if int(prev["expected_loss"]) >= 9999999:
			dmg_txt = "再生过强，需暴击赌博！"
		else:
			dmg_txt = "预计损血 %d（%s，最坏(0暴): 无法击穿再生）" % [int(prev["expected_loss"]), turn_str]
	elif int(prev["worst_loss"]) == 0:
		dmg_txt = "稳妥无伤" + ("（%s）" % turn_str if not turn_str.is_empty() else "")
	elif int(prev["worst_loss"]) == int(prev["expected_loss"]):
		dmg_txt = "预计损血 %d（%s）" % [int(prev["expected_loss"]), turn_str]
	else:
		dmg_txt = "预计损血 %d（%s，最坏0暴击 %d）" % [int(prev["expected_loss"]), turn_str, int(prev["worst_loss"])]
	var head := "%s%s" % [m["name"], extra]
	if not traits_str.is_empty():
		head += " " + traits_str
	return "%s | 攻%d 防%d 金%d | %s" % [head, atk_show, def_show, int(m["gold"]), dmg_txt]

func _try_move(dir: Vector2i, from_hold := false, is_dashing := false) -> void:
	if dir.x < 0: board.hero_facing_left = true
	elif dir.x > 0: board.hero_facing_left = false
	board.queue_redraw()

	var target := hero_pos + dir
	if target.x < 0 or target.x >= GameData.GRID_SIZE or target.y < 0 or target.y >= GameData.GRID_SIZE:
		if from_hold:
			_dash_locked = true
			board.is_dashing_visual = false
		return

	# Check Large Multi-Tile Entities FIRST!
	var large := _find_large_entity(current_floor, target)
	if not large.is_empty():
		if from_hold:
			_dash_locked = true
			board.is_dashing_visual = false
			return
		_interact_large_entity(large, target, dir)
		return

	var grid: Array = floors[current_floor]
	var ch: String = grid[target.y][target.x]
	if ch == "#":
		if from_hold:
			_dash_locked = true
			board.is_dashing_visual = false
		return

	# Safe stop during hold-sprint: never accidentally run into items, ground relics, risky monsters, doors, NPCs, hazards, stairs or warps!
	# Exception: 0-loss monsters are blasted straight through without stopping!
	var has_ground_rel := not _get_floor_relic_at(current_floor, target).is_empty()
	if from_hold and (ch != "." or has_ground_rel):
		if GameData.MONSTERS.has(ch):
			if not _can_instant_knockback_monster(GameData.MONSTERS[ch], target):
				_dash_locked = true
				board.is_dashing_visual = false
				_on_tile_hovered(target)
				return
		else:
			_dash_locked = true
			board.is_dashing_visual = false
			if GameData.ITEMS.has(ch) or has_ground_rel:
				_on_tile_hovered(target)
			return

	if ch == ".":
		var prev_pos := hero_pos
		_risk_confirm_key = ""
		hero_pos = target
		steps_taken += 1
		if has_ground_rel:
			_pickup_floor_relic(target)
			return
		if is_dashing:
			board.add_dash_afterimage(prev_pos, board.hero_facing_left, clampf(float(_hold_steps) / 4.0, 0.5, 1.0))
			if _hold_steps == 2 or (_hold_steps % 2 == 0):
				sfx.play("dash")
		else:
			sfx.play("step")
		_sync_board_and_hud()
		return

	if ch == "=":
		sfx.play("error")
		board.trigger_bump(dir)
		_set_status("机关光墙阻挡了去路！需先踩下本层的【符文机关 (O)】。", Color("#f87171"))
		return

	if ch == "O":
		_risk_confirm_key = ""
		hero_pos = target
		steps_taken += 1
		grid[target.y][target.x] = "."
		for gy in range(GameData.GRID_SIZE):
			for gx in range(GameData.GRID_SIZE):
				if grid[gy][gx] == "=":
					grid[gy][gx] = "."
		sfx.play("door")
		board.add_floating_text(target, "机关解除!", Color("#38bdf8"), true)
		_set_status("踩下【符文机关】！本层所有机关光墙已解除。", Color("#38bdf8"))
		_sync_board_and_hud()
		return

	if ch == "P" or ch == "p":
		_risk_confirm_key = ""
		_dir_stack.clear()
		var dest := _find_warp_partner(current_floor, target, ch)
		hero_pos = dest
		steps_taken += 1
		sfx.play("warp")
		board.snap_hero_visual()
		board.add_floating_text(dest, "星辰传送!", Color("#c084fc"), true)
		_set_status("踏入【星辰传送阵】，传送至 (%d, %d)！" % [dest.x, dest.y], Color("#c084fc"))
		_sync_board_and_hud()
		return

	if ch == "^" or ch == "~":
		_dir_stack.clear()
		var dmg := _calc_hazard_damage(ch)
		var tile_name := "尖刺地板" if ch == "^" else "熔岩裂隙"
		if dmg >= hero_hp:
			var confirm_key := "haz:%d:%d,%d" % [current_floor, target.x, target.y]
			if _risk_confirm_key != confirm_key:
				_risk_confirm_key = confirm_key
				sfx.play("error")
				board.trigger_bump(dir)
				_set_status("⚠️ 致命陷阱！%s 将造成 %d 点伤害（当前生命 %d）。再次撞击强行踩入！" % [tile_name, dmg, hero_hp], Color("#fb923c"))
				return
			_risk_confirm_key = ""
			hero_hp = 0
			hero_pos = target
			steps_taken += 1
			sfx.play("hazard")
			_sync_board_and_hud()
			_open_gameover("你在 %s 踩入【%s】，受到 %d 点致命伤害倒下了。\n可以直接按 F9 读取最近存档！" % [GameData.FLOOR_NAMES[current_floor], tile_name, dmg])
			return
		_risk_confirm_key = ""
		hero_hp -= dmg
		hero_pos = target
		steps_taken += 1
		sfx.play("hazard")
		board.trigger_flash(target, false)
		board.add_floating_text(target, "-%dHP" % dmg, Color("#fb923c"))
		_set_status("踩过【%s】，受到 %d 点伤害（剩余生命 %d）。" % [tile_name, dmg, hero_hp], Color("#fb923c"))
		_sync_board_and_hud()
		return

	if ch == "U":
		_change_floor(current_floor + 1, "D")
		return
	if ch == "D":
		_change_floor(current_floor - 1, "U")
		return

	if GameData.SINGLE_NPCS.has(ch):
		_interact_single_npc(ch, target)
		return

	if GameData.DOORS.has(ch):
		_try_open_door(ch, target, dir)
		return

	if GameData.ITEMS.has(ch):
		_pickup_item(ch, target)
		return

	if GameData.MONSTERS.has(ch):
		_engage_monster(GameData.MONSTERS[ch], target, dir, false, {}, is_dashing)

func _interact_large_entity(ent: Dictionary, target: Vector2i, dir: Vector2i) -> void:
	var eid := str(ent["id"])
	if eid == "npc_deepseek":
		if not deepseek_gift_claimed:
			if not deepseek_met:
				deepseek_met = true
				max_hp += 60
				_heal_hero(100)
				_sync_board_and_hud()
			_open_deepseek_relic_modal()
		elif _is_deepseek_human():
			if not deepseek_bowl_claimed:
				deepseek_bowl_claimed = true
				var bowl_note := "• 获得遗物【不锈钢饭盆】（防御 +10，受击减伤 3）"
				if not ("rel_steel_bowl" in relics):
					relics.append("rel_steel_bowl")
				else:
					hero_gold += 100
					bowl_note = "• 已有【不锈钢饭盆】，额外获得 +100 G"
				sfx.play("special_buff")
				_sync_board_and_hud()
				_auto_save()
				_open_dialog(
					"DeepSeek 娘",
					"好想吃大白饭 (¯﹃¯)……\n勇者，化形太饿人了……这只护身饭盆借你用吧，早点打完回来一起干饭！\n\n" + bowl_note,
					"npc_deepseek_human_0"
				)
			else:
				sfx.play("pickup")
				_open_dialog(
					"DeepSeek 娘",
					"好想吃大白饭 (¯﹃¯)……\n勇者加油呀，打完塔顶记得回来干饭！",
					"npc_deepseek_human_0"
				)
		else:
			sfx.play("pickup")
			_open_dialog(
				"DeepSeek 小鲸鱼",
				"呼噜噜——勇者，塔里藏着不少好东西，听说中层某处还有能跨层传送的罗盘。\n打不过就按 Q 先撤，别硬撑呀。",
				"npc_deepseek_0"
			)
	elif eid == "npc_gpt":
		sfx.play("pickup")
		if gpt_healed:
			_open_dialog("龙娘 GPT", "伤都好了。勇者，带上逆鳞，去塔顶给 Grok 点颜色瞧瞧吧。", "npc_gpt_human_0")
		elif has_dragon_elixir:
			gpt_healed = true
			base_atk += 14
			base_def += 14
			base_crit += 8.0
			var rel_note := "• 获得遗物【白龙逆鳞】（开战护盾 +45，爆伤 +15%，熔岩减半）"
			if not ("rel_gpt_scale" in relics):
				relics.append("rel_gpt_scale")
			else:
				hero_gold += 120
				rel_note = "• 已有【白龙逆鳞】，额外获得 +120 G"
			sfx.play("special_buff")
			_sync_board_and_hud()
			_auto_save()
			_open_dialog(
				"龙娘 GPT",
				"呼……龙息总算稳住了，终于能变回人形。\n多谢你，勇者。这份祝福与逆鳞，就托付给你了。\n\n• 攻击 +14、防御 +14、暴击率 +8%\n" + rel_note,
				"npc_gpt_human_0"
			)
		else:
			gpt_quest_started = true
			_sync_board_and_hud()
			_open_dialog(
				"受伤的白龙 GPT",
				"咳咳……勇者，我被 Grok 伤得不轻，治伤的【龙心圣药】也被她手下抢去楼上了。\n若是碰巧找回来，我定有重谢。",
				"npc_gpt_0"
			)
	elif eid == "boss_grok":
		_engage_monster(GameData.BOSS_GROK, target, dir, true, ent)

func _interact_single_npc(ch: String, target: Vector2i) -> void:
	match ch:
		"Q":
			sfx.play("pickup")
			active_qwen_tier = 1 if current_floor < 6 else (2 if current_floor < 12 else 3)
			_open_qwen_shop()
		"K":
			sfx.play("pickup")
			_open_kimi_shop()
		"L":
			# Rescue GLM Fox Thief on 7F!
			glm_rescued = true
			floors[current_floor][target.y][target.x] = "."
			keys["yellow"] += 1
			keys["blue"] += 1
			var glm_note := "• 获得黄钥匙×1、蓝钥匙×1、遗物【狐狸撬锁器】（开门回复 25 生命）"
			if not ("rel_glm_lockpick" in relics):
				relics.append("rel_glm_lockpick")
			else:
				hero_gold += 90
				glm_note = "• 已有【狐狸撬锁器】，获得黄钥匙×1、蓝钥匙×1、+90 G"
			_unlock_all_secret_doors()
			sfx.play("special_buff")
			sfx.play("hextech")
			_sync_board_and_hud()
			_auto_save()
			_open_dialog(
				"狐狸小偷 GLM",
				"嘿嘿，谢啦勇者！再关下去尾巴都要憋秃了。\n楼上那几扇暗门我顺手帮你撬开了，东西自己去摸吧。\n\n" + glm_note,
				"npc_glm_0"
			)
		"C":
			# Rescue Claude Orange Fairy on 12F!
			claude_rescued = true
			floors[current_floor][target.y][target.x] = "."
			max_hp += 140
			_heal_hero(350)
			var cl_note := "• 生命上限 +140，回复 +350，获得遗物【橙妖精微光】（爆伤 +20%）"
			if not ("rel_claude_glow" in relics):
				relics.append("rel_claude_glow")
			else:
				hero_gold += 120
				cl_note = "• 生命上限 +140，回复 +350，已有【橙妖精微光】额外获得 +120 G"
			sfx.play("special_buff")
			_sync_board_and_hud()
			_auto_save()
			_open_dialog(
				"橙色妖精 Claude",
				"呼……终于见到光了。谢谢你，勇者。\n我把 Grok 身上那层「狂斧霸体」解开了，剩下的就交给你了。\n\n" + cl_note,
				"npc_claude_0"
			)

func _unlock_all_secret_doors() -> void:
	for f_idx in range(floors.size()):
		var g: Array = floors[f_idx]
		for y in range(GameData.GRID_SIZE):
			for x in range(GameData.GRID_SIZE):
				if g[y][x] == "G":
					g[y][x] = "."

func _try_open_door(ch: String, target: Vector2i, dir: Vector2i) -> void:
	var door: Dictionary = GameData.DOORS[ch]
	var color_key: String = door["color"]
	if color_key == "secret":
		sfx.play("error")
		board.trigger_bump(dir)
		_set_status("这是狐狸暗门！需要先去 7F 救出被囚禁的狐狸小偷 GLM 才会自动开启。", Color("#38bdf8"))
		return
	if keys[color_key] > 0:
		keys[color_key] -= 1
		floors[current_floor][target.y][target.x] = "."
		hero_pos = target
		steps_taken += 1
		sfx.play("door")
		var bonus_msg := ""
		if "hex_locksmith" in augments:
			hero_gold += 12
			bonus_msg += " +12G"
		if "rel_glm_lockpick" in relics:
			var healed := _heal_hero(25)
			bonus_msg += (" +%dHP" % healed) if healed > 0 else " (满血)"
		board.add_floating_text(target, "开启" + door["name"] + bonus_msg, Color("#fde047"))
		_set_status("打开了 %s！%s" % [door["name"], bonus_msg], Color("#fde047"))
		_sync_board_and_hud()
	else:
		sfx.play("error")
		board.trigger_bump(dir)
		_set_status("没有对应的钥匙，无法打开 %s！" % door["name"], Color("#f87171"))

func _pickup_item(ch: String, target: Vector2i) -> void:
	var item: Dictionary = GameData.ITEMS[ch]
	floors[current_floor][target.y][target.x] = "."
	hero_pos = target
	steps_taken += 1
	_risk_confirm_key = ""

	var popup_col := Color("#fde047")
	var popup_txt := str(item["desc"])
	match item["type"]:
		"key":
			keys[item["color"]] += 1
			sfx.play("pickup")
		"atk":
			base_atk += int(item["value"])
			sfx.play("equip" if int(item["value"]) >= 10 else "pickup")
			popup_col = Color("#f87171")
			popup_txt = "ATK +%d" % int(item["value"])
		"def":
			base_def += int(item["value"])
			sfx.play("equip" if int(item["value"]) >= 10 else "pickup")
			popup_col = Color("#60a5fa")
			popup_txt = "DEF +%d" % int(item["value"])
		"crit":
			var before_c := CombatEngine.get_effective_stats(_build_combat_state())
			base_crit += float(item["value"])
			var after_c := CombatEngine.get_effective_stats(_build_combat_state())
			sfx.play("pickup")
			popup_col = Color("#fbbf24")
			popup_txt = _format_crit_delta_short(before_c, after_c, "CRIT+%d%%" % int(item["value"]))
		"crit_dmg":
			var before_cd := CombatEngine.get_effective_stats(_build_combat_state())
			base_crit_dmg += float(item["value"])
			var after_cd := CombatEngine.get_effective_stats(_build_combat_state())
			sfx.play("pickup")
			popup_col = Color("#c084fc")
			popup_txt = _format_crit_delta_short(before_cd, after_cd, "爆伤+%d%%" % int(item["value"]))
		"hp":
			var heal := int(item["value"])
			var heal_mult := 1.0
			if "hex_vitality" in augments:
				heal_mult += 0.20
			if "rel_amber_heart" in relics:
				heal_mult += 0.20
			if "rel_rice_cooker" in relics:
				heal_mult += 0.15
			heal = int(round(float(heal) * heal_mult))
			var healed := _heal_hero(heal)
			sfx.play("pickup")
			popup_col = Color("#4ade80")
			popup_txt = "HP +%d" % healed
		"max_hp":
			var gain := int(item["value"])
			max_hp += gain
			var healed := _heal_hero(gain)
			sfx.play("equip")
			popup_col = Color("#34d399")
			popup_txt = "上限+%d 血+%d" % [gain, healed]
		"holy_elixir":
			var m_gain := int(item.get("max_hp_gain", 45))
			max_hp += m_gain
			var heal := int(item["value"])
			var elixir_mult := 1.0
			if "hex_vitality" in augments:
				elixir_mult += 0.20
			if "rel_amber_heart" in relics:
				elixir_mult += 0.20
			if "rel_rice_cooker" in relics:
				elixir_mult += 0.15
			heal = int(round(float(heal) * elixir_mult))
			var healed := _heal_hero(heal)
			sfx.play("equip")
			popup_col = Color("#4ade80")
			popup_txt = "上限+%d 血+%d" % [m_gain, healed]
		"atk_crit":
			base_atk += int(item["atk"])
			base_crit += float(item["crit"])
			sfx.play("special_buff")
			popup_col = Color("#fb923c")
			popup_txt = "ATK+%d CRIT+%d%%" % [int(item["atk"]), int(item["crit"])]
		"def_crit":
			base_def += int(item["def"])
			base_crit += float(item["crit"])
			sfx.play("special_buff")
			popup_col = Color("#34d399")
			popup_txt = "DEF+%d CRIT+%d%%" % [int(item["def"]), int(item["crit"])]
		"quest_dragon":
			has_dragon_elixir = true
			sfx.play("special_buff")
			popup_col = Color("#34d399")
			popup_txt = "获得龙心圣药!"
			var tp_hint := "按 F 键飞回 4F" if _has_compass() else "沿楼梯返回 4F（或取得【塔之罗盘】后按 F 传送）"
			_set_status("获得任务道具【龙心圣药】！%s 交给受伤的白龙 GPT 吧！" % tp_hint, Color("#34d399"))
			board.add_floating_text(target, popup_txt, popup_col, true)
			_sync_board_and_hud()
			return
		"relic_compass":
			sfx.play("special_buff")
			if not ("rel_compass" in relics):
				relics.append("rel_compass")
				board.add_floating_text(target, "解锁: 塔之罗盘!", Color("#f59e0b"), true)
				_set_status("获得遗物【塔之罗盘】！已永久解锁跨层传送功能（按 F 随时飞往任意已探索楼层）！", Color("#fde047"))
			else:
				var bonus_rolls := RoguelikeData.roll_relic_choices(relics, rng, 1, [], character_id)
				if not bonus_rolls.is_empty():
					var br: Dictionary = bonus_rolls[0]
					var brid := str(br["id"])
					relics.append(brid)
					if brid == "rel_glm_lockpick":
						_unlock_all_secret_doors()
					board.add_floating_text(target, "遗物: " + str(br["name"]), Color("#facc15"), true)
					_set_status("你已持有【塔之罗盘】，守卫秘宝化作遗物【%s】：%s" % [br["name"], br["desc"]], Color("#fde047"))
				else:
					hero_gold += 180
					base_atk += 4
					base_def += 4
					board.add_floating_text(target, "+180G 攻+4 防+4", Color("#fde047"), true)
					_set_status("你已集齐全部遗物！罗盘秘宝化作 +180 金币、攻击 +4、防御 +4！", Color("#fde047"))
			_sync_board_and_hud()
			_auto_save()
			return
		"mystery":
			_open_mystery_chest(target)
			return

	board.add_floating_text(target, popup_txt, popup_col)
	_set_status("获得了 %s（%s）" % [item["name"], popup_txt], popup_col)
	_sync_board_and_hud()

func _open_mystery_chest(target: Vector2i) -> void:
	# Mostly fluctuating gold (65%), with a solid 35% chance to drop an unowned Spire Relic!
	# Gemini's lucky rel_four_color_star boosts relic drop rate to 55%!
	var unowned_relics: Array[String] = []
	for rid in RoguelikeData.MYSTERY_RELIC_POOL:
		var rinfo: Dictionary = RoguelikeData.RELICS.get(rid, {})
		var co := str(rinfo.get("char_only", ""))
		if not co.is_empty() and co != character_id:
			continue
		if not (rid in relics):
			unowned_relics.append(rid)

	var relic_chance := 0.55 if ("rel_four_color_star" in relics) else 0.35
	if not unowned_relics.is_empty() and rng.randf() < relic_chance:
		var pick_id := unowned_relics[rng.randi_range(0, unowned_relics.size() - 1)]
		relics.append(pick_id)
		var rel: Dictionary = RoguelikeData.RELICS[pick_id]
		sfx.play("special_buff")
		board.add_floating_text(target, "遗物: " + rel["name"], Color("#facc15"), true)
		_set_status("开启星辉秘宝盒！欧气爆发获得遗物【%s】：%s" % [rel["name"], rel["desc"]], Color("#fde047"))
	else:
		var base_g := 45.0 + float(current_floor) * 16.0
		var mult := rng.randf_range(0.65, 1.45)
		var g := maxi(25, int(round(base_g * mult)))
		hero_gold += g
		sfx.play("pickup")
		var jackpot := mult >= 1.25
		board.add_floating_text(target, ("暴富! +%dG" if jackpot else "+%dG") % g, Color("#fde047") if jackpot else Color("#fbbf24"), jackpot)
		_set_status("开启星辉秘宝盒！%s获得星币 +%d 金币！" % ["大发横财，" if jackpot else "", g], Color("#fde047"))
	_sync_board_and_hud()

func _engage_monster(m: Dictionary, target: Vector2i, dir: Vector2i, is_large_boss: bool, large_ent: Dictionary, is_dashing := false) -> void:
	var state := _build_combat_state()
	var m_key := _monster_key(target, is_large_boss)
	var m_ov := _get_monster_override(current_floor, m_key)

	# Instant knockback smash! (For standard non-boss monsters when worst-case net loss is 0
	# — including full relic/equip/trait recovery — or < 5% of current HP and guaranteed non-lethal)
	if not is_large_boss:
		var preview_kb := CombatEngine.preview_combat(state, m, m_ov)
		if _can_instant_knockback_monster(m, target, preview_kb):
			_instant_knockback_monster(m, target, dir, m_key, m_ov, is_dashing)
			return

	board.trigger_bump(dir)

	# With Spyglass relic: provide intelligent risk warning / 2-step confirmation before high-risk fights
	# Without Spyglass: true Magic Tower tension — enter Samurai Duel directly (press Q anytime to retreat!)
	if _has_spyglass():
		var prev := CombatEngine.preview_combat(state, m, m_ov)
		var confirm_key := "%d:%d,%d" % [current_floor, target.x, target.y]
		var worst_to := bool(prev.get("worst_timeout", false))
		var risky := (not bool(prev["can_damage"])) or int(prev["best_loss"]) >= hero_hp or worst_to or int(prev["worst_loss"]) >= hero_hp
		if risky and _risk_confirm_key != confirm_key:
			_risk_confirm_key = confirm_key
			sfx.play("error")
			if not bool(prev["can_damage"]):
				_set_status("⚠️ 望远镜预警：攻击不足无法破防 %s（防御 %d）！再次撞击强行开战（战中可按 Q 撤退）。" % [m["name"], int(prev["eff_def"])], Color("#f87171"))
			elif int(prev["best_loss"]) >= hero_hp:
				_set_status("⚠️ 望远镜预警：打不过 %s！就算刀刀暴击也需损血 %d（当前生命 %d）。再次撞击可强行开战消耗并按 Q 撤退！" % [m["name"], int(prev["best_loss"]), hero_hp], Color("#f87171"))
			elif worst_to:
				var exp_str := "未知" if int(prev["expected_loss"]) >= 9999999 else str(int(prev["expected_loss"]))
				_set_status("⚠️ 望远镜预警：%s 若 0 暴击将无法击穿【再生】（期望损血 %s）。再次撞击强行开战！" % [m["name"], exp_str], Color("#fb923c"))
			else:
				_set_status("⚠️ 望远镜预警：%s 期望损血 %d，但 0 暴击最坏损血 %d（高于当前血量）。再次撞击强行开战！" % [m["name"], int(prev["expected_loss"]), int(prev["worst_loss"])], Color("#fb923c"))
			return

	_risk_confirm_key = ""
	_start_animated_combat(m, target, dir, is_large_boss, large_ent, m_key, m_ov)

func _instant_knockback_monster(m: Dictionary, target: Vector2i, dir: Vector2i, m_key: String, m_ov: Dictionary, is_dashing := false) -> void:
	var prev_pos := hero_pos
	var state := _build_combat_state()
	var res := CombatEngine.execute_combat(state, m, rng, m_ov)
	var net_loss := maxi(0, int(res.get("net_loss", 0)))
	if net_loss > 0:
		hero_hp = maxi(1, hero_hp - net_loss)
	metronome_count = int(res.get("metronome", metronome_count))
	meow_claw_count = int(res.get("meow_claw_count", meow_claw_count))
	whale_hit_count = int(res.get("whale_hit_count", whale_hit_count))
	var gold_gain := int(res.get("gold_gained", int(m["gold"])))
	if "rel_four_color_star" in relics and gold_gain > 0 and rng.randf() < 0.25:
		gold_gain = int(round(float(gold_gain) * 1.5))
		board.add_floating_text(target, "星运! +%dG" % gold_gain, Color("#fde047"), true)

	if monster_states.has(current_floor):
		monster_states[current_floor].erase(m_key)
	floors[current_floor][target.y][target.x] = "."
	hero_pos = target
	hero_gold += gold_gain
	kill_count += 1
	steps_taken += 1
	_risk_confirm_key = ""

	if is_dashing:
		board.add_dash_afterimage(prev_pos, board.hero_facing_left, 1.0)
		_dash_streak += 1
	else:
		_dash_streak = 1

	var extra_note := ""
	if "rel_gemini_core" in relics and kill_count % 3 == 0:
		match rng.randi_range(0, 3):
			0: base_atk += 2; extra_note = " [星核:攻+2]"
			1: base_def += 2; extra_note = " [星核:防+2]"
			2: base_crit += 2.0; extra_note = " [星核:暴击+2%]"
			_:
				max_hp += 45
				var healed := _heal_hero(45)
				extra_note = " [星核:上限+45 血+%d]" % healed
	if "hex_heartsteel" in augments and kill_count % 4 == 0:
		base_atk += 2
		extra_note += " [心之钢:攻+2]"

	sfx.play("knockback")
	board.trigger_monster_knockback(target, str(m["sprite"]), dir)
	var hp_tag := (" -%dHP" % net_loss) if net_loss > 0 else ""
	var ftxt := ("无双连斩×%d! +%dG%s" % [_dash_streak, gold_gain, hp_tag]) if _dash_streak >= 2 else ("撞飞! +%dG%s" % [gold_gain, hp_tag])
	board.add_floating_text(target, ftxt, Color("#38bdf8") if _dash_streak < 2 else Color("#fde047"), true)
	var smash_label := ("轻伤撞飞 %s（损血 %d）" % [m["name"], net_loss]) if net_loss > 0 else ("无伤撞飞 %s" % m["name"])
	_set_status("%s！获得 +%d 金币%s" % [smash_label, gold_gain, extra_note], Color("#38bdf8"))
	_sync_board_and_hud()

func _start_animated_combat(m: Dictionary, target: Vector2i, dir: Vector2i, is_large_boss: bool, large_ent: Dictionary, m_key: String, m_ov: Dictionary) -> void:
	var state := _build_combat_state()
	var battle := CombatEngine.create_battle(state, m, hero_hp, m_ov)
	_active_combat_ctx = {
		"monster": m,
		"target": target,
		"dir": dir,
		"is_large_boss": is_large_boss,
		"large_ent": large_ent,
		"m_key": m_key,
		"start_hp": hero_hp,
	}
	modal_mode = "combat"
	_dir_stack.clear()
	_reset_dash_state()
	_show_only(combat_panel)
	var duel_hero_name := _get_hero_display_name()
	var duel_hero_spr := _get_hero_sprite_prefix()
	duel_view.start_duel(battle, rng, duel_hero_name, duel_hero_spr, _get_eff_max_hp())

func _on_duel_round_settled(_ev: Dictionary, battle: Dictionary) -> void:
	hero_hp = maxi(0, int(battle["hero_hp"]))
	metronome_count = int(battle["metro"])
	meow_claw_count = int(battle["meow_count"])
	whale_hit_count = int(battle.get("whale_hit_count", whale_hit_count))
	_sync_board_and_hud()

func _on_duel_finished(outcome: String, battle: Dictionary) -> void:
	var ctx := _active_combat_ctx
	_active_combat_ctx = {}
	if ctx.is_empty():
		_close_modal()
		return

	var m: Dictionary = ctx["monster"]
	var target: Vector2i = ctx["target"]
	var is_large_boss := bool(ctx["is_large_boss"])
	var large_ent: Dictionary = ctx["large_ent"]
	var m_key: String = str(ctx["m_key"])
	var start_hp := int(ctx["start_hp"])

	hero_hp = maxi(0, int(battle["hero_hp"]))
	metronome_count = int(battle["metro"])
	meow_claw_count = int(battle["meow_count"])
	whale_hit_count = int(battle.get("whale_hit_count", whale_hit_count))
	var crits := int(battle["crit_count"])
	var net_loss := start_hp - hero_hp

	if outcome == "retreat":
		_close_modal()
		var turns_done := int(battle["turns"])
		if turns_done > 0 and int(battle["m_hp"]) > 0:
			if not monster_states.has(current_floor):
				monster_states[current_floor] = {}
			monster_states[current_floor][m_key] = {
				"hp": int(battle["m_hp"]),
				"max_hp": int(battle["m_max_hp"]),
				"barrier": int(battle["m_barrier"]),
				"max_barrier": int(battle["m_max_barrier"]),
				"vuln": int(battle["m_vuln"]),
				"phase2": bool(battle["phase2"]),
				"engaged_before": true,
			}
		_sync_board_and_hud()
		if turns_done > 0:
			board.add_floating_text(hero_pos, "撤退!", Color("#fb923c"))
			var trait_note := ""
			if character_id == "gemini_cat":
				trait_note = "，喵爪计数 %d/%d 已保留" % [meow_claw_count, _get_meow_threshold()]
			elif character_id == "deepseek_whale":
				trait_note = "，铁盆计数 %d/%d 已保留" % [whale_hit_count, _get_whale_threshold()]
			_set_status("已从与 %s 的决斗中撤退（完成 %d 回合，双方损伤已保留%s）！" % [m["name"], turns_done, trait_note], Color("#fb923c"))
		else:
			_set_status("在交锋结算前迅速撤离了与 %s 的战斗！" % m["name"], Color("#94a3b8"))
		return

	if outcome == "defeat" or hero_hp <= 0:
		hero_hp = 0
		sfx.play("error")
		_close_modal()
		_sync_board_and_hud()
		_open_gameover("你在与 %s 的拔刀决斗中力竭倒下了（第 %d 回合，触发 %d 次暴击）。\n提示：战中随时按 Q 可立刻撤退，也可以按 F9 读取最近存档！" % [m["name"], int(battle["turns"]), crits])
		return

	# Victory!
	if monster_states.has(current_floor):
		monster_states[current_floor].erase(m_key)
	var gold_gain := int(battle["gold_gained"])
	var lucky_gold := false
	if "rel_four_color_star" in relics and gold_gain > 0 and rng.randf() < 0.25:
		gold_gain = int(round(float(gold_gain) * 1.5))
		lucky_gold = true
	hero_gold += gold_gain
	kill_count += 1
	steps_taken += 1

	var extra_note := " [四色星运! 金币+50%]" if lucky_gold else ""
	if "rel_gemini_core" in relics and kill_count % 3 == 0:
		match rng.randi_range(0, 3):
			0: base_atk += 2; extra_note = " [星核:攻+2]"
			1: base_def += 2; extra_note = " [星核:防+2]"
			2: base_crit += 2.0; extra_note = " [星核:暴击+2%]"
			_:
				max_hp += 45
				var healed := _heal_hero(45)
				extra_note = " [星核:上限+45 血+%d]" % healed
	if "hex_heartsteel" in augments and kill_count % 4 == 0:
		base_atk += 2
		extra_note += " [心之钢:攻+2]"

	if is_large_boss:
		large_ent["alive"] = false
		_close_modal()
		board.trigger_flash(Vector2i(int(large_ent["x"]), int(large_ent["y"])), crits > 0, int(large_ent["w"]), int(large_ent["h"]), true)
		board.trigger_grok_shrink(Vector2i(int(large_ent["x"]), int(large_ent["y"])), int(large_ent["w"]), int(large_ent["h"]))
		_sync_board_and_hud()
		sfx.play("victory")
		_open_victory(crits, net_loss)
		return

	floors[current_floor][target.y][target.x] = "."
	hero_pos = target
	_close_modal()
	board.trigger_flash(target, crits > 0, 1, 1, false)

	if crits > 0:
		sfx.play("crit")
		var ctxt := "CRIT×%d! %s" % [crits, ("-%dHP" % net_loss if net_loss > 0 else "无伤")]
		board.add_floating_text(target, ctxt, Color("#fde047"), true)
	else:
		sfx.play("hit")
		var ntxt := ("-%dHP" % net_loss if net_loss > 0 else "无伤!")
		board.add_floating_text(target, "%s +%dG" % [ntxt, gold_gain], Color("#4ade80") if net_loss <= 0 else Color("#fb923c"))

	var exec_str := "【收集者处决!】" if bool(battle.get("executed", false)) else ""
	var loss_str := "损血 %d" % net_loss if net_loss > 0 else "无伤"
	_set_status("击败 %s%s！共 %d 回合，暴击 %d 次，%s，金币 +%d%s" % [m["name"], exec_str, int(battle["turns"]), crits, loss_str, gold_gain, extra_note], Color("#fde047") if crits > 0 else Color("#a7f3d0"))
	_sync_board_and_hud()

func _change_floor(new_floor: int, spawn_tile: String) -> void:
	if new_floor < 0 or new_floor >= floors.size():
		return
	_reset_dash_state()
	if board:
		board.dash_afterimages.clear()
		board.knocked_monsters.clear()
		board.shatter_particles.clear()
		board.grok_shrink_fx.clear()
	var prev_max_floor := max_floor_reached
	current_floor = new_floor
	if current_floor > max_floor_reached:
		max_floor_reached = current_floor
	var grid: Array = floors[current_floor]
	var found := false
	for y in range(GameData.GRID_SIZE):
		for x in range(GameData.GRID_SIZE):
			if grid[y][x] == spawn_tile:
				hero_pos = Vector2i(x, y)
				found = true
				break
		if found: break
	if not found:
		if current_floor == 0 and _is_safe_spawn(0, floor0_start):
			hero_pos = floor0_start
		else:
			hero_pos = _find_safe_floor_tile(current_floor)
	_risk_confirm_key = ""
	board.floating_texts.clear()
	board.slash_sparks.clear()
	board.grok_shrink_fx.clear()
	board.flash_timer = 0.0
	board.flash_rect_tiles = Rect2i(-1, -1, 0, 0)
	sfx.play("stairs")
	_sync_board_and_hud()
	board.snap_hero_visual()
	_auto_save()
	if prev_max_floor < 5 and max_floor_reached >= 5:
		board.add_floating_text(hero_pos, "1F 传来喊饿声...", Color("#7dd3fc"), true)
		_set_status("到达 %s！隐约听到 1F 传来某条鲸鱼喊饿的声音……（也许该回去看看 DeepSeek？）" % GameData.FLOOR_NAMES[current_floor], Color("#7dd3fc"))
	else:
		_set_status("到达 %s！（已自动存档）" % GameData.FLOOR_NAMES[current_floor], Color("#fde047"))

	# Trigger Hextech 3-of-1 Augment on first entry to milestone floors!
	if GameData.HEXTECH_FLOORS.has(current_floor) and not (current_floor in hextech_claimed_floors):
		_trigger_hextech_modal(str(GameData.HEXTECH_FLOORS[current_floor]))

# === CHARACTER CARD SELECT / INSPECT MODAL (Slay the Spire 2 Style) ===
func _open_character_modal(mode := "new_run", cancelable := false) -> void:
	if mode == "inspect" and modal_mode == "char_select":
		_close_modal()
		return
	if mode == "inspect" and modal_mode != "":
		return
	_char_select_mode = mode
	_char_select_cancelable = cancelable
	modal_mode = "char_select"
	_dir_stack.clear()
	_refresh_character_modal_ui()
	_show_only(char_select_panel)

func _refresh_character_modal_ui() -> void:
	if _char_select_mode == "new_run":
		char_select_title.text = "✦ 选择冒险角色卡 · Gemini 海克斯魔塔 ✦"
	else:
		var ch_cur_t := CharacterData.get_character(character_id)
		var detail_tag := ""
		if character_id == "gemini_cat":
			detail_tag = "（喵爪计数 %d/%d）" % [meow_claw_count, _get_meow_threshold()]
		elif character_id == "deepseek_whale":
			detail_tag = "（铁盆计数 %d/%d）" % [whale_hit_count, _get_whale_threshold()]
		char_select_title.text = "✦ 当前角色卡：%s%s ✦" % [str(ch_cur_t["name"]), detail_tag]

	for c in char_cards_box.get_children():
		c.queue_free()

	for ch in CharacterData.CHARACTERS:
		var unlocked := bool(ch.get("unlocked", false))
		var selected := (str(ch["id"]) == character_id)
		var accent := Color(str(ch.get("accent_color", "#60a5fa")))
		var bg := Color(str(ch.get("card_bg", "#1a233d")))

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(232, 326)
		var border_col := Color("#fde047") if (unlocked and selected) else (accent if unlocked else Color("#334155"))
		card.add_theme_stylebox_override("panel", _make_panel_style(bg, border_col, 10, 2 if selected else 1, 12))
		char_cards_box.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 8)
		card.add_child(cv)

		var badge := Label.new()
		badge.text = ("★ 已选择 · 初始角色卡" if selected else "可选择角色") if unlocked else "🔒 敬请期待"
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.add_theme_font_size_override("font_size", 11)
		badge.add_theme_color_override("font_color", Color("#fde047") if selected else Color("#64748b"))
		cv.add_child(badge)

		var pwrap := CenterContainer.new()
		pwrap.custom_minimum_size = Vector2(0, 68)
		cv.add_child(pwrap)
		if unlocked and not str(ch.get("sprite", "")).is_empty():
			var ptr := TextureRect.new()
			ptr.texture = textures.get("%s_0" % str(ch["sprite"]))
			ptr.custom_minimum_size = Vector2(64, 64)
			ptr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ptr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			pwrap.add_child(ptr)
		else:
			var ql := Label.new()
			ql.text = "?"
			ql.add_theme_font_size_override("font_size", 42)
			ql.add_theme_color_override("font_color", Color("#334155"))
			pwrap.add_child(ql)

		var nl := Label.new()
		nl.text = str(ch["name"])
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.add_theme_font_size_override("font_size", 18)
		nl.add_theme_color_override("font_color", Color("#ffffff") if unlocked else Color("#64748b"))
		cv.add_child(nl)

		var tl := Label.new()
		tl.text = str(ch["title"])
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.add_theme_font_size_override("font_size", 11)
		tl.add_theme_color_override("font_color", accent)
		cv.add_child(tl)

		if unlocked:
			var sl := Label.new()
			sl.text = "生命 %d/%d · 攻 %d · 防 %d · 暴 %d%%" % [
				int(ch["hero_hp"]), int(ch["max_hp"]), int(ch["base_atk"]), int(ch["base_def"]), int(ch["base_crit"])
			]
			sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sl.add_theme_font_size_override("font_size", 11)
			sl.add_theme_color_override("font_color", Color("#a7f3d0"))
			cv.add_child(sl)

		# Character Trait Box
		var tbox := PanelContainer.new()
		tbox.add_theme_stylebox_override("panel", _make_panel_style(Color("#12192e"), accent.darkened(0.35), 6, 1, 7))
		cv.add_child(tbox)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 3)
		tbox.add_child(tv)
		var tn := Label.new()
		tn.text = "◆ 特性：%s" % str(ch["trait_name"])
		tn.add_theme_font_size_override("font_size", 12)
		tn.add_theme_color_override("font_color", Color("#fde047") if unlocked else Color("#64748b"))
		tv.add_child(tn)
		var td := Label.new()
		td.text = str(ch["trait_desc"])
		td.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		td.add_theme_font_size_override("font_size", 11)
		td.add_theme_color_override("font_color", Color("#cbd5e1") if unlocked else Color("#64748b"))
		tv.add_child(td)

		# Starter Relic Box
		var srid := str(ch.get("starter_relic_id", ""))
		if unlocked and RoguelikeData.RELICS.has(srid):
			var srel: Dictionary = RoguelikeData.RELICS[srid]
			var rbox := PanelContainer.new()
			rbox.add_theme_stylebox_override("panel", _make_panel_style(Color("#151f36"), Color("#60a5fa").darkened(0.2), 6, 1, 6))
			cv.add_child(rbox)
			var rh := HBoxContainer.new()
			rh.add_theme_constant_override("separation", 7)
			rbox.add_child(rh)
			if textures.has(srid):
				var ric := TextureRect.new()
				ric.texture = textures[srid]
				ric.custom_minimum_size = Vector2(28, 28)
				ric.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				ric.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				rh.add_child(ric)
			var rv := VBoxContainer.new()
			rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rh.add_child(rv)
			var rn := Label.new()
			rn.text = "初始遗物：%s" % str(srel["name"])
			rn.add_theme_font_size_override("font_size", 12)
			rn.add_theme_color_override("font_color", Color("#93c5fd"))
			rv.add_child(rn)
			var rd := Label.new()
			rd.text = str(srel["desc"])
			rd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rd.add_theme_font_size_override("font_size", 11)
			rd.add_theme_color_override("font_color", Color("#fde68a"))
			rv.add_child(rd)

		if _char_select_mode == "new_run":
			var pick_btn := Button.new()
			pick_btn.text = "✓ 已选择" if selected else "选择此角色"
			pick_btn.custom_minimum_size = Vector2(0, 30)
			_style_button(pick_btn, Color("#ca8a04") if selected else accent.darkened(0.35), Color("#eab308") if selected else accent)
			var cid := str(ch["id"])
			pick_btn.pressed.connect(func():
				character_id = cid
				sfx.play("pickup")
				_refresh_character_modal_ui()
			)
			cv.add_child(pick_btn)

	for c in char_btn_row.get_children():
		c.queue_free()

	if _char_select_mode == "new_run":
		var ch_cur := CharacterData.get_character(character_id)
		var start_btn := Button.new()
		start_btn.text = "以【%s】开始登塔 (Enter)" % str(ch_cur["name"])
		start_btn.custom_minimum_size = Vector2(250, 38)
		_style_button(start_btn, Color("#2563eb"), Color("#3b82f6"))
		start_btn.pressed.connect(_confirm_character_start)
		char_btn_row.add_child(start_btn)

		if SaveManager.has_slot("slot_1") or SaveManager.has_slot("auto"):
			var load_btn := Button.new()
			load_btn.text = "读取最近存档继续 (F9)"
			load_btn.custom_minimum_size = Vector2(190, 38)
			_style_button(load_btn, Color("#1f4e3d"), Color("#296952"))
			load_btn.pressed.connect(_quick_load)
			char_btn_row.add_child(load_btn)

		if _char_select_cancelable:
			var cancel_btn := Button.new()
			cancel_btn.text = "取消 (Esc)"
			cancel_btn.custom_minimum_size = Vector2(110, 38)
			_style_button(cancel_btn, Color("#334155"), Color("#475569"))
			cancel_btn.pressed.connect(_close_modal)
			char_btn_row.add_child(cancel_btn)
	else:
		var back_btn := Button.new()
		back_btn.text = "返回冒险 (C / Esc)"
		back_btn.custom_minimum_size = Vector2(200, 36)
		_style_button(back_btn, Color("#334155"), Color("#475569"))
		back_btn.pressed.connect(_close_modal)
		char_btn_row.add_child(back_btn)

func _restart_to_character_select() -> void:
	_reset_game()
	_open_character_modal("new_run", false)

func _confirm_character_start() -> void:
	sfx.play("hextech")
	_close_modal()
	if steps_taken > 0:
		_reset_game()
	else:
		# Re-initialize with the chosen character's stats, starter relic, and character-exclusive LOGO ground drop!
		_reset_game(run_seed)
		var ch := CharacterData.get_character(character_id)
		var srid := str(ch.get("starter_relic_id", ""))
		var sr_name := str(RoguelikeData.RELICS.get(srid, {}).get("name", "初始遗物"))
		_set_status("【%s】已出发！携带初始遗物【%s】，快去 1F 寻找 DeepSeek 小鲸鱼领取三选一遗物吧！" % [str(ch["name"]), sr_name], Color("#93c5fd"))

# === DEEPSEEK 1F FULL RELIC POOL 3-OF-1 MODAL ===
func _open_deepseek_relic_modal() -> void:
	modal_mode = "relic_choice"
	_dir_stack.clear()
	relic_rerolls_left = 1
	current_relic_choices = RoguelikeData.roll_relic_choices(relics, rng, 3, [], character_id)
	sfx.play("hextech")
	_refresh_deepseek_relic_ui()
	_show_only(relic_choice_panel)

func _reroll_deepseek_relics() -> void:
	if relic_rerolls_left <= 0:
		return
	relic_rerolls_left -= 1
	var prev_ids: Array = []
	for r in current_relic_choices:
		prev_ids.append(str(r.get("id", "")))
	current_relic_choices = RoguelikeData.roll_relic_choices(relics, rng, 3, prev_ids, character_id)
	sfx.play("pickup")
	_refresh_deepseek_relic_ui()

func _refresh_deepseek_relic_ui() -> void:
	relic_reroll_btn.text = "刷新全遗物池选项（剩余 %d 次）" % relic_rerolls_left
	relic_reroll_btn.disabled = (relic_rerolls_left <= 0)

	for c in relic_cards_box.get_children():
		c.queue_free()

	for i in range(current_relic_choices.size()):
		var r: Dictionary = current_relic_choices[i]
		var rid := str(r["id"])
		var rcol := Color(str(r.get("color", "#60a5fa")))

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(224, 215)
		card.add_theme_stylebox_override("panel", _make_panel_style(Color("#192238"), rcol, 8, 2, 12))
		relic_cards_box.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 8)
		card.add_child(cv)

		var tlbl := Label.new()
		tlbl.text = "✦ 全遗物池馈赠 ✦"
		tlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tlbl.add_theme_font_size_override("font_size", 11)
		tlbl.add_theme_color_override("font_color", rcol)
		cv.add_child(tlbl)

		if textures.has(rid):
			var ic_wrap := CenterContainer.new()
			cv.add_child(ic_wrap)
			var ic := TextureRect.new()
			ic.texture = textures[rid]
			ic.custom_minimum_size = Vector2(48, 48)
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ic_wrap.add_child(ic)

		var nlbl := Label.new()
		nlbl.text = str(r["name"])
		nlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nlbl.add_theme_font_size_override("font_size", 17)
		nlbl.add_theme_color_override("font_color", Color("#ffffff"))
		cv.add_child(nlbl)

		var dlbl := Label.new()
		dlbl.text = str(r["desc"])
		dlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dlbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		dlbl.add_theme_font_size_override("font_size", 13)
		dlbl.add_theme_color_override("font_color", Color("#cbd5e1"))
		cv.add_child(dlbl)

		var pbtn := Button.new()
		pbtn.text = "[%d] 收下此遗物" % (i + 1)
		pbtn.custom_minimum_size = Vector2(0, 34)
		_style_button(pbtn, rcol.darkened(0.55), rcol.darkened(0.35))
		var idx := i
		pbtn.pressed.connect(func(): _pick_deepseek_relic(idx))
		cv.add_child(pbtn)

func _pick_deepseek_relic(idx: int) -> void:
	if idx < 0 or idx >= current_relic_choices.size():
		return
	var r: Dictionary = current_relic_choices[idx]
	var rid := str(r["id"])
	deepseek_gift_claimed = true
	if not (rid in relics):
		relics.append(rid)
	if rid == "rel_glm_lockpick":
		_unlock_all_secret_doors()
	sfx.play("special_buff")
	_close_modal()
	_sync_board_and_hud()
	_auto_save()
	board.add_floating_text(hero_pos, "馈赠: " + str(r["name"]), Color(str(r.get("color", "#fde047"))), true)
	_set_status("收下了 DeepSeek 馈赠遗物【%s】：%s" % [r["name"], r["desc"]], Color(str(r.get("color", "#7dd3fc"))))

# === HEXTECH AUGMENTS MODAL ===
func _trigger_hextech_modal(pool_mode: String) -> void:
	modal_mode = "hextech"
	_dir_stack.clear()
	current_hextech_pool = pool_mode
	hextech_rerolls_left = 1
	current_hextech_choices = RoguelikeData.roll_hextech_choices(pool_mode, augments, rng)
	sfx.play("hextech")
	_refresh_hextech_ui()
	_show_only(hextech_panel)

func _reroll_hextech() -> void:
	if hextech_rerolls_left <= 0:
		return
	hextech_rerolls_left -= 1
	var prev_ids: Array = []
	for a in current_hextech_choices:
		prev_ids.append(str(a.get("id", "")))
	current_hextech_choices = RoguelikeData.roll_hextech_choices(current_hextech_pool, augments, rng, prev_ids)
	sfx.play("pickup")
	_refresh_hextech_ui()

func _refresh_hextech_ui() -> void:
	var tier_label: String = str({"silver": "白银阶位", "silver_gold": "白银 / 黄金阶位", "gold": "黄金阶位", "gold_prismatic": "黄金 / 棱彩阶位", "prismatic": "★ 必出棱彩阶位 ★"}.get(current_hextech_pool, "海克斯强化"))
	hextech_title.text = "✦ 海克斯强化 · 三选一（%s · %s）" % [GameData.FLOOR_NAMES[current_floor], tier_label]
	hextech_reroll_btn.text = "刷新海克斯选项（剩余 %d 次）" % hextech_rerolls_left
	hextech_reroll_btn.disabled = (hextech_rerolls_left <= 0)

	for c in hextech_cards_box.get_children():
		c.queue_free()

	for i in range(current_hextech_choices.size()):
		var a: Dictionary = current_hextech_choices[i]
		var tier := str(a["tier"])
		var border_col := Color("#cbd5e1") if tier == "silver" else (Color("#facc15") if tier == "gold" else Color("#c084fc"))
		var tier_cn := "白银海克斯" if tier == "silver" else ("黄金海克斯" if tier == "gold" else "★ 棱彩海克斯 ★")

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(224, 210)
		card.add_theme_stylebox_override("panel", _make_panel_style(Color("#1d2238"), border_col, 8, 2, 12))
		hextech_cards_box.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 8)
		card.add_child(cv)

		var tlbl := Label.new()
		tlbl.text = tier_cn
		tlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tlbl.add_theme_font_size_override("font_size", 12)
		tlbl.add_theme_color_override("font_color", border_col)
		cv.add_child(tlbl)

		var aid_str := str(a["id"])
		if textures.has(aid_str):
			var ic_wrap := CenterContainer.new()
			cv.add_child(ic_wrap)
			var ic := TextureRect.new()
			ic.texture = textures[aid_str]
			ic.custom_minimum_size = Vector2(48, 48)
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ic_wrap.add_child(ic)

		var nlbl := Label.new()
		nlbl.text = str(a["name"])
		nlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nlbl.add_theme_font_size_override("font_size", 17)
		nlbl.add_theme_color_override("font_color", Color("#ffffff"))
		cv.add_child(nlbl)

		var dlbl := Label.new()
		dlbl.text = str(a["desc"])
		dlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dlbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		dlbl.add_theme_font_size_override("font_size", 13)
		dlbl.add_theme_color_override("font_color", Color("#cbd5e1"))
		cv.add_child(dlbl)

		var pbtn := Button.new()
		pbtn.text = "[%d] 选择此海克斯" % (i + 1)
		pbtn.custom_minimum_size = Vector2(0, 34)
		_style_button(pbtn, border_col.darkened(0.55), border_col.darkened(0.35))
		var idx := i
		pbtn.pressed.connect(func(): _pick_hextech(idx))
		cv.add_child(pbtn)

func _pick_hextech(idx: int) -> void:
	if idx < 0 or idx >= current_hextech_choices.size():
		return
	var a: Dictionary = current_hextech_choices[idx]
	var aid := str(a["id"])
	augments.append(aid)
	hextech_claimed_floors.append(current_floor)

	# Immediate one-shot effects
	if aid == "hex_locksmith":
		keys["yellow"] += 2
		keys["blue"] += 1
	elif aid == "hex_vitality":
		max_hp += 180
		_heal_hero(300)
	elif aid == "hex_lucky_dice":
		hero_gold += 100
	elif aid == "hex_key_hoarder":
		keys["yellow"] += 1
		keys["blue"] += 1
		keys["red"] += 1
	elif aid == "hex_gold_power":
		hero_gold += 120
	elif aid == "hex_prism_bastion":
		max_hp += 260
		_heal_hero(350)

	sfx.play("special_buff")
	_close_modal()
	_sync_board_and_hud()
	_auto_save()
	board.add_floating_text(hero_pos, "海克斯: " + str(a["name"]), Color("#d8b4fe"), true)
	_set_status("已激活海克斯强化【%s】：%s" % [a["name"], a["desc"]], Color("#d8b4fe"))

# === QWEN MERCHANT MODAL ===
func _open_qwen_shop() -> void:
	modal_mode = "qwen"
	_dir_stack.clear()
	_refresh_qwen_ui()
	_show_only(qwen_panel)

func _refresh_qwen_ui() -> void:
	var tier_name := "3F 初级商站" if active_qwen_tier == 1 else ("9F 中层商站" if active_qwen_tier == 2 else "15F 巅峰黑市")
	qwen_title.text = "商人 Qwen · %s" % tier_name
	qwen_gold_label.text = "持有金币：%d G  |  已穿戴成装：%d / %d" % [hero_gold, equips.size(), MAX_EQUIPS]

	for c in qwen_items_box.get_children():
		c.queue_free()

	for eid in RoguelikeData.EQUIP_ITEMS.keys():
		var eq: Dictionary = RoguelikeData.EQUIP_ITEMS[eid]
		if int(eq["tier"]) != active_qwen_tier:
			continue
		var owned: bool = (str(eid) in equips)
		var price := int(eq["price"])

		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _make_panel_style(Color("#20263b"), Color("#4c3a75"), 5, 1, 7))
		qwen_items_box.add_child(row)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		row.add_child(hb)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(info)

		var n := Label.new()
		n.text = "%s（%d G）" % [eq["name"], price]
		n.add_theme_font_size_override("font_size", 14)
		n.add_theme_color_override("font_color", Color("#fde047") if not owned else Color("#86efac"))
		info.add_child(n)

		var d := Label.new()
		d.text = str(eq["desc"])
		d.add_theme_font_size_override("font_size", 12)
		d.add_theme_color_override("font_color", Color("#cbd5e1"))
		info.add_child(d)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(90, 34)
		if owned:
			btn.text = "已拥有"
			btn.disabled = true
		elif equips.size() >= MAX_EQUIPS:
			btn.text = "格子已满"
			btn.disabled = true
		else:
			btn.text = "购买"
			btn.disabled = (hero_gold < price)
		_style_button(btn, Color("#4c2863"), Color("#6b388c"))
		var buy_id := str(eid)
		btn.pressed.connect(func(): _buy_qwen_equip(buy_id))
		hb.add_child(btn)

	var gains: Dictionary = RoguelikeData.QWEN_STAT_GAINS.get(active_qwen_tier, {"stat": 4, "hp": 180})
	var stat_gain := int(gains["stat"])
	var hp_gain := int(gains["hp"])
	qwen_hp_btn.text = "上限/血 +%d (%dG)" % [hp_gain, qwen_stat_cost]
	qwen_atk_btn.text = "攻击 +%d (%dG)" % [stat_gain, qwen_stat_cost]
	qwen_def_btn.text = "防御 +%d (%dG)" % [stat_gain, qwen_stat_cost]
	var can_stat := hero_gold >= qwen_stat_cost
	qwen_hp_btn.disabled = not can_stat
	qwen_atk_btn.disabled = not can_stat
	qwen_def_btn.disabled = not can_stat

func _buy_qwen_equip(eid: String) -> void:
	var eq: Dictionary = RoguelikeData.EQUIP_ITEMS[eid]
	var price := int(eq["price"])
	if hero_gold < price or eid in equips or equips.size() >= MAX_EQUIPS:
		sfx.play("error")
		return
	hero_gold -= price
	equips.append(eid)
	if int(eq.get("max_hp_bonus", 0)) > 0:
		_heal_hero(int(eq["max_hp_bonus"]))
	sfx.play("equip")
	_sync_board_and_hud()
	_auto_save()
	_set_status("从商人 Qwen 处购得【%s】：%s" % [eq["name"], eq["desc"]], Color("#c4b5fd"))
	_refresh_qwen_ui()

func _buy_qwen_stat(kind: String) -> void:
	if hero_gold < qwen_stat_cost:
		sfx.play("error")
		return
	var gains: Dictionary = RoguelikeData.QWEN_STAT_GAINS.get(active_qwen_tier, {"stat": 4, "hp": 180})
	var stat_gain := int(gains["stat"])
	var hp_gain := int(gains["hp"])
	hero_gold -= qwen_stat_cost
	qwen_stat_cost += RoguelikeData.QWEN_STAT_COST_STEP
	match kind:
		"hp":
			max_hp += hp_gain
			_heal_hero(hp_gain)
		"atk": base_atk += stat_gain
		"def": base_def += stat_gain
	sfx.play("shop")
	_sync_board_and_hud()
	_auto_save()
	_refresh_qwen_ui()

# === KIMI MAGE MODAL ===
func _open_kimi_shop() -> void:
	modal_mode = "kimi"
	_dir_stack.clear()
	_refresh_kimi_ui()
	_show_only(kimi_panel)

func _format_crit_delta_short(before: Dictionary, after: Dictionary, fallback: String) -> String:
	var dc := float(after["crit_rate"]) - float(before["crit_rate"])
	var dcd := float(after["crit_dmg"]) - float(before["crit_dmg"])
	var da := int(after["atk"]) - int(before["atk"])
	var parts: Array[String] = []
	if dc > 0.05: parts.append("暴击+%s" % _fmt_pct(dc))
	if dcd > 0.05: parts.append("爆伤+%s" % _fmt_pct(dcd))
	if da > 0: parts.append("转攻+%d" % da)
	if parts.is_empty():
		return "已满上限"
	return " ".join(parts)

func _preview_kimi_delta(add_crit: float, add_cdmg: float) -> Dictionary:
	var before := CombatEngine.get_effective_stats(_build_combat_state())
	var st_after := _build_combat_state()
	st_after["base_crit"] = float(st_after["base_crit"]) + add_crit
	st_after["base_crit_dmg"] = float(st_after["base_crit_dmg"]) + add_cdmg
	var after := CombatEngine.get_effective_stats(st_after)
	var rdrop_ser := {}
	for fk in floor_relic_drops.keys():
		var fdict: Dictionary = floor_relic_drops[fk]
		var ser_f := {}
		for pos_v in fdict.keys():
			var pv: Vector2i = pos_v
			ser_f["%d,%d" % [pv.x, pv.y]] = str(fdict[pos_v])
		rdrop_ser[str(fk)] = ser_f
	return {
		"dc": float(after["crit_rate"]) - float(before["crit_rate"]),
		"dcd": float(after["crit_dmg"]) - float(before["crit_dmg"]),
		"da": int(after["atk"]) - int(before["atk"]),
		"before": before,
		"after": after,
	}

func _refresh_kimi_ui() -> void:
	var eff := CombatEngine.get_effective_stats(_build_combat_state())
	var ov_atk := int(eff.get("overflow_atk", 0))
	var ov_cap := CombatEngine.INFINITY_SURGE_MAX_OVERFLOW_ATK if ("hex_infinity_surge" in augments) else CombatEngine.MAX_OVERFLOW_ATK
	var cap_tag := "【已满】" if ov_atk >= ov_cap else ""
	kimi_info_label.text = "「长夜漫漫，让星月为你点亮暴击之光吧。」\n金币：%d G | 面板暴击 %s（原 %.0f%%，>50%%折半/上限75%%）\n面板爆伤 %s（原 %.0f%%，>200%%折半/上限235%%）\n折损/溢出自动转攻：+%d / +%d 攻 %s" % [
		hero_gold, _fmt_pct(float(eff["crit_rate"])), float(eff["raw_crit"]),
		_fmt_pct(float(eff["crit_dmg"])), float(eff.get("raw_crit_dmg", eff["crit_dmg"])),
		ov_atk, ov_cap, cap_tag
	]

	var pc := _preview_kimi_delta(RoguelikeData.KIMI_CRIT_GAIN, 0.0)
	var crit_no_gain := float(pc["dc"]) < 0.05 and int(pc["da"]) <= 0
	if crit_no_gain:
		kimi_crit_btn.text = "暴击与转攻均已达上限（无需再附魔）"
		kimi_crit_btn.disabled = true
	else:
		var gain_str := _format_crit_delta_short(pc["before"], pc["after"], "")
		kimi_crit_btn.text = "暴击附魔 +%d%% → 实得【%s】（%d G）" % [int(RoguelikeData.KIMI_CRIT_GAIN), gain_str, kimi_enchant_cost]
		kimi_crit_btn.disabled = (hero_gold < kimi_enchant_cost)

	var pcd := _preview_kimi_delta(0.0, RoguelikeData.KIMI_CDMG_GAIN)
	var cdmg_no_gain := float(pcd["dcd"]) < 0.05 and int(pcd["da"]) <= 0
	if cdmg_no_gain:
		kimi_cdmg_btn.text = "爆伤与转攻均已达上限（无需再附魔）"
		kimi_cdmg_btn.disabled = true
	else:
		var gain_cd_str := _format_crit_delta_short(pcd["before"], pcd["after"], "")
		kimi_cdmg_btn.text = "爆伤附魔 +%d%% → 实得【%s】（%d G）" % [int(RoguelikeData.KIMI_CDMG_GAIN), gain_cd_str, kimi_enchant_cost]
		kimi_cdmg_btn.disabled = (hero_gold < kimi_enchant_cost)

	if kimi_tome_bought or ("rel_kimi_tome" in relics):
		kimi_tome_btn.text = "遗物【月之魔典】已获得"
		kimi_tome_btn.disabled = true
	else:
		var pt := _preview_kimi_delta(6.0, 15.0)
		var tome_gain := _format_crit_delta_short(pt["before"], pt["after"], "暴击+6% 爆伤+15%")
		kimi_tome_btn.text = "遗物【月之魔典】→ 实得【%s】（%d G）" % [tome_gain, RoguelikeData.KIMI_TOME_PRICE]
		kimi_tome_btn.disabled = (hero_gold < RoguelikeData.KIMI_TOME_PRICE)

func _buy_kimi(kind: String) -> void:
	if kind == "tome":
		if kimi_tome_bought or ("rel_kimi_tome" in relics) or hero_gold < RoguelikeData.KIMI_TOME_PRICE:
			sfx.play("error")
			return
		var b_t := CombatEngine.get_effective_stats(_build_combat_state())
		hero_gold -= RoguelikeData.KIMI_TOME_PRICE
		kimi_tome_bought = true
		if not ("rel_kimi_tome" in relics):
			relics.append("rel_kimi_tome")
		var a_t := CombatEngine.get_effective_stats(_build_combat_state())
		sfx.play("special_buff")
		_set_status("获得遗物【月之魔典】！面板实得：%s" % _format_crit_delta_short(b_t, a_t, "暴击+6% 爆伤+15%"), Color("#7dd3fc"))
	else:
		if hero_gold < kimi_enchant_cost:
			sfx.play("error")
			return
		var b_e := CombatEngine.get_effective_stats(_build_combat_state())
		var pv := _preview_kimi_delta(RoguelikeData.KIMI_CRIT_GAIN if kind == "crit" else 0.0, RoguelikeData.KIMI_CDMG_GAIN if kind != "crit" else 0.0)
		if float(pv["dc"]) < 0.05 and float(pv["dcd"]) < 0.05 and int(pv["da"]) <= 0:
			sfx.play("error")
			_set_status("该项与溢出转攻均已满上限，已阻止浪费金币！", Color("#fb923c"))
			_refresh_kimi_ui()
			return
		hero_gold -= kimi_enchant_cost
		kimi_enchant_cost += RoguelikeData.KIMI_ENCHANT_COST_STEP
		if kind == "crit":
			base_crit += RoguelikeData.KIMI_CRIT_GAIN
			var a_e := CombatEngine.get_effective_stats(_build_combat_state())
			_set_status("Kimi 暴击附魔成功（原暴+%d%%）→ 面板实得：%s" % [int(RoguelikeData.KIMI_CRIT_GAIN), _format_crit_delta_short(b_e, a_e, "")], Color("#fbbf24"))
		else:
			base_crit_dmg += RoguelikeData.KIMI_CDMG_GAIN
			var a_e2 := CombatEngine.get_effective_stats(_build_combat_state())
			_set_status("Kimi 爆伤附魔成功（原爆伤+%d%%）→ 面板实得：%s" % [int(RoguelikeData.KIMI_CDMG_GAIN), _format_crit_delta_short(b_e, a_e2, "")], Color("#c084fc"))
		sfx.play("shop")
	_sync_board_and_hud()
	_auto_save()
	_refresh_kimi_ui()

# === MONSTER BOOK, BUILD, TELEPORT, SAVE MODALS ===
func _toggle_monster_book() -> void:
	if modal_mode == "book": _close_modal(); return
	if modal_mode != "": return
	modal_mode = "book"
	_dir_stack.clear()
	for c in book_list.get_children(): c.queue_free()

	var entries: Array[Dictionary] = []
	var seen := {}
	var grid: Array = floors[current_floor]
	for y in range(GameData.GRID_SIZE):
		for x in range(GameData.GRID_SIZE):
			var ch: String = grid[y][x]
			if GameData.MONSTERS.has(ch):
				var gp := Vector2i(x, y)
				var mk := _monster_key(gp, false)
				var ov := _get_monster_override(current_floor, mk)
				var is_wounded := not ov.is_empty() and int(ov.get("hp", GameData.MONSTERS[ch]["hp"])) < int(GameData.MONSTERS[ch]["hp"])
				if is_wounded:
					entries.append({"monster": GameData.MONSTERS[ch], "key": mk, "override": ov, "wounded": true})
				elif not seen.has(ch):
					seen[ch] = true
					entries.append({"monster": GameData.MONSTERS[ch], "key": mk, "override": {}, "wounded": false})
	for ent in large_entities_by_floor.get(current_floor, []):
		if ent.get("alive", true) and ent["kind"] == "boss":
			var bmk := _monster_key(Vector2i.ZERO, true)
			var bov := _get_monster_override(current_floor, bmk)
			entries.append({"monster": GameData.BOSS_GROK, "key": bmk, "override": bov, "wounded": not bov.is_empty()})

	if entries.is_empty():
		var el := Label.new()
		el.text = "本层怪物已经全部清空！"
		el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		el.add_theme_color_override("font_color", Color("#4ade80"))
		book_list.add_child(el)
	else:
		var state := _build_combat_state()
		var max_floor_hp := 1
		for e in entries:
			max_floor_hp = maxi(max_floor_hp, int(e["monster"]["hp"]))
		var has_spy := _has_spyglass()
		for e in entries:
			var m: Dictionary = e["monster"]
			var m_key: String = str(e["key"])
			var m_ov: Dictionary = e["override"]
			var bar_info := _get_monster_bar_info(current_floor, m_key, m)
			var eff_m := CombatEngine._get_effective_monster(state, m)
			var prev := CombatEngine.preview_combat(state, m, m_ov) if has_spy else {}

			var row := PanelContainer.new()
			row.add_theme_stylebox_override("panel", _make_panel_style(Color("#20263b"), Color("#fb923c") if bool(e["wounded"]) else Color("#374166"), 5, 1, 8))
			book_list.add_child(row)

			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
			row.add_child(hb)

			var ic := TextureRect.new()
			ic.texture = textures.get("%s_0" % m["sprite"])
			ic.custom_minimum_size = Vector2(72 if m.get("is_boss", false) else 48, 48)
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			hb.add_child(ic)

			var mid_v := VBoxContainer.new()
			mid_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mid_v.add_theme_constant_override("separation", 4)
			hb.add_child(mid_v)

			var tag := "【狂斧霸体】" if bool(eff_m["is_enraged"]) else ""
			var w_tag := " [已受伤]" if bool(e["wounded"]) else ""
			var trait_list: Array = eff_m.get("traits", [])
			var trait_tags := _format_trait_tags(trait_list)

			var head_lbl := Label.new()
			head_lbl.text = "%s%s%s %s" % [m["name"], tag, w_tag, trait_tags]
			head_lbl.add_theme_font_size_override("font_size", 13)
			head_lbl.add_theme_color_override("font_color", Color("#fde68a") if bool(e["wounded"]) else Color("#ffffff"))
			mid_v.add_child(head_lbl)

			# Pure Graphical Monster HP Bar (scaled visually by relative monster max HP; ZERO numeric HP!)
			var bar_row := HBoxContainer.new()
			bar_row.add_theme_constant_override("separation", 6)
			mid_v.add_child(bar_row)

			var hp_tag := Label.new()
			hp_tag.text = "生命"
			hp_tag.add_theme_font_size_override("font_size", 11)
			hp_tag.add_theme_color_override("font_color", Color("#fca5a5"))
			bar_row.add_child(hp_tag)

			var rel_w := int(round(clampf(sqrt(float(int(m["hp"])) / float(max_floor_hp)), 0.36, 1.0) * 150.0))
			var pb := ProgressBar.new()
			pb.custom_minimum_size = Vector2(rel_w, 10)
			pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pb.show_percentage = false
			pb.min_value = 0.0
			pb.max_value = 100.0
			pb.value = float(bar_info["ratio"]) * 100.0
			var pb_bg := StyleBoxFlat.new()
			pb_bg.bg_color = Color("#1e1222")
			pb_bg.border_color = Color("#475569")
			pb_bg.set_border_width_all(1)
			pb_bg.set_corner_radius_all(3)
			pb.add_theme_stylebox_override("background", pb_bg)
			var pb_fill := StyleBoxFlat.new()
			var r_val := float(bar_info["ratio"])
			pb_fill.bg_color = Color("#ef4444") if r_val > 0.5 else (Color("#f97316") if r_val > 0.25 else Color("#dc2626"))
			pb_fill.set_corner_radius_all(2)
			pb.add_theme_stylebox_override("fill", pb_fill)
			bar_row.add_child(pb)

			if float(bar_info["barrier_ratio"]) > 0.0:
				var b_chip := Label.new()
				b_chip.text = "[护壁]"
				b_chip.add_theme_font_size_override("font_size", 11)
				b_chip.add_theme_color_override("font_color", Color("#38bdf8"))
				bar_row.add_child(b_chip)
			if int(bar_info["vuln"]) > 0:
				var v_chip := Label.new()
				v_chip.text = "[易伤]"
				v_chip.add_theme_font_size_override("font_size", 11)
				v_chip.add_theme_color_override("font_color", Color("#fb923c"))
				bar_row.add_child(v_chip)

			var trait_descs: Array[String] = []
			for t in trait_list:
				var tinfo: Dictionary = GameData.TRAIT_INFO.get(str(t), {})
				if not tinfo.is_empty():
					trait_descs.append("%s:%s" % [tinfo["name"], tinfo["desc"]])
			var stat_txt := "攻 %d  防 %d  金 %d" % [int(eff_m["atk"]), int(eff_m["def"]), int(m["gold"])]
			if not trait_descs.is_empty():
				stat_txt += "\n特性：" + "；".join(trait_descs)

			var info := Label.new()
			info.text = stat_txt
			info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_theme_font_size_override("font_size", 11)
			info.add_theme_color_override("font_color", Color("#cbd5e1"))
			mid_v.add_child(info)

			var dmg_lbl := Label.new()
			dmg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			dmg_lbl.add_theme_font_size_override("font_size", 12)
			if not has_spy:
				dmg_lbl.text = "损血预测：???\n（需【望远镜】）"
				dmg_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
			else:
				var turns_txt := "约%d回合" % int(prev["expected_turns"]) if int(prev.get("expected_turns", -1)) > 0 else ""
				if not prev["can_damage"]:
					dmg_lbl.text = "无法破防"
					dmg_lbl.add_theme_color_override("font_color", Color("#f87171"))
				elif bool(prev.get("worst_timeout", false)):
					var exp_s := "再生赌暴击" if int(prev["expected_loss"]) >= 9999999 else ("期望损血: %d (%s)" % [int(prev["expected_loss"]), turns_txt])
					dmg_lbl.text = "%s\n最坏(0暴): 无法击穿再生" % exp_s
					dmg_lbl.add_theme_color_override("font_color", Color("#f87171") if int(prev["expected_loss"]) >= hero_hp else Color("#fb923c"))
				elif int(prev["worst_loss"]) == 0:
					dmg_lbl.text = "稳妥无伤\n%s" % turns_txt
					dmg_lbl.add_theme_color_override("font_color", Color("#4ade80"))
				else:
					dmg_lbl.text = "期望损血: %d (%s)\n最坏(0暴): %d" % [int(prev["expected_loss"]), turns_txt, int(prev["worst_loss"])]
					dmg_lbl.add_theme_color_override("font_color", Color("#f87171") if int(prev["expected_loss"]) >= hero_hp else (Color("#fb923c") if int(prev["worst_loss"]) >= hero_hp else Color("#fde047")))
			hb.add_child(dmg_lbl)

	_show_only(book_panel)

func _toggle_build_modal() -> void:
	if modal_mode == "build": _close_modal(); return
	if modal_mode != "": return
	modal_mode = "build"
	_dir_stack.clear()
	for c in build_scroll_box.get_children(): c.queue_free()

	var eff := CombatEngine.get_effective_stats(_build_combat_state())
	var eff_max := max_hp + int(eff.get("max_hp_bonus", 0))
	var ov_atk := int(eff.get("overflow_atk", 0))
	var ov_cap := CombatEngine.INFINITY_SURGE_MAX_OVERFLOW_ATK if ("hex_infinity_surge" in augments) else CombatEngine.MAX_OVERFLOW_ATK
	var ch_def := CharacterData.get_character(character_id)
	var sum := Label.new()
	sum.text = "角色：%s（%s %d/3）| 地图种子 #%d\n生命 %d / %d | 攻击 %d（转攻 +%d/%d）| 防御 %d\n暴击 %s/75%%（原 %.0f%%，>50%%折半）| 爆伤 %s/235%%（原 %.0f%%）| 护盾 %d/180 | 节拍器 %d/4" % [
		str(ch_def["name"]), str(ch_def["trait_name"]), meow_claw_count, run_seed,
		hero_hp, eff_max, eff["atk"], ov_atk, ov_cap, eff["def"],
		_fmt_pct(float(eff["crit_rate"])), eff["raw_crit"],
		_fmt_pct(float(eff["crit_dmg"])), float(eff.get("raw_crit_dmg", eff["crit_dmg"])),
		eff["pre_shield"], metronome_count
	]
	sum.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sum.add_theme_color_override("font_color", Color("#fde047"))
	build_scroll_box.add_child(sum)

	_add_build_section("◆ 已激活海克斯符文（%d / 5）" % augments.size(), Color("#d8b4fe"))
	if augments.is_empty():
		_add_build_empty("尚未获得（2F / 6F / 10F / 14F / 18F 触发三选一）")
	else:
		for aid in augments:
			var a := RoguelikeData.get_augment(str(aid))
			if not a.is_empty():
				_add_build_entry("[%s] %s" % [a["tier"].to_upper(), a["name"]], str(a["desc"]), Color("#e9d5ff"), str(aid))

	_add_build_section("◆ 已穿戴 LOL 成装（%d / %d）" % [equips.size(), MAX_EQUIPS], Color("#93c5fd"))
	if equips.is_empty():
		_add_build_empty("尚未购买（前往 3F / 9F / 15F 商人 Qwen 处购入）")
	else:
		for eid in equips:
			if RoguelikeData.EQUIP_ITEMS.has(eid):
				var eq: Dictionary = RoguelikeData.EQUIP_ITEMS[eid]
				_add_build_entry(str(eq["name"]), str(eq["desc"]), Color("#bfdbfe"))

	_add_build_section("◆ 已拥有遗物与 NPC 祝福（%d）" % relics.size(), Color("#86efac"))
	if relics.is_empty():
		_add_build_empty("尚未获得（与 1F DeepSeek 对话或开启秘宝盒/营救 NPC 获得）")
	else:
		for rid in relics:
			if RoguelikeData.RELICS.has(rid):
				var r: Dictionary = RoguelikeData.RELICS[rid]
				_add_build_entry(str(r["name"]), str(r["desc"]), Color(str(r["color"])), str(rid))

	_show_only(build_panel)

func _add_build_section(title: String, col: Color) -> void:
	var l := Label.new()
	l.text = title
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", col)
	build_scroll_box.add_child(l)

func _add_build_empty(txt: String) -> void:
	var l := Label.new()
	l.text = "  " + txt
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color("#64748b"))
	build_scroll_box.add_child(l)

func _add_build_entry(name_txt: String, desc_txt: String, col: Color, icon_key := "") -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _make_panel_style(Color("#20263b"), Color("#333c5e"), 5, 1, 7))
	build_scroll_box.add_child(p)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	p.add_child(hb)
	if icon_key != "" and textures.has(icon_key):
		var ic := TextureRect.new()
		ic.texture = textures[icon_key]
		ic.custom_minimum_size = Vector2(32, 32)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		hb.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(v)
	var n := Label.new()
	n.text = name_txt
	n.add_theme_color_override("font_color", col)
	v.add_child(n)
	var d := Label.new()
	d.text = desc_txt
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_theme_font_size_override("font_size", 12)
	d.add_theme_color_override("font_color", Color("#cbd5e1"))
	v.add_child(d)

func _toggle_teleport_modal() -> void:
	if modal_mode == "teleport": _close_modal(); return
	if modal_mode != "": return
	if not _has_compass():
		sfx.play("error")
		_set_status("尚未解锁跨层传送！请前往 7F–10F 击败强敌守卫，获取遗物【塔之罗盘】后按 F 使用。", Color("#fb923c"))
		return
	modal_mode = "teleport"
	_dir_stack.clear()
	for c in teleport_grid.get_children(): c.queue_free()

	var tags := {0: "鲸鱼", 1: "海克斯", 2: "Qwen", 3: "白龙GPT", 5: "Kimi", 6: "狐狸GLM", 7: "龙药", 8: "Qwen", 9: "海克斯", 11: "Claude", 13: "Kimi", 14: "Qwen", 17: "棱彩", 19: "魔王Grok"}
	for f in range(GameData.FLOOR_MAPS.size()):
		var unlocked := (f <= max_floor_reached)
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 38)
		var t: String = " · " + tags[f] if tags.has(f) else ""
		b.text = ("%dF%s" % [f + 1, t]) if unlocked else ("%dF (未探索)" % [f + 1])
		b.disabled = not unlocked
		var bg_c := Color("#2563eb") if f == current_floor else (Color("#1e3a5f") if unlocked else Color("#1f2433"))
		_style_button(b, bg_c, bg_c.lightened(0.2))
		var target_f := f
		b.pressed.connect(func():
			_close_modal()
			_change_floor(target_f, "S" if target_f == 0 else "D")
		)
		teleport_grid.add_child(b)

	_show_only(teleport_panel)

# === SAVE / LOAD SYSTEM ===
func _serialize_state() -> Dictionary:
	var eff := CombatEngine.get_effective_stats(_build_combat_state())
	var eff_max := max_hp + int(eff.get("max_hp_bonus", 0))
	var large_ser := {}
	for fk in large_entities_by_floor.keys():
		large_ser[str(fk)] = large_entities_by_floor[fk].duplicate(true)
	var mstate_ser := {}
	for fk in monster_states.keys():
		mstate_ser[str(fk)] = monster_states[fk].duplicate(true)
	var rdrop_ser := {}
	for fk in floor_relic_drops.keys():
		var fdict: Dictionary = floor_relic_drops[fk]
		var ser_f := {}
		for pos_v in fdict.keys():
			var pv: Vector2i = pos_v
			ser_f["%d,%d" % [pv.x, pv.y]] = str(fdict[pos_v])
		rdrop_ser[str(fk)] = ser_f
	return {
		"version": 4,
		"character_id": character_id,
		"floor_index": current_floor,
		"max_floor_reached": max_floor_reached,
		"floor_name": GameData.FLOOR_NAMES[current_floor],
		"run_seed": run_seed,
		"compass_floor": compass_floor,
		"floor0_start": [floor0_start.x, floor0_start.y],
		"hero_pos": [hero_pos.x, hero_pos.y],
		"hero_facing_left": board.hero_facing_left,
		"hero_hp": hero_hp,
		"max_hp": max_hp,
		"eff_max_hp": eff_max,
		"base_atk": base_atk,
		"base_def": base_def,
		"base_crit": base_crit,
		"base_crit_dmg": base_crit_dmg,
		"eff_atk": eff["atk"],
		"eff_def": eff["def"],
		"eff_crit": int(round(float(eff["crit_rate"]))),
		"hero_gold": hero_gold,
		"keys": keys.duplicate(true),
		"augments": augments.duplicate(true),
		"equips": equips.duplicate(true),
		"relics": relics.duplicate(true),
		"hextech_claimed_floors": hextech_claimed_floors.duplicate(true),
		"qwen_stat_cost": qwen_stat_cost,
		"kimi_enchant_cost": kimi_enchant_cost,
		"kill_count": kill_count,
		"metronome_count": metronome_count,
		"meow_claw_count": meow_claw_count,
		"whale_hit_count": whale_hit_count,
		"steps_taken": steps_taken,
		"deepseek_met": deepseek_met,
		"deepseek_gift_claimed": deepseek_gift_claimed,
		"deepseek_bowl_claimed": deepseek_bowl_claimed,
		"gpt_quest_started": gpt_quest_started,
		"has_dragon_elixir": has_dragon_elixir,
		"gpt_healed": gpt_healed,
		"glm_rescued": glm_rescued,
		"claude_rescued": claude_rescued,
		"kimi_tome_bought": kimi_tome_bought,
		"floors": floors.duplicate(true),
		"large_entities": large_ser,
		"floor_relic_drops": rdrop_ser,
		"monster_states": mstate_ser,
	}

func _apply_state(data: Dictionary) -> bool:
	if int(data.get("version", 1)) < 2 or not data.has("floors") or data["floors"].size() != GameData.FLOOR_MAPS.size():
		return false
	character_id = str(data.get("character_id", CharacterData.DEFAULT_CHARACTER_ID))
	floors = data["floors"].duplicate(true)
	large_entities_by_floor.clear()
	var lser: Dictionary = data.get("large_entities", {})
	if not data.has("large_entities") or lser.is_empty():
		for fk in GameData.LARGE_ENTITIES.keys():
			var arr: Array = []
			for ent in GameData.LARGE_ENTITIES[fk]:
				var copy: Dictionary = ent.duplicate(true)
				copy["alive"] = true
				arr.append(copy)
			large_entities_by_floor[int(fk)] = arr
	else:
		for fk_str in lser.keys():
			large_entities_by_floor[int(fk_str)] = lser[fk_str].duplicate(true)
	monster_states.clear()
	var mser: Dictionary = data.get("monster_states", {})
	for fk_str in mser.keys():
		monster_states[int(fk_str)] = mser[fk_str].duplicate(true)
	floor_relic_drops.clear()
	var rser: Dictionary = data.get("floor_relic_drops", {})
	for fk_str in rser.keys():
		var fmap: Dictionary = rser[fk_str]
		var dst_f := {}
		for p_str in fmap.keys():
			var parts := str(p_str).split(",")
			if parts.size() == 2:
				dst_f[Vector2i(int(parts[0]), int(parts[1]))] = str(fmap[p_str])
		if not dst_f.is_empty():
			floor_relic_drops[int(fk_str)] = dst_f
	current_floor = clampi(int(data.get("floor_index", 0)), 0, floors.size() - 1)
	max_floor_reached = clampi(int(data.get("max_floor_reached", current_floor)), current_floor, floors.size() - 1)
	var hp_arr: Array = data["hero_pos"]
	hero_pos = Vector2i(int(hp_arr[0]), int(hp_arr[1]))
	run_seed = int(data.get("run_seed", 0))
	compass_floor = int(data.get("compass_floor", -1))
	if data.has("floor0_start") and data["floor0_start"] is Array and data["floor0_start"].size() >= 2:
		floor0_start = Vector2i(int(data["floor0_start"][0]), int(data["floor0_start"][1]))
	else:
		floor0_start = Vector2i(5, 9) if _is_safe_spawn(0, Vector2i(5, 9)) else _find_safe_floor_tile(0)
	board.hero_facing_left = bool(data.get("hero_facing_left", false))
	hero_hp = int(data.get("hero_hp", 500))
	if data.has("max_hp"):
		max_hp = maxi(100, int(data["max_hp"]))
	else:
		# V2 -> V3/V4 save migration: preserve existing HP without silent truncation
		max_hp = maxi(600, hero_hp)
	base_atk = int(data.get("base_atk", 15))
	base_def = int(data.get("base_def", 10))
	base_crit = float(data.get("base_crit", 8.0))
	base_crit_dmg = float(data.get("base_crit_dmg", 150.0))
	hero_gold = int(data.get("hero_gold", 0))
	var k: Dictionary = data.get("keys", {})
	keys = {"yellow": int(k.get("yellow", 0)), "blue": int(k.get("blue", 0)), "red": int(k.get("red", 0))}
	augments = data.get("augments", []).duplicate(true)
	equips = data.get("equips", []).duplicate(true)
	relics = data.get("relics", []).duplicate(true)
	var ch_def := CharacterData.get_character(character_id)
	var starter_rel := str(ch_def.get("starter_relic_id", ""))
	if not starter_rel.is_empty() and not (starter_rel in relics):
		relics.push_front(starter_rel)
	hextech_claimed_floors = []
	for cf in data.get("hextech_claimed_floors", []):
		hextech_claimed_floors.append(int(cf))
	qwen_stat_cost = int(data.get("qwen_stat_cost", RoguelikeData.QWEN_STAT_BASE_COST))
	kimi_enchant_cost = int(data.get("kimi_enchant_cost", RoguelikeData.KIMI_ENCHANT_BASE_COST))
	kill_count = int(data.get("kill_count", 0))
	metronome_count = int(data.get("metronome_count", 0))
	meow_claw_count = int(data.get("meow_claw_count", 0))
	whale_hit_count = int(data.get("whale_hit_count", 0))
	steps_taken = int(data.get("steps_taken", 0))
	deepseek_met = bool(data.get("deepseek_met", false))
	deepseek_gift_claimed = bool(data.get("deepseek_gift_claimed", false))
	deepseek_bowl_claimed = bool(data.get("deepseek_bowl_claimed", false))
	gpt_quest_started = bool(data.get("gpt_quest_started", false))
	has_dragon_elixir = bool(data.get("has_dragon_elixir", false))
	gpt_healed = bool(data.get("gpt_healed", false))
	glm_rescued = bool(data.get("glm_rescued", false))
	claude_rescued = bool(data.get("claude_rescued", false))
	kimi_tome_bought = bool(data.get("kimi_tome_bought", false))
	_active_combat_ctx = {}
	if duel_view:
		duel_view.active = false
	_risk_confirm_key = ""
	_dir_stack.clear()
	_close_modal()
	_sync_board_and_hud()
	board.snap_hero_visual()
	return true

func _auto_save() -> void:
	SaveManager.save_slot("auto", _serialize_state())

func _save_to_slot(slot_id: String, label: String) -> void:
	if SaveManager.save_slot(slot_id, _serialize_state()):
		sfx.play("pickup")
		board.add_floating_text(hero_pos, "已存档!", Color("#86efac"))
		_set_status("已保存至【%s】！" % label, Color("#86efac"))
		if modal_mode == "save":
			_refresh_save_list()
	else:
		sfx.play("error")
		_set_status("保存失败！", Color("#f87171"))

func _load_from_slot(slot_id: String, label: String) -> void:
	var data := SaveManager.load_slot(slot_id)
	if data.is_empty() or not _apply_state(data):
		sfx.play("error")
		_set_status("【%s】为空或属于旧版 5 层存档，请重新保存！" % label, Color("#f87171"))
		return
	sfx.play("stairs")
	board.add_floating_text(hero_pos, "读档成功", Color("#93c5fd"))
	_set_status("已读取【%s】（%s）！" % [label, GameData.FLOOR_NAMES[current_floor]], Color("#93c5fd"))

func _toggle_save_modal() -> void:
	if modal_mode == "save": _close_modal(); return
	if modal_mode != "": return
	modal_mode = "save"
	_dir_stack.clear()
	_refresh_save_list()
	_show_only(save_panel)

func _refresh_save_list() -> void:
	for c in save_list.get_children(): c.queue_free()
	var slots := [
		{"id": "auto", "label": "自动存档", "allow_save": false},
		{"id": "slot_1", "label": "存档位 1 (F5)", "allow_save": true},
		{"id": "slot_2", "label": "存档位 2", "allow_save": true},
		{"id": "slot_3", "label": "存档位 3", "allow_save": true},
	]
	for s in slots:
		var slot_id: String = s["id"]
		var label: String = s["label"]
		var allow_save: bool = s["allow_save"]
		var exists := SaveManager.has_slot(slot_id)

		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _make_panel_style(Color("#20263b"), Color("#374166"), 5, 1, 8))
		save_list.add_child(row)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		row.add_child(hb)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(info)

		var title := Label.new()
		title.text = label
		title.add_theme_color_override("font_color", Color("#fde047") if slot_id == "auto" else Color("#ffffff"))
		info.add_child(title)

		var sub := Label.new()
		sub.text = SaveManager.get_slot_summary(slot_id)
		sub.add_theme_font_size_override("font_size", 12)
		sub.add_theme_color_override("font_color", Color("#a7f3d0") if exists else Color("#64748b"))
		info.add_child(sub)

		if allow_save:
			var sbtn := Button.new()
			sbtn.text = "保存"
			sbtn.custom_minimum_size = Vector2(64, 34)
			_style_button(sbtn, Color("#1f4e3d"), Color("#296952"))
			sbtn.pressed.connect(func(): _save_to_slot(slot_id, label))
			hb.add_child(sbtn)

		var lbtn := Button.new()
		lbtn.text = "读取"
		lbtn.custom_minimum_size = Vector2(64, 34)
		lbtn.disabled = not exists
		_style_button(lbtn, Color("#2563eb"), Color("#3b82f6"))
		lbtn.pressed.connect(func(): _load_from_slot(slot_id, label))
		hb.add_child(lbtn)

func _open_dialog(title: String, body: String, portrait_name: String) -> void:
	modal_mode = "dialog"
	_dir_stack.clear()
	dialog_title.text = title
	dialog_body.text = body
	dialog_portrait.texture = textures.get(portrait_name)
	if portrait_name.begins_with("npc_deepseek") and not portrait_name.contains("_human"):
		dialog_portrait.custom_minimum_size = Vector2(96, 96)
	elif (portrait_name.begins_with("npc_gpt") and not portrait_name.contains("_human")) or portrait_name.begins_with("boss_grok"):
		dialog_portrait.custom_minimum_size = Vector2(144, 96)
	else:
		dialog_portrait.custom_minimum_size = Vector2(72, 72)
	_show_only(dialog_panel)

func _open_victory(boss_crits: int, boss_loss: int) -> void:
	modal_mode = "victory"
	_dir_stack.clear()
	if sfx:
		sfx.stop_bgm()
	_victory_grok_timer = 0.0
	if victory_hero_ic:
		victory_hero_ic.texture = textures.get("%s_0" % _get_hero_sprite_prefix())
	if victory_grok_ic:
		victory_grok_ic.texture = textures.get("boss_grok_0")
		victory_grok_ic.custom_minimum_size = Vector2(114, 76)
		victory_grok_ic.modulate = Color(1.0, 1.0, 1.0, 1.0)
	var eff := CombatEngine.get_effective_stats(_build_combat_state())
	victory_stats_label.text = "决战暴击 %d 次（损血 %d）| 剩余生命 %d | 随机种子 #%d\n最终攻 %d（溢出转攻 +%d）/ 防 %d / 暴击 %.1f%% / 爆伤 %.1f%%\n海克斯 %d 个 · 成装 %d 件 · 遗物 %d 个 · 共 %d 步" % [boss_crits, boss_loss, hero_hp, run_seed, eff["atk"], int(eff.get("overflow_atk", 0)), eff["def"], eff["crit_rate"], eff["crit_dmg"], augments.size(), equips.size(), relics.size(), steps_taken]
	_show_only(victory_panel)

func _open_gameover(desc: String) -> void:
	modal_mode = "gameover"
	_dir_stack.clear()
	if sfx:
		sfx.stop_bgm()
	gameover_desc.text = desc
	_show_only(gameover_panel)

func _open_restart_confirm() -> void:
	if modal_mode != "":
		return
	modal_mode = "confirm_restart"
	_dir_stack.clear()
	_show_only(restart_confirm_panel)

func _is_safe_spawn(f_idx: int, pos: Vector2i) -> bool:
	if f_idx < 0 or f_idx >= floors.size():
		return false
	if pos.x < 1 or pos.y < 1 or pos.x >= GameData.GRID_SIZE - 1 or pos.y >= GameData.GRID_SIZE - 1:
		return false
	if not _find_large_entity(f_idx, pos).is_empty():
		return false
	var ch: String = floors[f_idx][pos.y][pos.x]
	return ch == "." or ch == "D"

func _find_safe_floor_tile(f_idx: int) -> Vector2i:
	if f_idx >= 0 and f_idx < floors.size():
		for y in range(GameData.GRID_SIZE - 2, 0, -1):
			for x in range(1, GameData.GRID_SIZE - 1):
				var p := Vector2i(x, y)
				if _is_safe_spawn(f_idx, p):
					return p
	return Vector2i(5, 9)

func _toggle_audio_modal() -> void:
	if modal_mode == "audio":
		_close_modal()
		return
	if modal_mode != "":
		return
	modal_mode = "audio"
	_dir_stack.clear()
	_refresh_audio_modal_ui()
	_show_only(audio_panel)

func _refresh_audio_modal_ui() -> void:
	if sfx == null or master_slider == null:
		return
	_syncing_audio_ui = true
	var mv := int(round(sfx.master_volume * 100.0))
	var bv := int(round(sfx.bgm_volume * 100.0))
	var sv := int(round(sfx.sfx_volume * 100.0))
	master_slider.value = float(mv)
	master_val_label.text = "%d%%" % mv
	bgm_slider.value = float(bv)
	bgm_val_label.text = "静音" if sfx.bgm_muted else ("%d%%" % bv)
	sfx_slider.value = float(sv)
	sfx_val_label.text = "静音" if sfx.sfx_muted else ("%d%%" % sv)
	bgm_mute_btn.text = "已静音" if sfx.bgm_muted else "开启"
	_style_button(bgm_mute_btn, Color("#7f1d1d") if sfx.bgm_muted else Color("#1f4e3d"), Color("#991b1b") if sfx.bgm_muted else Color("#296952"))
	sfx_mute_btn.text = "已静音" if sfx.sfx_muted else "开启"
	_style_button(sfx_mute_btn, Color("#7f1d1d") if sfx.sfx_muted else Color("#1f4e3d"), Color("#991b1b") if sfx.sfx_muted else Color("#296952"))
	_syncing_audio_ui = false

func _show_only(panel: Control) -> void:
	modal_backdrop.visible = true
	for p in [char_select_panel, relic_choice_panel, combat_panel, dialog_panel, hextech_panel, qwen_panel, kimi_panel, book_panel, build_panel, teleport_panel, save_panel, restart_confirm_panel, audio_panel, victory_panel, gameover_panel]:
		p.visible = (p == panel)

func _close_modal() -> void:
	modal_mode = ""
	modal_backdrop.visible = false
	for p in [char_select_panel, relic_choice_panel, combat_panel, dialog_panel, hextech_panel, qwen_panel, kimi_panel, book_panel, build_panel, teleport_panel, save_panel, restart_confirm_panel, audio_panel, victory_panel, gameover_panel]:
		p.visible = false
