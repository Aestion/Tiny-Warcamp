extends Node2D

const BattleScene := preload("res://scenes/battle/battle_scene.tscn")
const Economy = preload("res://scripts/run/economy.gd")
const CardHelpers = preload("res://scripts/ui/card_helpers.gd")
const ShopPanelUI = preload("res://scripts/ui/shop_panel_ui.gd")
const DeployGeometry = preload("res://scripts/ui/deploy_geometry.gd")
const StashPanelUI = preload("res://scripts/ui/stash_panel_ui.gd")
const DeployBoardUI = preload("res://scripts/ui/deploy_board_ui.gd")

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
const BLUE_BATTLE_DEPLOY_RECT := Rect2(Vector2(210, 164), Vector2(350, 380))
const UI_PANEL_BG := Color(0.07, 0.12, 0.09, 0.96)
const UI_PANEL_BORDER := Color(0.31, 0.50, 0.37, 0.95)
const UI_GOLD := Color(0.96, 0.69, 0.24)
const UI_BLUE := Color(0.24, 0.62, 0.95)
const UI_GREEN := Color(0.28, 0.72, 0.42)
const UI_RED := Color(0.92, 0.34, 0.30)

@onready var battle_layer: Node2D = $BattleLayer
@onready var _deploy_board: DeployBoardUI = $DeployBoard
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
var _shop_panel_ui
var _geometry
var _stash_panel_ui
var gold: int:
	get: return _run_controller().gold
	set(value): _run_controller().gold = value
var lives: int:
	get: return _run_controller().lives
	set(value): _run_controller().lives = value
var wins: int:
	get: return _run_controller().wins
	set(value): _run_controller().wins = value
var win_streak: int:
	get: return _run_controller().win_streak
	set(value): _run_controller().win_streak = value
var round_index: int:
	get: return _run_controller().round_index
	set(value): _run_controller().round_index = value
var total_score: int:
	get: return _run_controller().total_score
	set(value): _run_controller().total_score = value
var last_battle_score: int:
	get: return _run_controller().last_battle_score
	set(value): _run_controller().last_battle_score = value
var stash: Array[Dictionary]:
	get: return _run_controller().stash
	set(value): _run_controller().stash = value
var shop: Array[Dictionary]:
	get: return _run_controller().shop
	set(value): _run_controller().shop = value
var selected: Array[int]:
	get: return _run_controller().selected
	set(value): _run_controller().selected = value
var active_battle: Node
var deploy_rect := Rect2()
var bottom_msg := ""
var run_state: String:
	get: return _run_controller().run_state
	set(value): _run_controller().run_state = value
var _drag_id := ""
var _pending_player_entries: Array = []
var _pending_enemy_entries: Array = []
var _last_income: int:
	get: return _run_controller().last_income
	set(value): _run_controller().last_income = value
var _last_completed_round: int:
	get: return _run_controller().last_completed_round
	set(value): _run_controller().last_completed_round = value
var _last_result_won: bool:
	get: return _run_controller().last_result_won
	set(value): _run_controller().last_result_won = value
var _last_report: Dictionary:
	get: return _run_controller().last_report
	set(value): _run_controller().last_report = value
var _last_placement_error := ""
var _current_profile := {}
var _autosave_enabled := false
var _run_completion_recorded := false
var _active_slot_id := ""
var _slot_stats := {}
var _slot_select_overlay: CanvasLayer
var _slot_cards: Array = []
var _flow_overlay: CanvasLayer
var _flow_dim: ColorRect
var _flow_panel: PanelContainer
var _flow_title: Label
var _flow_body: RichTextLabel
var _flow_primary: Button
var _flow_secondary: Button
var _flow_primary_action := ""
var _flow_secondary_action := ""

func _run_controller():
	return get_node("/root/RunController")

func _ready() -> void:
	rng.randomize()
	_run_controller().state_changed.connect(_redraw_all)
	deploy_rect = DeployGeometry.battle_rect_to_prep(BLUE_BATTLE_DEPLOY_RECT)
	_geometry = DeployGeometry.new(deploy_rect, _run_controller())
	_deploy_board.configure(_run_controller(), _geometry, self)
	_deploy_board.setup()
	_initialize_account_services()
	_apply_ui_style()
	_build_flow_overlay()
	_build_slot_select_overlay()
	_shop_panel_ui = ShopPanelUI.new(shop_box, reroll_button, _run_controller())
	_shop_panel_ui.setup()
	_shop_panel_ui.status_message.connect(_on_shop_status)
	_stash_panel_ui = StashPanelUI.new(stash_box, stash_panel, sell_button, _run_controller(), _geometry, self)
	_stash_panel_ui.setup()
	_stash_panel_ui.status_message.connect(_on_shop_status)
	combine_button.pressed.connect(_stash_panel_ui._combine_selected)
	sell_button.pressed.connect(_stash_panel_ui._sell_selected)
	start_button.pressed.connect(_start_battle)
	prep_ui.visible = false
	_migrate_legacy_saves()
	_show_slot_select_overlay()


