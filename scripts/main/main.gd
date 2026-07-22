extends Node2D
const L10n := preload("res://scripts/localization/l10n.gd")

const BattleScene := preload("res://scenes/battle/battle_scene.tscn")
const CardHelpers = preload("res://scripts/ui/card_helpers.gd")
const ShopPanelUI = preload("res://scripts/ui/shop_panel_ui.gd")
const DeployGeometry = preload("res://scripts/ui/deploy_geometry.gd")
const StashPanelUI = preload("res://scripts/ui/stash_panel_ui.gd")
const DeployBoardUI = preload("res://scripts/ui/deploy_board_ui.gd")
const BattlePreload = preload("res://scripts/battle/battle_preload.gd")
const TinyUITheme = preload("res://scripts/ui/tiny_ui_theme.gd")
const SupplyChoiceOverlayScene = preload("res://scripts/ui/supply_choice_overlay.gd")
const OpponentBrief = preload("res://scripts/prep/opponent_brief.gd")
const ScoutService = preload("res://scripts/prep/scout_service.gd")
const IntelScoutOverlayScene = preload("res://scripts/ui/intel_scout_overlay.gd")
const ReplayService = preload("res://scripts/replay/replay_service.gd")
const ReplaySceneResource = preload("res://scenes/replay/replay_scene.tscn")
const BattleReportPanelScene = preload("res://scripts/ui/battle_report_panel.gd")
const LocalTelemetry = preload("res://scripts/telemetry/local_telemetry.gd")
const MetaHubOverlayScene = preload("res://scripts/ui/meta_hub_overlay.gd")
const StartMenuOverlayScene = preload("res://scripts/ui/start_menu_overlay.gd")
const HomeHubOverlayScene = preload("res://scripts/ui/home_hub_overlay.gd")

const RUN_PLAYING := "playing"
const RUN_WON := "won"
const RUN_LOST := "lost"
const FLOW_BEGIN_RUN := "begin_run"
const FLOW_CONFIRM_BATTLE := "confirm_battle"
const FLOW_CONTINUE_PREP := "continue_prep"
const FLOW_SHOW_RUN_END := "show_run_end"
const FLOW_RESTART_RUN := "restart_run"
const FLOW_TUTORIAL := "tutorial"
const FLOW_TUTORIAL_NEXT := "tutorial_next"
const FLOW_TUTORIAL_COMPLETE := "tutorial_complete"
const FLOW_TUTORIAL_RETRY := "tutorial_retry"
const FLOW_TUTORIAL_BACK := "tutorial_back"
const FLOW_SWITCH_CAMPAIGN := "switch_campaign"
const FLOW_RETURN_HOME := "return_home"
const SAVE_SCHEMA_VERSION := 3
const BLUE_BATTLE_DEPLOY_RECT := Rect2(Vector2(150, 72), Vector2(560, 576))
const UI_PANEL_BG := Color(0.07, 0.12, 0.09, 0.96)
const UI_PANEL_BORDER := Color(0.31, 0.50, 0.37, 0.95)
const UI_GOLD := Color(0.96, 0.69, 0.24)
const UI_BLUE := Color(0.24, 0.62, 0.95)
const UI_GREEN := Color(0.28, 0.72, 0.42)
const UI_RED := Color(0.92, 0.34, 0.30)
const SLOT_COUNT := 3 # Legacy UI compatibility; the live frontend uses slot 1 only.
const DEFAULT_SLOT_ID := "1"
const CAMPAIGN_RANKED := "ranked"
const CAMPAIGN_STORY := "story"
const SLOT_BACKDROP := "res://art/tiny_swords/maps/prep_map_final.png"
const SLOT_CREST := "res://art/tiny_swords/buildings/blue/castle.png"

@onready var battle_layer: Node2D = $BattleLayer
@onready var _deploy_board: DeployBoardUI = $DeployBoard
@onready var prep_ui: CanvasLayer = $PrepUI
@onready var top_bar: PanelContainer = $PrepUI/TopBar
@onready var phase_label: Label = $PrepUI/TopBar/TopContent/PhaseLabel
@onready var gold_chip: PanelContainer = $PrepUI/TopBar/TopContent/GoldChip
@onready var morale_chip: PanelContainer = $PrepUI/TopBar/TopContent/LivesChip
@onready var wins_chip: PanelContainer = $PrepUI/TopBar/TopContent/WinsChip
@onready var pop_chip: PanelContainer = $PrepUI/TopBar/TopContent/PopChip
@onready var stash_chip: PanelContainer = $PrepUI/TopBar/TopContent/StashChip
@onready var gold_value: Label = $PrepUI/TopBar/TopContent/GoldChip/Value
@onready var morale_value: Label = $PrepUI/TopBar/TopContent/LivesChip/Value
@onready var wins_value: Label = $PrepUI/TopBar/TopContent/WinsChip/Value
@onready var pop_value: Label = $PrepUI/TopBar/TopContent/PopChip/Value
@onready var stash_value: Label = $PrepUI/TopBar/TopContent/StashChip/Value
@onready var shop_panel: PanelContainer = $PrepUI/ShopPanel
@onready var formation_panel: PanelContainer = $PrepUI/FormationPanel
@onready var formation_box: GridContainer = $PrepUI/FormationPanel/FormationContent/FormationScroll/FormationBox
@onready var formation_title: Label = $PrepUI/FormationPanel/FormationContent/FormationTitle
@onready var formation_hint: Label = $PrepUI/FormationPanel/FormationContent/FormationHint
@onready var stash_panel: PanelContainer = $PrepUI/StashPanel
@onready var camp_header: PanelContainer = $PrepUI/CampHeader
@onready var camp_title: Label = $PrepUI/CampHeader/CampHeaderContent/CampTitle
@onready var camp_hint: Label = $PrepUI/CampHeader/CampHeaderContent/CampHint
@onready var bottom_bar: PanelContainer = $PrepUI/BottomBar
@onready var status_label: Label = $PrepUI/TopBar/TopContent/StatusLabel
@onready var round_label: Label = $PrepUI/TopBar/TopContent/RoundLabel
@onready var intel_label: Label = $PrepUI/TopBar/TopContent/IntelLabel
@onready var shop_box: GridContainer = $PrepUI/ShopPanel/ShopContent/ShopScroll/ShopBox
@onready var stash_box: GridContainer = $PrepUI/StashPanel/StashContent/StashScroll/StashBox
@onready var stash_title: Label = $PrepUI/StashPanel/StashContent/StashInfo/StashTitle
@onready var stash_hint: Label = $PrepUI/StashPanel/StashContent/StashInfo/StashHint
@onready var reroll_button: Button = $PrepUI/ShopPanel/ShopContent/RerollButton
@onready var auto_button: Button = $PrepUI/StashPanel/StashContent/StashInfo/Actions/AutoButton
@onready var combine_button: Button = $PrepUI/StashPanel/StashContent/StashInfo/Actions/CombineButton
@onready var sell_button: Button = $PrepUI/StashPanel/StashContent/StashInfo/Actions/SellButton
@onready var withdraw_button: Button = $PrepUI/StashPanel/StashContent/StashInfo/Actions/WithdrawButton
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
var morale: int:
	get: return _run_controller().morale
	set(value): _run_controller().morale = value
var wins: int:
	get: return _run_controller().wins
	set(value): _run_controller().wins = value
var win_streak: int:
	get: return _run_controller().win_streak
	set(value): _run_controller().win_streak = value
var battle_index: int:
	get: return _run_controller().battle_index
	set(value): _run_controller().battle_index = value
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
var _last_completed_battle: int:
	get: return _run_controller().last_completed_battle
	set(value): _run_controller().last_completed_battle = value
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
var _loading_overlay: CanvasLayer
var _loading_label: Label
var _selected_mode := "standard"
var _mode_selector: OptionButton
var _challenge_menu: MenuButton
var _selected_challenge_modifiers: Array[String] = ["enemy_core_plus_20"]
var _selected_doctrine := "balanced"
var _doctrine_selector: OptionButton
var _tutorial_stage_index := 0
var _tutorial_battle_active := false
var _tutorial_prep_active := false
var _tutorial_session_active := false
var _tutorial_stage: Dictionary = {}
var _tutorial_restore_state: Dictionary = {}
var _tutorial_restore_autosave := false
var _supply_choice_overlay
var _intel_scout_overlay
var _intel_button: Button
var _battle_report_panel
var _replay_scene
var _reported_lineup_baseline: Array = []
var _reported_battle_context := {}
var _pending_adjustment_context := {}
var _run_telemetry_id := ""
var _run_active_seconds := 0.0
var _run_session_started_msec := 0
var _settings_button: Button
var _settings_overlay: CanvasLayer
var _settings_root: Control
var _settings_title: Label
var _settings_previous_time_scale := 1.0
var _meta_button: Button
var _meta_overlay
var _bottom_actions: HBoxContainer
var _home_button: Button
var _start_menu
var _home_hub
var _campaign_kind := CAMPAIGN_RANKED
var _pending_campaign_kind := ""
var _loaded_active_run := false

func _run_controller():
	return get_node("/root/RunController")

func _ready() -> void:
	TinyUITheme.install_global_font()
	rng.randomize()
	_run_controller().state_changed.connect(_redraw_all)
	deploy_rect = DeployGeometry.battle_rect_to_prep(BLUE_BATTLE_DEPLOY_RECT)
	_geometry = DeployGeometry.new(deploy_rect, _run_controller())
	_deploy_board.configure(_run_controller(), _geometry, self)
	_deploy_board.setup()
	_initialize_account_services()
	_apply_ui_style()
	round_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	intel_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
	_build_mode_selector()
	_build_doctrine_selector()
	_build_flow_overlay()
	_build_loading_overlay()
	_build_supply_choice_overlay()
	_build_intel_scout_overlay()
	_build_battle_report_panel()
	_build_settings_overlay()
	_build_meta_hub()
	_build_start_menu()
	_build_home_hub()
	_shop_panel_ui = ShopPanelUI.new(shop_box, reroll_button, _run_controller())
	_shop_panel_ui.setup()
	_shop_panel_ui.status_message.connect(_on_shop_status)
	_stash_panel_ui = StashPanelUI.new(stash_box, formation_box, stash_panel, formation_panel, sell_button, _run_controller(), _geometry, self)
	_stash_panel_ui.setup()
	_stash_panel_ui.status_message.connect(_on_shop_status)
	combine_button.pressed.connect(_stash_panel_ui._combine_selected)
	sell_button.pressed.connect(_stash_panel_ui._sell_selected)
	withdraw_button.pressed.connect(_stash_panel_ui._withdraw_selected)
	start_button.pressed.connect(_start_battle)
	if has_node("/root/MetaProgression"):
		get_node("/root/MetaProgression").changed.connect(_on_meta_progression_changed)
	prep_ui.visible = false
	_migrate_legacy_saves()
	# Keep the title screen side-effect free. The persisted campaign is mounted
	# only after the player chooses Start Game, so systems that open the title
	# (including the tutorial harness) retain their current runtime state.
	_active_slot_id = DEFAULT_SLOT_ID
	if has_node("/root/SaveService"):
		_slot_stats = _extract_slot_stats(get_node("/root/SaveService").load_run_slot(DEFAULT_SLOT_ID, {}))
	_show_start_menu()


func _initialize_account_services() -> void:
	if has_node("/root/PlatformServices"):
		get_node("/root/PlatformServices").initialize()
	if has_node("/root/ProfileService"):
		_current_profile = get_node("/root/ProfileService").initialize()
	if has_node("/root/SaveService"):
		var save_service = get_node("/root/SaveService")
		save_service.initialize(_current_profile)
		LocalTelemetry.configure(save_service.load_profile_settings({"local_telemetry_enabled": true}))
	if has_node("/root/SnapshotService"):
		get_node("/root/SnapshotService").initialize()
	if has_node("/root/SettingsService"):
		get_node("/root/SettingsService").initialize()
	if has_node("/root/GhostMatchService"):
		get_node("/root/GhostMatchService").flush_pending_uploads()


func _build_mode_selector() -> void:
	_mode_selector = OptionButton.new()
	_mode_selector.custom_minimum_size = Vector2(110, 34)
	_mode_selector.tooltip_text = L10n.text("runtime.scripts.main.main.0232.01")
	_mode_selector.focus_mode = Control.FOCUS_ALL
	_mode_selector.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var modes := [[L10n.text("runtime.scripts.main.main.0235.01"), "standard"], [L10n.text("runtime.scripts.main.main.0235.02"), "endless"], [L10n.text("runtime.scripts.main.main.0235.03"), "challenge"], [L10n.text("runtime.scripts.main.main.0235.04"), "daily"]]
	for mode in modes:
		_mode_selector.add_item(str(mode[0]))
		_mode_selector.set_item_metadata(_mode_selector.item_count - 1, str(mode[1]))
	_mode_selector.item_selected.connect(_on_mode_selected)
	$PrepUI/TopBar/TopContent.add_child(_mode_selector)
	TinyUITheme.apply_button(_mode_selector, "blue")
	_challenge_menu = MenuButton.new()
	_challenge_menu.custom_minimum_size = Vector2(132, 34)
	_challenge_menu.focus_mode = Control.FOCUS_ALL
	TinyUITheme.apply_button(_challenge_menu, "blue")
	$PrepUI/TopBar/TopContent.add_child(_challenge_menu)
	var popup := _challenge_menu.get_popup()
	var definitions: Array = get_node("/root/MetaProgression").content.get("challenge_modifiers", []) if has_node("/root/MetaProgression") else []
	for definition in definitions:
		var item_index := popup.item_count
		popup.add_check_item(str(definition.get("title", definition.get("id", ""))), item_index)
		popup.set_item_metadata(item_index, str(definition.get("id", "")))
	popup.id_pressed.connect(_on_challenge_modifier_pressed)
	_refresh_mode_selector()
	_update_challenge_menu()


