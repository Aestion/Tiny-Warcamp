extends Node2D

const BattleScene := preload("res://scenes/battle/battle_scene.tscn")
const Economy = preload("res://scripts/run/economy.gd")

const STASH_CAPACITY := 10
const BASE_POP := 6
const TARGET_WINS := 6
const STARTING_LIVES := 5
const STARTING_GOLD := 12
const RUN_PLAYING := "playing"
const RUN_WON := "won"
const RUN_LOST := "lost"
const FLOW_BEGIN_RUN := "begin_run"
const FLOW_CONFIRM_BATTLE := "confirm_battle"
const FLOW_CONTINUE_PREP := "continue_prep"
const FLOW_SHOW_RUN_END := "show_run_end"
const FLOW_RESTART_RUN := "restart_run"
const SAVE_SCHEMA_VERSION := 1
const VIEW_SIZE := Vector2(1280, 720)
const BATTLE_VIEW_SIZE := Vector2(1280, 720)
const MAP_RECT := Rect2(Vector2(324, 128), Vector2(624, 351))
const BLUE_BATTLE_DEPLOY_RECT := Rect2(Vector2(210, 164), Vector2(350, 380))
const TERRAIN_MAP_PATH := "res://art/tiny_swords/maps/battle_terrain_layout_A_bg.png"
const UI_PANEL_BG := Color(0.07, 0.12, 0.09, 0.96)
const UI_PANEL_BORDER := Color(0.31, 0.50, 0.37, 0.95)
const UI_GOLD := Color(0.96, 0.69, 0.24)
const UI_BLUE := Color(0.24, 0.62, 0.95)
const UI_GREEN := Color(0.28, 0.72, 0.42)
const UI_RED := Color(0.92, 0.34, 0.30)
const DEPLOY_NAV_SAMPLE := 12.0
const DEPLOY_NAV_CLEARANCE := 5.0

const CN_NAMES := {
	"pawn": "步兵", "warrior": "战士", "archer": "弓手", "lancer": "枪骑", "monk": "修士",
	"pawn_ii": "步兵 II", "warrior_ii": "战士 II", "archer_ii": "弓手 II", "lancer_ii": "枪骑 II", "monk_ii": "修士 II",
	"shield_guard": "盾卫", "sword_guard": "剑卫", "marksman": "神射手", "heavy_cavalry": "重骑", "bishop": "主教",
	"tower": "守卫塔", "barracks": "兵营", "banner": "军旗", "monastery": "修道院", "house": "民居",
	"arrow_tower": "强弩塔", "elite_barracks": "精兵营", "war_banner": "战争旗", "great_monastery": "大修道院",
	"house_ii": "民居 II", "house_iii": "民居 III",
	"blade": "利刃", "armor": "重甲", "arrow": "羽箭", "medicine": "圣药", "banner_mat": "战旗", "stone": "石料",
}

@onready var battle_layer: Node2D = $BattleLayer
@onready var prep_ui: CanvasLayer = $PrepUI
@onready var top_bar: PanelContainer = $PrepUI/TopBar
@onready var shop_panel: PanelContainer = $PrepUI/ShopPanel
@onready var stash_panel: PanelContainer = $PrepUI/StashPanel
@onready var bottom_bar: PanelContainer = $PrepUI/BottomBar
@onready var status_label: Label = $PrepUI/TopBar/TopContent/StatusLabel
@onready var round_label: Label = $PrepUI/TopBar/TopContent/RoundLabel
@onready var intel_label: Label = $PrepUI/TopBar/TopContent/IntelLabel
@onready var shop_box: GridContainer = $PrepUI/ShopPanel/ShopContent/ShopScroll/ShopBox
@onready var stash_box: GridContainer = $PrepUI/StashPanel/StashContent/StashScroll/StashBox
@onready var reroll_button: Button = $PrepUI/ShopPanel/ShopContent/RerollButton
@onready var auto_button: Button = $PrepUI/StashPanel/StashContent/Actions/AutoButton
@onready var combine_button: Button = $PrepUI/StashPanel/StashContent/Actions/CombineButton
@onready var sell_button: Button = $PrepUI/StashPanel/StashContent/Actions/SellButton
@onready var hint_label: Label = $PrepUI/BottomBar/BottomContent/HintLabel
@onready var start_button: Button = $PrepUI/BottomBar/BottomContent/StartBattleButton
@onready var field_zone: Control = $PrepUI/FieldZone

var rng := RandomNumberGenerator.new()
var gold: int:
	get: return RunController.gold
	set(value): RunController.gold = value
var lives: int:
	get: return RunController.lives
	set(value): RunController.lives = value
var wins: int:
	get: return RunController.wins
	set(value): RunController.wins = value
var win_streak: int:
	get: return RunController.win_streak
	set(value): RunController.win_streak = value
var round_index: int:
	get: return RunController.round_index
	set(value): RunController.round_index = value
var total_score: int:
	get: return RunController.total_score
	set(value): RunController.total_score = value
var last_battle_score: int:
	get: return RunController.last_battle_score
	set(value): RunController.last_battle_score = value
var stash: Array[Dictionary]:
	get: return RunController.stash
	set(value): RunController.stash = value
var shop: Array[Dictionary]:
	get: return RunController.shop
	set(value): RunController.shop = value
var selected: Array[int]:
	get: return RunController.selected
	set(value): RunController.selected = value
var active_battle: Node
var deploy_rect := Rect2()
var bottom_msg := ""
var run_state: String:
	get: return RunController.run_state
	set(value): RunController.run_state = value
var _field_preview_pos := Vector2(-1.0, -1.0)
var _field_preview_valid := false
var _drag_id := ""
var _terrain_texture_cache: Texture2D
var _pending_player_entries: Array = []
var _pending_enemy_entries: Array = []
var _last_income: int:
	get: return RunController.last_income
	set(value): RunController.last_income = value
var _last_completed_round: int:
	get: return RunController.last_completed_round
	set(value): RunController.last_completed_round = value
var _last_result_won: bool:
	get: return RunController.last_result_won
	set(value): RunController.last_result_won = value
var _last_report: Dictionary:
	get: return RunController.last_report
	set(value): RunController.last_report = value
var _last_placement_error := ""
var _current_profile := {}
var _autosave_enabled := false
var _run_completion_recorded := false
var _flow_overlay: CanvasLayer
var _flow_dim: ColorRect
var _flow_panel: PanelContainer
var _flow_title: Label
var _flow_body: RichTextLabel
var _flow_primary: Button
var _flow_secondary: Button
var _flow_primary_action := ""
var _flow_secondary_action := ""

func _ready() -> void:
	rng.randomize()
	deploy_rect = _battle_rect_to_prep(BLUE_BATTLE_DEPLOY_RECT)
	_initialize_account_services()
	_apply_ui_style()
	_build_flow_overlay()
	reroll_button.pressed.connect(_reroll_shop)
	auto_button.pressed.connect(_auto_deploy)
	combine_button.pressed.connect(_combine_selected)
	sell_button.pressed.connect(_sell_selected)
	start_button.pressed.connect(_start_battle)
	RunController.state_changed.connect(_redraw_all)
	field_zone.set_drag_forwarding(_field_get_drag_data, _field_can_drop, _field_drop)
	stash_panel.set_drag_forwarding(Callable(), _stash_can_drop, _stash_drop)
	sell_button.set_drag_forwarding(Callable(), _sell_can_drop, _sell_drop)
	prep_ui.visible = false
	if _load_saved_run():
		_autosave_enabled = true
		bottom_msg = "已读取 %s 存档。" % _profile_display_text()
		_redraw_all()
		if run_state == RUN_PLAYING:
			_show_resume_overlay()
		else:
			_show_run_end_overlay()
	else:
		RunController.seed_starting_state()
		_roll_shop(true)
		bottom_msg = "侦察敌情，调整阵型，然后开战。"
		_redraw_all()
		_show_start_overlay()


func _initialize_account_services() -> void:
	if has_node("/root/PlatformServices"):
		get_node("/root/PlatformServices").initialize()
	if has_node("/root/ProfileService"):
		_current_profile = get_node("/root/ProfileService").initialize()
	if has_node("/root/SaveService"):
		get_node("/root/SaveService").initialize(_current_profile)
	if has_node("/root/SnapshotService"):
		get_node("/root/SnapshotService").initialize()


func _load_saved_run() -> bool:
	if not has_node("/root/SaveService"):
		return false
	var data: Dictionary = get_node("/root/SaveService").load_run({})
	if data.is_empty():
		return false
	return _apply_saved_run(data)


func _apply_saved_run(data: Dictionary) -> bool:
	var saved_stash = data.get("stash", [])
	var saved_shop = data.get("shop", [])
	if typeof(saved_stash) != TYPE_ARRAY or typeof(saved_shop) != TYPE_ARRAY:
		return false
	gold = int(data.get("gold", STARTING_GOLD))
	lives = int(data.get("lives", STARTING_LIVES))
	wins = int(data.get("wins", 0))
	round_index = maxi(1, int(data.get("round_index", 1)))
	total_score = int(data.get("total_score", 0))
	last_battle_score = int(data.get("last_battle_score", 0))
	run_state = str(data.get("run_state", RUN_PLAYING))
	if not [RUN_PLAYING, RUN_WON, RUN_LOST].has(run_state):
		run_state = RUN_PLAYING
	_last_income = int(data.get("last_income", 0))
	_last_completed_round = int(data.get("last_completed_round", 0))
	_last_result_won = bool(data.get("last_result_won", false))
	_last_report = data.get("last_report", {}) if typeof(data.get("last_report", {})) == TYPE_DICTIONARY else {}
	_run_completion_recorded = bool(data.get("run_completion_recorded", false))
	stash.clear()
	for entry in saved_stash:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id := str(entry.get("id", ""))
		if not _is_known_item_id(id):
			continue
		var pos := _json_to_pos(entry.get("pos", {}))
		var deployed := bool(entry.get("deployed", false)) and GameDB.type_for(id) != GameDB.TYPE_MATERIAL
		if pos.x < 0.0 or pos.y < 0.0:
			deployed = false
		stash.append({
			"id": id,
			"deployed": deployed,
			"pos": pos,
		})
	if stash.is_empty():
		return false
	shop.clear()
	for entry in saved_shop:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var id := str(entry.get("id", ""))
		if _is_known_item_id(id):
			shop.append({"id": id, "locked": bool(entry.get("locked", false))})
	if shop.is_empty():
		_roll_shop(true)
	selected.clear()
	return true