func _initialize_account_services() -> void:
	if has_node("/root/PlatformServices"):
		get_node("/root/PlatformServices").initialize()
	if has_node("/root/ProfileService"):
		_current_profile = get_node("/root/ProfileService").initialize()
	if has_node("/root/SaveService"):
		get_node("/root/SaveService").initialize(_current_profile)
	if has_node("/root/SnapshotService"):
		get_node("/root/SnapshotService").initialize()


func _select_slot(slot_id: String) -> void:
	_active_slot_id = slot_id
	var data := {}
	if has_node("/root/SaveService"):
		data = get_node("/root/SaveService").load_run_slot(slot_id, {})
	_slot_stats = _extract_slot_stats(data)
	_hide_slot_select_overlay()
	var loaded := (not data.is_empty()) and _apply_saved_run(data)
	if loaded and run_state == RUN_PLAYING:
		_autosave_enabled = true
		bottom_msg = "已读取 %s 存档。" % _profile_display_text()
		_redraw_all()
		_show_resume_overlay()
	else:
		_reset_run()
		_run_controller().roll_shop(true)
		_autosave_enabled = true
		prep_ui.visible = true
		bottom_msg = "侦察敌情，调整阵型，然后开战。"
		_redraw_all()
		_show_start_overlay()


# 一次性迁移：slot_1 不存在 + (autosave|progression 存在) → 合并写 slot_1
func _migrate_legacy_saves() -> void:
	if not has_node("/root/SaveService"):
		return
	var sv = get_node("/root/SaveService")
	if not sv.load_run_slot("1", {}).is_empty():
		return
	var autosave: Dictionary = sv.load_run({})
	var progression: Dictionary = sv.load_progression({})
	if autosave.is_empty() and progression.is_empty():
		return
	var data: Dictionary = autosave.duplicate(true) if not autosave.is_empty() else {"stash": [], "shop": []}
	for key in ["runs_played", "runs_won", "runs_lost", "best_score", "best_wins", "last_score", "last_wins", "last_run_state", "last_completed_at"]:
		if progression.has(key):
			data[key] = progression[key]
	sv.save_run_slot("1", data)


func _export_slot_state() -> Dictionary:
	var data := _export_run_state()
	data["runs_played"] = int(_slot_stats.get("runs_played", 0))
	data["runs_won"] = int(_slot_stats.get("runs_won", 0))
	data["runs_lost"] = int(_slot_stats.get("runs_lost", 0))
	data["best_score"] = int(_slot_stats.get("best_score", 0))
	data["best_wins"] = int(_slot_stats.get("best_wins", 0))
	data["last_score"] = int(_slot_stats.get("last_score", 0))
	data["last_wins"] = int(_slot_stats.get("last_wins", 0))
	data["last_run_state"] = str(_slot_stats.get("last_run_state", ""))
	data["last_completed_at"] = _slot_stats.get("last_completed_at", 0)
	return data


func _extract_slot_stats(data: Dictionary) -> Dictionary:
	return {
		"runs_played": int(data.get("runs_played", 0)),
		"runs_won": int(data.get("runs_won", 0)),
		"runs_lost": int(data.get("runs_lost", 0)),
		"best_score": int(data.get("best_score", 0)),
		"best_wins": int(data.get("best_wins", 0)),
		"last_score": int(data.get("last_score", 0)),
		"last_wins": int(data.get("last_wins", 0)),
		"last_run_state": str(data.get("last_run_state", "")),
		"last_completed_at": data.get("last_completed_at", 0),
	}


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
		_run_controller().roll_shop(true)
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
	if not _autosave_enabled or not has_node("/root/SaveService") or _active_slot_id == "":
		return
	get_node("/root/SaveService").save_run_slot(_active_slot_id, _export_slot_state())


func _save_lineup_snapshot() -> void:
	if not has_node("/root/SnapshotService"):
		return
	get_node("/root/SnapshotService").save_latest_lineup(_run_controller().deployed_entries(), {
		"wins": wins,
		"lives": lives,
		"round_index": round_index,
		"score": total_score,
		"run_state": run_state,
	})