func _refresh_mode_selector() -> void:
	if _mode_selector == null:
		return
	var meta = get_node_or_null("/root/MetaProgression")
	for index in _mode_selector.item_count:
		var mode_id := str(_mode_selector.get_item_metadata(index))
		_mode_selector.set_item_disabled(index, meta != null and not meta.is_mode_unlocked(mode_id))
	if meta != null and not meta.is_mode_unlocked(_selected_mode):
		_selected_mode = "standard"
	_mode_selector.select(_mode_index(_selected_mode))


func _build_doctrine_selector() -> void:
	_doctrine_selector = OptionButton.new()
	_doctrine_selector.custom_minimum_size = Vector2(170, 48)
	_doctrine_selector.tooltip_text = L10n.text("runtime.scripts.main.main.0248.01")
	_doctrine_selector.focus_mode = Control.FOCUS_ALL
	_doctrine_selector.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_refresh_doctrine_selector()
	_doctrine_selector.item_selected.connect(_on_doctrine_selected)
	TinyUITheme.apply_button(_doctrine_selector, "blue")
	$PrepUI/CampHeader/CampHeaderContent.add_child(_doctrine_selector)


func _refresh_doctrine_selector() -> void:
	if _doctrine_selector == null:
		return
	var unlocked: Array[String] = ["balanced"]
	if has_node("/root/MetaProgression"):
		unlocked = get_node("/root/MetaProgression").unlocked_doctrines()
	_doctrine_selector.clear()
	var ids := GameDB.doctrine_ids()
	ids.sort_custom(func(a: String, b: String):
		if a == "balanced": return true
		if b == "balanced": return false
		return a < b
	)
	for doctrine_id in ids:
		var definition := GameDB.doctrine_for(doctrine_id)
		var available := doctrine_id in unlocked
		var label := L10n.text("runtime.scripts.main.main.0273.01") % str(definition.get("name", doctrine_id))
		if not available:
			label += L10n.text("runtime.scripts.main.main.0275.01") % int(definition.get("unlock_medals", 0))
		_doctrine_selector.add_item(label)
		var index := _doctrine_selector.item_count - 1
		_doctrine_selector.set_item_metadata(index, doctrine_id)
		_doctrine_selector.set_item_disabled(index, not available)
	_doctrine_selector.select(_doctrine_index(_selected_doctrine))


func _doctrine_index(doctrine_id: String) -> int:
	if _doctrine_selector == null:
		return 0
	for i in _doctrine_selector.item_count:
		if str(_doctrine_selector.get_item_metadata(i)) == doctrine_id:
			return i
	return 0


func _on_doctrine_selected(index: int) -> void:
	_selected_doctrine = str(_doctrine_selector.get_item_metadata(index))
	var definition := GameDB.doctrine_for(_selected_doctrine)
	bottom_msg = "%s：%s" % [str(definition.get("name", L10n.text("runtime.scripts.main.main.0295.01"))), str(definition.get("description", ""))]
	_redraw_bottom()


func _mode_index(mode: String) -> int:
	for i in _mode_selector.item_count:
		if str(_mode_selector.get_item_metadata(i)) == mode:
			return i
	return 0


func _on_mode_selected(index: int) -> void:
	_selected_mode = str(_mode_selector.get_item_metadata(index))
	_update_challenge_menu()
	bottom_msg = L10n.text("runtime.scripts.main.main.0308.01") % _mode_selector.get_item_text(index)
	_redraw_bottom()


func _on_challenge_modifier_pressed(item_id: int) -> void:
	var popup := _challenge_menu.get_popup()
	var index := popup.get_item_index(item_id)
	if index < 0:
		return
	var modifier_id := str(popup.get_item_metadata(index))
	if modifier_id in _selected_challenge_modifiers:
		if _selected_challenge_modifiers.size() <= 1:
			bottom_msg = L10n.text("challenge.none")
			_redraw_bottom()
			return
		_selected_challenge_modifiers.erase(modifier_id)
	else:
		_selected_challenge_modifiers.append(modifier_id)
	_update_challenge_menu()


func _update_challenge_menu() -> void:
	if _challenge_menu == null:
		return
	var popup := _challenge_menu.get_popup()
	for index in popup.item_count:
		popup.set_item_checked(index, str(popup.get_item_metadata(index)) in _selected_challenge_modifiers)
	_challenge_menu.text = "%s %d/%d" % [L10n.text("challenge.configure"), _selected_challenge_modifiers.size(), popup.item_count]
	_challenge_menu.visible = _selected_mode == "challenge"


func _on_meta_progression_changed(_state: Dictionary) -> void:
	_refresh_mode_selector()
	_refresh_doctrine_selector()
	if _meta_overlay:
		_meta_overlay.refresh()
	if is_instance_valid(_home_hub) and _home_hub.visible:
		_refresh_home_hub()


func _select_slot(_slot_id: String, enter_run := true) -> void:
	# The frontend exposes one continuous commander profile. Keep the slot API for
	# old saves and QA callers, but always mount the canonical slot 1 document.
	_active_slot_id = DEFAULT_SLOT_ID
	var data := {}
	if has_node("/root/SaveService"):
		data = get_node("/root/SaveService").load_run_slot(DEFAULT_SLOT_ID, {})
	_slot_stats = _extract_slot_stats(data)
	var retired_legacy_run := bool(data.get("retired_legacy_run", false))
	_hide_slot_select_overlay()
	var loaded := (not data.is_empty()) and _apply_saved_run(data)
	_loaded_active_run = loaded and run_state == RUN_PLAYING
	if loaded and run_state == RUN_PLAYING:
		_selected_mode = str(_run_controller().run_mode)
		_mode_selector.select(_mode_index(_selected_mode))
		_mode_selector.disabled = true
		_selected_challenge_modifiers.clear()
		_selected_challenge_modifiers.append_array(_run_controller().challenge_modifiers)
		_challenge_menu.disabled = true
		_update_challenge_menu()
		_selected_doctrine = _run_controller().doctrine_id
		_refresh_doctrine_selector()
		_doctrine_selector.select(_doctrine_index(_selected_doctrine))
		_doctrine_selector.disabled = true
		_autosave_enabled = true
		bottom_msg = L10n.text("runtime.scripts.main.main.0330.01") % _profile_display_text()
		if enter_run:
			_hide_frontend_overlays()
			_resume_loaded_campaign()
			_show_resume_overlay()
		else:
			_pause_run_timer()
			prep_ui.visible = false
	else:
		_mode_selector.disabled = false
		_challenge_menu.disabled = false
		_doctrine_selector.disabled = false
		_autosave_enabled = true
		bottom_msg = L10n.text("runtime.scripts.main.main.0342.01") if retired_legacy_run else L10n.text("runtime.scripts.main.main.0342.02")
		if enter_run:
			_reset_run()
			_hide_frontend_overlays()
			_run_controller().roll_shop(true)
			_ensure_current_opponent_locked()
			prep_ui.visible = true
			_redraw_all()
			_show_start_overlay()
		else:
			prep_ui.visible = false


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
	if int(data.get("schema_version", 0)) != SAVE_SCHEMA_VERSION:
		return false
	if str(data.get("ruleset", "")) != str(GameDB.RULES.get("ruleset", "formal-v3.0")):
		return false
	if bool(data.get("retired_legacy_run", false)):
		return false
	var saved_stash = data.get("stash", [])
	var saved_shop = data.get("shop", [])
	if typeof(saved_stash) != TYPE_ARRAY or typeof(saved_shop) != TYPE_ARRAY:
		return false
	_campaign_kind = str(data.get("campaign_kind", CAMPAIGN_RANKED))
	if _campaign_kind not in [CAMPAIGN_RANKED, CAMPAIGN_STORY]:
		_campaign_kind = CAMPAIGN_RANKED
	gold = int(data.get("gold", _run_controller().starting_gold()))
	morale = int(data.get("morale", _run_controller().starting_morale()))
	wins = int(data.get("wins", 0))
	win_streak = maxi(0, int(data.get("win_streak", 0)))
	battle_index = maxi(1, int(data.get("battle_index", 1)))
	total_score = int(data.get("total_score", 0))
	last_battle_score = int(data.get("last_battle_score", 0))
	run_state = str(data.get("run_state", RUN_PLAYING))
	if not [RUN_PLAYING, RUN_WON, RUN_LOST].has(run_state):
		run_state = RUN_PLAYING
	_run_controller().run_mode = str(data.get("run_mode", _run_controller().MODE_STANDARD))
	_run_controller().run_seed = int(data.get("run_seed", 0))
	_run_controller().theater_id = str(data.get("theater_id", "greenfields"))
	_run_controller().pack_id = str(data.get("pack_id", "standard"))
	_run_controller().doctrine_id = str(data.get("doctrine_id", "balanced"))
	_run_controller().scout_tokens = clampi(int(data.get("scout_tokens", 0)), 0, 2)
	_run_controller().stash_bonus = clampi(int(data.get("stash_bonus", 0)), 0, 4)
	_run_controller().free_reroll_pending = bool(data.get("free_reroll_pending", false))
	_run_controller().current_opponent_snapshot_id = str(data.get("current_opponent_snapshot_id", ""))
	_run_controller().current_opponent_source = str(data.get("current_opponent_source", ""))
	_run_controller().current_opponent_entries.clear()
	for opponent_entry in data.get("current_opponent_entries", []):
		if typeof(opponent_entry) != TYPE_DICTIONARY:
			continue
		var opponent_id := str(opponent_entry.get("id", ""))
		if not GameDB.is_known_id(opponent_id):
			continue
		_run_controller().current_opponent_entries.append({
			"id": opponent_id,
			"pos": _json_to_pos(opponent_entry.get("pos", {})),
		})
	_run_controller().scouted_lanes.clear()
	for lane in data.get("scouted_lanes", []):
		if str(lane) in ScoutService.LANES:
			_run_controller().scouted_lanes.append(str(lane))
	_run_controller().pending_supply_win = int(data.get("pending_supply_win", 0))
	_run_controller().claimed_supply_wins.clear()
	for trigger in data.get("claimed_supply_wins", []):
		_run_controller().claimed_supply_wins.append(int(trigger))
	_run_controller().guaranteed_shop_type = str(data.get("guaranteed_shop_type", ""))
	_run_controller().recent_bot_snapshot_ids.clear()
	for snapshot_id in data.get("recent_bot_snapshot_ids", []):
		_run_controller().recent_bot_snapshot_ids.append(str(snapshot_id))
	_run_controller().recent_bot_tags.clear()
	for tag in data.get("recent_bot_tags", []):
		_run_controller().recent_bot_tags.append(str(tag))
	_run_controller().challenge_modifiers.clear()
	for modifier in data.get("challenge_modifiers", []):
		_run_controller().challenge_modifiers.append(str(modifier))
	_run_controller().reroll_used = bool(data.get("reroll_used", false))
	_last_income = int(data.get("last_income", 0))
	_last_completed_battle = int(data.get("last_completed_battle", 0))
	_last_result_won = bool(data.get("last_result_won", false))
	_last_report = data.get("last_report", {}) if typeof(data.get("last_report", {})) == TYPE_DICTIONARY else {}
	_run_completion_recorded = bool(data.get("run_completion_recorded", false))
	_run_telemetry_id = str(data.get("run_telemetry_id", ""))
	if _run_telemetry_id == "":
		_run_telemetry_id = _new_run_telemetry_id()
	_run_active_seconds = maxf(0.0, float(data.get("run_active_seconds", 0.0)))
	_run_session_started_msec = 0
	_reported_battle_context = data.get("reported_battle_context", {}).duplicate(true) if typeof(data.get("reported_battle_context", {})) == TYPE_DICTIONARY else {}
	_pending_adjustment_context = data.get("pending_adjustment_context", {}).duplicate(true) if typeof(data.get("pending_adjustment_context", {})) == TYPE_DICTIONARY else {}
	_reported_lineup_baseline.clear()
	for baseline_entry in data.get("reported_lineup_baseline", []):
		if typeof(baseline_entry) != TYPE_DICTIONARY:
			continue
		_reported_lineup_baseline.append({
			"id": str(baseline_entry.get("id", "")),
			"pos": _json_to_pos(baseline_entry.get("pos", {})),
		})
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
	var saved_opponent_entries := []
	for opponent_entry in _run_controller().current_opponent_entries:
		saved_opponent_entries.append({
			"id": str(opponent_entry.get("id", "")),
			"pos": _pos_to_json(opponent_entry.get("pos", Vector2.ZERO)),
		})
	var saved_reported_lineup := []
	for baseline_entry in _reported_lineup_baseline:
		if typeof(baseline_entry) != TYPE_DICTIONARY:
			continue
		saved_reported_lineup.append({
			"id": str(baseline_entry.get("id", "")),
			"pos": _pos_to_json(baseline_entry.get("pos", Vector2.ZERO)),
		})
	return {
		"schema_version": SAVE_SCHEMA_VERSION,
		"ruleset": str(GameDB.RULES.get("ruleset", "formal-v3.0")),
		"campaign_kind": _campaign_kind,
		"gold": gold,
		"morale": morale,
		"wins": wins,
		"win_streak": win_streak,
		"target_wins": _run_controller().target_wins(),
		"battle_index": battle_index,
		"total_score": total_score,
		"last_battle_score": last_battle_score,
		"run_state": run_state,
		"stash": saved_stash,
		"shop": saved_shop,
		"last_income": _last_income,
		"last_completed_battle": _last_completed_battle,
		"last_result_won": _last_result_won,
		"last_report": _last_report.duplicate(true),
		"run_completion_recorded": _run_completion_recorded,
		"run_telemetry_id": _run_telemetry_id,
		"run_active_seconds": _current_run_active_seconds(),
		"reported_lineup_baseline": saved_reported_lineup,
		"reported_battle_context": _reported_battle_context.duplicate(true),
		"pending_adjustment_context": _pending_adjustment_context.duplicate(true),
		"run_mode": _run_controller().run_mode,
		"run_seed": _run_controller().run_seed,
		"theater_id": _run_controller().theater_id,
		"pack_id": _run_controller().pack_id,
		"doctrine_id": _run_controller().doctrine_id,
		"scout_tokens": _run_controller().scout_tokens,
		"stash_bonus": _run_controller().stash_bonus,
		"free_reroll_pending": _run_controller().free_reroll_pending,
		"current_opponent_snapshot_id": _run_controller().current_opponent_snapshot_id,
		"current_opponent_entries": saved_opponent_entries,
		"current_opponent_source": _run_controller().current_opponent_source,
		"scouted_lanes": _run_controller().scouted_lanes.duplicate(),
		"pending_supply_win": _run_controller().pending_supply_win,
		"claimed_supply_wins": _run_controller().claimed_supply_wins.duplicate(),
		"guaranteed_shop_type": _run_controller().guaranteed_shop_type,
		"recent_bot_snapshot_ids": _run_controller().recent_bot_snapshot_ids.duplicate(),
		"recent_bot_tags": _run_controller().recent_bot_tags.duplicate(),
		"challenge_modifiers": _run_controller().challenge_modifiers.duplicate(),
		"reroll_used": _run_controller().reroll_used,
	}