func _export_run_state() -> Dictionary:
	var saved_stash := []
	for item in stash:
		saved_stash.append({
			"id": str(item.get("id", "")),
			"deployed": bool(item.get("deployed", false)),
			"pos": _pos_to_json(item.get("pos", Vector2(-1.0, -1.0))),
		})
	var saved_shop := []
	for entry in shop:
		saved_shop.append({
			"id": str(entry.get("id", "")),
			"locked": bool(entry.get("locked", false)),
		})
	return {
		"schema_version": SAVE_SCHEMA_VERSION,
		"gold": gold,
		"lives": lives,
		"wins": wins,
		"target_wins": TARGET_WINS,
		"round_index": round_index,
		"total_score": total_score,
		"last_battle_score": last_battle_score,
		"run_state": run_state,
		"stash": saved_stash,
		"shop": saved_shop,
		"last_income": _last_income,
		"last_completed_round": _last_completed_round,
		"last_result_won": _last_result_won,
		"last_report": _last_report.duplicate(true),
		"run_completion_recorded": _run_completion_recorded,
	}


func _save_current_run() -> void:
	if not _autosave_enabled or not has_node("/root/SaveService"):
		return
	get_node("/root/SaveService").save_run(_export_run_state())


func _save_lineup_snapshot() -> void:
	if not has_node("/root/SnapshotService"):
		return
	get_node("/root/SnapshotService").save_latest_lineup(_deployed_entries(), {
		"wins": wins,
		"lives": lives,
		"round_index": round_index,
		"score": total_score,
		"run_state": run_state,
	})


func _record_run_completion() -> void:
	if _run_completion_recorded or run_state == RUN_PLAYING or not has_node("/root/SaveService"):
		return
	var progression: Dictionary = get_node("/root/SaveService").load_progression({
		"schema_version": SAVE_SCHEMA_VERSION,
		"runs_played": 0,
		"runs_won": 0,
		"runs_lost": 0,
		"best_score": 0,
		"best_wins": 0,
	})
	progression["runs_played"] = int(progression.get("runs_played", 0)) + 1
	if run_state == RUN_WON:
		progression["runs_won"] = int(progression.get("runs_won", 0)) + 1
	else:
		progression["runs_lost"] = int(progression.get("runs_lost", 0)) + 1
	progression["best_score"] = maxi(int(progression.get("best_score", 0)), total_score)
	progression["best_wins"] = maxi(int(progression.get("best_wins", 0)), wins)
	progression["last_score"] = total_score
	progression["last_wins"] = wins
	progression["last_run_state"] = run_state
	progression["last_completed_at"] = Time.get_unix_time_from_system()
	get_node("/root/SaveService").save_progression(progression)
	_run_completion_recorded = true


func _profile_display_text() -> String:
	var provider := str(_current_profile.get("provider", "local"))
	if provider == "steam":
		return "Steam"
	return "本地 Profile"


func _pos_to_json(pos) -> Dictionary:
	if pos is Vector2:
		return {"x": float(pos.x), "y": float(pos.y)}
	if typeof(pos) == TYPE_DICTIONARY:
		return {"x": float(pos.get("x", -1.0)), "y": float(pos.get("y", -1.0))}
	return {"x": -1.0, "y": -1.0}


func _json_to_pos(pos) -> Vector2:
	if pos is Vector2:
		return pos
	if typeof(pos) == TYPE_DICTIONARY:
		return Vector2(float(pos.get("x", -1.0)), float(pos.get("y", -1.0)))
	return Vector2(-1.0, -1.0)


func _is_known_item_id(id: String) -> bool:
	return GameDB.UNITS.has(id) or GameDB.BUILDINGS.has(id) or GameDB.MATERIALS.has(id)

func _cn(id: String) -> String:
	return str(CN_NAMES.get(id, GameDB.display_name(id)))

func _apply_ui_style() -> void:
	for panel in [top_bar, shop_panel, stash_panel, bottom_bar]:
		var style := StyleBoxFlat.new()
		style.bg_color = UI_PANEL_BG
		style.border_width_left = 2
		style.border_width_top = 2
		style.border_width_right = 2
		style.border_width_bottom = 2
		style.border_color = UI_PANEL_BORDER
		style.corner_radius_top_left = 6
		style.corner_radius_top_right = 6
		style.corner_radius_bottom_left = 6
		style.corner_radius_bottom_right = 6
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.content_margin_top = 10
		style.content_margin_bottom = 10
		panel.add_theme_stylebox_override("panel", style)
	status_label.modulate = Color(0.95, 0.98, 0.92)
	round_label.modulate = Color(0.80, 0.92, 0.82)
	intel_label.modulate = Color(1.0, 0.80, 0.78)
	hint_label.modulate = Color(0.95, 0.96, 0.80)
	var shop_title := get_node_or_null("PrepUI/ShopPanel/ShopContent/ShopTitle") as Label
	if shop_title:
		shop_title.text = "商店"
		shop_title.modulate = Color(0.96, 0.98, 0.90)
	var stash_title := get_node_or_null("PrepUI/StashPanel/StashContent/StashTitle") as Label
	if stash_title:
		stash_title.text = "阵容"
		stash_title.modulate = Color(0.96, 0.98, 0.90)
	reroll_button.text = "刷新 2 金"
	auto_button.text = "自动布阵"
	combine_button.text = "合成"
	sell_button.text = "卖出"
	_style_button(start_button, UI_GOLD)
	_style_button(reroll_button, UI_GREEN.darkened(0.15))
	_style_button(auto_button, Color(0.22, 0.47, 0.38))
	_style_button(combine_button, Color(0.24, 0.46, 0.68))
	_style_button(sell_button, Color(0.38, 0.32, 0.28))

func _style_button(button: Button, color: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.corner_radius_top_left = 5
	normal.corner_radius_top_right = 5
	normal.corner_radius_bottom_left = 5
	normal.corner_radius_bottom_right = 5
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	var hover := normal.duplicate()
	hover.bg_color = color.lightened(0.12)
	var pressed := normal.duplicate()
	pressed.bg_color = color.darkened(0.10)
	var disabled := normal.duplicate()
	disabled.bg_color = Color(0.18, 0.20, 0.18)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(0.62, 0.66, 0.60))