func _record_run_completion() -> void:
	if _run_completion_recorded or run_state == RUN_PLAYING:
		return
	_slot_stats["runs_played"] = int(_slot_stats.get("runs_played", 0)) + 1
	if run_state == RUN_WON:
		_slot_stats["runs_won"] = int(_slot_stats.get("runs_won", 0)) + 1
	else:
		_slot_stats["runs_lost"] = int(_slot_stats.get("runs_lost", 0)) + 1
	_slot_stats["best_score"] = maxi(int(_slot_stats.get("best_score", 0)), total_score)
	_slot_stats["best_wins"] = maxi(int(_slot_stats.get("best_wins", 0)), wins)
	_slot_stats["last_score"] = total_score
	_slot_stats["last_wins"] = wins
	_slot_stats["last_run_state"] = run_state
	_slot_stats["last_completed_at"] = Time.get_unix_time_from_system()
	_run_completion_recorded = true
	_save_current_run()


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
	CardHelpers.style_button(start_button, UI_GOLD)
	CardHelpers.style_button(reroll_button, UI_GREEN.darkened(0.15))
	CardHelpers.style_button(auto_button, Color(0.22, 0.47, 0.38))
	CardHelpers.style_button(combine_button, Color(0.24, 0.46, 0.68))
	CardHelpers.style_button(sell_button, Color(0.38, 0.32, 0.28))

func _build_slot_select_overlay() -> void:
	_slot_select_overlay = CanvasLayer.new()
	_slot_select_overlay.layer = 30
	add_child(_slot_select_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.035, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_slot_select_overlay.add_child(dim)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 460)
	panel.position = Vector2(360, 130)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.12, 0.09, 0.98)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = UI_GOLD
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 18
	style.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", style)
	_slot_select_overlay.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	var title := Label.new()
	title.text = "选择存档"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	_slot_cards = []
	for i in 3:
		var card := Button.new()
		card.custom_minimum_size = Vector2(0, 84)
		card.text = "槽位 %d" % (i + 1)
		card.add_theme_font_size_override("font_size", 15)
		card.pressed.connect(_select_slot.bind(str(i + 1)))
		CardHelpers.style_button(card, Color(0.22, 0.34, 0.30))
		vbox.add_child(card)
		_slot_cards.append(card)
	_slot_select_overlay.visible = false


func _show_slot_select_overlay() -> void:
	for i in 3:
		var data := {}
		if has_node("/root/SaveService"):
			data = get_node("/root/SaveService").load_run_slot(str(i + 1), {})
		_slot_cards[i].text = _slot_card_text(i + 1, data)
	_slot_select_overlay.visible = true


func _hide_slot_select_overlay() -> void:
	_slot_select_overlay.visible = false


func _slot_card_text(slot_n: int, data: Dictionary) -> String:
	if data.is_empty():
		return "槽位 %d\n（空槽 — 开始新游戏）" % slot_n
	var runs_played := int(data.get("runs_played", 0))
	var state := str(data.get("run_state", ""))
	var status := "对局 %d 次" % runs_played
	if state == "playing":
		status += " · 进行中 第%d轮 胜%d 命%d" % [int(data.get("round_index", 1)), int(data.get("wins", 0)), int(data.get("lives", 0))]
	elif state == "won":
		status += " · 已通关"
	elif state == "lost":
		status += " · 已淘汰"
	status += " · 最高分 %d" % int(data.get("best_score", 0))
	return "槽位 %d\n%s" % [slot_n, status]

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
	CardHelpers.style_button(_flow_secondary, Color(0.28, 0.34, 0.32))
	buttons.add_child(_flow_secondary)

	_flow_primary = Button.new()
	_flow_primary.custom_minimum_size = Vector2(180, 42)
	_flow_primary.pressed.connect(_on_flow_primary_pressed)
	CardHelpers.style_button(_flow_primary, UI_GOLD.darkened(0.05))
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
			_run_controller().roll_shop(true)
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
	body += "当前阵容：%s\n\n" % _entries_summary(_run_controller().deployed_entries())
	body += "继续会从整备阶段恢复；重新开始会覆盖当前槽存档。"
	_show_flow("继续战役", body, "继续整备", FLOW_CONTINUE_PREP, "重新开始", FLOW_RESTART_RUN)

func _begin_run_from_overlay() -> void:
	_reset_run()
	_run_controller().roll_shop(true)
	_autosave_enabled = true
	prep_ui.visible = true
	bottom_msg = "侦察敌情，调整阵型，然后开战。"
	_hide_flow()
	_redraw_all()

func _start_battle() -> void:
	if run_state != RUN_PLAYING:
		_show_run_end_overlay()
		return
	var player_entries: Array = _run_controller().deployed_entries()
	if player_entries.is_empty():
		bottom_msg = "至少部署一个单位或建筑才能开战。"
		_redraw_all()
		return
	_pending_player_entries = player_entries
	_pending_enemy_entries = _run_controller().bot_entries_for_wins()
	_show_battle_briefing()