func _save_current_run() -> void:
	if not _autosave_enabled or not has_node("/root/SaveService") or _active_slot_id == "":
		return
	get_node("/root/SaveService").save_run_slot(_active_slot_id, _export_slot_state())


func _save_lineup_snapshot() -> void:
	if not has_node("/root/SnapshotService"):
		return
	var metadata := {
		"campaign_kind": _campaign_kind,
		"wins": wins,
		"morale": morale,
		"battle_index": battle_index,
		"theater_id": _run_controller().theater_id,
		"pack_id": _run_controller().pack_id,
		"snapshot_role": "final_stronghold" if _run_controller().is_final_stronghold() else "standard",
		"doctrine_id": _run_controller().doctrine_id,
		"score": total_score,
		"run_state": run_state,
	}
	var snapshot_service = get_node("/root/SnapshotService")
	var latest: Dictionary = snapshot_service.save_latest_lineup(_run_controller().deployed_entries(), metadata)
	if _campaign_kind == CAMPAIGN_STORY:
		return
	if run_state == RUN_PLAYING:
		var queued: Dictionary = snapshot_service.enqueue_upload_snapshot(_run_controller().deployed_entries(), metadata)
		if has_node("/root/GhostMatchService"):
			get_node("/root/GhostMatchService").submit_snapshot(queued)
	else:
		snapshot_service.publish_ghost_snapshot(_run_controller().deployed_entries(), metadata)
		if has_node("/root/GhostMatchService"):
			get_node("/root/GhostMatchService").submit_snapshot(latest)


func _record_run_completion() -> void:
	if _run_completion_recorded or run_state == RUN_PLAYING:
		return
	_pause_run_timer()
	_loaded_active_run = false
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
	LocalTelemetry.record("run_completed", {
		"run_id": _run_telemetry_id,
		"run_mode": _run_controller().run_mode,
		"campaign_kind": _campaign_kind,
		"theater_id": _run_controller().theater_id,
		"pack_id": _run_controller().pack_id,
		"result": run_state,
		"active_seconds": roundi(_run_active_seconds),
		"battles": _last_completed_battle,
		"wins": wins,
		"score": total_score,
	})
	if has_node("/root/MetaProgression"):
		var recipes_completed := 0
		for item in stash:
			var item_id := str(item.get("id", ""))
			if item_id.ends_with("_ii") or item_id in ["shield_guard", "sword_guard", "marksman", "heavy_cavalry", "bishop", "axeman", "heavy_guard", "field_medic", "reaper_lancer", "war_monk", "cannon_tower", "assault_barracks", "holy_banner", "shield_monastery", "house_ii", "house_iii"]:
				recipes_completed += 1
		var unlocked: Array[String] = get_node("/root/MetaProgression").record_run_result({
			"won": run_state == RUN_WON,
			"run_mode": _run_controller().run_mode,
			"campaign_kind": _campaign_kind,
			"wins": wins,
			"morale": morale,
			"score": total_score,
			"recipes": recipes_completed,
			"endless_wins": wins if _run_controller().is_endless() else 0,
			"theater_id": _run_controller().theater_id,
			"doctrine_id": _run_controller().doctrine_id,
			"challenge_modifiers": _run_controller().challenge_modifiers.duplicate(),
			"daily_id": _run_controller().daily_id() if _run_controller().run_mode == _run_controller().MODE_DAILY else "",
		})
		if not unlocked.is_empty():
			bottom_msg = L10n.text("runtime.scripts.main.main.0611.01") % "、".join(unlocked)
	_save_current_run()


func _profile_display_text() -> String:
	var provider := str(_current_profile.get("provider", "local"))
	if provider == "steam":
		return "Steam"
	return L10n.text("runtime.scripts.main.main.0619.01")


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
	for panel in [top_bar, shop_panel, stash_panel, camp_header, bottom_bar]:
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
	TinyUITheme.apply_panel(shop_panel, false, Color(0.68, 0.82, 0.70, 0.78))
	TinyUITheme.apply_panel(formation_panel, false, Color(0.68, 0.82, 0.70, 0.78))
	TinyUITheme.apply_panel(stash_panel, false, Color(0.68, 0.82, 0.70, 0.78))
	TinyUITheme.apply_panel(camp_header, true, Color(0.60, 0.76, 0.64, 0.88))
	_style_prep_chip(gold_chip, UI_GOLD)
	_style_prep_chip(morale_chip, UI_RED)
	_style_prep_chip(wins_chip, UI_GOLD)
	_style_prep_chip(pop_chip, UI_BLUE)
	_style_prep_chip(stash_chip, Color(0.70, 0.52, 0.94))
	phase_label.text = L10n.text("runtime.scripts.main.main.0668.01")
	phase_label.modulate = Color(0.96, 0.98, 0.90)
	status_label.modulate = Color(0.95, 0.98, 0.92)
	round_label.modulate = Color(0.80, 0.92, 0.82)
	intel_label.modulate = Color(1.0, 0.80, 0.78)
	hint_label.modulate = Color(0.95, 0.96, 0.80)
	var shop_title := get_node_or_null("PrepUI/ShopPanel/ShopContent/ShopTitle") as Label
	if shop_title:
		shop_title.text = L10n.text("runtime.scripts.main.main.0676.01")
		shop_title.modulate = Color(0.96, 0.98, 0.90)
	var stash_title := get_node_or_null("PrepUI/StashPanel/StashContent/StashInfo/StashTitle") as Label
	if stash_title:
		stash_title.text = L10n.text("runtime.scripts.main.main.0680.01") % _run_controller().stash_capacity()
		stash_title.modulate = Color(0.96, 0.98, 0.90)
	formation_title.text = L10n.text("runtime.scripts.main.main.0682.01")
	formation_title.modulate = Color(0.96, 0.98, 0.90)
	formation_hint.text = L10n.text("runtime.scripts.main.main.0684.01")
	formation_hint.modulate = Color(0.70, 0.86, 0.76)
	stash_hint.text = L10n.text("runtime.scripts.main.main.0686.01")
	stash_hint.modulate = Color(0.70, 0.86, 0.76)
	camp_title.text = L10n.text("runtime.scripts.main.main.0688.01")
	camp_title.modulate = Color(0.92, 0.98, 0.88)
	camp_hint.text = L10n.text("runtime.scripts.main.main.0690.01")
	camp_hint.modulate = Color(0.72, 0.86, 0.78)
	reroll_button.text = L10n.text("runtime.scripts.main.main.0692.01")
	auto_button.text = L10n.text("runtime.scripts.main.main.0693.01")
	combine_button.text = L10n.text("runtime.scripts.main.main.0694.01")
	sell_button.text = L10n.text("runtime.scripts.main.main.0695.01")
	withdraw_button.text = L10n.text("runtime.scripts.main.main.0696.01")
	start_button.text = L10n.text("runtime.scripts.main.main.0697.01")
	TinyUITheme.apply_button(start_button, "blue")
	TinyUITheme.apply_button(reroll_button, "blue")
	TinyUITheme.apply_compact_button(auto_button, "blue")
	TinyUITheme.apply_compact_button(combine_button, "blue")
	TinyUITheme.apply_compact_button(sell_button, "red")
	TinyUITheme.apply_compact_button(withdraw_button, "blue")
	for action_button in [auto_button, combine_button, sell_button, withdraw_button]:
		action_button.add_theme_font_size_override("font_size", 13)


func _style_prep_chip(chip: PanelContainer, accent: Color) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22, 0.96)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(accent, 0.70)
	style.corner_radius_top_left = 5
	style.corner_radius_top_right = 5
	style.corner_radius_bottom_left = 5
	style.corner_radius_bottom_right = 5
	style.content_margin_left = 7
	style.content_margin_right = 7
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	chip.add_theme_stylebox_override("panel", style)
	var value := chip.get_node("Value") as Label
	value.add_theme_color_override("font_color", accent.lightened(0.22))

func _build_slot_select_overlay() -> void:
	_slot_select_overlay = CanvasLayer.new()
	_slot_select_overlay.layer = 30
	add_child(_slot_select_overlay)
	var backdrop := TextureRect.new()
	backdrop.texture = load(SLOT_BACKDROP)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.modulate = Color(0.45, 0.62, 0.47, 0.48)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_slot_select_overlay.add_child(backdrop)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.035, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slot_select_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_slot_select_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1160, 650)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.095, 0.075, 0.98)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = UI_GOLD
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 22
	style.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)
	var heading := HBoxContainer.new()
	heading.custom_minimum_size = Vector2(0, 62)
	heading.add_theme_constant_override("separation", 14)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(heading)
	var crest := TextureRect.new()
	crest.texture = load(SLOT_CREST)
	crest.custom_minimum_size = Vector2(72, 58)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(crest)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(title_box)
	var title := Label.new()
	title.text = L10n.text("runtime.scripts.main.main.0791.01")
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	title_box.add_child(title)
	var subtitle := Label.new()
	subtitle.text = L10n.text("runtime.scripts.main.main.0796.01")
	subtitle.add_theme_font_size_override("font_size", 15)
	subtitle.add_theme_color_override("font_color", Color(0.72, 0.84, 0.75))
	title_box.add_child(subtitle)
	var profile_label := Label.new()
	profile_label.text = _profile_display_text()
	profile_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	profile_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	profile_label.add_theme_font_size_override("font_size", 14)
	profile_label.add_theme_color_override("font_color", Color(0.68, 0.80, 0.72))
	profile_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_child(profile_label)
	var divider := HSeparator.new()
	divider.modulate = Color(0.45, 0.66, 0.49, 0.72)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(divider)
	var grid := GridContainer.new()
	grid.columns = SLOT_COUNT
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 0)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(grid)
	_slot_cards = []
	for i in SLOT_COUNT:
		var card := Button.new()
		card.custom_minimum_size = Vector2(350, 410)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.focus_mode = Control.FOCUS_ALL
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.text = ""
		card.pressed.connect(_select_slot.bind(str(i + 1)))
		_style_slot_card(card, Color(0.22, 0.38, 0.28))
		grid.add_child(card)
		_slot_cards.append(card)
	var footer := Label.new()
	footer.text = L10n.text("runtime.scripts.main.main.0834.01")
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 14)
	footer.add_theme_color_override("font_color", Color(0.62, 0.74, 0.65))
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(footer)
	_slot_select_overlay.visible = false