func _build_flow_overlay() -> void:
	_flow_overlay = CanvasLayer.new()
	_flow_overlay.layer = 30
	add_child(_flow_overlay)

	_flow_dim = ColorRect.new()
	_flow_dim.color = Color(0.02, 0.04, 0.035, 0.82)
	_flow_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flow_overlay.add_child(_flow_dim)

	_flow_panel = PanelContainer.new()
	_flow_panel.custom_minimum_size = Vector2(620, 360)
	_flow_panel.position = Vector2(330, 150)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.07, 0.12, 0.09, 0.98)
	panel_style.border_width_left = 3
	panel_style.border_width_top = 3
	panel_style.border_width_right = 3
	panel_style.border_width_bottom = 3
	panel_style.border_color = UI_GOLD
	panel_style.corner_radius_top_left = 6
	panel_style.corner_radius_top_right = 6
	panel_style.corner_radius_bottom_left = 6
	panel_style.corner_radius_bottom_right = 6
	panel_style.content_margin_left = 24
	panel_style.content_margin_right = 24
	panel_style.content_margin_top = 20
	panel_style.content_margin_bottom = 20
	_flow_panel.add_theme_stylebox_override("panel", panel_style)
	_flow_overlay.add_child(_flow_panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	_flow_panel.add_child(layout)

	_flow_title = Label.new()
	_flow_title.add_theme_font_size_override("font_size", 28)
	_flow_title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	_flow_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(_flow_title)

	_flow_body = RichTextLabel.new()
	_flow_body.custom_minimum_size = Vector2(560, 220)
	_flow_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_flow_body.bbcode_enabled = true
	_flow_body.fit_content = true
	_flow_body.scroll_active = false
	_flow_body.add_theme_font_size_override("normal_font_size", 16)
	_flow_body.add_theme_color_override("default_color", Color(0.92, 0.96, 0.86))
	layout.add_child(_flow_body)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	layout.add_child(buttons)

	_flow_secondary = Button.new()
	_flow_secondary.custom_minimum_size = Vector2(150, 42)
	_flow_secondary.pressed.connect(_on_flow_secondary_pressed)
	_style_button(_flow_secondary, Color(0.28, 0.34, 0.32))
	buttons.add_child(_flow_secondary)

	_flow_primary = Button.new()
	_flow_primary.custom_minimum_size = Vector2(180, 42)
	_flow_primary.pressed.connect(_on_flow_primary_pressed)
	_style_button(_flow_primary, UI_GOLD.darkened(0.05))
	buttons.add_child(_flow_primary)

	_flow_overlay.visible = false

func _show_flow(title: String, body: String, primary_text: String, primary_action: String, secondary_text := "", secondary_action := "") -> void:
	_flow_title.text = title
	_flow_body.text = body
	_flow_primary.text = primary_text
	_flow_primary_action = primary_action
	_flow_secondary.text = secondary_text
	_flow_secondary_action = secondary_action
	_flow_secondary.visible = secondary_text != ""
	_flow_overlay.visible = true

func _hide_flow() -> void:
	_flow_overlay.visible = false
	_flow_primary_action = ""
	_flow_secondary_action = ""

func _on_flow_primary_pressed() -> void:
	_handle_flow_action(_flow_primary_action)

func _on_flow_secondary_pressed() -> void:
	_handle_flow_action(_flow_secondary_action)

func _handle_flow_action(action: String) -> void:
	match action:
		FLOW_BEGIN_RUN:
			_begin_run_from_overlay()
		FLOW_CONFIRM_BATTLE:
			_launch_pending_battle()
		FLOW_CONTINUE_PREP:
			_hide_flow()
			prep_ui.visible = true
			_redraw_all()
		FLOW_SHOW_RUN_END:
			_show_run_end_overlay()
		FLOW_RESTART_RUN:
			_reset_run()
			_roll_shop(true)
			_autosave_enabled = true
			prep_ui.visible = true
			bottom_msg = "新的一局开始，准备迎战第 1 波。"
			_hide_flow()
			_redraw_all()
		_:
			_hide_flow()

func _show_start_overlay() -> void:
	var body := "[center]Tiny Warcamp Demo[/center]\n\n"
	body += "目标：在一局内取得 %d 场胜利。失败会扣除 1 点生命，生命归零则本局结束。\n" % TARGET_WINS
	body += "资源：金币、阵容、合成结果会在多场战斗之间保留。\n"
	body += "评分：每场按击破、存活、核心血量、建筑和速胜奖励计分，通关时再结算剩余生命与金币。"
	_show_flow("新一局", body, "开始整备", FLOW_BEGIN_RUN)

func _show_resume_overlay() -> void:
	var body := "已载入%s存档。\n\n" % _profile_display_text()
	body += "当前进度：第 %d 轮，胜场 %d/%d，生命 %d，金币 %d。\n" % [round_index, wins, TARGET_WINS, lives, gold]
	body += "累计得分：%d\n" % total_score
	body += "当前阵容：%s\n\n" % _entries_summary(_deployed_entries())
	body += "继续会从整备阶段恢复；重新开始会覆盖当前 autosave。"
	_show_flow("继续战役", body, "继续整备", FLOW_CONTINUE_PREP, "重新开始", FLOW_RESTART_RUN)

func _begin_run_from_overlay() -> void:
	_reset_run()
	_roll_shop(true)
	_autosave_enabled = true
	prep_ui.visible = true
	bottom_msg = "侦察敌情，调整阵型，然后开战。"
	_hide_flow()
	_redraw_all()

func _unhandled_input(event: InputEvent) -> void:
	if not prep_ui.visible or active_battle:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _is_in_deploy_area(event.position):
			_on_deploy_field_pressed(_screen_to_field_pos(event.position), event.position)

func _draw() -> void:
	if active_battle:
		return
	_draw_prep_battlefield()

func _process(_delta: float) -> void:
	if active_battle != null or not prep_ui.visible:
		return
	if not get_viewport().gui_is_dragging() and _field_preview_pos.x >= 0.0:
		_field_preview_pos = Vector2(-1.0, -1.0)
		queue_redraw()
	if selected.size() == 1 or _field_preview_pos.x >= 0.0:
		queue_redraw()

func _seed_starting_state() -> void:
	for id in ["warrior", "pawn", "archer", "tower"]:
		stash.append(_make_item(id))
	stash[0]["deployed"] = true
	stash[0]["pos"] = Vector2(0.40, 0.36)
	stash[1]["deployed"] = true
	stash[1]["pos"] = Vector2(0.40, 0.64)
	stash[2]["deployed"] = true
	stash[2]["pos"] = Vector2(0.20, 0.36)
	stash[3]["deployed"] = true
	stash[3]["pos"] = Vector2(0.12, 0.66)

func _make_item(id: String) -> Dictionary:
	return {"id": id, "deployed": false, "pos": Vector2(-1.0, -1.0)}

func _roll_shop(first_roll := false) -> void:
	var old_shop := shop
	shop = []
	if first_roll:
		for id in ["pawn", "warrior", "archer", "armor", "barracks"]:
			shop.append({"id": id, "locked": false})
		_enforce_shop_shape()
		return
	for entry in old_shop:
		if bool(entry.get("locked", false)):
			shop.append({"id": entry["id"], "locked": true})
	while shop.size() < 5:
		shop.append({"id": _random_shop_id(), "locked": false})
	_enforce_shop_shape()

func _random_shop_id() -> String:
	var pool := GameDB.shop_pool()
	var total := 0
	for id in pool:
		total += GameDB.shop_weight_for(id, wins)
	var roll := rng.randi_range(1, total)
	for id in pool:
		roll -= GameDB.shop_weight_for(id, wins)
		if roll <= 0:
			return id
	return pool[pool.size() - 1]

func _enforce_shop_shape() -> void:
	var material_count := 0
	var combat_count := 0
	for entry in shop:
		if GameDB.type_for(str(entry["id"])) == GameDB.TYPE_MATERIAL:
			material_count += 1
		else:
			combat_count += 1
	for i in shop.size():
		if material_count <= 2 and combat_count >= 2:
			return
		if material_count > 2 and GameDB.type_for(str(shop[i]["id"])) == GameDB.TYPE_MATERIAL and not bool(shop[i].get("locked", false)):
			shop[i]["id"] = ["pawn", "warrior", "archer", "tower", "barracks"][rng.randi_range(0, 4)]
			material_count -= 1
			combat_count += 1

func _reroll_shop() -> void:
	if run_state != RUN_PLAYING:
		bottom_msg = "请先开始新的一局。"
		_redraw_all()
		return
	if gold < 2:
		bottom_msg = "金币不足，无法刷新。"
		_redraw_all()
		return
	gold -= 2
	_roll_shop()
	bottom_msg = "商店已刷新。"
	_redraw_all()

func _buy_shop_slot(index: int) -> void:
	if run_state != RUN_PLAYING:
		bottom_msg = "请先开始新的一局。"
		_redraw_all()
		return
	if _bench_count() >= STASH_CAPACITY:
		bottom_msg = "暂存区已满，先卖出、合成或上场条目腾位置。"
		_redraw_all()
		return
	var id := str(shop[index]["id"])
	var cost := GameDB.cost_for(id)
	if gold < cost:
		bottom_msg = "金币不足。"
		_redraw_all()
		return
	gold -= cost
	stash.append(_make_item(id))
	selected.clear()
	selected.append(stash.size() - 1)
	shop[index] = {"id": _random_shop_id(), "locked": false}
	_enforce_shop_shape()
	if GameDB.type_for(id) == GameDB.TYPE_MATERIAL:
		bottom_msg = "买入 %s。素材需要和对应单位或建筑合成。" % _cn(id)
	else:
		bottom_msg = "买入 %s。选中后放到营地空位即可上场。" % _cn(id)
	_redraw_all()

func _toggle_shop_lock(index: int) -> void:
	shop[index]["locked"] = not bool(shop[index].get("locked", false))
	_redraw_all()

func _toggle_stash_selection(index: int) -> void:
	if selected.has(index):
		selected.erase(index)
	else:
		if selected.size() >= 2:
			selected.pop_front()
		selected.append(index)
	_redraw_all()

func _combine_selected() -> void:
	if run_state != RUN_PLAYING:
		bottom_msg = "请先开始新的一局。"
		_redraw_all()
		return
	if selected.size() != 2:
		bottom_msg = "选中两个阵容条目才能合成。"
		_redraw_all()
		return
	_combine_indices(selected[0], selected[1])

func _combine_indices(a: int, b: int) -> void:
	if a < 0 or b < 0 or a == b or a >= stash.size() or b >= stash.size():
		return
	var first: int = min(a, b)
	var second: int = max(a, b)
	var result := GameDB.find_recipe(stash[first]["id"], stash[second]["id"])
	if result == "":
		bottom_msg = "这两个条目没有可用配方。"
		_redraw_all()
		return
	var deployed := bool(stash[first]["deployed"])
	var pos: Vector2 = stash[first]["pos"]
	if not deployed and bool(stash[second]["deployed"]):
		deployed = true
		pos = stash[second]["pos"]
	stash.remove_at(second)
	stash.remove_at(first)
	var item := _make_item(result)
	item["deployed"] = deployed and GameDB.type_for(result) != GameDB.TYPE_MATERIAL
	item["pos"] = pos
	stash.append(item)
	var new_index := stash.size() - 1
	if bool(item["deployed"]) and not _can_place_item(result, pos, new_index):
		stash[new_index]["deployed"] = false
		stash[new_index]["pos"] = Vector2(-1.0, -1.0)
		bottom_msg = "合成出 %s，但场上空间不足，需要重新放置。" % _cn(result)
	else:
		bottom_msg = "合成出 %s。" % _cn(result)
	selected.clear()
	selected.append(stash.size() - 1)
	_redraw_all()

func _sell_selected() -> void:
	if run_state != RUN_PLAYING:
		bottom_msg = "请先开始新的一局。"
		_redraw_all()
		return
	if selected.is_empty():
		bottom_msg = "选中一个条目才能卖出。"
		_redraw_all()
		return
	selected.sort()
	selected.reverse()
	var total := 0
	for index in selected:
		total += int(floor(GameDB.cost_for(stash[index]["id"]) * 0.5))
		stash.remove_at(index)
	selected.clear()
	gold += total
	bottom_msg = "卖出获得 %d 金币。" % total
	_redraw_all()

func _auto_deploy() -> void:
	if run_state != RUN_PLAYING:
		bottom_msg = "请先开始新的一局。"
		_redraw_all()
		return
	var placed := 0
	for i in stash.size():
		var id := str(stash[i]["id"])
		if bool(stash[i]["deployed"]) or GameDB.type_for(id) == GameDB.TYPE_MATERIAL:
			continue
		if GameDB.type_for(id) == GameDB.TYPE_UNIT and _current_pop() + 1 > _pop_limit():
			continue
		var pos := _find_open_field_pos(id, i)
		if pos.x < 0.0:
			continue
		stash[i]["deployed"] = true
		stash[i]["pos"] = pos
		placed += 1
	selected.clear()
	bottom_msg = "自动布阵：上场 %d 个条目。" % placed
	_redraw_all()

func _find_open_field_pos(id: String, moving_index: int) -> Vector2:
	var candidates := [
		Vector2(0.18, 0.32), Vector2(0.18, 0.68),
		Vector2(0.34, 0.28), Vector2(0.34, 0.50), Vector2(0.34, 0.72),
		Vector2(0.52, 0.34), Vector2(0.52, 0.66),
		Vector2(0.68, 0.42), Vector2(0.68, 0.60),
		Vector2(0.82, 0.50),
	]
	if GameDB.type_for(id) == GameDB.TYPE_BUILDING:
		candidates = [
			Vector2(0.14, 0.30), Vector2(0.14, 0.70),
			Vector2(0.32, 0.26), Vector2(0.32, 0.74),
			Vector2(0.52, 0.50), Vector2(0.70, 0.36), Vector2(0.70, 0.64),
		]
	for candidate in candidates:
		if _can_place_item(id, candidate, moving_index):
			return candidate
	return Vector2(-1.0, -1.0)

func _on_deploy_field_pressed(field_pos: Vector2, screen_pos: Vector2) -> void:
	if run_state != RUN_PLAYING:
		bottom_msg = "请先开始新的一局。"
		_redraw_all()
		return
	var occupied := _item_at_point(screen_pos)
	if occupied >= 0 and (selected.is_empty() or selected.has(occupied)):
		if _bench_count() >= STASH_CAPACITY:
			bottom_msg = "暂存区已满，先卖出、合成或上场条目后才能撤下。"
			_redraw_all()
			return
		stash[occupied]["deployed"] = false
		stash[occupied]["pos"] = Vector2(-1.0, -1.0)
		bottom_msg = "撤下 %s。" % _cn(str(stash[occupied]["id"]))
		_redraw_all()
		return
	if occupied >= 0 and not selected.is_empty():
		bottom_msg = "那个位置被占用了，请点空地。"
		_redraw_all()
		return
	if selected.size() != 1:
		bottom_msg = "先在阵容里选中一个条目，再点营地空地放置。"
		_redraw_all()
		return
	var index := selected[0]
	var id := str(stash[index]["id"])
	if GameDB.type_for(id) == GameDB.TYPE_MATERIAL:
		bottom_msg = "素材不能上场，只能用于合成或卖出。"
		_redraw_all()
		return
	if GameDB.type_for(id) == GameDB.TYPE_UNIT and _current_pop() + 1 > _pop_limit():
		bottom_msg = "人口已达上限，建造民居可提升上限。"
		_redraw_all()
		return
	if not _can_place_item(id, field_pos, index):
		bottom_msg = _placement_failure_text("%s 放不下，空间不足。" % _cn(id))
		_redraw_all()
		return
	stash[index]["deployed"] = true
	stash[index]["pos"] = field_pos
	selected.clear()
	bottom_msg = "已部署 %s。" % _cn(id)
	_redraw_all()

func _item_at_point(screen_pos: Vector2) -> int:
	var best := -1
	var best_distance := INF
	for i in stash.size():
		if bool(stash[i]["deployed"]):
			var center := _field_pos_to_screen(stash[i]["pos"])
			var id := str(stash[i]["id"])
			var distance := screen_pos.distance_to(center)
			if _footprint_contains_point(id, center, screen_pos) and distance < best_distance:
				best = i
				best_distance = distance
	return best

func _can_place_item(id: String, field_pos: Vector2, moving_index: int) -> bool:
	_last_placement_error = ""
	var center := _field_pos_to_screen(field_pos)
	var bounds := _footprint_bounds(id, center)
	if bounds.position.x < deploy_rect.position.x or bounds.end.x > deploy_rect.end.x:
		_last_placement_error = "%s 超出部署区边界。" % _cn(id)
		return false
	if bounds.position.y < deploy_rect.position.y or bounds.end.y > deploy_rect.end.y:
		_last_placement_error = "%s 超出部署区边界。" % _cn(id)
		return false
	for i in stash.size():
		if i == moving_index or not bool(stash[i]["deployed"]):
			continue
		var other_id := str(stash[i]["id"])
		var other_center := _field_pos_to_screen(stash[i]["pos"])
		if _footprints_overlap(id, center, other_id, other_center):
			_last_placement_error = "%s 会和 %s 重叠。" % [_cn(id), _cn(other_id)]
			return false
	if GameDB.type_for(id) == GameDB.TYPE_BUILDING and not _deployment_path_is_open(id, center, moving_index):
		_last_placement_error = "%s 会封闭核心基地通往战场的道路。" % _cn(id)
		return false
	return true

func _placement_failure_text(default_text: String) -> String:
	return _last_placement_error if _last_placement_error != "" else default_text

func _placement_radius_for(id: String) -> float:
	var size := _footprint_size_screen(id)
	return maxf(size.x, size.y) * 0.5

func _footprint_size_screen(id: String) -> Vector2:
	var world_size := GameDB.footprint_size_for(id)
	return Vector2(
		world_size.x / BATTLE_VIEW_SIZE.x * MAP_RECT.size.x,
		world_size.y / BATTLE_VIEW_SIZE.y * MAP_RECT.size.y
	)

func _footprint_bounds(id: String, center: Vector2) -> Rect2:
	var size := _footprint_size_screen(id)
	return Rect2(center - size * 0.5, size)

func _footprint_contains_point(id: String, center: Vector2, point: Vector2) -> bool:
	var size := _footprint_size_screen(id)
	if GameDB.footprint_shape_for(id) == "circle":
		return center.distance_to(point) <= size.x * 0.5
	return _footprint_bounds(id, center).has_point(point)

func _footprints_overlap(id_a: String, center_a: Vector2, id_b: String, center_b: Vector2) -> bool:
	var padding := 4.0
	var shape_a := GameDB.footprint_shape_for(id_a)
	var shape_b := GameDB.footprint_shape_for(id_b)
	var size_a := _footprint_size_screen(id_a)
	var size_b := _footprint_size_screen(id_b)
	if shape_a == "circle" and shape_b == "circle":
		return center_a.distance_to(center_b) < size_a.x * 0.5 + size_b.x * 0.5 + padding
	if shape_a == "rect" and shape_b == "rect":
		return _footprint_bounds(id_a, center_a).grow(padding).intersects(_footprint_bounds(id_b, center_b), true)
	if shape_a == "circle":
		return _circle_rect_overlap(center_a, size_a.x * 0.5 + padding, _footprint_bounds(id_b, center_b))
	return _circle_rect_overlap(center_b, size_b.x * 0.5 + padding, _footprint_bounds(id_a, center_a))

func _circle_rect_overlap(circle_center: Vector2, radius: float, rect: Rect2) -> bool:
	var closest := Vector2(
		clampf(circle_center.x, rect.position.x, rect.end.x),
		clampf(circle_center.y, rect.position.y, rect.end.y)
	)
	return circle_center.distance_to(closest) <= radius

func _deployment_path_is_open(candidate_id := "", candidate_center := Vector2.ZERO, moving_index := -1) -> bool:
	var obstacles := _deployment_obstacle_rects(candidate_id, candidate_center, moving_index)
	var cols := maxi(2, int(ceil(deploy_rect.size.x / DEPLOY_NAV_SAMPLE)) + 1)
	var rows := maxi(2, int(ceil(deploy_rect.size.y / DEPLOY_NAV_SAMPLE)) + 1)
	var queue: Array[Vector2i] = []
	var visited := {}
	for row in range(rows):
		var cell := Vector2i(0, row)
		if _deploy_nav_cell_walkable(cell, cols, rows, obstacles):
			queue.append(cell)
			visited[cell] = true
	var head := 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if cell.x >= cols - 1:
			return true
		for dir in dirs:
			var next: Vector2i = cell + dir
			if next.x < 0 or next.y < 0 or next.x >= cols or next.y >= rows:
				continue
			if visited.has(next):
				continue
			if not _deploy_nav_cell_walkable(next, cols, rows, obstacles):
				continue
			visited[next] = true
			queue.append(next)
	return false

func _deployment_obstacle_rects(candidate_id: String, candidate_center: Vector2, moving_index: int) -> Array[Rect2]:
	var obstacles: Array[Rect2] = []
	for i in stash.size():
		if i == moving_index or not bool(stash[i]["deployed"]):
			continue
		var id := str(stash[i]["id"])
		if GameDB.type_for(id) != GameDB.TYPE_BUILDING:
			continue
		obstacles.append(_footprint_bounds(id, _field_pos_to_screen(stash[i]["pos"])).grow(DEPLOY_NAV_CLEARANCE))
	if candidate_id != "" and GameDB.type_for(candidate_id) == GameDB.TYPE_BUILDING:
		obstacles.append(_footprint_bounds(candidate_id, candidate_center).grow(DEPLOY_NAV_CLEARANCE))
	return obstacles

func _deploy_nav_cell_walkable(cell: Vector2i, cols: int, rows: int, obstacles: Array[Rect2]) -> bool:
	var pos := Vector2(
		lerpf(deploy_rect.position.x, deploy_rect.end.x, float(cell.x) / float(maxi(cols - 1, 1))),
		lerpf(deploy_rect.position.y, deploy_rect.end.y, float(cell.y) / float(maxi(rows - 1, 1)))
	)
	for obstacle in obstacles:
		if obstacle.has_point(pos):
			return false
	return true

func _current_pop() -> int:
	var pop := 0
	for item in stash:
		if bool(item["deployed"]) and GameDB.type_for(item["id"]) == GameDB.TYPE_UNIT:
			pop += 1
	return pop

func _bench_count() -> int:
	var count := 0
	for item in stash:
		if not bool(item["deployed"]):
			count += 1
	return count

func _pop_limit() -> int:
	var limit := BASE_POP
	for item in stash:
		if bool(item["deployed"]) and GameDB.type_for(item["id"]) == GameDB.TYPE_BUILDING:
			limit += int(GameDB.def_for(item["id"]).get("pop_bonus", 0))
	return limit

func _start_battle() -> void:
	if run_state != RUN_PLAYING:
		_show_run_end_overlay()
		return
	var player_entries := _deployed_entries()
	if player_entries.is_empty():
		bottom_msg = "至少部署一个单位或建筑才能开战。"
		_redraw_all()
		return
	_pending_player_entries = player_entries
	_pending_enemy_entries = _bot_entries_for_wins()
	_show_battle_briefing()

func _show_battle_briefing() -> void:
	var body := "即将进入：%s / 第 %d 轮\n\n" % [_enemy_wave_name(), round_index]
	body += "我方上阵：%s\n" % _entries_summary(_pending_player_entries)
	body += "敌方阵容：%s\n" % _entries_summary(_pending_enemy_entries)
	body += "战场情报：%s\n\n" % _enemy_scout_text()
	body += "胜利奖励：基础金币 + 胜场奖励 + 3 金，并获得更高战斗分。\n"
	body += "失败处理：扣 1 命，仍获得保底金币，阵容和资源保留。"
	_show_flow("战前情报", body, "确认出征", FLOW_CONFIRM_BATTLE, "返回整备", FLOW_CONTINUE_PREP)

func _launch_pending_battle() -> void:
	if _pending_player_entries.is_empty():
		_hide_flow()
		prep_ui.visible = true
		return
	_save_lineup_snapshot()
	_save_current_run()
	prep_ui.visible = false
	_hide_flow()
	active_battle = BattleScene.instantiate()
	bottom_msg = "第 %d 轮开战。资源和阵容会在战后保留。" % round_index
	active_battle.configure(_pending_player_entries, _pending_enemy_entries, Callable(self, "_on_battle_result"))
	battle_layer.add_child(active_battle)
	_pending_player_entries = []
	_pending_enemy_entries = []

func _on_battle_result(player_won: bool, _message: String, report := {}) -> void:
	await get_tree().create_timer(2.2).timeout
	if active_battle:
		active_battle.queue_free()
		active_battle = null
	_last_completed_round = round_index
	RunController.apply_battle_result(player_won, report)
	if run_state == RUN_WON:
		bottom_msg = "通关，达成 %d 胜，剩余生命 %d。最终得分 %d。" % [TARGET_WINS, lives, total_score]
	elif run_state == RUN_LOST:
		bottom_msg = "在第 %d 轮失败，本局结束。最终得分 %d。" % [_last_completed_round, total_score]
	elif player_won:
		bottom_msg = "胜利，本场 %d 分，获得 %d 金币。继续强化阵容迎战 %s。" % [last_battle_score, _last_income, _enemy_wave_name()]
	else:
		bottom_msg = "失败，本场 %d 分，保底获得 %d 金币。%s" % [last_battle_score, _last_income, _battle_advice_after_loss()]
	if run_state != RUN_PLAYING:
		_record_run_completion()
		_save_lineup_snapshot()
	if run_state == RUN_PLAYING:
		_roll_shop()
	prep_ui.visible = true
	_redraw_all()
	_show_battle_result_overlay()

func _show_battle_result_overlay() -> void:
	var title := "战斗胜利" if _last_result_won else "战斗失败"
	var report := _last_report
	var body := "第 %d 轮战报\n\n" % _last_completed_round
	body += "结果：%s\n" % str(report.get("message", ""))
	body += "本场得分：%d（累计 %d）\n" % [last_battle_score, total_score]
	body += "金币收入：+%d，目前金币 %d\n\n" % [_last_income, gold]
	body += "核心血量：我方 %d / 敌方 %d\n" % [int(report.get("blue_base_hp", 0)), int(report.get("red_base_hp", 0))]
	body += "击破数：我方 %d / 敌方 %d\n" % [int(report.get("blue_kills", 0)), int(report.get("red_kills", 0))]
	body += "存活：单位 %d，建筑 %d\n" % [int(report.get("blue_survivors", 0)), int(report.get("blue_buildings", 0))]
	body += "我方伤害 %d / 治疗 %d / 承伤 %d\n" % [int(report.get("blue_damage", 0)), int(report.get("blue_heal", 0)), int(report.get("red_damage", 0))]
	if not _last_result_won and str(report.get("loss_cause", "")) != "":
		body += "败因：%s\n" % str(report.get("loss_cause", ""))
	if int(report.get("time_bonus", 0)) > 0:
		body += "速胜奖励：%d 分\n" % int(report.get("time_bonus", 0))
	body += "\n%s" % _next_step_text()
	if run_state == RUN_PLAYING:
		_show_flow(title, body, "继续整备", FLOW_CONTINUE_PREP)
	else:
		_show_flow(title, body, "查看本局结算", FLOW_SHOW_RUN_END)

func _next_step_text() -> String:
	if run_state == RUN_WON:
		return "已达成通关条件，进入最终结算。"
	if run_state == RUN_LOST:
		return "生命归零，本局结束。"
	if _last_result_won:
		return "下一场敌军会升级，建议利用新金币补强前排、治疗或建筑。"
	return _battle_advice_after_loss()

func _show_run_end_overlay() -> void:
	var cleared := run_state == RUN_WON
	var title := "本局通关" if cleared else "本局结束"
	var body := "最终得分：%d  /  评级：%s\n\n" % [total_score, _score_grade(total_score, cleared)]
	body += "胜场：%d/%d\n" % [wins, TARGET_WINS]
	body += "剩余生命：%d\n" % lives
	body += "剩余金币：%d\n" % gold
	body += "已完成轮次：%d\n\n" % max(0, round_index - 1)
	body += "最终阵容：%s\n\n" % _entries_summary(_deployed_entries())
	if cleared:
		body += "通关奖励已经计入总分：剩余生命和金币越多，最终分越高。"
	else:
		body += "建议下局优先补足前排、治疗和建筑功能，避免阵容只堆单一输出。"
	_show_flow(title, body, "再来一局", FLOW_RESTART_RUN)

func _score_grade(score: int, cleared: bool) -> String:
	if not cleared:
		if score >= 4000:
			return "B"
		if score >= 2500:
			return "C"
		return "D"
	if score >= 7600:
		return "S"
	if score >= 6200:
		return "A"
	if score >= 5000:
		return "B"
	return "C"

func _reset_run() -> void:
	RunController.reset_run()
	_run_completion_recorded = false

func _income_for_round(player_won: bool) -> int:
	return Economy.income_for_round(round_index, wins, win_streak, player_won)

func _fallback_battle_score(player_won: bool) -> int:
	return 650 if player_won else 180

func _deployed_entries() -> Array:
	var entries := []
	for item in stash:
		if bool(item["deployed"]):
			entries.append({"id": item["id"], "pos": item["pos"]})
	return entries

func _entries_summary(entries: Array) -> String:
	if entries.is_empty():
		return "无"
	var counts := {}
	for entry in entries:
		var id := str(entry["id"])
		counts[id] = int(counts.get(id, 0)) + 1
	var parts := []
	for id in counts.keys():
		var count := int(counts[id])
		parts.append("%s x%d" % [_cn(str(id)), count])
	var text := ""
	for i in parts.size():
		if i > 0:
			text += "，"
		text += str(parts[i])
	return text

func _bot_entries_for_wins() -> Array:
	var wave := clampi(wins, 0, TARGET_WINS - 1)
	match wave:
		0:
			return [{"id": "pawn", "pos": Vector2(0.34, 0.38)}, {"id": "warrior", "pos": Vector2(0.34, 0.64)}, {"id": "archer", "pos": Vector2(0.16, 0.38)}]
		1:
			return [{"id": "warrior", "pos": Vector2(0.38, 0.32)}, {"id": "shield_guard", "pos": Vector2(0.42, 0.62)}, {"id": "archer", "pos": Vector2(0.16, 0.42)}, {"id": "barracks", "pos": Vector2(0.14, 0.72)}]
		2:
			return [{"id": "warrior", "pos": Vector2(0.36, 0.34)}, {"id": "lancer", "pos": Vector2(0.55, 0.74)}, {"id": "archer_ii", "pos": Vector2(0.15, 0.38)}, {"id": "tower", "pos": Vector2(0.14, 0.78)}]
		3:
			return [{"id": "warrior_ii", "pos": Vector2(0.36, 0.32)}, {"id": "sword_guard", "pos": Vector2(0.43, 0.62)}, {"id": "monk", "pos": Vector2(0.16, 0.62)}, {"id": "war_banner", "pos": Vector2(0.20, 0.38)}, {"id": "tower", "pos": Vector2(0.12, 0.80)}]
		4:
			return [{"id": "shield_guard", "pos": Vector2(0.36, 0.30)}, {"id": "heavy_cavalry", "pos": Vector2(0.58, 0.78)}, {"id": "marksman", "pos": Vector2(0.13, 0.36)}, {"id": "great_monastery", "pos": Vector2(0.16, 0.62)}, {"id": "arrow_tower", "pos": Vector2(0.15, 0.16)}]
		_:
			return [{"id": "warrior_ii", "pos": Vector2(0.36, 0.28)}, {"id": "shield_guard", "pos": Vector2(0.40, 0.58)}, {"id": "heavy_cavalry", "pos": Vector2(0.60, 0.78)}, {"id": "bishop", "pos": Vector2(0.14, 0.56)}, {"id": "marksman", "pos": Vector2(0.12, 0.32)}, {"id": "elite_barracks", "pos": Vector2(0.16, 0.78)}, {"id": "arrow_tower", "pos": Vector2(0.15, 0.14)}]

func _redraw_all() -> void:
	_redraw_status()
	_redraw_shop()
	_redraw_stash()
	_redraw_bottom()
	start_button.disabled = run_state == RUN_PLAYING and _deployed_entries().is_empty()
	if run_state == RUN_WON:
		start_button.text = "新的一局"
	elif run_state == RUN_LOST:
		start_button.text = "重开一局"
	else:
		start_button.text = "开战 ▶ %s" % _enemy_wave_name()
	reroll_button.disabled = run_state != RUN_PLAYING
	auto_button.disabled = run_state != RUN_PLAYING
	var can_combine := selected.size() == 2 and GameDB.find_recipe(stash[selected[0]]["id"], stash[selected[1]]["id"]) != ""
	combine_button.disabled = run_state != RUN_PLAYING or not can_combine
	sell_button.disabled = run_state != RUN_PLAYING or selected.is_empty()
	_save_current_run()
	queue_redraw()

func _redraw_status() -> void:
	status_label.text = "金 %d    命 %d    胜场 %d/%d    分 %d    人口 %d/%d    暂存 %d/%d" % [
		gold, lives, wins, TARGET_WINS, total_score, _current_pop(), _pop_limit(), _bench_count(), STASH_CAPACITY
	]
	var state_text := ""
	if run_state == RUN_WON:
		state_text = "（已通关）"
	elif run_state == RUN_LOST:
		state_text = "（已结束）"
	round_label.text = "第 %d 轮 %s" % [round_index, state_text]
	intel_label.text = "情报：%s" % _enemy_scout_text()

func _redraw_bottom() -> void:
	if bottom_msg != "":
		hint_label.text = bottom_msg
		bottom_msg = ""
		return
	hint_label.text = _guidance_text()

func _guidance_text() -> String:
	if run_state == RUN_WON:
		return "本局胜利结束，最终得分 %d。可以开启新的一局。" % total_score
	if run_state == RUN_LOST:
		return "本局失败结束，最终得分 %d。重开后会回到第 1 轮。" % total_score
	if _current_pop() < _pop_limit() and _has_undeployed_unit():
		return "人口还没满，把阵容里的士兵拖到营地空位上场。"
	if _has_ready_combo():
		return "阵容里有可合成组合，选中两个条目后点击合成。"
	if _has_idle_material():
		return "素材不能上场，需要和对应单位或建筑合成。"
	if _deployed_entries().is_empty():
		return "至少部署一个单位或建筑后才能开战。"
	return "阵型已就绪。检查前排、后排和建筑范围后开战。"
func _has_undeployed_unit() -> bool:
	for item in stash:
		if not bool(item["deployed"]) and GameDB.type_for(item["id"]) == GameDB.TYPE_UNIT:
			return true
	return false

func _has_idle_material() -> bool:
	for item in stash:
		if GameDB.type_for(item["id"]) == GameDB.TYPE_MATERIAL:
			return true
	return false

func _has_ready_combo() -> bool:
	for i in stash.size():
		for j in range(i + 1, stash.size()):
			if GameDB.find_recipe(stash[i]["id"], stash[j]["id"]) != "":
				return true
	return false

func _redraw_shop() -> void:
	for child in shop_box.get_children():
		child.queue_free()
	for i in shop.size():
		var id := str(shop[i]["id"])
		var note := _shop_recipe_note(id)
		var box := _make_shop_card(id, i, bool(shop[i].get("locked", false)), note, note.begins_with("可合成") or note.begins_with("买入可合成"))
		shop_box.add_child(box)

func _redraw_stash() -> void:
	for child in stash_box.get_children():
		child.queue_free()
	for i in stash.size():
		var id := str(stash[i]["id"])
		var note := _stash_recipe_note(i)
		var card := _make_item_card(id, true, false, selected.has(i), bool(stash[i]["deployed"]), note, note.begins_with("可合成") or note.begins_with("配对"), i)
		card.gui_input.connect(_on_stash_card_input.bind(i))
		stash_box.add_child(card)

func _on_stash_card_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_toggle_stash_selection(index)

func _make_item_card(id: String, in_stash: bool, locked := false, is_selected := false, deployed := false, recipe_note := "", can_combine := false, card_index := -1) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(280, 86)
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", _card_style(id, is_selected, can_combine, deployed))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(46, 46)
	icon.size = Vector2(46, 46)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = _texture_for_item(id, 0)
	row.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	info.add_child(top)

	var title := Label.new()
	title.text = _cn(id)
	title.add_theme_font_size_override("font_size", 15)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	top.add_child(title)

	var tag := Label.new()
	tag.text = _status_tag(id, deployed)
	tag.add_theme_font_size_override("font_size", 12)
	tag.modulate = _color_for_item(id, is_selected, can_combine)
	top.add_child(tag)

	var type_label := Label.new()
	type_label.text = _summary_for_item(id)
	type_label.add_theme_font_size_override("font_size", 12)
	type_label.modulate = Color(0.80, 0.86, 0.78)
	type_label.clip_text = true
	info.add_child(type_label)

	var bottom := Label.new()
	bottom.text = recipe_note if recipe_note != "" else ("已上场" if deployed else "待部署")
	bottom.add_theme_font_size_override("font_size", 12)
	bottom.modulate = Color(0.55, 1.0, 0.58) if can_combine else Color(1.0, 0.84, 0.35) if recipe_note != "" else Color(0.70, 0.90, 1.0)
	bottom.clip_text = true
	info.add_child(bottom)

	if card_index >= 0:
		card.set_drag_forwarding(_card_get_drag_data.bind(card_index), _card_can_drop.bind(card_index), _card_drop.bind(card_index))
	return card

func _make_shop_card(id: String, index: int, locked := false, recipe_note := "", can_combine := false) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(280, 118)
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _card_style(id, false, can_combine, false))

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	card.add_child(root)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	root.add_child(row)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(44, 44)
	icon.size = Vector2(44, 44)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = _texture_for_item(id, 0)
	row.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)

	var title := Label.new()
	title.text = "%s%s" % [_cn(id), "  锁定" if locked else ""]
	title.add_theme_font_size_override("font_size", 15)
	title.clip_text = true
	info.add_child(title)

	var type_label := Label.new()
	type_label.text = _summary_for_item(id)
	type_label.add_theme_font_size_override("font_size", 12)
	type_label.modulate = Color(0.80, 0.86, 0.78)
	type_label.clip_text = true
	info.add_child(type_label)

	var note := Label.new()
	note.text = recipe_note if recipe_note != "" else "费用 %d 金" % GameDB.cost_for(id)
	note.add_theme_font_size_override("font_size", 12)
	note.clip_text = true
	note.modulate = Color(0.55, 1.0, 0.58) if can_combine else UI_GOLD
	info.add_child(note)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	root.add_child(actions)

	var buy := Button.new()
	buy.text = "购买 %d" % GameDB.cost_for(id)
	buy.custom_minimum_size = Vector2(0, 28)
	buy.disabled = gold < GameDB.cost_for(id) or _bench_count() >= STASH_CAPACITY
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy.pressed.connect(_buy_shop_slot.bind(index))
	_style_button(buy, UI_GREEN.darkened(0.10))
	actions.add_child(buy)

	var lock := Button.new()
	lock.text = "解锁" if locked else "锁定"
	lock.custom_minimum_size = Vector2(70, 28)
	lock.pressed.connect(_toggle_shop_lock.bind(index))
	_style_button(lock, Color(0.30, 0.34, 0.36))
	actions.add_child(lock)
	return card