func _show_battle_briefing() -> void:
	var body := "即将进入：%s / 第 %d 轮\n\n" % [_run_controller().enemy_wave_name(), round_index]
	body += "我方上阵：%s\n" % _entries_summary(_pending_player_entries)
	body += "敌方阵容：%s\n" % _entries_summary(_pending_enemy_entries)
	body += "战场情报：%s\n\n" % _run_controller().enemy_scout_text()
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
	_run_controller().apply_battle_result(player_won, report)
	if run_state == RUN_WON:
		bottom_msg = "通关，达成 %d 胜，剩余生命 %d。最终得分 %d。" % [TARGET_WINS, lives, total_score]
	elif run_state == RUN_LOST:
		bottom_msg = "在第 %d 轮失败，本局结束。最终得分 %d。" % [_last_completed_round, total_score]
	elif player_won:
		bottom_msg = "胜利，本场 %d 分，获得 %d 金币。继续强化阵容迎战 %s。" % [last_battle_score, _last_income, _run_controller().enemy_wave_name()]
	else:
		bottom_msg = "失败，本场 %d 分，保底获得 %d 金币。%s" % [last_battle_score, _last_income, _battle_advice_after_loss()]
	if run_state != RUN_PLAYING:
		_record_run_completion()
		_save_lineup_snapshot()
	if run_state == RUN_PLAYING:
		_run_controller().roll_shop()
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
	body += "最终阵容：%s\n\n" % _entries_summary(_run_controller().deployed_entries())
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
	_run_controller().reset_run()
	_run_completion_recorded = false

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
		parts.append("%s x%d" % [CardHelpers.cn(str(id)), count])
	var text := ""
	for i in parts.size():
		if i > 0:
			text += "，"
		text += str(parts[i])
	return text

func _on_shop_status(msg: String) -> void:
	bottom_msg = msg
	_redraw_bottom()

func _redraw_all() -> void:
	_redraw_status()
	_redraw_bottom()
	start_button.disabled = run_state == RUN_PLAYING and _run_controller().deployed_entries().is_empty()
	if run_state == RUN_WON:
		start_button.text = "新的一局"
	elif run_state == RUN_LOST:
		start_button.text = "重开一局"
	else:
		start_button.text = "开战 ▶ %s" % _run_controller().enemy_wave_name()
	reroll_button.disabled = run_state != RUN_PLAYING
	auto_button.disabled = run_state != RUN_PLAYING
	var can_combine := selected.size() == 2 and GameDB.find_recipe(stash[selected[0]]["id"], stash[selected[1]]["id"]) != ""
	combine_button.disabled = run_state != RUN_PLAYING or not can_combine
	sell_button.disabled = run_state != RUN_PLAYING or selected.is_empty()
	_save_current_run()
	_deploy_board.queue_redraw()

func _redraw_status() -> void:
	status_label.text = "金 %d    命 %d    胜场 %d/%d    分 %d    人口 %d/%d    暂存 %d/%d" % [
		gold, lives, wins, TARGET_WINS, total_score, _run_controller().current_pop(), _run_controller().pop_limit(), _run_controller().bench_count(), STASH_CAPACITY
	]
	var state_text := ""
	if run_state == RUN_WON:
		state_text = "（已通关）"
	elif run_state == RUN_LOST:
		state_text = "（已结束）"
	round_label.text = "第 %d 轮 %s" % [round_index, state_text]
	intel_label.text = "情报：%s" % _run_controller().enemy_scout_text()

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
	if _run_controller().current_pop() < _run_controller().pop_limit() and _has_undeployed_unit():
		return "人口还没满，把阵容里的士兵拖到营地空位上场。"
	if _has_ready_combo():
		return "阵容里有可合成组合，选中两个条目后点击合成。"
	if _has_idle_material():
		return "素材不能上场，需要和对应单位或建筑合成。"
	if _run_controller().deployed_entries().is_empty():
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

func _field_pos_to_screen(field_pos: Vector2) -> Vector2:
	return _geometry.field_pos_to_screen(field_pos)

func _battle_advice_after_loss() -> String:
	var cause := str(_last_report.get("loss_cause", ""))
	if cause != "":
		return cause
	if _run_controller().current_pop() < _run_controller().pop_limit():
		return "失败。还有空余人口没用，战前多上几个士兵。"
	if _count_deployed_type(GameDB.TYPE_UNIT) < 3:
		return "失败。士兵太少，光靠建筑守不住。"
	if _has_deployed("archer") and not _has_deployed("warrior"):
		return "失败。弓手前面需要战士或步兵挡线。"
	if _enemy_has("lancer"):
		return "失败。敌方枪骑威胁后排，注意保护侧翼。"
	return "失败。试着把前排前压，或合成更强单位。"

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
	for entry in _run_controller().bot_entries_for_wins():
		if str(entry["id"]).contains(fragment):
			return true
	return false