func _show_slot_select_overlay() -> void:
	if not is_instance_valid(_slot_select_overlay):
		return
	for i in SLOT_COUNT:
		var data := {}
		if has_node("/root/SaveService"):
			data = get_node("/root/SaveService").load_run_slot(str(i + 1), {})
		_populate_slot_card(_slot_cards[i], i + 1, data)
	_slot_select_overlay.visible = true
	if not _slot_cards.is_empty():
		_slot_cards[0].grab_focus()


func _hide_slot_select_overlay() -> void:
	if is_instance_valid(_slot_select_overlay):
		_slot_select_overlay.visible = false


func _slot_card_text(slot_n: int, data: Dictionary) -> String:
	if data.is_empty():
		return L10n.text("runtime.scripts.main.main.0860.01") % slot_n
	var runs_played := int(data.get("runs_played", 0))
	var state := str(data.get("run_state", ""))
	var status := L10n.text("runtime.scripts.main.main.0863.01") % runs_played
	if state == "playing":
		status += L10n.text("runtime.scripts.main.main.0865.01") % [int(data.get("battle_index", 1)), int(data.get("wins", 0)), int(data.get("morale", 0))]
	elif state == "won":
		status += L10n.text("runtime.scripts.main.main.0867.01")
	elif state == "lost":
		status += L10n.text("runtime.scripts.main.main.0869.01")
	elif state == "retired":
		status += L10n.text("runtime.scripts.main.main.0871.01")
	status += L10n.text("runtime.scripts.main.main.0872.01") % [int(data.get("best_score", 0)), _format_save_time(int(data.get("updated_at", data.get("last_completed_at", 0))))]
	return L10n.text("runtime.scripts.main.main.0873.01") % [slot_n, status]


func _style_slot_card(card: Button, border_color: Color) -> void:
	var normal := _slot_card_style(Color(0.085, 0.145, 0.115, 0.98), border_color)
	var hover := _slot_card_style(Color(0.13, 0.22, 0.16, 0.99), border_color.lightened(0.12))
	var pressed := _slot_card_style(Color(0.065, 0.12, 0.095, 0.99), UI_GOLD)
	var focus := _slot_card_style(Color(0.11, 0.19, 0.14, 0.99), UI_GOLD)
	card.add_theme_stylebox_override("normal", normal)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("pressed", pressed)
	card.add_theme_stylebox_override("focus", focus)
	card.add_theme_color_override("font_color", Color.WHITE)
	card.add_theme_color_override("font_hover_color", Color.WHITE)


func _slot_card_style(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = border_color
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	return style


func _populate_slot_card(card: Button, slot_n: int, data: Dictionary) -> void:
	for child in card.get_children():
		child.queue_free()
	var is_empty := data.is_empty()
	var state := str(data.get("run_state", ""))
	var accent := Color(0.36, 0.72, 0.45)
	var badge_text := L10n.text("runtime.scripts.main.main.0914.01")
	var headline := L10n.text("runtime.scripts.main.main.0915.01")
	var action_text := L10n.text("runtime.scripts.main.main.0916.01")
	if not is_empty:
		match state:
			"playing":
				accent = UI_GREEN
				badge_text = L10n.text("runtime.scripts.main.main.0921.01")
				headline = L10n.text("runtime.scripts.main.main.0922.01")
				action_text = L10n.text("runtime.scripts.main.main.0923.01")
			"won":
				accent = UI_GOLD
				badge_text = L10n.text("runtime.scripts.main.main.0926.01")
				headline = L10n.text("runtime.scripts.main.main.0927.01")
				action_text = L10n.text("runtime.scripts.main.main.0928.01")
			"lost":
				accent = UI_RED
				badge_text = L10n.text("runtime.scripts.main.main.0931.01")
				headline = L10n.text("runtime.scripts.main.main.0932.01")
				action_text = L10n.text("runtime.scripts.main.main.0928.01")
		_style_slot_card(card, accent)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(body)
	body.set_anchors_preset(Control.PRESET_FULL_RECT)
	body.offset_left = 18.0
	body.offset_top = 16.0
	body.offset_right = -18.0
	body.offset_bottom = -16.0
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(top)
	var slot_label := Label.new()
	slot_label.text = L10n.text("runtime.scripts.main.main.0948.01") % slot_n
	slot_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_label.add_theme_font_size_override("font_size", 20)
	slot_label.add_theme_color_override("font_color", Color(0.97, 0.98, 0.88))
	slot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(slot_label)
	top.add_child(_make_slot_badge(badge_text, accent))
	var icon_box := CenterContainer.new()
	icon_box.custom_minimum_size = Vector2(0, 112)
	icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(icon_box)
	var icon := TextureRect.new()
	icon.texture = load(SLOT_CREST)
	icon.custom_minimum_size = Vector2(112, 104)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.modulate = Color(0.86, 1.0, 0.88) if not is_empty else Color(0.60, 0.78, 0.64)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_box.add_child(icon)
	var headline_label := Label.new()
	headline_label.text = headline
	headline_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	headline_label.add_theme_font_size_override("font_size", 22)
	headline_label.add_theme_color_override("font_color", accent.lightened(0.16))
	headline_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(headline_label)
	var divider := HSeparator.new()
	divider.modulate = Color(accent, 0.58)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(divider)
	var info := Label.new()
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 15)
	info.add_theme_color_override("font_color", Color(0.80, 0.88, 0.78))
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_empty:
		info.text = L10n.text("runtime.scripts.main.main.0986.01")
	else:
		var saved_battle := maxi(1, int(data.get("battle_index", 1)))
		var target_wins: int = _run_controller().target_wins()
		var wins_in_run := clampi(int(data.get("wins", 0)), 0, target_wins)
		var slot_morale := maxi(0, int(data.get("morale", 0)))
		info.text = L10n.text("runtime.scripts.main.main.0992.01") % [saved_battle, _run_controller().max_battles(), wins_in_run, target_wins, slot_morale]
	body.add_child(info)
	var progress := ProgressBar.new()
	progress.custom_minimum_size = Vector2(0, 12)
	progress.max_value = _run_controller().target_wins()
	progress.value = 0 if is_empty else clampi(int(data.get("wins", 0)), 0, _run_controller().target_wins())
	progress.show_percentage = false
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var progress_bg := StyleBoxFlat.new()
	progress_bg.bg_color = Color(0.03, 0.06, 0.045, 0.9)
	progress_bg.corner_radius_top_left = 5
	progress_bg.corner_radius_top_right = 5
	progress_bg.corner_radius_bottom_left = 5
	progress_bg.corner_radius_bottom_right = 5
	var progress_fill := progress_bg.duplicate()
	progress_fill.bg_color = accent
	progress.add_theme_stylebox_override("background", progress_bg)
	progress.add_theme_stylebox_override("fill", progress_fill)
	body.add_child(progress)
	var stats := Label.new()
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.add_theme_font_size_override("font_size", 14)
	stats.add_theme_color_override("font_color", Color(0.65, 0.76, 0.67))
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_empty:
		stats.text = L10n.text("runtime.scripts.main.main.1017.01")
	else:
		stats.text = L10n.text("runtime.scripts.main.main.1019.01") % [int(data.get("best_score", 0)), int(data.get("runs_played", 0)), _format_save_time(int(data.get("updated_at", data.get("last_completed_at", 0))))]
	body.add_child(stats)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(spacer)
	var action := Label.new()
	action.text = action_text
	action.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action.add_theme_font_size_override("font_size", 18)
	action.add_theme_color_override("font_color", UI_GOLD if not is_empty else Color(0.65, 0.90, 0.70))
	action.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(action)
	card.tooltip_text = _slot_card_text(slot_n, data)


func _make_slot_badge(text: String, color: Color) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color, 0.18)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(color, 0.72)
	style.corner_radius_top_left = 5
	style.corner_radius_top_right = 5
	style.corner_radius_bottom_left = 5
	style.corner_radius_bottom_right = 5
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	badge.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", color.lightened(0.20))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(label)
	return badge


func _format_save_time(timestamp: int) -> String:
	if timestamp <= 0:
		return L10n.text("runtime.scripts.main.main.1065.01")
	var elapsed := maxi(0, int(Time.get_unix_time_from_system()) - timestamp)
	if elapsed < 60:
		return L10n.text("runtime.scripts.main.main.1068.01")
	if elapsed < 3600:
		return L10n.text("runtime.scripts.main.main.1070.01") % maxi(1, elapsed / 60)
	if elapsed < 86400:
		return L10n.text("runtime.scripts.main.main.1072.01") % maxi(1, elapsed / 3600)
	return L10n.text("runtime.scripts.main.main.1073.01") % maxi(1, elapsed / 86400)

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
	TinyUITheme.apply_button(_flow_secondary, "blue")
	buttons.add_child(_flow_secondary)

	_flow_primary = Button.new()
	_flow_primary.custom_minimum_size = Vector2(180, 42)
	_flow_primary.pressed.connect(_on_flow_primary_pressed)
	CardHelpers.style_button(_flow_primary, UI_GOLD.darkened(0.05))
	TinyUITheme.apply_button(_flow_primary, "blue")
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
	_flow_primary.grab_focus()

func _hide_flow() -> void:
	_flow_overlay.visible = false
	_flow_primary_action = ""
	_flow_secondary_action = ""

func _build_loading_overlay() -> void:
	_loading_overlay = CanvasLayer.new()
	_loading_overlay.layer = 40
	add_child(_loading_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.035, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.add_child(center)
	_loading_label = Label.new()
	_loading_label.text = L10n.text("runtime.scripts.main.main.1175.01")
	_loading_label.add_theme_font_size_override("font_size", 30)
	_loading_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	_loading_label.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.04))
	_loading_label.add_theme_constant_override("outline_size", 4)
	center.add_child(_loading_label)
	_loading_overlay.visible = false


func _build_supply_choice_overlay() -> void:
	_supply_choice_overlay = SupplyChoiceOverlayScene.new()
	add_child(_supply_choice_overlay)
	_supply_choice_overlay.choice_selected.connect(_on_supply_choice_selected)


func _build_intel_scout_overlay() -> void:
	_intel_scout_overlay = IntelScoutOverlayScene.new()
	_intel_scout_overlay.configure(_run_controller())
	add_child(_intel_scout_overlay)
	_intel_scout_overlay.scout_changed.connect(_on_scout_changed)
	_intel_button = Button.new()
	_intel_button.text = L10n.text("runtime.scripts.main.main.1196.01")
	_intel_button.custom_minimum_size = Vector2(150, 48)
	_intel_button.tooltip_text = L10n.text("runtime.scripts.main.main.1198.01")
	TinyUITheme.apply_button(_intel_button, "blue")
	_intel_button.pressed.connect(_open_intel_scout_overlay)
	$PrepUI/CampHeader/CampHeaderContent.add_child(_intel_button)


func _build_battle_report_panel() -> void:
	_battle_report_panel = BattleReportPanelScene.new()
	add_child(_battle_report_panel)
	_battle_report_panel.continue_requested.connect(_on_report_continue_requested)
	_battle_report_panel.replay_requested.connect(_on_report_replay_requested)
	_battle_report_panel.cause_selected.connect(_on_report_cause_selected)


func _open_intel_scout_overlay() -> void:
	_ensure_current_opponent_locked()
	_play_feedback("scout")
	_intel_scout_overlay.open()


func _on_scout_changed() -> void:
	_save_current_run()
	_deploy_board.queue_redraw()
	_redraw_status()


func _on_supply_choice_selected(choice_id: String, requisition_type: String) -> void:
	if not _run_controller().apply_supply_choice(choice_id, requisition_type):
		return
	_supply_choice_overlay.close()
	_run_controller().roll_shop()
	_ensure_current_opponent_locked()
	prep_ui.visible = true
	bottom_msg = L10n.text("runtime.scripts.main.main.1231.01") % _supply_choice_label(choice_id, requisition_type)
	_save_current_run()
	_redraw_all()


func _supply_choice_label(choice_id: String, requisition_type: String) -> String:
	if choice_id == _run_controller().SUPPLY_REQUISITION:
		match requisition_type:
			GameDB.TYPE_BUILDING: return L10n.text("runtime.scripts.main.main.1239.01")
			GameDB.TYPE_MATERIAL: return L10n.text("runtime.scripts.main.main.1240.01")
			_: return L10n.text("runtime.scripts.main.main.1241.01")
	if choice_id == _run_controller().SUPPLY_SCOUTS:
		return L10n.text("runtime.scripts.main.main.1243.01")
	return L10n.text("runtime.scripts.main.main.1244.01")

func _show_loading_overlay() -> void:
	if _loading_label:
		_loading_label.text = L10n.text("runtime.scripts.main.main.1175.01")
	_loading_overlay.visible = true