func _card_style(id: String, is_selected: bool, can_combine := false, deployed := false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.14, 0.12, 0.98) if deployed else Color(0.08, 0.11, 0.10, 0.98)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = _color_for_item(id, is_selected, can_combine)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

func _status_tag(id: String, deployed: bool) -> String:
	if GameDB.type_for(id) == GameDB.TYPE_MATERIAL:
		return "素材"
	return "上场" if deployed else "待命"

func _summary_for_item(id: String) -> String:
	var type := GameDB.type_for(id)
	var def := GameDB.def_for(id)
	if type == GameDB.TYPE_UNIT:
		if def.has("heal"):
			return "%s  血 %d  治疗 %d  射程 %d" % [_role_label_for(id), int(def.hp), int(def.heal), int(def.range)]
		return "%s  血 %d  攻 %d  射程 %d" % [_role_label_for(id), int(def.hp), int(def.damage), int(def.range)]
	if type == GameDB.TYPE_BUILDING:
		if def.has("pop_bonus"):
			return "民生  人口 +%d  血 %d" % [int(def.pop_bonus), int(def.hp)]
		if def.has("spawn"):
			return "兵营  生成 %s  血 %d" % [_cn(str(def.spawn)), int(def.hp)]
		if def.has("heal"):
			return "支援  治疗 %d  范围 %d" % [int(def.heal), int(def.range)]
		if def.has("buff_damage"):
			return "军旗  攻击 +%d  范围 %d" % [int(def.buff_damage), int(def.buff_radius)]
		return "防御  攻 %d  范围 %d" % [int(def.get("damage", 0)), int(def.get("range", 0))]
	return "素材  用于合成进阶"

