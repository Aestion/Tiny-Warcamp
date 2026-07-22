class_name ReplayScene
extends Node2D
const L10n := preload("res://scripts/localization/l10n.gd")

signal closed()

const BattleScene = preload("res://scenes/battle/battle_scene.tscn")
const ReplayService = preload("res://scripts/replay/replay_service.gd")
const TinyUITheme = preload("res://scripts/ui/tiny_ui_theme.gd")
const IMPORTANT_EVENT_TYPES := [
	"core_first_hit", "core_pressure_threshold", "backline_breached",
	"lane_breakthrough", "building_destroyed", "unit_died", "timeout_tiebreak_stage",
]

var document: Dictionary = {}
var battle
var _paused := false
var _speed_index := 0
var _speeds := [1.0, 2.0, 3.0]
var _event_index := -1
var _status: Label
var _pause_button: Button
var _speed_button: Button
var _targets_enabled := true
var _ranges_enabled := false


func configure(value: Dictionary) -> void:
	document = value.duplicate(true)


func _ready() -> void:
	TinyUITheme.install_global_font()
	if not bool(ReplayService.validate_document(document).get("ok", false)):
		queue_free()
		return
	_build_controls()
	_start_battle(0)


func _process(_delta: float) -> void:
	_update_status()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.position.y > 146.0:
		_select_nearest(event.position)


func _start_battle(target_step: int) -> void:
	if battle != null and is_instance_valid(battle):
		battle.queue_free()
	battle = BattleScene.instantiate()
	battle.configure(
		ReplayService.entries_for_runtime(document.get("player_entries", [])),
		ReplayService.entries_for_runtime(document.get("enemy_entries", [])),
		Callable(),
		{
			"theater_id": str(document.get("theater_id", "greenfields")),
			"pack_id": str(document.get("pack_id", "standard")),
			"snapshot_a_id": str(document.get("snapshot_a_id", "")),
			"snapshot_b_id": str(document.get("snapshot_b_id", "")),
		}
	)
	add_child(battle)
	battle.set_process(false)
	var battle_speed_button = battle.get("_speed_button")
	if battle_speed_button is Control:
		battle_speed_button.visible = false
	for _step in target_step:
		if battle.battle_over:
			break
		battle._simulation_step(1.0 / float(document.get("fixed_hz", 30)))
	battle.set_process(not _paused and not battle.battle_over)
	_apply_debug()
	_update_status()