func _hide_loading_overlay() -> void:
	if _loading_overlay:
		_loading_overlay.visible = false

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
			if _run_controller().has_pending_supply_choice():
				_supply_choice_overlay.open(_run_controller().pending_supply_win)
			else:
				_redraw_all()
		FLOW_SHOW_RUN_END:
			_show_run_end_overlay()
		FLOW_RESTART_RUN:
			_reset_run()
			_loaded_active_run = true
			_run_controller().roll_shop(true)
			_ensure_current_opponent_locked()
			_autosave_enabled = true
			prep_ui.visible = true
			bottom_msg = L10n.text("runtime.scripts.main.main.1282.01")
			_hide_flow()
			_redraw_all()
		FLOW_SWITCH_CAMPAIGN:
			var next_campaign := _pending_campaign_kind
			_hide_flow()
			_begin_campaign(next_campaign)
		FLOW_RETURN_HOME:
			_pending_campaign_kind = ""
			_show_home_hub()
		FLOW_TUTORIAL:
			_show_tutorial_stage(0)
		FLOW_TUTORIAL_NEXT:
			_launch_tutorial_stage()
		FLOW_TUTORIAL_COMPLETE:
			_complete_tutorial_stage()
		FLOW_TUTORIAL_RETRY:
			_launch_tutorial_stage()
		FLOW_TUTORIAL_BACK:
			_exit_tutorial_to_start()
		_:
			_hide_flow()

func _show_start_overlay() -> void:
	var body := "[center]Tiny Warcamp[/center]\n\n"
	body += L10n.text("runtime.scripts.main.main.1300.01") % _run_controller().mode_label()
	body += L10n.text("runtime.scripts.main.main.1301.01") % str(GameDB.theater_for(_run_controller().theater_id).get("name", _run_controller().theater_id))
	body += L10n.text("runtime.scripts.main.main.1302.01") % _run_controller().doctrine_label()
	body += L10n.text("runtime.scripts.main.main.1303.01") % [_run_controller().target_wins(), _run_controller().max_battles()]
	if _run_controller().is_endless():
		body += L10n.text("runtime.scripts.main.main.1305.01")
	if _run_controller().run_mode == _run_controller().MODE_DAILY:
		body += L10n.text("runtime.scripts.main.main.1307.01")
	if _run_controller().run_mode == _run_controller().MODE_CHALLENGE:
		body += L10n.text("runtime.scripts.main.main.1309.01")
	body += L10n.text("runtime.scripts.main.main.1310.01")
	body += L10n.text("runtime.scripts.main.main.1311.01")
	_show_flow(L10n.text("runtime.scripts.main.main.1312.01"), body, L10n.text("runtime.scripts.main.main.1312.02"), FLOW_BEGIN_RUN, L10n.text("runtime.scripts.main.main.1312.03"), FLOW_TUTORIAL)


func _show_tutorial_stage(index: int) -> void:
	var stages: Array = []
	if has_node("/root/MetaProgression"):
		stages = get_node("/root/MetaProgression").content.get("tutorial", [])
	if stages.is_empty():
		_show_start_overlay()
		return
	_tutorial_stage_index = clampi(index, 0, stages.size() - 1)
	var stage: Dictionary = stages[_tutorial_stage_index]
	var body := L10n.text("runtime.scripts.main.main.1324.01") % [_tutorial_stage_index + 1, stages.size()]
	body += "%s\n\n" % str(stage.get("objective", L10n.text("runtime.scripts.main.main.1325.01")))
	body += L10n.text("runtime.scripts.main.main.1326.01")
	body += L10n.text("runtime.scripts.main.main.1327.01") % str(stage.get("success_condition", L10n.text("runtime.scripts.main.main.1327.02")))
	body += L10n.text("runtime.scripts.main.main.1328.01") % int(stage.get("reward_medals", 1))
	_show_flow(str(stage.get("title", L10n.text("runtime.scripts.main.main.1312.03"))), body, str(stage.get("action_label", L10n.text("runtime.scripts.main.main.1329.02"))), FLOW_TUTORIAL_NEXT, L10n.text("runtime.scripts.main.main.1329.03"), FLOW_TUTORIAL_BACK)


func _launch_tutorial_stage() -> void:
	var stages: Array = get_node("/root/MetaProgression").content.get("tutorial", []) if has_node("/root/MetaProgression") else []
	if _tutorial_stage_index < 0 or _tutorial_stage_index >= stages.size():
		_show_start_overlay()
		return
	var stage: Dictionary = stages[_tutorial_stage_index]
	var prep_entries: Array = stage.get("prep_entries", [])
	var enemy_entries := _tutorial_runtime_entries(stage.get("enemy_entries", []))
	if prep_entries.is_empty() or enemy_entries.is_empty():
		bottom_msg = L10n.text("runtime.scripts.main.main.1341.01")
		_show_tutorial_stage(_tutorial_stage_index)
		return
	_begin_tutorial_session_if_needed()
	_configure_tutorial_prep(stage)
	_hide_flow()
	prep_ui.visible = true
	bottom_msg = str(stage.get("action_label", stage.get("objective", "")))
	_redraw_all()


func _begin_tutorial_session_if_needed() -> void:
	if _tutorial_session_active:
		return
	_tutorial_restore_state = _export_run_state().duplicate(true)
	_tutorial_restore_autosave = _autosave_enabled
	_autosave_enabled = false
	_tutorial_session_active = true


func _configure_tutorial_prep(stage: Dictionary) -> void:
	_tutorial_stage = stage.duplicate(true)
	_tutorial_prep_active = true
	_tutorial_battle_active = false
	var controller = _run_controller()
	controller.run_state = controller.RUN_PLAYING
	controller.gold = 0
	controller.morale = controller.starting_morale()
	controller.wins = 0
	controller.battle_index = 1
	controller.total_score = 0
	controller.stash.clear()
	controller.selected.clear()
	controller.shop.clear()
	controller.scouted_lanes.clear()
	controller.scout_tokens = int(stage.get("prep_scout_tokens", 0))
	controller.current_opponent_snapshot_id = "tutorial_%s" % str(stage.get("id", "stage"))
	controller.current_opponent_source = "tutorial"
	controller.current_opponent_entries.clear()
	for enemy_entry in _tutorial_runtime_entries(stage.get("enemy_entries", [])):
		controller.current_opponent_entries.append(enemy_entry)
	for value in stage.get("prep_entries", []):
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var id := str(value.get("id", ""))
		if not GameDB.is_known_id(id):
			continue
		var pos: Dictionary = value.get("pos", {})
		controller.stash.append({
			"id": id,
			"deployed": bool(value.get("deployed", false)) and GameDB.type_for(id) != GameDB.TYPE_MATERIAL,
			"pos": Vector2(float(pos.get("x", -1.0)), float(pos.get("y", -1.0))),
		})
	controller.notify_state_changed()


func _start_tutorial_battle_from_prep() -> void:
	if not _tutorial_required_action_complete(_tutorial_stage):
		bottom_msg = L10n.text("tutorial.prep.invalid") % str(_tutorial_stage.get("objective", ""))
		_play_feedback("invalid")
		_redraw_all()
		return
	var player_entries: Array = _run_controller().deployed_entries()
	var enemy_entries := _tutorial_runtime_entries(_tutorial_stage.get("enemy_entries", []))
	if player_entries.is_empty() or enemy_entries.is_empty():
		bottom_msg = L10n.text("runtime.scripts.main.main.1341.01")
		_redraw_all()
		return
	bottom_msg = L10n.text("tutorial.prep.ready")
	_tutorial_prep_active = false
	_tutorial_battle_active = true
	prep_ui.visible = false
	_hide_flow()
	active_battle = BattleScene.instantiate()
	active_battle.configure(player_entries, enemy_entries, Callable(self, "_on_tutorial_battle_result"), {
		"theater_id": "greenfields", "pack_id": "standard", "tutorial_id": str(_tutorial_stage.get("id", "")),
	})
	active_battle.pause_requested.connect(_show_settings)
	battle_layer.add_child(active_battle)
	await get_tree().process_frame
	if is_instance_valid(active_battle):
		active_battle._speed_index = 2
		active_battle._apply_battle_speed()


func _tutorial_required_action_complete(stage: Dictionary) -> bool:
	var deployed: Array = _run_controller().deployed_entries()
	match str(stage.get("required_action", "")):
		"move_ranged_to_backline":
			var guard_pos := _tutorial_deployed_position(deployed, ["shield_guard", "heavy_guard", "sword_guard"])
			var ranged_pos := _tutorial_deployed_position(deployed, ["marksman", "archer", "archer_ii"])
			return guard_pos.x >= 0.0 and ranged_pos.x >= 0.0 and ranged_pos.x <= guard_pos.x - 0.18
		"overlap_defense_and_range":
			var guard_pos := _tutorial_deployed_position(deployed, ["shield_guard", "heavy_guard", "sword_guard"])
			var tower_pos := _tutorial_deployed_position(deployed, ["arrow_tower", "tower"])
			return guard_pos.x >= 0.0 and tower_pos.x >= 0.0 and guard_pos.x >= tower_pos.x + 0.15 and absf(guard_pos.y - tower_pos.y) <= 0.18
		"combine_recipe":
			return _tutorial_has_deployed(deployed, "pawn_ii")
		"scout_one_lane":
			return not _run_controller().scouted_lanes.is_empty()
		"open_lane_decapitation":
			for entry in deployed:
				if str(entry.get("id", "")) not in ["lancer", "lancer_ii", "heavy_cavalry", "reaper_lancer"]:
					continue
				var pos: Vector2 = entry.get("pos", Vector2(-1.0, -1.0))
				if pos.x >= 0.50 and (pos.y <= 0.30 or pos.y >= 0.70):
					return true
			return false
	return not deployed.is_empty()


func _tutorial_deployed_position(entries: Array, ids: Array) -> Vector2:
	for entry in entries:
		if str(entry.get("id", "")) in ids:
			return entry.get("pos", Vector2(-1.0, -1.0))
	return Vector2(-1.0, -1.0)


func _tutorial_has_deployed(entries: Array, id: String) -> bool:
	for entry in entries:
		if str(entry.get("id", "")) == id:
			return true
	return false


func _tutorial_runtime_entries(values: Array) -> Array:
	var result: Array = []
	for value in values:
		if typeof(value) != TYPE_DICTIONARY or not GameDB.is_known_id(str(value.get("id", ""))):
			continue
		var pos: Dictionary = value.get("pos", {})
		result.append({"id": str(value["id"]), "pos": Vector2(float(pos.get("x", 0.5)), float(pos.get("y", 0.5)))})
	return result


func _on_tutorial_battle_result(player_won: bool, message: String, report := {}) -> void:
	await get_tree().create_timer(0.8).timeout
	if active_battle:
		active_battle.queue_free()
		active_battle = null
	_tutorial_battle_active = false
	var passed := _tutorial_battle_condition_complete(_tutorial_stage, player_won, report)
	var body := "%s\n\n%s\n" % [L10n.text("tutorial.result.passed") if passed else L10n.text("tutorial.result.failed"), message]
	body += L10n.text("runtime.scripts.main.main.1375.01") % [int(report.get("blue_damage", 0)), int(report.get("red_damage", 0)), int(report.get("red_base_hp", 0))]
	body += L10n.text("runtime.scripts.main.main.1376.01")
	_show_flow(L10n.text("runtime.scripts.main.main.1377.01"), body, L10n.text("runtime.scripts.main.main.1377.02") if passed else L10n.text("runtime.scripts.main.main.1377.03"), FLOW_TUTORIAL_COMPLETE if passed else FLOW_TUTORIAL_RETRY, L10n.text("runtime.scripts.main.main.1329.03"), FLOW_TUTORIAL_BACK)


func _tutorial_battle_condition_complete(stage: Dictionary, player_won: bool, report: Dictionary) -> bool:
	match str(stage.get("success_condition", "")):
		"backline_survives_first_contact":
			return player_won and not bool(report.get("blue_backline_died", false))
		"tower_deals_damage_while_guard_holds":
			return player_won and int(report.get("blue_damage", 0)) > 0 and int(report.get("blue_buildings", 0)) > 0
		"combined_unit_enters_battle":
			return player_won and int(report.get("blue_damage", 0)) > 0
		"scouted_threat_is_countered":
			return player_won
		"enemy_core_takes_damage":
			return int(report.get("red_base_hp", 999999)) < GameDB.rule_int("battle", "core_hp", 300)
	return player_won


func _complete_tutorial_stage() -> void:
	var stages: Array = []
	if has_node("/root/MetaProgression"):
		stages = get_node("/root/MetaProgression").content.get("tutorial", [])
		if _tutorial_stage_index < stages.size():
			get_node("/root/MetaProgression").complete_tutorial(str(stages[_tutorial_stage_index].get("id", "")))
	if _tutorial_stage_index + 1 < stages.size():
		_show_tutorial_stage(_tutorial_stage_index + 1)
	else:
		_exit_tutorial_to_start()


func _exit_tutorial_to_start() -> void:
	_tutorial_prep_active = false
	_tutorial_battle_active = false
	_tutorial_stage = {}
	if _tutorial_session_active and not _tutorial_restore_state.is_empty():
		_apply_saved_run(_tutorial_restore_state)
	_autosave_enabled = _tutorial_restore_autosave
	_tutorial_restore_state = {}
	_tutorial_session_active = false
	prep_ui.visible = true
	_redraw_all()
	_show_start_overlay()