func _role_label_for(id: String) -> String:
	if id == "shield_guard":
		return "坦克"
	if id == "sword_guard":
		return "决斗"
	if id == "marksman":
		return "狙击"
	if id == "heavy_cavalry":
		return "突袭"
	if id == "bishop":
		return "治疗"
	if id.contains("archer"):
		return "远程"
	if id.contains("lancer"):
		return "侧翼"
	if id.contains("monk"):
		return "治疗"
	if id.contains("warrior"):
		return "前排"
	return "士兵"
func _color_for_item(id: String, is_selected: bool, can_combine := false) -> Color:
	if is_selected:
		return Color(1.0, 0.9, 0.25)
	if can_combine:
		return Color(0.45, 1.0, 0.48)
	var type := GameDB.type_for(id)
	if type == GameDB.TYPE_UNIT:
		return Color(0.28, 0.68, 1.0)
	if type == GameDB.TYPE_BUILDING:
		return Color(0.78, 0.58, 0.28)
	return Color(0.65, 0.45, 0.95)

func _texture_for_item(id: String, team := 0) -> Texture2D:
	var type := GameDB.type_for(id)
	var def := GameDB.def_for(id)
	if type == GameDB.TYPE_MATERIAL:
		return load(str(def.get("icon", "")))
	var path := str(def.blue if team == 0 else def.red)
	var texture: Texture2D = load(path)
	if type == GameDB.TYPE_UNIT:
		return _first_frame_texture(texture)
	return texture