func _build_controls() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 80
	add_child(layer)
	var bar := PanelContainer.new()
	bar.position = Vector2(12, 10)
	bar.size = Vector2(1256, 128)
	TinyUITheme.apply_panel(bar)
	layer.add_child(bar)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	bar.add_child(stack)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.custom_minimum_size = Vector2(0, 34)
	_status.add_theme_font_size_override("font_size", 17)
	stack.add_child(_status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_child(row)
	for spec in [
		[L10n.text("runtime.scripts.replay.replay_scene.0103.01"), Callable(self, "_previous_event")],
		[L10n.text("runtime.scripts.replay.replay_scene.0104.01"), Callable(self, "_next_event")],
		[L10n.text("runtime.scripts.replay.replay_scene.0105.01"), Callable(self, "_toggle_targets")],
		[L10n.text("runtime.scripts.replay.replay_scene.0106.01"), Callable(self, "_toggle_ranges")],
	]:
		var button := _control_button(str(spec[0]))
		button.pressed.connect(spec[1])
		row.add_child(button)
	_pause_button = _control_button(L10n.text("runtime.scripts.replay.replay_scene.0111.01"))
	_pause_button.pressed.connect(_toggle_pause)
	row.add_child(_pause_button)
	_speed_button = _control_button(L10n.text("runtime.scripts.battle.battle_scene.0149.01"))
	_speed_button.pressed.connect(_cycle_speed)
	row.add_child(_speed_button)
	var restart := _control_button(L10n.text("runtime.scripts.main.main.1397.03"))
	restart.pressed.connect(func(): _event_index = -1; _start_battle(0))
	row.add_child(restart)
	var close_button := _control_button(L10n.text("runtime.scripts.replay.replay_scene.0120.01"), "red")
	close_button.pressed.connect(func(): closed.emit())
	row.add_child(close_button)


func _control_button(text: String, color := "blue") -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(138, 58)
	TinyUITheme.apply_button(button, color)
	return button


func _toggle_pause() -> void:
	_paused = not _paused
	if battle:
		battle.set_process(not _paused and not battle.battle_over)
	_pause_button.text = L10n.text("runtime.scripts.replay.replay_scene.0137.01") if _paused else L10n.text("runtime.scripts.replay.replay_scene.0111.01")


func _cycle_speed() -> void:
	_speed_index = (_speed_index + 1) % _speeds.size()
	Engine.time_scale = float(_speeds[_speed_index])
	_speed_button.text = L10n.text("runtime.scripts.battle.battle_scene.0190.01") % int(_speeds[_speed_index])


func _previous_event() -> void:
	var events := _key_events()
	if events.is_empty():
		return
	_event_index = maxi(0, _event_index - 1 if _event_index >= 0 else 0)
	_start_battle(int(events[_event_index].get("step", 0)))


func _next_event() -> void:
	var events := _key_events()
	if events.is_empty():
		return
	_event_index = mini(events.size() - 1, _event_index + 1)
	_start_battle(int(events[_event_index].get("step", 0)))


func _key_events() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for value in document.get("event_log", []):
		if typeof(value) == TYPE_DICTIONARY and str(value.get("type", "")) in IMPORTANT_EVENT_TYPES:
			result.append(value)
	return result


func _toggle_targets() -> void:
	_targets_enabled = not _targets_enabled
	_apply_debug()


func _toggle_ranges() -> void:
	_ranges_enabled = not _ranges_enabled
	_apply_debug()


func _select_nearest(position: Vector2) -> void:
	if battle == null:
		return
	var best_id := 0
	var best_distance := 34.0
	for actor in battle._simulation_actors():
		if not battle._is_alive(actor):
			continue
		var distance: float = position.distance_to(actor.global_position)
		if distance < best_distance:
			best_distance = distance
			best_id = int(actor.spawn_id)
	battle.replay_selected_spawn_id = best_id
	_apply_debug()


func _apply_debug() -> void:
	if battle:
		battle.replay_debug_targets = _targets_enabled
		battle.replay_debug_ranges = _ranges_enabled
		battle.queue_redraw()


func _update_status() -> void:
	if battle == null:
		return
	var event_text := ""
	var events := _key_events()
	if _event_index >= 0 and _event_index < events.size():
		event_text = L10n.text("runtime.scripts.replay.replay_scene.0209.01") % [_event_index + 1, events.size(), _event_label(str(events[_event_index].get("type", "")))]
	var verification_text := ""
	if battle.battle_over:
		verification_text = L10n.text("runtime.scripts.replay.replay_scene.0212.01") if str(document.get("final_state_hash", "")) == battle._final_state_hash() else L10n.text("runtime.scripts.replay.replay_scene.0212.02")
	_status.text = L10n.text("runtime.scripts.replay.replay_scene.0213.01") % [
		battle._simulation_step_count, int(document.get("outcome", {}).get("final_step", 0)), battle.elapsed,
		event_text + verification_text,
	]


func _event_label(type: String) -> String:
	return {
		"core_first_hit": L10n.text("runtime.scripts.replay.replay_scene.0221.01"),
		"core_pressure_threshold": L10n.text("runtime.scripts.replay.replay_scene.0222.01"),
		"backline_breached": L10n.text("runtime.scripts.replay.replay_scene.0223.01"),
		"lane_breakthrough": L10n.text("runtime.scripts.replay.replay_scene.0224.01"),
		"building_destroyed": L10n.text("runtime.scripts.replay.replay_scene.0225.01"),
		"unit_died": L10n.text("runtime.scripts.replay.replay_scene.0226.01"),
		"timeout_tiebreak_stage": L10n.text("runtime.scripts.replay.replay_scene.0227.01"),
	}.get(type, L10n.text("runtime.scripts.replay.replay_scene.0228.01"))