func _show_resume_overlay() -> void:
	var body := L10n.text("runtime.scripts.main.main.1392.01") % _profile_display_text()
	body += L10n.text("runtime.scripts.main.main.1393.01") % [battle_index, wins, _run_controller().target_wins(), morale, gold]
	body += L10n.text("runtime.scripts.main.main.1394.01") % total_score
	body += L10n.text("runtime.scripts.main.main.1395.01") % _entries_summary(_run_controller().deployed_entries())
	body += L10n.text("runtime.scripts.main.main.1396.01")
	_show_flow(L10n.text("runtime.scripts.main.main.1397.01"), body, L10n.text("runtime.scripts.main.main.1397.02"), FLOW_CONTINUE_PREP, L10n.text("runtime.scripts.main.main.1397.03"), FLOW_RESTART_RUN)

func _begin_run_from_overlay() -> void:
	_reset_run(true)
	_loaded_active_run = true
	_run_controller().roll_shop(true)
	_ensure_current_opponent_locked()
	_autosave_enabled = true
	prep_ui.visible = true
	bottom_msg = L10n.text("runtime.scripts.main.main.0342.02")
	_hide_frontend_overlays()
	_hide_flow()
	_redraw_all()

func _start_battle() -> void:
	if _tutorial_prep_active:
		_start_tutorial_battle_from_prep()
		return
	if run_state != RUN_PLAYING:
		_show_run_end_overlay()
		return
	var player_entries: Array = _run_controller().deployed_entries()
	if player_entries.is_empty():
		bottom_msg = L10n.text("runtime.scripts.main.main.1415.01")
		_redraw_all()
		return
	if not _reported_lineup_baseline.is_empty():
		var delta := LocalTelemetry.lineup_delta(_reported_lineup_baseline, player_entries)
		delta["run_id"] = _run_telemetry_id
		delta["battle"] = battle_index
		delta["theater_id"] = _run_controller().theater_id
		delta["previous_battle"] = int(_reported_battle_context.get("battle", battle_index - 1))
		delta["report_was_loss"] = bool(_reported_battle_context.get("was_loss", false))
		delta["system_cause_code"] = str(_reported_battle_context.get("system_cause_code", ""))
		delta["player_cause_code"] = str(_reported_battle_context.get("player_cause_code", ""))
		_pending_adjustment_context = delta.duplicate(true)
		LocalTelemetry.record("next_battle_lineup_adjustment", delta)
		_reported_lineup_baseline = []
		_reported_battle_context = {}
	_pending_player_entries = player_entries
	_ensure_current_opponent_locked()
	_pending_enemy_entries = _run_controller().current_opponent_entries.duplicate(true)
	_show_battle_briefing()

func _show_battle_briefing() -> void:
	var body := L10n.text("runtime.scripts.main.main.1430.01") % [_run_controller().enemy_wave_name(), battle_index]
	body += L10n.text("runtime.scripts.main.main.1431.01") % _run_controller().mode_label()
	body += L10n.text("runtime.scripts.main.main.1432.01") % _entries_summary(_pending_player_entries)
	body += L10n.text("runtime.scripts.main.main.1433.01") % _entries_summary(_pending_enemy_entries)
	body += L10n.text("runtime.scripts.main.main.1434.01") % _run_controller().enemy_scout_text()
	if _run_controller().scouted_lanes.is_empty():
		body += L10n.text("runtime.scripts.main.main.1436.01")
	else:
		body += L10n.text("runtime.scripts.main.main.1438.01") % "、".join(_run_controller().scouted_lanes)
	body += L10n.text("runtime.scripts.main.main.1439.01") % _run_controller().income_for_battle(false)
	body += L10n.text("runtime.scripts.main.main.1440.01")
	_show_flow(L10n.text("runtime.scripts.main.main.1441.01"), body, L10n.text("runtime.scripts.main.main.1441.02"), FLOW_CONFIRM_BATTLE, L10n.text("runtime.scripts.main.main.1441.03"), FLOW_CONTINUE_PREP)

func _launch_pending_battle() -> void:
	if _pending_player_entries.is_empty():
		_hide_flow()
		prep_ui.visible = true
		return
	_save_lineup_snapshot()
	_save_current_run()
	_play_feedback("battle")
	prep_ui.visible = false
	_hide_flow()
	_show_loading_overlay()
	# 异步预载本场所需贴图：单位两色 idle/run/attack|heal + 建筑两色。
	# 资源就绪后再 instantiate，此时 _ready 里的 load() 全是缓存命中，不再卡主线程。
	var preload_paths: Array[String] = BattlePreload.texture_paths_for_loadout(_pending_player_entries, _pending_enemy_entries)
	for path in preload_paths:
		if not path.is_empty() and not ResourceLoader.has_cached(path):
			ResourceLoader.load_threaded_request(path)
	_launch_battle_when_ready(preload_paths)

func _launch_battle_when_ready(preload_paths: Array[String]) -> void:
	var waited := 0.0
	while true:
		var all_ready := true
		for path in preload_paths:
			if path.is_empty() or ResourceLoader.has_cached(path):
				continue
			var status := ResourceLoader.load_threaded_get_status(path)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				ResourceLoader.load_threaded_get(path)
			elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				continue  # 跳过失败项，交给战斗内 load() 兜底（push_warning）
			else:
				all_ready = false
		if all_ready:
			break
		await get_tree().process_frame
		waited += get_process_delta_time()
		if waited >= 5.0:
			break  # 安全超时：不再无限阻塞
	_hide_loading_overlay()
	active_battle = BattleScene.instantiate()
	bottom_msg = L10n.text("runtime.scripts.main.main.1484.01") % battle_index
	active_battle.configure(_pending_player_entries, _pending_enemy_entries, Callable(self, "_on_battle_result"), {
		"theater_id": _run_controller().theater_id,
		"pack_id": _run_controller().pack_id,
		"snapshot_a_id": "profile_%s_battle_%d" % [str(_current_profile.get("profile_id", "local")), battle_index],
		"snapshot_b_id": _run_controller().current_opponent_snapshot_id,
	})
	active_battle.challenge_modifiers = _run_controller().challenge_modifiers.duplicate()
	active_battle.enemy_core_hp_multiplier = _run_controller().enemy_core_hp_multiplier()
	active_battle.pause_requested.connect(_show_settings)
	battle_layer.add_child(active_battle)
	_pending_player_entries = []
	_pending_enemy_entries = []

func _on_battle_result(player_won: bool, _message: String, report := {}) -> void:
	await get_tree().create_timer(2.2).timeout
	if active_battle:
		active_battle.queue_free()
		active_battle = null
	var replay_document = report.get("replay_document", {}) if typeof(report) == TYPE_DICTIONARY else {}
	if typeof(replay_document) == TYPE_DICTIONARY:
		ReplayService.save_latest(replay_document)
		if not player_won and LocalTelemetry.enabled:
			ReplayService.save_playtest_loss(replay_document, _run_telemetry_id, battle_index)
	if _campaign_kind == CAMPAIGN_RANKED and typeof(report) == TYPE_DICTIONARY and has_node("/root/GhostMatchService"):
		get_node("/root/GhostMatchService").submit_battle_result(report)
	_last_completed_battle = battle_index
	_run_controller().apply_battle_result(player_won, report)
	if not _pending_adjustment_context.is_empty():
		var adjustment_outcome := _pending_adjustment_context.duplicate(true)
		adjustment_outcome["next_battle"] = _last_completed_battle
		adjustment_outcome["next_battle_won"] = player_won
		adjustment_outcome["next_battle_score"] = last_battle_score
		LocalTelemetry.record("post_report_adjustment_outcome", adjustment_outcome)
		_pending_adjustment_context = {}
	_play_feedback("victory" if player_won else "defeat")
	if run_state == RUN_PLAYING:
		_ensure_current_opponent_locked()
	if run_state == RUN_WON:
		bottom_msg = L10n.text("runtime.scripts.main.main.1512.01") % [_run_controller().target_wins(), morale, total_score]
	elif run_state == RUN_LOST:
		bottom_msg = L10n.text("runtime.scripts.main.main.1514.01") % [_last_completed_battle, total_score]
	elif player_won:
		bottom_msg = L10n.text("runtime.scripts.main.main.1516.01") % [last_battle_score, _last_income, _run_controller().enemy_wave_name()]
	else:
		bottom_msg = L10n.text("runtime.scripts.main.main.1518.01") % [last_battle_score, _last_income, _battle_advice_after_loss()]
	if run_state != RUN_PLAYING:
		_record_run_completion()
		_save_lineup_snapshot()
	if run_state == RUN_PLAYING and not _run_controller().has_pending_supply_choice():
		_run_controller().roll_shop()
	prep_ui.visible = true
	_redraw_all()
	_show_battle_result_overlay()

func _show_battle_result_overlay() -> void:
	var report := _last_report
	_play_feedback("report")
	if has_node("/root/MetaProgression"):
		get_node("/root/MetaProgression").record_report_opened()
	_reported_lineup_baseline = _run_controller().deployed_entries().duplicate(true)
	var report_won := bool(report.get("challenge_succeeded", report.get("won", false)))
	var system_cause_code := str(report.get("primary_cause_code", ""))
	_reported_battle_context = {
		"run_id": _run_telemetry_id,
		"battle": _last_completed_battle,
		"was_loss": not report_won,
		"can_continue": run_state == RUN_PLAYING,
		"system_cause_code": system_cause_code,
		"player_cause_code": "",
	}
	LocalTelemetry.record("battle_report_opened", {
		"run_id": _run_telemetry_id,
		"battle": _last_completed_battle,
		"theater_id": _run_controller().theater_id,
		"won": report_won,
		"can_continue": run_state == RUN_PLAYING,
		"outcome_reason": str(report.get("outcome_reason", "")),
		"system_cause_code": system_cause_code,
	})
	_battle_report_panel.open(report, {
		"battle": _last_completed_battle,
		"score": last_battle_score,
		"income": _last_income,
		"gold": gold,
		"continue_label": L10n.text("runtime.scripts.main.main.1397.02") if run_state == RUN_PLAYING else L10n.text("runtime.scripts.main.main.1545.02"),
		"require_cause_selection": LocalTelemetry.enabled and not report_won,
	})


func _on_report_continue_requested() -> void:
	_battle_report_panel.close()
	if run_state == RUN_PLAYING:
		prep_ui.visible = true
		if _run_controller().has_pending_supply_choice():
			_supply_choice_overlay.open(_run_controller().pending_supply_win)
		else:
			_redraw_all()
	else:
		_show_run_end_overlay()


func _on_report_replay_requested(document: Dictionary) -> void:
	if not bool(ReplayService.validate_document(document).get("ok", false)):
		bottom_msg = L10n.text("runtime.scripts.main.main.1563.01")
		return
	LocalTelemetry.record("battle_replay_opened", {
		"run_id": _run_telemetry_id,
		"battle": _last_completed_battle,
		"theater_id": str(document.get("theater_id", "")),
		"final_step": int(document.get("outcome", {}).get("final_step", 0)),
	})
	if has_node("/root/MetaProgression"):
		get_node("/root/MetaProgression").record_replay_opened()
	_battle_report_panel.close()
	prep_ui.visible = false
	_replay_scene = ReplaySceneResource.instantiate()
	_replay_scene.configure(document)
	_replay_scene.closed.connect(_on_replay_closed)
	add_child(_replay_scene)


func _on_report_cause_selected(cause_code: String) -> void:
	_reported_battle_context["player_cause_code"] = cause_code
	LocalTelemetry.record("player_selected_loss_cause", {
		"run_id": _run_telemetry_id,
		"battle": _last_completed_battle,
		"theater_id": _run_controller().theater_id,
		"cause_code": cause_code,
		"system_cause_code": str(_last_report.get("primary_cause_code", "")),
	})


func _on_replay_closed() -> void:
	if _replay_scene != null and is_instance_valid(_replay_scene):
		_replay_scene.queue_free()
	_replay_scene = null
	prep_ui.visible = true
	_battle_report_panel.visible = true

func _next_step_text() -> String:
	if run_state == RUN_WON:
		return L10n.text("runtime.scripts.main.main.1598.01")
	if run_state == RUN_LOST:
		return L10n.text("runtime.scripts.main.main.1600.01")
	if _last_result_won:
		return L10n.text("runtime.scripts.main.main.1602.01")
	return _battle_advice_after_loss()

func _show_run_end_overlay() -> void:
	_refresh_doctrine_selector()
	var cleared := run_state == RUN_WON
	var title := L10n.text("runtime.scripts.main.main.1608.01") if cleared else L10n.text("runtime.scripts.main.main.1608.02")
	var body := L10n.text("runtime.scripts.main.main.1609.01") % [total_score, _score_grade(total_score, cleared)]
	body += L10n.text("runtime.scripts.main.main.1610.01") % [wins, _run_controller().target_wins()]
	body += L10n.text("runtime.scripts.main.main.1611.01") % morale
	body += L10n.text("runtime.scripts.main.main.1612.01") % gold
	body += L10n.text("runtime.scripts.main.main.1613.01") % max(0, battle_index - 1)
	body += L10n.text("runtime.scripts.main.main.1614.01") % _entries_summary(_run_controller().deployed_entries())
	if cleared:
		body += L10n.text("runtime.scripts.main.main.1616.01")
	else:
		body += L10n.text("runtime.scripts.main.main.1618.01")
	_show_flow(title, body, L10n.text("home.return"), FLOW_RETURN_HOME)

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