func _first_frame_texture(texture: Texture2D) -> Texture2D:
	if not texture:
		return null
	if texture.get_width() <= texture.get_height():
		return texture
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(Vector2.ZERO, Vector2(texture.get_height(), texture.get_height()))
	return atlas

func _shop_recipe_note(id: String) -> String:
	if selected.size() == 1:
		var selected_id := str(stash[selected[0]]["id"])
		var result := GameDB.find_recipe(selected_id, id)
		if result != "":
			return "可合成 → %s" % _cn(result)
	for recipe in GameDB.recipes_for(id):
		var partner := _partner_for_recipe(recipe, id)
		if _has_stash_item(partner):
			return "买入可合成 → %s" % _cn(str(recipe["result"]))
	return ""

func _stash_recipe_note(index: int) -> String:
	var id := str(stash[index]["id"])
	if selected.size() == 1 and selected[0] != index:
		var selected_id := str(stash[selected[0]]["id"])
		var result := GameDB.find_recipe(selected_id, id)
		if result != "":
			return "可合成 → %s" % _cn(result)
	if selected.has(index):
		var recipe := _first_recipe_for(id)
		if recipe.is_empty():
			return "已选中"
		return "配对 %s 可合成" % _cn(_partner_for_recipe(recipe, id))
	for recipe in GameDB.recipes_for(id):
		var partner := _partner_for_recipe(recipe, id)
		if _has_stash_item(partner, index):
			return "可合成 → %s" % _cn(str(recipe["result"]))
	return "已上场" if bool(stash[index]["deployed"]) else "待部署"