func _reset_run(start_telemetry := false) -> void:
	_pause_run_timer()
	_run_controller().reset_run(_selected_mode, 0, _selected_doctrine, _selected_challenge_modifiers)
	_run_completion_recorded = false
	_reported_lineup_baseline.clear()
	_reported_battle_context = {}
	_pending_adjustment_context = {}
	_run_telemetry_id = _new_run_telemetry_id() if start_telemetry else ""
	_run_active_seconds = 0.0
	_run_session_started_msec = 0
	if start_telemetry:
		_resume_run_timer()
		LocalTelemetry.record("run_started", {
			"run_id": _run_telemetry_id,
			"run_mode": _run_controller().run_mode,
			"theater_id": _run_controller().theater_id,
			"pack_id": _run_controller().pack_id,
			"ruleset": str(GameDB.RULES.get("ruleset", "formal-v3.0")),
		})


func _new_run_telemetry_id() -> String:
	return "%d-%08x" % [int(Time.get_unix_time_from_system()), rng.randi()]


func _current_run_active_seconds() -> float:
	if _run_session_started_msec <= 0:
		return _run_active_seconds
	return _run_active_seconds + maxf(0.0, float(Time.get_ticks_msec() - _run_session_started_msec) / 1000.0)


func _resume_run_timer() -> void:
	if _run_session_started_msec <= 0 and run_state == RUN_PLAYING:
		_run_session_started_msec = Time.get_ticks_msec()


func _pause_run_timer() -> void:
	if _run_session_started_msec <= 0:
		return
	_run_active_seconds = _current_run_active_seconds()
	_run_session_started_msec = 0


func _notification(what: int) -> void:
	if not is_inside_tree() or not has_node("/root/RunController"):
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pause_run_timer()
		_save_current_run()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and _active_slot_id != "" and run_state == RUN_PLAYING:
		_resume_run_timer()


func _ensure_current_opponent_locked() -> void:
	var controller = _run_controller()
	if controller.current_opponent_snapshot_id != "" and not controller.current_opponent_entries.is_empty():
		return
	var bot_snapshot: Dictionary = controller.bot_snapshot_for_current()
	var fallback: Array = controller.bot_entries_for_wins()
	if _campaign_kind == CAMPAIGN_STORY:
		controller.lock_opponent(str(bot_snapshot.get("snapshot_id", "story_bot_%d" % battle_index)), fallback, "bot_fallback")
		if not bot_snapshot.is_empty():
			controller.record_bot_selection(bot_snapshot)
		return
	var criteria := {
		"ruleset": str(GameDB.RULES.get("ruleset", "formal-v3.0")),
		"data_version": int(GameDB.RULES.get("schema_version", 3)),
		"app_version": str(ProjectSettings.get_setting("application/config/version", "dev")),
		"wins": wins,
		"morale": morale,
		"battle_index": battle_index,
		"theater_id": controller.theater_id,
		"pack_id": controller.pack_id,
		"snapshot_role": "final_stronghold" if controller.is_final_stronghold() else "standard",
		"doctrine_id": controller.doctrine_id,
	}
	if has_node("/root/GhostMatchService") or has_node("/root/SnapshotService"):
		var match_result: Dictionary
		if has_node("/root/GhostMatchService"):
			match_result = get_node("/root/GhostMatchService").match_opponent(controller.deployed_entries(), criteria, fallback)
		else:
			match_result = get_node("/root/SnapshotService").match_opponent(controller.deployed_entries(), criteria, fallback)
		if str(match_result.get("source", "")) == "bot_fallback" and not bot_snapshot.is_empty():
			controller.lock_opponent(str(bot_snapshot.get("snapshot_id", "")), fallback, "bot_fallback")
			controller.record_bot_selection(bot_snapshot)
		else:
			controller.lock_opponent(str(match_result.get("snapshot_id", "")), match_result.get("entries", fallback), str(match_result.get("source", "local_ghost")))
	else:
		controller.lock_opponent(str(bot_snapshot.get("snapshot_id", "bot_%d" % battle_index)), fallback, "bot_fallback")
		controller.record_bot_selection(bot_snapshot)


func _build_settings_overlay() -> void:
	_bottom_actions = HBoxContainer.new()
	_bottom_actions.add_theme_constant_override("separation", 5)
	$PrepUI/BottomBar/BottomContent.add_child(_bottom_actions)
	_settings_button = Button.new()
	_settings_button.text = _localized("menu.settings", L10n.text("menu.settings"))
	_settings_button.custom_minimum_size = Vector2(0, 30)
	_settings_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_button.focus_mode = Control.FOCUS_ALL
	_settings_button.tooltip_text = L10n.text("runtime.scripts.main.main.1679.01")
	_bottom_actions.add_child(_settings_button)
	start_button.custom_minimum_size.y = 46
	hint_label.custom_minimum_size.y = 22
	TinyUITheme.apply_button(_settings_button, "blue")
	_settings_button.pressed.connect(_show_settings)

	_settings_overlay = CanvasLayer.new()
	_settings_overlay.layer = 700
	_settings_overlay.visible = false
	add_child(_settings_overlay)
	var dim := ColorRect.new()
	_settings_root = dim
	dim.color = Color(0.01, 0.03, 0.02, 0.88)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-350, -300)
	panel.size = Vector2(700, 600)
	dim.add_child(panel)
	TinyUITheme.apply_panel(panel, false)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)
	_settings_title = Label.new()
	_settings_title.text = _localized("settings.title", L10n.text("settings.title"))
	_settings_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_title.add_theme_font_size_override("font_size", 26)
	content.add_child(_settings_title)
	_add_settings_slider(content, "settings.music", L10n.text("settings.music"), "music_volume")
	_add_settings_slider(content, "settings.sfx", L10n.text("settings.sfx"), "sfx_volume")
	_add_settings_option(content, L10n.text("settings.battle_speed"), "battle_speed", [["1×", 1], ["2×", 2], ["4×", 4]])
	_add_settings_option(content, L10n.text("settings.resolution"), "resolution", [["1280 × 720", "1280x720"], ["1440 × 900（16:10）", "1440x900"], ["1600 × 900", "1600x900"], ["1920 × 1080", "1920x1080"]])
	_add_settings_option(content, L10n.text("settings.ui_scale"), "ui_scale", [["80%", 0.8], ["100%", 1.0], ["125%", 1.25]])
	_add_settings_option(content, L10n.text("settings.colorblind"), "colorblind_mode", [[L10n.text("common.close"), "off"], [L10n.text("runtime.scripts.main.main.1714.03"), "deuteranopia"], [L10n.text("runtime.scripts.main.main.1714.04"), "protanopia"], [L10n.text("runtime.scripts.main.main.1714.05"), "tritanopia"]])
	_add_settings_check(content, L10n.text("settings.fullscreen"), "fullscreen")
	_add_settings_check(content, L10n.text("settings.reduce_flashes"), "reduce_flashes")
	_add_settings_check(content, L10n.text("settings.telemetry"), "local_telemetry_enabled")
	var privacy := Label.new()
	privacy.text = _localized("settings.privacy", L10n.text("runtime.scripts.main.main.1719.01"))
	privacy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	privacy.add_theme_font_size_override("font_size", 13)
	content.add_child(privacy)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	content.add_child(actions)
	var export_data := Button.new()
	export_data.text = L10n.text("settings.export_telemetry")
	export_data.custom_minimum_size = Vector2(170, 48)
	export_data.focus_mode = Control.FOCUS_ALL
	export_data.pressed.connect(_export_local_playtest_data)
	TinyUITheme.apply_button(export_data, "green")
	actions.add_child(export_data)
	var reset := Button.new()
	reset.text = _localized("common.reset", L10n.text("common.reset"))
	reset.custom_minimum_size = Vector2(150, 48)
	reset.focus_mode = Control.FOCUS_ALL
	reset.pressed.connect(func():
		get_node("/root/SettingsService").reset_defaults()
		LocalTelemetry.configure(get_node("/root/SettingsService").snapshot())
		_hide_settings()
	)
	TinyUITheme.apply_button(reset, "red")
	actions.add_child(reset)
	var close := Button.new()
	close.text = _localized("common.close", L10n.text("common.close"))
	close.custom_minimum_size = Vector2(130, 48)
	close.focus_mode = Control.FOCUS_ALL
	close.pressed.connect(_hide_settings)
	TinyUITheme.apply_button(close, "blue")
	actions.add_child(close)


func _build_meta_hub() -> void:
	_meta_button = Button.new()
	_meta_button.text = L10n.text("home.armory")
	_meta_button.tooltip_text = L10n.text("meta.hub.open")
	_meta_button.custom_minimum_size = Vector2(0, 30)
	_meta_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_meta_button.focus_mode = Control.FOCUS_ALL
	TinyUITheme.apply_button(_meta_button, "blue")
	_meta_button.pressed.connect(func(): _meta_overlay.open())
	_bottom_actions.add_child(_meta_button)
	_meta_overlay = MetaHubOverlayScene.new()
	_meta_overlay.configure(get_node("/root/MetaProgression"))
	add_child(_meta_overlay)


func _build_start_menu() -> void:
	_start_menu = StartMenuOverlayScene.new()
	add_child(_start_menu)
	_start_menu.start_requested.connect(_on_start_game_requested)
	_start_menu.settings_requested.connect(_show_settings)
	_start_menu.quit_requested.connect(func(): get_tree().quit())


func _build_home_hub() -> void:
	_home_hub = HomeHubOverlayScene.new()
	add_child(_home_hub)
	_home_hub.campaign_requested.connect(_on_home_campaign_requested)
	_home_hub.settings_requested.connect(_show_settings)
	_home_hub.armory_requested.connect(func(): _meta_overlay.open())
	_home_hub.title_requested.connect(_show_start_menu)

	_home_button = Button.new()
	_home_button.text = L10n.text("home.return")
	_home_button.custom_minimum_size = Vector2(0, 30)
	_home_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_home_button.focus_mode = Control.FOCUS_ALL
	_home_button.tooltip_text = L10n.text("home.return")
	TinyUITheme.apply_button(_home_button, "red")
	_home_button.pressed.connect(_show_home_hub)
	_bottom_actions.add_child(_home_button)


func _on_start_game_requested() -> void:
	_select_slot(DEFAULT_SLOT_ID, false)
	_start_menu.close()
	_show_home_hub()


func _show_start_menu() -> void:
	_pause_run_timer()
	prep_ui.visible = false
	_hide_flow()
	if is_instance_valid(_home_hub):
		_home_hub.close()
	if is_instance_valid(_start_menu):
		_start_menu.open()


func _show_home_hub() -> void:
	_pause_run_timer()
	if _loaded_active_run:
		_save_current_run()
	prep_ui.visible = false
	_hide_flow()
	if is_instance_valid(_start_menu):
		_start_menu.close()
	_refresh_home_hub()


func _refresh_home_hub() -> void:
	if not is_instance_valid(_home_hub):
		return
	var meta_state := {}
	if has_node("/root/MetaProgression"):
		meta_state = get_node("/root/MetaProgression").snapshot()
	_home_hub.open(_current_profile, meta_state, _slot_stats, _loaded_active_run, _campaign_kind)


func _on_home_campaign_requested(campaign_kind: String) -> void:
	if campaign_kind not in [CAMPAIGN_RANKED, CAMPAIGN_STORY]:
		return
	if _loaded_active_run and campaign_kind == _campaign_kind:
		_enter_active_campaign()
		return
	if _loaded_active_run:
		_pending_campaign_kind = campaign_kind
		_show_flow(
			L10n.text("home.switch.title"),
			L10n.text("home.switch.body") % [_campaign_label(_campaign_kind), _campaign_label(campaign_kind)],
			L10n.text("home.switch.confirm"),
			FLOW_SWITCH_CAMPAIGN,
			L10n.text("home.switch.cancel"),
			FLOW_RETURN_HOME
		)
		return
	_begin_campaign(campaign_kind)


func _begin_campaign(campaign_kind: String) -> void:
	_campaign_kind = campaign_kind
	_pending_campaign_kind = ""
	_selected_mode = _run_controller().MODE_STANDARD
	_reset_run(true)
	_loaded_active_run = true
	_mode_selector.select(_mode_index(_selected_mode))
	_mode_selector.disabled = true
	_challenge_menu.disabled = true
	_doctrine_selector.disabled = true
	_run_controller().roll_shop(true)
	_ensure_current_opponent_locked()
	_autosave_enabled = true
	_hide_frontend_overlays()
	prep_ui.visible = true
	bottom_msg = L10n.text("home.entered_story") if campaign_kind == CAMPAIGN_STORY else L10n.text("home.entered_ranked")
	_save_current_run()
	_redraw_all()


func _enter_active_campaign() -> void:
	_hide_frontend_overlays()
	_resume_loaded_campaign()
	prep_ui.visible = true
	if _run_controller().has_pending_supply_choice():
		_supply_choice_overlay.open(_run_controller().pending_supply_win)
	_redraw_all()