func _partner_for_recipe(recipe: Dictionary, id: String) -> String:
	return str(recipe["b"]) if str(recipe["a"]) == id else str(recipe["a"])

func _first_recipe_for(id: String) -> Dictionary:
	var recipes := GameDB.recipes_for(id)
	if recipes.is_empty():
		return {}
	return recipes[0]

func _has_stash_item(id: String, except_index := -1) -> bool:
	for i in stash.size():
		if i != except_index and str(stash[i]["id"]) == id:
			return true
	return false

func _make_drag_preview(id: String) -> Control:
	var wrap := Control.new()
	var tex := TextureRect.new()
	tex.texture = _texture_for_item(id, 0)
	tex.custom_minimum_size = Vector2(50, 50)
	tex.size = Vector2(50, 50)
	tex.position = Vector2(-25, -25)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.modulate = Color(1.0, 1.0, 1.0, 0.85)
	wrap.add_child(tex)
	return wrap

func _field_get_drag_data(at_position: Vector2):
	if run_state != RUN_PLAYING:
		return null
	var screen: Vector2 = field_zone.global_position + at_position
	var idx := _item_at_point(screen)
	if idx < 0:
		return null
	_drag_id = str(stash[idx]["id"])
	field_zone.set_drag_preview(_make_drag_preview(_drag_id))
	return {"source": "field", "index": idx, "id": _drag_id}

func _field_can_drop(at_position: Vector2, data) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var id := str(data.get("id", ""))
	if id == "" or GameDB.type_for(id) == GameDB.TYPE_MATERIAL:
		_field_preview_pos = Vector2(-1.0, -1.0)
		return false
	var fp := _screen_to_field_pos(field_zone.global_position + at_position)
	var moving_index := -1
	if str(data.get("source")) == "field":
		moving_index = int(data["index"])
	var ok := _can_place_item(id, fp, moving_index)
	if str(data.get("source")) == "stash" and GameDB.type_for(id) == GameDB.TYPE_UNIT and _current_pop() + 1 > _pop_limit():
		ok = false
	_drag_id = id
	_field_preview_pos = fp
	_field_preview_valid = ok
	queue_redraw()
	return ok

func _field_drop(at_position: Vector2, data) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	var idx := int(data["index"])
	if idx < 0 or idx >= stash.size():
		return
	var fp := _screen_to_field_pos(field_zone.global_position + at_position)
	if not _can_place_item(str(data.get("id", "")), fp, idx if str(data.get("source")) == "field" else -1):
		bottom_msg = _placement_failure_text("那里放不下，空间不足。")
	elif str(data.get("source")) == "field":
		stash[idx]["pos"] = fp
		bottom_msg = "移动了 %s。" % _cn(str(stash[idx]["id"]))
	else:
		stash[idx]["deployed"] = true
		stash[idx]["pos"] = fp
		bottom_msg = "部署了 %s。" % _cn(str(stash[idx]["id"]))
	_field_preview_pos = Vector2(-1.0, -1.0)
	selected.clear()
	_redraw_all()

func _stash_can_drop(_at_position: Vector2, data) -> bool:
	return typeof(data) == TYPE_DICTIONARY and str(data.get("source")) == "field" and _bench_count() < STASH_CAPACITY

func _stash_drop(_at_position: Vector2, data) -> void:
	if typeof(data) == TYPE_DICTIONARY:
		_withdraw_index(int(data["index"]))

func _sell_can_drop(_at_position: Vector2, data) -> bool:
	return run_state == RUN_PLAYING and typeof(data) == TYPE_DICTIONARY and data.has("index")

func _sell_drop(_at_position: Vector2, data) -> void:
	if typeof(data) == TYPE_DICTIONARY:
		_sell_index(int(data["index"]))

func _card_get_drag_data(at_position: Vector2, index: int):
	if run_state != RUN_PLAYING or index < 0 or index >= stash.size():
		return null
	var card := stash_box.get_child(index) as Control
	_drag_id = str(stash[index]["id"])
	if card:
		card.set_drag_preview(_make_drag_preview(_drag_id))
	return {"source": "stash", "index": index, "id": _drag_id}

func _card_can_drop(_at_position: Vector2, data, index: int) -> bool:
	if typeof(data) != TYPE_DICTIONARY or index < 0 or index >= stash.size():
		return false
	var src := str(data.get("source"))
	if src == "field":
		return _bench_count() < STASH_CAPACITY
	if src == "stash":
		var from := int(data["index"])
		if from == index:
			return false
		return GameDB.find_recipe(stash[from]["id"], stash[index]["id"]) != ""
	return false

func _card_drop(_at_position: Vector2, data, index: int) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	if str(data.get("source")) == "field":
		_withdraw_index(int(data["index"]))
	else:
		_combine_indices(int(data["index"]), index)

func _withdraw_index(idx: int) -> void:
	if idx < 0 or idx >= stash.size():
		return
	if _bench_count() >= STASH_CAPACITY:
		bottom_msg = "暂存区已满，先卖出、合成或上场条目后才能撤下。"
		_redraw_all()
		return
	stash[idx]["deployed"] = false
	stash[idx]["pos"] = Vector2(-1.0, -1.0)
	bottom_msg = "撤下了 %s。" % _cn(str(stash[idx]["id"]))
	selected.clear()
	_redraw_all()

func _sell_index(idx: int) -> void:
	if run_state != RUN_PLAYING or idx < 0 or idx >= stash.size():
		return
	var refund := int(floor(GameDB.cost_for(stash[idx]["id"]) * 0.5))
	var disp := _cn(str(stash[idx]["id"]))
	stash.remove_at(idx)
	gold += refund
	selected.clear()
	bottom_msg = "卖出 %s，返还 %d 金币。" % [disp, refund]
	_redraw_all()

func _draw_prep_battlefield() -> void:
	draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color(0.08, 0.18, 0.14))
	draw_rect(MAP_RECT.grow(10.0), Color(0.05, 0.09, 0.07, 0.72))
	var terrain_map := _terrain_texture()
	if terrain_map:
		draw_texture_rect(terrain_map, MAP_RECT, false)
	draw_rect(MAP_RECT, Color(0.05, 0.08, 0.06, 0.14))
	_draw_deploy_area()
	var castle_center := _battle_point_to_prep(Vector2(112, 384))
	_draw_static_texture("res://art/tiny_swords/buildings/blue/castle.png", Rect2(castle_center - Vector2(52, 52), Vector2(104, 104)))
	_draw_deployed_building_effects()
	for i in stash.size():
		if bool(stash[i]["deployed"]):
			_draw_deployed_item(i)
	_draw_selected_placement_preview()
	_draw_drag_field_preview()
	draw_rect(MAP_RECT, Color(0.72, 0.88, 0.60, 0.45), false, 3.0)
	draw_string(ThemeDB.fallback_font, MAP_RECT.position + Vector2(14, 26), "我方营地", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.82, 0.95, 1.0))
	draw_string(ThemeDB.fallback_font, Vector2(MAP_RECT.end.x - 124, MAP_RECT.position.y + 26), "敌军方向", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.86, 0.62))

func _draw_drag_field_preview() -> void:
	if _field_preview_pos.x < 0.0:
		return
	var center := _field_pos_to_screen(_field_preview_pos)
	var color := Color(0.35, 1.0, 0.45, 0.30) if _field_preview_valid else Color(1.0, 0.30, 0.24, 0.28)
	_draw_footprint(_drag_id, center, color, Color(color.r, color.g, color.b, 0.88), 3.0)

func _draw_deploy_area() -> void:
	draw_rect(deploy_rect, Color(0.08, 0.13, 0.10, 0.50))
	draw_rect(Rect2(deploy_rect.position, Vector2(deploy_rect.size.x * 0.34, deploy_rect.size.y)), Color(0.26, 0.48, 0.72, 0.08))
	draw_rect(Rect2(Vector2(deploy_rect.position.x + deploy_rect.size.x * 0.58, deploy_rect.position.y), Vector2(deploy_rect.size.x * 0.42, deploy_rect.size.y)), Color(0.88, 0.63, 0.26, 0.08))
	draw_line(Vector2(deploy_rect.position.x, deploy_rect.position.y + deploy_rect.size.y * 0.5), Vector2(deploy_rect.end.x, deploy_rect.position.y + deploy_rect.size.y * 0.5), Color(0.86, 0.95, 0.64, 0.22), 2.0)
	draw_line(Vector2(deploy_rect.position.x + deploy_rect.size.x * 0.58, deploy_rect.position.y), Vector2(deploy_rect.position.x + deploy_rect.size.x * 0.58, deploy_rect.end.y), Color(1.0, 0.84, 0.42, 0.28), 2.0)
	draw_rect(deploy_rect, Color(0.86, 0.95, 0.64, 0.45), false, 2.0)
	draw_string(ThemeDB.fallback_font, deploy_rect.position + Vector2(10, 22), "后排", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.78, 0.90, 1.0, 0.92))
	draw_string(ThemeDB.fallback_font, Vector2(deploy_rect.end.x - 70, deploy_rect.position.y + 22), "前排 →", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.92, 0.65, 0.95))