func _resume_loaded_campaign() -> void:
	_resume_run_timer()
	LocalTelemetry.record("run_resumed", {
		"run_id": _run_telemetry_id,
		"run_mode": _run_controller().run_mode,
		"campaign_kind": _campaign_kind,
		"theater_id": _run_controller().theater_id,
		"active_seconds": roundi(_run_active_seconds),
	})
	_ensure_current_opponent_locked()
	_redraw_all()


func _hide_frontend_overlays() -> void:
	if is_instance_valid(_start_menu):
		_start_menu.close()
	if is_instance_valid(_home_hub):
		_home_hub.close()


func _campaign_label(campaign_kind: String) -> String:
	return L10n.text("home.story.label") if campaign_kind == CAMPAIGN_STORY else L10n.text("home.ranked.label")


func _add_settings_slider(parent: VBoxContainer, key_text: String, fallback: String, setting_key: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = _localized(key_text, fallback)
	label.custom_minimum_size.x = 190
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = float(get_node("/root/SettingsService").get_value(setting_key, 0.8))
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_ALL
	slider.value_changed.connect(func(value: float): get_node("/root/SettingsService").set_value(setting_key, value))
	row.add_child(slider)


func _add_settings_option(parent: VBoxContainer, label_text: String, setting_key: String, options: Array) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 190
	row.add_child(label)
	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.focus_mode = Control.FOCUS_ALL
	option.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var current = get_node("/root/SettingsService").get_value(setting_key)
	for index in options.size():
		option.add_item(str(options[index][0]))
		option.set_item_metadata(index, options[index][1])
		if options[index][1] == current:
			option.select(index)
	option.item_selected.connect(func(index: int): get_node("/root/SettingsService").set_value(setting_key, option.get_item_metadata(index)))
	TinyUITheme.apply_button(option, "blue")
	row.add_child(option)


func _add_settings_check(parent: VBoxContainer, label_text: String, setting_key: String) -> void:
	var check := CheckButton.new()
	check.text = label_text
	check.button_pressed = bool(get_node("/root/SettingsService").get_value(setting_key, false))
	check.focus_mode = Control.FOCUS_ALL
	check.toggled.connect(func(value: bool):
		get_node("/root/SettingsService").set_value(setting_key, value)
		if setting_key == "local_telemetry_enabled":
			LocalTelemetry.configure({"local_telemetry_enabled": value})
	)
	parent.add_child(check)


func _export_local_playtest_data() -> void:
	LocalTelemetry.record("playtest_export_requested", {
		"run_id": _run_telemetry_id,
		"run_mode": _run_controller().run_mode,
		"active_seconds": roundi(_current_run_active_seconds()),
	})
	var result := LocalTelemetry.export_playtest_bundle(ReplayService.playtest_replay_paths())
	if bool(result.get("ok", false)):
		bottom_msg = L10n.text("settings.telemetry_exported") % [str(result.get("path", "")), int(result.get("replays", 0))]
		OS.shell_open(str(result.get("path", "")))
	else:
		var reason := str(result.get("reason", ""))
		bottom_msg = L10n.text("settings.telemetry_empty") if reason == "no_data" else L10n.text("settings.telemetry_export_failed")
	_hide_settings()
	_redraw_bottom()


func _show_settings() -> void:
	_settings_previous_time_scale = Engine.time_scale
	if is_instance_valid(active_battle) and not bool(active_battle.get("battle_over")):
		Engine.time_scale = 0.0
		_settings_title.text = L10n.text("battle.pause_settings")
	else:
		_settings_title.text = _localized("settings.title", L10n.text("settings.title"))
	_settings_overlay.visible = true
	_settings_root.visible = true
	for control in _settings_overlay.find_children("*", "Control", true, false):
		if control is Control and control.focus_mode == Control.FOCUS_ALL and control.visible:
			control.grab_focus()
			break


func _hide_settings() -> void:
	_settings_root.visible = false
	_settings_overlay.visible = false
	if is_instance_valid(active_battle) and not bool(active_battle.get("battle_over")):
		Engine.time_scale = maxf(_settings_previous_time_scale, 1.0)
	if is_instance_valid(_start_menu) and _start_menu.visible:
		_start_menu.focus_primary()
	elif is_instance_valid(_home_hub) and _home_hub.visible:
		_home_hub.focus_primary()
	elif is_instance_valid(_settings_button):
		_settings_button.grab_focus()


func _localized(key: String, fallback: String) -> String:
	return get_node("/root/LocalizationService").text(key, fallback) if has_node("/root/LocalizationService") else fallback


func _play_feedback(event_name: String) -> void:
	if has_node("/root/AudioFeedback"):
		get_node("/root/AudioFeedback").play_event(event_name)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F10:
		if is_instance_valid(_settings_overlay) and _settings_overlay.visible:
			_hide_settings()
		else:
			_show_settings()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		if is_instance_valid(_settings_overlay) and _settings_overlay.visible:
			_hide_settings()
		elif is_instance_valid(_meta_overlay) and _meta_overlay.visible:
			_meta_overlay.close()
		elif is_instance_valid(_home_hub) and _home_hub.visible:
			_show_start_menu()
		elif is_instance_valid(_start_menu) and _start_menu.visible:
			_start_menu.focus_primary()
		else:
			_show_settings()
		get_viewport().set_input_as_handled()

func _entries_summary(entries: Array) -> String:
	if entries.is_empty():
		return L10n.text("runtime.scripts.main.main.1827.01")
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
	# 所有准备阶段动态内容从同一入口刷新，确保购买、部署、合成和撤下后
	# 左侧商店与右侧编队/暂存不会出现不同步。
	if _shop_panel_ui != null:
		_shop_panel_ui.redraw()
	if _stash_panel_ui != null:
		_stash_panel_ui.redraw()
	start_button.disabled = run_state == RUN_PLAYING and _run_controller().deployed_entries().is_empty()
	if run_state == RUN_WON:
		start_button.text = L10n.text("runtime.scripts.main.main.1858.01")
	elif run_state == RUN_LOST:
		start_button.text = L10n.text("runtime.scripts.main.main.1860.01")
	else:
		start_button.text = L10n.text("runtime.scripts.main.main.1862.01") % _run_controller().enemy_wave_name()
	reroll_button.disabled = run_state != RUN_PLAYING
	auto_button.disabled = run_state != RUN_PLAYING
	var can_combine := selected.size() == 2 and GameDB.find_recipe(stash[selected[0]]["id"], stash[selected[1]]["id"]) != ""
	combine_button.disabled = run_state != RUN_PLAYING or not can_combine
	sell_button.disabled = run_state != RUN_PLAYING or selected.is_empty()
	withdraw_button.disabled = run_state != RUN_PLAYING or _selected_deployed_count() == 0
	_apply_tutorial_controls()
	_record_visible_compendium_content()
	_save_current_run()
	_deploy_board.queue_redraw()


func _apply_tutorial_controls() -> void:
	if not _tutorial_prep_active:
		phase_label.text = L10n.text("runtime.scripts.main.main.0668.01")
		if _intel_button:
			_intel_button.disabled = run_state != RUN_PLAYING
		return
	phase_label.text = L10n.text("tutorial.prep.phase") % (_tutorial_stage_index + 1)
	start_button.text = L10n.text("tutorial.prep.start")
	start_button.disabled = _run_controller().deployed_entries().is_empty()
	reroll_button.disabled = true
	auto_button.disabled = true
	sell_button.disabled = true
	withdraw_button.disabled = true
	combine_button.disabled = str(_tutorial_stage.get("required_action", "")) != "combine_recipe" or combine_button.disabled
	if _intel_button:
		_intel_button.disabled = str(_tutorial_stage.get("required_action", "")) != "scout_one_lane"


func _record_visible_compendium_content() -> void:
	if not has_node("/root/MetaProgression"):
		return
	var ids: Array = []
	for item in stash:
		ids.append(str(item.get("id", "")))
	for item in shop:
		ids.append(str(item.get("id", "")))
	for entry in _run_controller().current_opponent_entries:
		ids.append(str(entry.get("id", "")))
	get_node("/root/MetaProgression").record_seen_content(ids)


func _selected_deployed_count() -> int:
	var count := 0
	for index in selected:
		if index >= 0 and index < stash.size() and bool(stash[index].get("deployed", false)):
			count += 1
	return count

func _redraw_status() -> void:
	var target_text := "∞" if _run_controller().is_endless() else str(_run_controller().target_wins())
	status_label.text = L10n.text("runtime.scripts.main.main.1882.01") % [
		gold, morale, wins, target_text, total_score, _run_controller().current_pop(), _run_controller().pop_limit(), _run_controller().deployed_building_count(), _run_controller().building_capacity(), _run_controller().bench_count(), _run_controller().stash_capacity()
	]
	gold_value.text = L10n.text("runtime.scripts.main.main.1885.01") % gold
	morale_value.text = L10n.text("runtime.scripts.main.main.1886.01") % morale
	wins_value.text = L10n.text("runtime.scripts.main.main.1887.01") % [wins, target_text]
	pop_value.text = L10n.text("runtime.scripts.main.main.1888.01") % [_run_controller().current_pop(), _run_controller().pop_limit()]
	stash_value.text = L10n.text("runtime.scripts.main.main.1889.01") % [_run_controller().bench_count(), _run_controller().stash_capacity()]
	var deployed_count: int = _run_controller().deployed_entries().size()
	var bench_count: int = _run_controller().bench_count()
	camp_title.text = L10n.text("runtime.scripts.main.main.1892.01") % deployed_count
	formation_title.text = L10n.text("runtime.scripts.main.main.1893.01") % deployed_count
	stash_title.text = L10n.text("runtime.scripts.main.main.1894.01") % [bench_count, _run_controller().stash_capacity()]
	stash_hint.text = L10n.text("runtime.scripts.main.main.1895.01") % selected.size()
	var state_text := ""
	if run_state == RUN_WON:
		state_text = L10n.text("runtime.scripts.main.main.1898.01")
	elif run_state == RUN_LOST:
		state_text = L10n.text("runtime.scripts.main.main.1900.01")
	var theater_name := str(GameDB.theater_for(_run_controller().theater_id).get("name", _run_controller().theater_id))
	round_label.text = L10n.text("runtime.scripts.main.main.1902.01") % [battle_index, _run_controller().campaign_stage_label(), state_text]
	round_label.tooltip_text = "%s · %s · %s" % [theater_name, _run_controller().campaign_stage_label(), _run_controller().mode_label()]
	var brief := OpponentBrief.build_public_brief(_run_controller().current_opponent_entries, _run_controller().deployed_entries())
	var tag_names := []
	for tag in brief.get("threat_tags", []):
		tag_names.append(str(tag.get("name", "")))
	var source_name := _opponent_source_name(_run_controller().current_opponent_source)
	intel_label.text = L10n.text("runtime.scripts.main.main.1909.01") % [source_name, "/".join(tag_names) if not tag_names.is_empty() else L10n.text("runtime.scripts.main.main.1909.02"), _run_controller().scouted_lanes.size()]
	intel_label.tooltip_text = L10n.text("runtime.scripts.main.main.1910.01") % [source_name, _run_controller().enemy_scout_text()]
	if _intel_button:
		_intel_button.text = L10n.text("runtime.scripts.main.main.1912.01") % _run_controller().scouted_lanes.size()


func _opponent_source_name(source: String) -> String:
	match source:
		"remote_ghost": return L10n.text("opponent.remote")
		"cached_ghost": return L10n.text("opponent.cache")
		"local_ghost": return L10n.text("opponent.local")
		_: return L10n.text("opponent.bot")

func _redraw_bottom() -> void:
	if bottom_msg != "":
		hint_label.text = bottom_msg
		bottom_msg = ""
		return
	hint_label.text = _guidance_text()

func _guidance_text() -> String:
	if _tutorial_prep_active:
		return str(_tutorial_stage.get("action_label", _tutorial_stage.get("objective", "")))
	if run_state == RUN_WON:
		return L10n.text("runtime.scripts.main.main.1931.01") % total_score
	if run_state == RUN_LOST:
		return L10n.text("runtime.scripts.main.main.1933.01") % total_score
	if _run_controller().current_pop() < _run_controller().pop_limit() and _has_undeployed_unit():
		return L10n.text("runtime.scripts.main.main.1935.01")
	if _has_ready_combo():
		return L10n.text("runtime.scripts.main.main.1937.01")
	if _has_idle_material():
		return L10n.text("runtime.scripts.main.main.1939.01")
	if _run_controller().deployed_entries().is_empty():
		return L10n.text("runtime.scripts.main.main.1941.01")
	return L10n.text("runtime.scripts.main.main.1942.01")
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
		return L10n.text("runtime.scripts.main.main.1970.01")
	if _count_deployed_type(GameDB.TYPE_UNIT) < 3:
		return L10n.text("runtime.scripts.main.main.1972.01")
	if _has_deployed("archer") and not _has_deployed("warrior"):
		return L10n.text("runtime.scripts.main.main.1974.01")
	if _enemy_has("lancer"):
		return L10n.text("runtime.scripts.main.main.1976.01")
	return L10n.text("runtime.scripts.main.main.1977.01")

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