func _draw_deployed_item(index: int) -> void:
	var item := stash[index]
	var id := str(item["id"])
	var center := _field_pos_to_screen(item["pos"])
	var radius := _placement_radius_for(id)
	_draw_footprint(id, center + Vector2(0, 8), Color(0.02, 0.04, 0.03, 0.28), Color(0.0, 0.0, 0.0, 0.0), 0.0)
	if selected.has(index):
		_draw_footprint(id, center, Color(1.0, 0.85, 0.22, 0.14), Color(1.0, 0.88, 0.22), 3.0, 7.0)
	var texture: Texture2D = _texture_for_item(id, 0)
	if texture:
		var target_size := Vector2(36, 36) if GameDB.type_for(id) == GameDB.TYPE_UNIT else Vector2(48, 42)
		if id.contains("banner"):
			target_size = Vector2(34, 34)
		draw_texture_rect(texture, Rect2(center - target_size * 0.5, target_size), false)
	var label_pos := center + Vector2(-radius - 8.0, radius + 14.0)
	draw_rect(Rect2(label_pos + Vector2(-4, -14), Vector2(radius * 2.0 + 18.0, 18.0)), Color(0.04, 0.07, 0.05, 0.72))
	draw_string(ThemeDB.fallback_font, label_pos, _cn(id), HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0 + 10.0, 12, Color.WHITE)

func _draw_deployed_building_effects() -> void:
	for item in stash:
		if not bool(item["deployed"]):
			continue
		var id := str(item["id"])
		if GameDB.type_for(id) != GameDB.TYPE_BUILDING:
			continue
		var radius := _prep_effect_radius_for(id)
		if radius <= 0.0:
			continue
		var center := _field_pos_to_screen(item["pos"])
		var color := Color(0.35, 0.78, 1.0, 0.09)
		if id.contains("banner"):
			color = Color(1.0, 0.82, 0.25, 0.11)
		elif id.contains("monastery"):
			color = Color(0.55, 1.0, 0.65, 0.10)
		draw_circle(center, radius, color)
		draw_arc(center, radius, 0.0, TAU, 56, Color(color.r, color.g, color.b, 0.36), 2.0)

func _draw_selected_placement_preview() -> void:
	if selected.size() != 1:
		return
	var id := str(stash[selected[0]]["id"])
	if GameDB.type_for(id) == GameDB.TYPE_MATERIAL:
		return
	var mouse_pos := get_viewport().get_mouse_position()
	if not _is_in_deploy_area(mouse_pos):
		return
	var field_pos := _screen_to_field_pos(mouse_pos)
	var valid := _can_place_item(id, field_pos, selected[0])
	var color := Color(0.35, 1.0, 0.45, 0.28) if valid else Color(1.0, 0.28, 0.22, 0.26)
	var center := _field_pos_to_screen(field_pos)
	_draw_footprint(id, center, color, Color(color.r, color.g, color.b, 0.82), 2.0)

func _draw_footprint(id: String, center: Vector2, fill: Color, outline: Color, outline_width: float, grow := 0.0) -> void:
	if id == "":
		return
	var size := _footprint_size_screen(id) + Vector2(grow * 2.0, grow * 2.0)
	if GameDB.footprint_shape_for(id) == "circle":
		var radius := size.x * 0.5
		draw_circle(center, radius, fill)
		if outline_width > 0.0 and outline.a > 0.0:
			draw_arc(center, radius, 0.0, TAU, 56, outline, outline_width)
		return
	var rect := Rect2(center - size * 0.5, size)
	draw_rect(rect, fill)
	if outline_width > 0.0 and outline.a > 0.0:
		draw_rect(rect, outline, false, outline_width)

func _prep_effect_radius_for(id: String) -> float:
	var def := GameDB.def_for(id)
	if def.has("range"):
		return clampf(float(def["range"]) * 0.26, 30.0, 74.0)
	if def.has("buff_radius"):
		return clampf(float(def["buff_radius"]) * 0.26, 30.0, 70.0)
	return 0.0

func _draw_static_texture(path: String, rect: Rect2) -> void:
	var texture: Texture2D = load(path)
	if texture:
		draw_texture_rect(texture, rect, false)

func _terrain_texture() -> Texture2D:
	if _terrain_texture_cache:
		return _terrain_texture_cache
	var image := Image.new()
	var err := image.load(ProjectSettings.globalize_path(TERRAIN_MAP_PATH))
	if err == OK:
		_terrain_texture_cache = ImageTexture.create_from_image(image)
		return _terrain_texture_cache
	push_warning("Failed to load terrain map PNG: %s" % TERRAIN_MAP_PATH)
	return null

func _draw_prep_lane(from: Vector2, to: Vector2, width: float) -> void:
	draw_line(from + Vector2(0, 6), to + Vector2(0, 6), Color(0.04, 0.06, 0.04, 0.18), width + 8.0)
	draw_line(from, to, Color(0.26, 0.22, 0.16, 0.62), width)
	draw_line(from, to, Color(0.56, 0.46, 0.29, 0.42), maxf(width - 16.0, 4.0))
	draw_line(from, to, Color(0.80, 0.70, 0.44, 0.18), 2.0)

func _draw_prep_water_feature(area: Rect2) -> void:
	draw_rect(area.grow(7.0), Color(0.05, 0.13, 0.13, 0.30))
	_draw_tiled_texture("res://art/tiny_swords/terrain/tileset/water.png", area, Vector2(96, 48), Color(0.78, 0.96, 1.0, 0.80))
	draw_rect(area, Color(0.32, 0.70, 0.78, 0.18), false, 2.0)

func _draw_prep_base_pad(center: Vector2) -> void:
	var pad := Rect2(center - Vector2(80, 58), Vector2(160, 116))
	draw_rect(pad, Color(0.05, 0.07, 0.05, 0.26))
	draw_line(pad.position + Vector2(18, 88), pad.end - Vector2(18, 26), Color(0.56, 0.46, 0.28, 0.48), 22.0)
	draw_rect(pad, Color(0.20, 0.54, 0.78, 0.28), false, 2.0)

func _draw_tiled_texture(path: String, area: Rect2, tile_size: Vector2, modulate := Color.WHITE) -> void:
	var texture: Texture2D = load(path)
	if not texture:
		return
	var y := area.position.y
	while y < area.end.y:
		var x := area.position.x
		while x < area.end.x:
			draw_texture_rect(texture, Rect2(Vector2(x, y), tile_size), true, modulate)
			x += tile_size.x
		y += tile_size.y

func _field_pos_to_screen(field_pos: Vector2) -> Vector2:
	return deploy_rect.position + Vector2(field_pos.x * deploy_rect.size.x, field_pos.y * deploy_rect.size.y)

func _battle_point_to_prep(point: Vector2) -> Vector2:
	return MAP_RECT.position + Vector2(point.x / BATTLE_VIEW_SIZE.x * MAP_RECT.size.x, point.y / BATTLE_VIEW_SIZE.y * MAP_RECT.size.y)

func _battle_rect_to_prep(rect: Rect2) -> Rect2:
	var pos := _battle_point_to_prep(rect.position)
	var end := _battle_point_to_prep(rect.end)
	return Rect2(pos, end - pos)

func _screen_to_field_pos(screen_pos: Vector2) -> Vector2:
	var local := screen_pos - deploy_rect.position
	return Vector2(
		clampf(local.x / deploy_rect.size.x, 0.0, 1.0),
		clampf(local.y / deploy_rect.size.y, 0.0, 1.0)
	)

func _is_in_deploy_area(screen_pos: Vector2) -> bool:
	return deploy_rect.has_point(screen_pos)

func _battle_advice_after_loss() -> String:
	var cause := str(_last_report.get("loss_cause", ""))
	if cause != "":
		return cause
	if _current_pop() < _pop_limit():
		return "失败。还有空余人口没用，战前多上几个士兵。"
	if _count_deployed_type(GameDB.TYPE_UNIT) < 3:
		return "失败。士兵太少，光靠建筑守不住。"
	if _has_deployed("archer") and not _has_deployed("warrior"):
		return "失败。弓手前面需要战士或步兵挡线。"
	if _enemy_has("lancer"):
		return "失败。敌方枪骑威胁后排，注意保护侧翼。"
	return "失败。试着把前排前压，或合成更强单位。"

func _enemy_scout_text() -> String:
	var entries := _bot_entries_for_wins()
	var has_lancer := false
	var has_tower := false
	var has_healer := false
	var has_spawner := false
	var ranged := 0
	for entry in entries:
		var id := str(entry["id"])
		if id.contains("lancer"):
			has_lancer = true
		if id.contains("tower"):
			has_tower = true
		if id.contains("monk") or id == "bishop" or id.contains("monastery"):
			has_healer = true
		if id.contains("barracks"):
			has_spawner = true
		if id.contains("archer") or id.contains("marksman"):
			ranged += 1
	if has_lancer:
		return "敌方有侧翼突袭"
	if has_healer:
		return "敌方有治疗续航"
	if has_spawner:
		return "敌方会持续增援"
	if has_tower:
		return "敌方有建筑防线"
	if ranged >= 1:
		return "敌方远程较多"
	return "敌方以近战为主"

func _enemy_wave_name() -> String:
	return "第 %d 波" % clampi(wins + 1, 1, TARGET_WINS)

func _count_deployed_type(type: String) -> int:
	var count := 0
	for item in stash:
		if bool(item["deployed"]) and GameDB.type_for(item["id"]) == type:
			count += 1
	return count

func _has_deployed(id: String) -> bool:
	for item in stash:
		if bool(item["deployed"]) and str(item["id"]) == id:
			return true
	return false

func _enemy_has(fragment: String) -> bool:
	for entry in _bot_entries_for_wins():
		if str(entry["id"]).contains(fragment):
			return true
	return false
