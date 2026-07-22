extends Node2D
const L10n := preload("res://scripts/localization/l10n.gd")
signal pause_requested()

const UnitActorScene := preload("res://scenes/battle/unit_actor.tscn")
const CoreBaseScene := preload("res://scenes/battle/core_base_actor.tscn")
const BuildingActorScene := preload("res://scenes/battle/building_actor.tscn")

const PAWN := preload("res://data/units/pawn.tres")
const WARRIOR := preload("res://data/units/warrior.tres")
const ARCHER := preload("res://data/units/archer.tres")
const Mechanics = preload("res://scripts/battle/mechanics.gd")
const BattleStats = preload("res://scripts/battle/battle_stats.gd")
const BattleNavGrid = preload("res://scripts/battle/battle_nav_grid.gd")
const BattleOutcome = preload("res://scripts/battle/battle_outcome.gd")
const BattleEventLog = preload("res://scripts/battle/battle_event_log.gd")
const BattleReportBuilder = preload("res://scripts/report/battle_report_builder.gd")
const ReplayService = preload("res://scripts/replay/replay_service.gd")
const BattleProjectile = preload("res://scripts/battle/battle_projectile.gd")
const TinyUITheme = preload("res://scripts/ui/tiny_ui_theme.gd")
const TEAM_BLUE := 0
const TEAM_RED := 1
const BATTLE_RECT := Rect2(Vector2(42, 92), Vector2(1196, 548))
const BLUE_DEPLOY_RECT := Rect2(Vector2(210, 164), Vector2(350, 380))
const RED_DEPLOY_RECT := Rect2(Vector2(720, 164), Vector2(350, 380))
const TERRAIN_MAP_PATH := "res://art/tiny_swords/maps/theater_open_plains.png"
const STRUCTURE_NAV_CLEARANCE := 30.0
const UNIT_COLLISION_RADIUS := 7.0
const UNIT_CONTACT_DISTANCE := UNIT_COLLISION_RADIUS * 2.0

@onready var blue_units: Node2D = $Teams/BlueUnits
@onready var red_units: Node2D = $Teams/RedUnits
@onready var blue_buildings: Node2D = $Teams/BlueBuildings
@onready var red_buildings: Node2D = $Teams/RedBuildings
@onready var blue_base_anchor: Node2D = $Teams/BlueBase
@onready var red_base_anchor: Node2D = $Teams/RedBase
@onready var background: CanvasItem = $Background
@onready var midline: CanvasItem = $Midline
@onready var debug_label: Label = $CanvasLayer/DebugLabel
@onready var result_panel: PanelContainer = $CanvasLayer/ResultPanel
@onready var result_label: Label = $CanvasLayer/ResultPanel/ResultLabel
@onready var battle_timer: Timer = $BattleTimer

var blue_base: Node
var red_base: Node
var battle_over := false
var elapsed := 0.0
var result_receiver: Callable
var battle_context: Dictionary = {}
var blue_loadout: Array = []
var red_loadout: Array = []
var battle_message := L10n.text("runtime.scripts.battle.battle_scene.0046.01")
var battle_report := {}
var stats := BattleStats.new()
var _spawn_counter := 0
var blue_kills := 0
var red_kills := 0
var _terrain_texture_cache: Texture2D
var _speed_index := 0
var _speed_button: Button
var _pause_button: Button
var _speed_values := [1.0, 2.0, 4.0]
var _nav_grid: BattleNavGrid
var _fixed_dt := 1.0 / 30.0
var _fixed_accumulator := 0.0
var _battle_duration := 90.0
var _max_steps := 2250
var _combat_tempo := 1.0
var _simulation_step_count := 0
var challenge_modifiers: Array = []
var enemy_core_hp_multiplier := 1.0
var _feedback_last_step := {}
var _damage_queue: Array[Dictionary] = []
var _damage_sequence := 0
var _support_queue: Array[Dictionary] = []
var _support_sequence := 0
var _projectiles: Array = []
var _projectile_counter := 0
var _movement_proposals: Dictionary = {}
var _collecting_movement_proposals := false
var _pending_destroyed_cores: Array[int] = []
var _last_damage_step := 0
var _navigation_dirty := false
var _initial_permanent_cp := {TEAM_BLUE: 0, TEAM_RED: 0}
var event_log: BattleEventLog
var replay_checkpoints: Array[Dictionary] = []
var _backline_breach_seen := {}
var _lane_breakthrough_seen := {}
var _core_first_hit_seen := {TEAM_BLUE: false, TEAM_RED: false}
var _core_thresholds_seen := {TEAM_BLUE: [], TEAM_RED: []}
var replay_selected_spawn_id := 0
var replay_debug_targets := false
var replay_debug_ranges := false
var _battle_rect := BATTLE_RECT
var _blue_deploy_rect := BLUE_DEPLOY_RECT
var _red_deploy_rect := RED_DEPLOY_RECT
var _blue_core_position := Vector2(112, 384)
var _red_core_position := Vector2(1168, 384)
var _terrain_map_path := TERRAIN_MAP_PATH
var _static_theater_obstacles: Array[Rect2] = []
var _theater_config: Dictionary = {}

func _ready() -> void:
	TinyUITheme.install_global_font()
	_apply_theater_config()
	_fixed_dt = 1.0 / float(GameDB.rule_int("battle", "fixed_hz", 30))
	event_log = BattleEventLog.new(GameDB.rule_int("battle", "fixed_hz", 30))
	_battle_duration = GameDB.rule_float("battle", "duration_seconds", 90.0)
	_max_steps = GameDB.rule_int("battle", "max_steps", int(round(_battle_duration / _fixed_dt)))
	_combat_tempo = GameDB.rule_float("battle", "combat_tempo", 1.0)
	battle_timer.wait_time = _battle_duration
	_apply_ui_style()
	_create_speed_button()
	_create_pause_button()
	background.visible = false
	midline.visible = false
	debug_label.visible = false
	result_panel.visible = false
	if blue_loadout.is_empty():
		blue_loadout = _default_blue_loadout()
	if red_loadout.is_empty():
		red_loadout = _default_red_loadout()
	_spawn_bases()
	_spawn_loadout(TEAM_BLUE, blue_loadout)
	_spawn_loadout(TEAM_RED, red_loadout)
	_initial_permanent_cp[TEAM_BLUE] = _permanent_cp_total(TEAM_BLUE)
	_initial_permanent_cp[TEAM_RED] = _permanent_cp_total(TEAM_RED)
	_build_nav_grid()
	_capture_checkpoint()
	_apply_banner_buffs()
	battle_timer.timeout.connect(_on_battle_timeout)
	# 战斗逻辑由显式固定步长推进；Timer 仅保留为兼容旧测试/外部调用的节点。
	# 这样速度倍率只改变模拟步运行频率，不会改变同一输入下的状态顺序。
	battle_timer.stop()
	_update_debug_label()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func _apply_ui_style() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.12, 0.10, 0.96)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = Color(0.90, 0.78, 0.34, 0.95)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	result_panel.add_theme_stylebox_override("panel", style)
	result_label.modulate = Color(1.0, 0.92, 0.68)
	debug_label.modulate = Color(0.92, 0.98, 0.90)

func _create_speed_button() -> void:
	_speed_button = Button.new()
	_speed_button.position = Vector2(1034, 22)
	_speed_button.size = Vector2(92, 34)
	_speed_button.custom_minimum_size = Vector2(92, 34)
	_speed_button.text = L10n.text("runtime.scripts.battle.battle_scene.0149.01")
	_speed_button.focus_mode = Control.FOCUS_ALL
	_speed_button.pressed.connect(_cycle_battle_speed)
	TinyUITheme.apply_compact_button(_speed_button, "blue")
	$CanvasLayer.add_child(_speed_button)
	if has_node("/root/SettingsService"):
		var preferred := float(get_node("/root/SettingsService").get_value("battle_speed", 1))
		var preferred_index := _speed_values.find(preferred)
		if preferred_index >= 0:
			_speed_index = preferred_index
	_apply_battle_speed()


func _create_pause_button() -> void:
	_pause_button = Button.new()
	_pause_button.position = Vector2(1136, 22)
	_pause_button.size = Vector2(92, 34)
	_pause_button.custom_minimum_size = Vector2(92, 34)
	_pause_button.text = L10n.text("battle.pause")
	_pause_button.focus_mode = Control.FOCUS_ALL
	_pause_button.pressed.connect(func(): pause_requested.emit())
	TinyUITheme.apply_compact_button(_pause_button, "blue")
	$CanvasLayer.add_child(_pause_button)

func _cycle_battle_speed() -> void:
	if battle_over:
		return
	_speed_index = (_speed_index + 1) % _speed_values.size()
	_apply_battle_speed()

func _apply_battle_speed() -> void:
	var speed := float(_speed_values[_speed_index])
	Engine.time_scale = speed
	if _speed_button:
		_speed_button.text = L10n.text("runtime.scripts.battle.battle_scene.0190.01") % int(speed)

func configure(player_entries: Array, enemy_entries: Array, callback: Callable = Callable(), context := {}) -> void:
	blue_loadout = player_entries
	red_loadout = enemy_entries
	result_receiver = callback
	battle_context = context.duplicate(true) if typeof(context) == TYPE_DICTIONARY else {}


func _apply_theater_config() -> void:
	var requested_id := str(battle_context.get("theater_id", "greenfields"))
	_theater_config = GameDB.theater_for(requested_id)
	if _theater_config.is_empty():
		_theater_config = GameDB.theater_for("greenfields")
		requested_id = "greenfields"
	battle_context["theater_id"] = requested_id
	_battle_rect = _rect_from_config(_theater_config.get("battle_rect", {}), BATTLE_RECT)
	_blue_deploy_rect = _rect_from_config(_theater_config.get("blue_deploy_rect", {}), BLUE_DEPLOY_RECT)
	_red_deploy_rect = _rect_from_config(_theater_config.get("red_deploy_rect", {}), RED_DEPLOY_RECT)
	_blue_core_position = _point_from_config(_theater_config.get("blue_core", {}), Vector2(112, 384))
	_red_core_position = _point_from_config(_theater_config.get("red_core", {}), Vector2(1168, 384))
	_terrain_map_path = str(_theater_config.get("background", TERRAIN_MAP_PATH))
	_terrain_texture_cache = null
	_static_theater_obstacles.clear()
	for value in _theater_config.get("static_obstacles", []):
		if typeof(value) == TYPE_DICTIONARY:
			_static_theater_obstacles.append(_rect_from_config(value, Rect2()))


func _rect_from_config(value, fallback: Rect2) -> Rect2:
	if typeof(value) != TYPE_DICTIONARY:
		return fallback
	return Rect2(
		float(value.get("x", fallback.position.x)),
		float(value.get("y", fallback.position.y)),
		float(value.get("w", fallback.size.x)),
		float(value.get("h", fallback.size.y))
	)


func _point_from_config(value, fallback: Vector2) -> Vector2:
	if typeof(value) != TYPE_DICTIONARY:
		return fallback
	return Vector2(float(value.get("x", fallback.x)), float(value.get("y", fallback.y)))

func _process(delta: float) -> void:
	if battle_over:
		return
	_fixed_accumulator += delta
	var steps := 0
	while _fixed_accumulator >= _fixed_dt and steps < 8 and not battle_over:
		_fixed_accumulator -= _fixed_dt
		_simulation_step(_fixed_dt)
		steps += 1
	if steps >= 8 and _fixed_accumulator >= _fixed_dt:
		# 机器卡顿时丢弃过量积压，避免永远追赶导致界面失去响应。
		_fixed_accumulator = fmod(_fixed_accumulator, _fixed_dt)
	_update_debug_label()
	queue_redraw()

func _simulation_step(delta: float) -> void:
	if battle_over:
		return
	var simulation_delta := delta * _combat_tempo
	_apply_attack_speed_auras()
	var actors := _simulation_actors()
	_movement_proposals.clear()
	_collecting_movement_proposals = true
	for actor in actors:
		if not _is_alive(actor):
			continue
		if actor.has_method("simulate_step"):
			actor.simulate_step(simulation_delta)
	_collecting_movement_proposals = false
	_commit_movement_proposals()
	_detect_line_events()
	_simulate_projectiles(simulation_delta)
	_flush_damage_queue()
	_flush_support_queue()
	if _navigation_dirty:
		_build_nav_grid()
		_navigation_dirty = false
	for building in _simulation_buildings():
		if _is_alive(building) and building.has_method("simulate_spawn_step"):
			building.simulate_spawn_step(simulation_delta)
	_simulation_step_count += 1
	elapsed = float(_simulation_step_count) * _fixed_dt
	if _simulation_step_count % 150 == 0:
		_capture_checkpoint()
	_resolve_pending_core_outcome()
	if not battle_over and _simulation_step_count >= 450 and _simulation_step_count % 30 == 0:
		_resolve_static_stalemate()
	if not battle_over and _simulation_step_count >= 450 and _simulation_step_count - _last_damage_step >= 450 and _simulation_step_count % 30 == 0:
		_resolve_inactive_stalemate()
	if not battle_over and _simulation_step_count >= _max_steps:
		_on_battle_timeout()


func propose_actor_move(actor: Node, desired_position: Vector2) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	if not _collecting_movement_proposals:
		actor.global_position = desired_position
		return
	_movement_proposals[actor.get_instance_id()] = {
		"actor": actor,
		"position": desired_position,
		"spawn_id": int(actor.get("spawn_id")) if "spawn_id" in actor else 0,
	}


func _commit_movement_proposals() -> void:
	var proposals: Array = _movement_proposals.values()
	proposals.sort_custom(func(a: Dictionary, b: Dictionary): return int(a["spawn_id"]) < int(b["spawn_id"]))
	for proposal in proposals:
		var actor = proposal["actor"]
		if actor != null and is_instance_valid(actor) and _is_alive(actor):
			actor.global_position = proposal["position"]
	_movement_proposals.clear()


func is_projectile_attack(actor: Node) -> bool:
	return _is_ranged(actor)


func queue_projectile(source: Node, target: Node, amount: int, options := {}) -> void:
	if source == null or target == null or amount <= 0 or not is_instance_valid(source) or not is_instance_valid(target):
		return
	_projectile_counter += 1
	var world_scale := GameDB.rule_float("battle", "world_units_to_pixels", 16.0)
	var projectile_speed := GameDB.rule_float("battle", "projectile_speed_wu", 12.0) * world_scale
	var projectile = BattleProjectile.new()
	projectile.configure({
		"projectile_id": _projectile_counter,
		"team": int(source.get("team")),
		"source_spawn_id": int(source.get("spawn_id")),
		"target_instance_id": target.get_instance_id(),
		"target_position": target.global_position,
		"origin_position": source.global_position,
		"speed": projectile_speed,
		"damage": amount,
		"effects": options.get("effects", {}),
		"splash_radius": float(options.get("splash_radius", 0.0)),
		"pierce_width": float(options.get("pierce_width", 0.0)),
		"style": str(options.get("style", "arrow")),
	})
	add_child(projectile)
	_projectiles.append(projectile)


func _simulate_projectiles(delta: float) -> void:
	_projectiles.sort_custom(func(a, b): return int(a.get("projectile_id")) < int(b.get("projectile_id")))
	var survivors: Array = []
	for projectile in _projectiles:
		if projectile == null or not is_instance_valid(projectile):
			continue
		if projectile.simulate_step(delta, self):
			projectile.queue_free()
		else:
			survivors.append(projectile)
	_projectiles = survivors


func projectile_impact_between(projectile_team: int, from: Vector2, to: Vector2) -> Dictionary:
	var best_fraction := 2.0
	var best_target = null
	for obstacle in _static_theater_obstacles:
		var fraction := _segment_rect_entry_fraction(from, to, obstacle)
		if fraction >= 0.0 and fraction < best_fraction:
			best_fraction = fraction
			best_target = null
	for structure in _enemy_structures(projectile_team):
		if not _is_alive(structure):
			continue
		var fraction := _segment_rect_entry_fraction(from, to, _structure_obstacle_rect(structure))
		if fraction < 0.0:
			continue
		var current_id := int(best_target.get("spawn_id")) if best_target != null and is_instance_valid(best_target) and "spawn_id" in best_target else 2147483647
		var next_id := int(structure.get("spawn_id")) if "spawn_id" in structure else 2147483647
		if fraction < best_fraction - 0.000001 or (absf(fraction - best_fraction) <= 0.000001 and next_id < current_id):
			best_fraction = fraction
			best_target = structure
	if best_fraction > 1.0:
		return {}
	return {
		"target": best_target,
		"position": from.lerp(to, clampf(best_fraction, 0.0, 1.0)),
	}


func resolve_projectile_impact(projectile: Node, hit_target: Node, impact_position: Vector2) -> void:
	if projectile == null or hit_target == null or not is_instance_valid(projectile) or not _is_alive(hit_target):
		return
	var projectile_team := int(projectile.get("team"))
	var source_id := int(projectile.get("source_spawn_id"))
	var amount := int(projectile.get("damage"))
	var effects: Dictionary = projectile.get("effects")
	var splash_radius := float(projectile.get("splash_radius"))
	var pierce_width := float(projectile.get("pierce_width"))
	var targets: Array = []
	if splash_radius > 0.0:
		for candidate in _enemy_nodes(projectile_team):
			if _is_alive(candidate) and candidate.global_position.distance_to(impact_position) <= splash_radius:
				targets.append(candidate)
		if hit_target not in targets:
			targets.append(hit_target)
	elif pierce_width > 0.0:
		targets = Mechanics.pierce_targets(_enemy_nodes(projectile_team), projectile.get("origin_position"), impact_position, pierce_width)
		if hit_target not in targets:
			targets.append(hit_target)
	else:
		targets.append(hit_target)
	targets.sort_custom(func(a, b): return int(a.get("spawn_id")) < int(b.get("spawn_id")))
	for target in targets:
		queue_damage(target, amount, source_id, effects if target == hit_target else {})
	if event_log != null:
		event_log.record("projectile_hit", _simulation_step_count, _event_fields(_actor_for_spawn_id(source_id), hit_target, {
			"value": amount,
			"reason": "projectile_impact",
			"projectile_id": int(projectile.get("projectile_id")),
		}))


func _segment_rect_entry_fraction(from: Vector2, to: Vector2, rect: Rect2) -> float:
	var direction := to - from
	var t_min := 0.0
	var t_max := 1.0
	for axis in 2:
		var origin := from.x if axis == 0 else from.y
		var delta := direction.x if axis == 0 else direction.y
		var lower := rect.position.x if axis == 0 else rect.position.y
		var upper := rect.end.x if axis == 0 else rect.end.y
		if absf(delta) <= 0.000001:
			if origin < lower or origin > upper:
				return -1.0
			continue
		var first := (lower - origin) / delta
		var second := (upper - origin) / delta
		if first > second:
			var swap := first
			first = second
			second = swap
		t_min = maxf(t_min, first)
		t_max = minf(t_max, second)
		if t_min > t_max:
			return -1.0
	return t_min if t_max >= 0.0 and t_min <= 1.0 else -1.0


func queue_damage(target: Node, amount: int, source_spawn_id := 0, effects := {}) -> void:
	if target == null or amount <= 0 or not is_instance_valid(target):
		return
	_damage_sequence += 1
	var event_effects: Dictionary = effects if typeof(effects) == TYPE_DICTIONARY else {}
	_damage_queue.append({"target": target, "amount": amount, "source_id": source_spawn_id, "sequence": _damage_sequence, "effects": event_effects.duplicate(true)})


func queue_heal(target: Node, amount: int, source_spawn_id := 0) -> void:
	_queue_support("heal", target, amount, source_spawn_id)
	play_combat_feedback("heal", 30)


func queue_shield(target: Node, amount: int, source_spawn_id := 0) -> void:
	_queue_support("shield", target, amount, source_spawn_id)


func _queue_support(kind: String, target: Node, amount: int, source_spawn_id: int) -> void:
	if target == null or amount <= 0 or not is_instance_valid(target):
		return
	_support_sequence += 1
	_support_queue.append({"kind": kind, "target": target, "amount": amount, "source_id": source_spawn_id, "sequence": _support_sequence})

func _flush_damage_queue() -> void:
	if _damage_queue.is_empty():
		return
	_damage_queue.sort_custom(func(a, b):
		if int(a["source_id"]) == int(b["source_id"]):
			return int(a["sequence"]) < int(b["sequence"])
		return int(a["source_id"]) < int(b["source_id"])
	)
	var index := 0
	while index < _damage_queue.size():
		var event: Dictionary = _damage_queue[index]
		var target = event["target"]
		if is_instance_valid(target) and _is_alive(target):
			var source = _actor_for_spawn_id(int(event["source_id"]))
			var hp_before := int(target.get("hp"))
			target.take_damage(int(event["amount"]))
			if int(target.get("hp")) != hp_before:
				_last_damage_step = _simulation_step_count
			_record_core_pressure_events(source, target, hp_before, int(target.get("hp")))
			if _is_alive(target):
				var wound: Dictionary = event.get("effects", {}).get("wound", {})
				if not wound.is_empty() and target.has_method("apply_wound"):
					target.apply_wound(float(wound.get("reduction", 0.30)), float(wound.get("duration", 3.0)))
					event_log.record("wound_applied", _simulation_step_count, _event_fields(source, target, {
						"value": int(round(float(wound.get("reduction", 0.30)) * 100.0)),
						"reason": "sword_guard_hit",
					}))
				var slow: Dictionary = event.get("effects", {}).get("slow", {})
				if not slow.is_empty():
					Mechanics.apply_slow(target, float(slow.get("duration", 1.0)), float(slow.get("factor", 0.5)))
			elif source != null and is_instance_valid(source) and source.has_method("on_confirmed_kill"):
				source.on_confirmed_kill()
		index += 1
	_damage_queue.clear()


func _flush_support_queue() -> void:
	_support_queue.sort_custom(func(a, b):
		if int(a["source_id"]) == int(b["source_id"]):
			return int(a["sequence"]) < int(b["sequence"])
		return int(a["source_id"]) < int(b["source_id"])
	)
	for event in _support_queue:
		var target = event["target"]
		if not is_instance_valid(target) or not _is_alive(target):
			continue
		if str(event["kind"]) == "heal" and target.has_method("receive_heal"):
			target.receive_heal(int(event["amount"]))
		elif str(event["kind"]) == "shield" and target.has_method("apply_shield"):
			target.apply_shield(int(event["amount"]))
	_support_queue.clear()


func _actor_for_spawn_id(spawn_id: int):
	if spawn_id <= 0:
		return null
	for actor in _simulation_actors():
		if int(actor.get("spawn_id")) == spawn_id:
			return actor
	return null


func record_target_event(actor: Node, previous_target_id: int, next_target_id: int) -> void:
	if event_log == null or actor == null:
		return
	var target = instance_from_id(next_target_id) if next_target_id != 0 else null
	var type := "target_acquired" if previous_target_id == 0 and next_target_id != 0 else "target_changed"
	event_log.record(type, _simulation_step_count, _event_fields(actor, target, {
		"previous_target_instance_id": previous_target_id,
		"reason": "role_priority_retarget",
	}))


func _event_fields(source, target, extra := {}) -> Dictionary:
	var result := {}
	if source != null and is_instance_valid(source):
		result["team"] = int(source.get("team"))
		result["actor_id"] = str(source.get("id")) if "id" in source else "core"
		result["source_spawn_id"] = int(source.get("spawn_id")) if "spawn_id" in source else 0
		result["lane"] = _lane_for_position(source.global_position)
		result["position"] = {"x": source.global_position.x, "y": source.global_position.y}
	if target != null and is_instance_valid(target):
		result["affected_team"] = int(target.get("team"))
		result["target_id"] = str(target.get("id")) if "id" in target else "core"
		result["target_spawn_id"] = int(target.get("spawn_id")) if "spawn_id" in target else 0
	for key in extra:
		result[key] = extra[key]
	return result


func _lane_for_position(position: Vector2) -> String:
	var normalized_y := (position.y - _battle_rect.position.y) / _battle_rect.size.y
	if normalized_y < 0.333:
		return L10n.text("runtime.scripts.battle.battle_scene.0395.01")
	if normalized_y < 0.667:
		return L10n.text("runtime.scripts.battle.battle_scene.0397.01")
	return L10n.text("runtime.scripts.battle.battle_scene.0398.01")


func _record_core_pressure_events(source, target, hp_before: int, hp_after: int) -> void:
	if target != blue_base and target != red_base:
		return
	var affected_team := int(target.get("team"))
	if hp_after >= hp_before:
		return
	if not bool(_core_first_hit_seen[affected_team]):
		_core_first_hit_seen[affected_team] = true
		if has_node("/root/AudioFeedback"):
			get_node("/root/AudioFeedback").play_event("core_hit")
		event_log.record("core_first_hit", _simulation_step_count, _event_fields(source, target, {"value": hp_before - hp_after, "reason": "first_core_damage"}))
	var ratio := 1.0 - float(hp_after) / maxf(float(target.get("max_hp")), 1.0)
	for threshold in [25, 50, 75, 100]:
		if ratio + 0.0001 < float(threshold) / 100.0 or threshold in _core_thresholds_seen[affected_team]:
			continue
		_core_thresholds_seen[affected_team].append(threshold)
		event_log.record("core_pressure_threshold", _simulation_step_count, _event_fields(source, target, {"value": threshold, "reason": "core_damage_ratio"}))


func _detect_line_events() -> void:
	for unit in blue_units.get_children() + red_units.get_children():
		if not _is_alive(unit):
			continue
		var spawn_id := int(unit.get("spawn_id"))
		var enemy_team := TEAM_RED if int(unit.get("team")) == TEAM_BLUE else TEAM_BLUE
		if not _backline_breach_seen.has(spawn_id) and _backline_rect(enemy_team).has_point(unit.global_position):
			_backline_breach_seen[spawn_id] = true
			event_log.record("backline_breached", _simulation_step_count, _event_fields(unit, null, {"affected_team": enemy_team, "reason": "entered_enemy_backline"}))
		var crossed: bool = unit.global_position.x >= _red_deploy_rect.position.x if int(unit.get("team")) == TEAM_BLUE else unit.global_position.x <= _blue_deploy_rect.end.x
		if crossed and not _lane_breakthrough_seen.has(spawn_id):
			_lane_breakthrough_seen[spawn_id] = true
			event_log.record("lane_breakthrough", _simulation_step_count, _event_fields(unit, null, {"affected_team": enemy_team, "reason": "entered_enemy_deploy_zone"}))

func _simulation_actors() -> Array:
	var actors: Array = []
	actors.append_array(blue_units.get_children())
	actors.append_array(blue_buildings.get_children())
	actors.append_array(red_units.get_children())
	actors.append_array(red_buildings.get_children())
	actors.sort_custom(func(a, b):
		var a_id := int(a.get("spawn_id"))
		var b_id := int(b.get("spawn_id"))
		return a_id < b_id
	)
	return actors


func _simulation_buildings() -> Array:
	var buildings: Array = blue_buildings.get_children() + red_buildings.get_children()
	buildings.sort_custom(func(a, b): return int(a.get("spawn_id")) < int(b.get("spawn_id")))
	return buildings

func _apply_attack_speed_auras() -> void:
	for unit in blue_units.get_children() + red_units.get_children():
		if is_instance_valid(unit) and unit.has_method("set_attack_speed_factor"):
			unit.set_attack_speed_factor(1.0)
	for source in blue_units.get_children() + red_units.get_children():
		if not _is_alive(source) or str(source.get("id")) != "war_monk":
			continue
		var mechanics: Dictionary = source.get("mechanics")
		var aura: Dictionary = mechanics.get("attack_speed_aura", {})
		var radius := float(aura.get("radius", 0.0))
		var factor := clampf(1.0 - float(aura.get("ratio", 0.0)), 0.1, 1.0)
		for ally in _ally_units(int(source.get("team"))):
			if _is_alive(ally) and source.global_position.distance_to(ally.global_position) <= radius and ally.has_method("set_attack_speed_factor"):
				ally.set_attack_speed_factor(factor)

func _draw() -> void:
	_draw_battlefield()
	_draw_battle_hud()
	_draw_replay_debug()


func _draw_replay_debug() -> void:
	if replay_selected_spawn_id <= 0:
		return
	var selected = _actor_for_spawn_id(replay_selected_spawn_id)
	if selected == null or not _is_alive(selected):
		return
	var color := Color(0.30, 0.78, 1.0, 0.92) if int(selected.get("team")) == TEAM_BLUE else Color(1.0, 0.40, 0.30, 0.92)
	draw_arc(selected.global_position, 22.0, 0.0, TAU, 36, Color(1.0, 0.88, 0.28), 3.0)
	if replay_debug_targets and "target_id" in selected:
		var target_instance_id := int(selected.get("target_id"))
		var target = instance_from_id(target_instance_id) if target_instance_id != 0 else null
		if target != null and is_instance_valid(target):
			draw_line(selected.global_position, target.global_position, color, 2.5)
		var path: Array = selected.get("_path")
		var route := PackedVector2Array([selected.global_position])
		for point in path:
			route.append(point)
		if route.size() >= 2:
			draw_polyline(route, Color(color, 0.65), 2.0, true)
		if bool(selected.get("_has_engagement_anchor")):
			var anchor: Vector2 = selected.get("engagement_anchor")
			draw_arc(anchor, 10.0, 0.0, TAU, 24, Color(1.0, 0.78, 0.24, 0.88), 2.0)
	if replay_debug_ranges:
		if "attack_range" in selected:
			draw_arc(selected.global_position, float(selected.get("attack_range")), 0.0, TAU, 64, Color(color, 0.44), 1.5)
		for rect in _obstacle_rects():
			draw_rect(rect, Color(1.0, 0.38, 0.24, 0.20))
			draw_rect(rect, Color(1.0, 0.48, 0.28, 0.58), false, 1.5)

func _enemy_nodes(team: int) -> Array:
	return red_units.get_children() + red_buildings.get_children() if team == TEAM_BLUE else blue_units.get_children() + blue_buildings.get_children()

func _enemy_units(team: int) -> Array:
	return red_units.get_children() if team == TEAM_BLUE else blue_units.get_children()

func _ally_units(team: int) -> Array:
	return blue_units.get_children() if team == TEAM_BLUE else red_units.get_children()

func _is_alive(node) -> bool:
	return node != null and is_instance_valid(node) and node.has_method("take_damage") and not bool(node.get("is_dead"))

func _own_base(team: int):
	var base = blue_base if team == TEAM_BLUE else red_base
	return base if _is_alive(base) else null

func _enemy_base(team: int):
	var base = red_base if team == TEAM_BLUE else blue_base
	return base if _is_alive(base) else null

func _select_best(candidates: Array, ref_pos: Vector2, actor: Node = null):
	var best = null
	var best_d := INF
	var best_hp := INF
	var best_id := INF
	for c in candidates:
		if not _is_alive(c):
			continue
		var approach := target_approach_point(ref_pos, c)
		var direct := false
		var close_to_structure := false
		if actor != null:
			var direct_range := float(actor.get("attack_range")) if actor.get("attack_range") != null else 8.0
			var current_distance := combat_distance(actor, c)
			direct = current_distance <= direct_range + 1.0
			close_to_structure = is_structure_target(c) and current_distance <= direct_range + STRUCTURE_NAV_CLEARANCE
		if not direct and not close_to_structure and not is_reachable(ref_pos, approach):
			continue
		var d: float = combat_distance(actor, c) if direct or close_to_structure else path_distance(ref_pos, approach)
		var hp_val: int = int(c.get("hp"))
		var sid: int = int(c.get("spawn_id"))
		var better := false
		if d < best_d - 0.001:
			better = true
		elif d <= best_d + 0.001:
			if hp_val < best_hp:
				better = true
			elif hp_val == best_hp and sid < best_id:
				better = true
		if better:
			best = c
			best_d = d
			best_hp = hp_val
			best_id = sid
	return best

func nearest_enemy(actor: Node):
	# Archer kite 每帧调用：用直线距离选最近威胁（而非 path_distance）。
	# 理由：(1) kite 判断本身用直线距离比较，选「寻路最近」语义不一致；
	# (2) 每帧每候选跑 A* 是战斗卡顿主因之一。直线距离 O(1) 且 spawn_id 保确定性。
	var best = null
	var best_d := INF
	var best_id := INF
	for c in _enemy_nodes(actor.team):
		if not _is_alive(c):
			continue
		var d: float = actor.global_position.distance_to(c.global_position)
		var sid: int = int(c.get("spawn_id"))
		if d < best_d - 0.001 or (absf(d - best_d) <= 0.001 and sid < best_id):
			best = c
			best_d = d
			best_id = sid
	return best

# --- 地形效果 API（供单位/建筑查询） ---
func on_high_ground(pos: Vector2) -> bool:
	return false

func _on_ramp(pos: Vector2) -> bool:
	return false

func _is_ranged(actor: Node) -> bool:
	if actor == null or actor.get("attack_range") == null:
		return false
	var role := str(actor.get("role")) if actor.get("role") != null else ""
	return role in ["archer", "marksman"] or float(actor.get("attack_range")) > 100.0

func terrain_range_mult(actor: Node) -> float:
	return 1.0

func terrain_attack_mult(attacker: Node, target: Node) -> float:
	return 1.0

func terrain_move_factor(pos: Vector2) -> float:
	return 1.0

func is_walkable(pos: Vector2) -> bool:
	if not _movement_rect().has_point(pos):
		return false
	for rect in _obstacle_rects():
		if rect.has_point(pos):
			return false
	return true

func constrain_to_walkable(from_pos: Vector2, desired_pos: Vector2, actor: Node = null) -> Vector2:
	var movement_rect := _movement_rect()
	var bounded := Vector2(
		clampf(desired_pos.x, movement_rect.position.x, movement_rect.end.x - 0.01),
		clampf(desired_pos.y, movement_rect.position.y, movement_rect.end.y - 0.01)
	)
	if _movement_point_is_clear(bounded, actor):
		return bounded
	var x_only := Vector2(bounded.x, from_pos.y)
	if _movement_point_is_clear(x_only, actor):
		return x_only
	var y_only := Vector2(from_pos.x, bounded.y)
	if _movement_point_is_clear(y_only, actor):
		return y_only
	var pushed := _push_out_of_obstacles(bounded)
	if _movement_point_is_clear(pushed, actor):
		return pushed
	return from_pos


func clip_move_to_target_contact(from_pos: Vector2, desired_pos: Vector2, actor: Node, target: Node) -> Vector2:
	# A fixed simulation step can jump from just outside melee range to inside the
	# collision circle. The regular constraint then rejects the whole step and the
	# attacker can run in place forever. Only clip against the actor's current
	# target; clipping against every enemy changes crowd flow and combat balance.
	if actor == null or target == null or not is_instance_valid(actor) or not _is_alive(target):
		return from_pos
	if is_structure_target(target):
		return from_pos
	var offset: Vector2 = from_pos - target.global_position
	var start_distance := offset.length()
	if start_distance <= UNIT_CONTACT_DISTANCE + 0.01:
		return from_pos
	var movement: Vector2 = desired_pos - from_pos
	if movement.length_squared() <= 0.0001:
		return from_pos
	var direction := movement.normalized()
	var toward := -offset.normalized()
	if direction.dot(toward) <= 0.0:
		return from_pos
	var stop_distance := UNIT_CONTACT_DISTANCE + 0.01
	var travel := minf(movement.length(), start_distance - stop_distance)
	if travel <= 0.0:
		return from_pos
	var clipped := from_pos + direction * travel
	# The direction can include lane/separation steering, so validate the final
	# circle distance instead of assuming a purely radial approach.
	if clipped.distance_to(target.global_position) < stop_distance:
		var radial: Vector2 = target.global_position.direction_to(clipped)
		if radial.length_squared() <= 0.001:
			radial = -toward
		clipped = target.global_position + radial.normalized() * stop_distance
	if _movement_point_is_clear(clipped, actor):
		return clipped
	return from_pos


func _movement_point_is_clear(pos: Vector2, actor: Node) -> bool:
	if not is_walkable(pos):
		return false
	if actor == null or not is_instance_valid(actor):
		return true
	for enemy in _enemy_units(int(actor.get("team"))):
		if _is_alive(enemy) and pos.distance_to(enemy.global_position) < UNIT_CONTACT_DISTANCE:
			return false
	return true


func _movement_rect() -> Rect2:
	# Cores sit at the terminal depth of the battlefield. The visual margin behind
	# them is not playable space; allowing archers into it created endless loops
	# around an indestructible friendly obstacle.
	var left := _blue_core_position.x + 58.0
	var right := _red_core_position.x - 58.0
	return Rect2(Vector2(left, _battle_rect.position.y), Vector2(maxf(1.0, right - left), _battle_rect.size.y))

func obstacle_push(pos: Vector2, ignored_structure: Node = null) -> Vector2:
	var push := Vector2.ZERO
	var ignored_rect := Rect2()
	var has_ignored_rect := ignored_structure != null and is_instance_valid(ignored_structure) and is_structure_target(ignored_structure)
	if has_ignored_rect:
		ignored_rect = _structure_obstacle_rect(ignored_structure)
	for rect in _obstacle_rects():
		if has_ignored_rect and rect.position.is_equal_approx(ignored_rect.position) and rect.size.is_equal_approx(ignored_rect.size):
			continue
		var influence := rect.grow(56.0)
		if not influence.has_point(pos):
			continue
		var closest := _closest_point_on_rect(pos, rect)
		var away := closest.direction_to(pos)
		var distance := pos.distance_to(closest)
		if rect.has_point(pos):
			away = rect.get_center().direction_to(pos)
			if away.length_squared() <= 0.001:
				away = Vector2.RIGHT
			distance = 0.0
		var strength := clampf(1.0 - distance / 56.0, 0.0, 1.0)
		push += away.normalized() * strength
	return push.normalized() if push.length_squared() > 0.001 else Vector2.ZERO


func unit_separation_push(actor: Node, radius := 26.0) -> Vector2:
	if actor == null or not is_instance_valid(actor):
		return Vector2.ZERO
	var push := Vector2.ZERO
	var actor_id := int(actor.get("spawn_id"))
	for other in _ally_units(int(actor.get("team"))):
		if other == actor or not _is_alive(other):
			continue
		var offset: Vector2 = actor.global_position - other.global_position
		var distance := offset.length()
		if distance >= radius:
			continue
		if distance <= 0.001:
			# Stable opposite directions for exact overlaps; no random jitter.
			offset = Vector2.UP if actor_id < int(other.get("spawn_id")) else Vector2.DOWN
			distance = 0.0
		push += offset.normalized() * (1.0 - distance / radius)
	return push.normalized() if push.length_squared() > 0.001 else Vector2.ZERO


func contact_enemy_for(actor: Node, tolerance := 0.5):
	if actor == null or not is_instance_valid(actor):
		return null
	var best = null
	var best_distance := INF
	var best_id := INF
	for enemy in _enemy_units(int(actor.get("team"))):
		if not _is_alive(enemy):
			continue
		var distance: float = actor.global_position.distance_to(enemy.global_position)
		var enemy_id := int(enemy.get("spawn_id"))
		if distance > UNIT_CONTACT_DISTANCE + float(tolerance):
			continue
		if distance < best_distance - 0.001 or (absf(distance - best_distance) <= 0.001 and enemy_id < best_id):
			best = enemy
			best_distance = distance
			best_id = enemy_id
	return best


func has_line_of_sight(from: Vector2, to: Vector2) -> bool:
	for obstacle in _static_theater_obstacles:
		if _segment_intersects_rect(from, to, obstacle.grow(2.0)):
			return false
	return true


func has_clear_movement_segment(from: Vector2, to: Vector2) -> bool:
	# Close enemies can still stand on opposite sides of a river corner or a
	# building. Keep following A* until the continuous segment itself is clear;
	# straight-line distance alone is not enough to enter direct pursuit.
	for obstacle in _obstacle_rects():
		if _segment_intersects_rect(from, to, obstacle.grow(UNIT_COLLISION_RADIUS)):
			return false
	return true


func _segment_intersects_rect(from: Vector2, to: Vector2, rect: Rect2) -> bool:
	var direction := to - from
	var t_min := 0.0
	var t_max := 1.0
	for axis in 2:
		var origin := from.x if axis == 0 else from.y
		var delta := direction.x if axis == 0 else direction.y
		var lower := rect.position.x if axis == 0 else rect.position.y
		var upper := rect.end.x if axis == 0 else rect.end.y
		if absf(delta) <= 0.000001:
			if origin < lower or origin > upper:
				return false
			continue
		var first := (lower - origin) / delta
		var second := (upper - origin) / delta
		if first > second:
			var swap := first
			first = second
			second = swap
		t_min = maxf(t_min, first)
		t_max = minf(t_max, second)
		if t_min > t_max:
			return false
	return true

func combat_distance(actor: Node, target: Node) -> float:
	if actor == null or target == null:
		return INF
	var center_distance: float = actor.global_position.distance_to(target.global_position)
	if _is_ranged(actor) and not has_line_of_sight(actor.global_position, target.global_position):
		return center_distance + 10000.0
	if is_structure_target(target):
		# Structures use rectangular footprints. A radial approximation made soldiers
		# stand visibly beside a castle yet remain a pixel outside attack range forever.
		var closest := _closest_point_on_rect(actor.global_position, _structure_obstacle_rect(target))
		return actor.global_position.distance_to(closest)
	return maxf(0.0, center_distance - _target_collision_radius(target))


func is_structure_target(target) -> bool:
	if target == null:
		return false
	if target == blue_base or target == red_base:
		return true
	var target_id = target.get("id") if "id" in target else null
	return target_id != null and GameDB.type_for(str(target_id)) == GameDB.TYPE_BUILDING


func target_approach_point(from: Vector2, target) -> Vector2:
	if target == null or not is_instance_valid(target):
		return from
	if not is_structure_target(target):
		return target.global_position
	var rect := _structure_obstacle_rect(target)
	# Navigation obstacles are rasterized with one 12px safety cell. 18px could still
	# land inside the blocked goal cell after rounding, making a living core appear
	# unreachable to units already standing beside it. Two cells plus clearance keeps
	# the path goal legal; continuous movement still closes to actual attack range.
	var clearance := STRUCTURE_NAV_CLEARANCE
	var clamped_x := clampf(from.x, rect.position.x, rect.end.x)
	var clamped_y := clampf(from.y, rect.position.y, rect.end.y)
	var candidates: Array[Vector2] = [
		Vector2(rect.position.x - clearance, clamped_y),
		Vector2(rect.end.x + clearance, clamped_y),
		Vector2(clamped_x, rect.position.y - clearance),
		Vector2(clamped_x, rect.end.y + clearance),
	]
	var best := Vector2(-10000.0, -10000.0)
	var best_distance := INF
	for point in candidates:
		point = Vector2(
			clampf(point.x, _battle_rect.position.x + 2.0, _battle_rect.end.x - 2.0),
			clampf(point.y, _battle_rect.position.y + 2.0, _battle_rect.end.y - 2.0)
		)
		if not is_reachable(from, point):
			continue
		var distance := path_distance(from, point)
		if distance < best_distance - 0.001 or (absf(distance - best_distance) <= 0.001 and (point.y < best.y or (is_equal_approx(point.y, best.y) and point.x < best.x))):
			best = point
			best_distance = distance
	return best

func _target_collision_radius(target: Node) -> float:
	if target == blue_base or target == red_base:
		return 54.0
	var id = target.get("id") if target != null else null
	if id != null and GameDB.type_for(str(id)) == GameDB.TYPE_BUILDING:
		return GameDB.footprint_radius_for(str(id))
	return UNIT_COLLISION_RADIUS

func find_blocking_target_for(actor: Node, desired_pos: Vector2):
	if actor == null:
		return null
	var candidates := []
	for enemy in _enemy_units(int(actor.get("team"))):
		if _is_alive(enemy) and desired_pos.distance_to(enemy.global_position) <= UNIT_CONTACT_DISTANCE:
			candidates.append(enemy)
	if not candidates.is_empty():
		return _select_best(candidates, actor.global_position, actor)
	for structure in _enemy_structures(actor.team):
		if not _is_alive(structure):
			continue
		var rect := _structure_obstacle_rect(structure).grow(8.0)
		if rect.has_point(desired_pos):
			candidates.append(structure)
	if candidates.is_empty():
		for structure in _enemy_structures(actor.team):
			if not _is_alive(structure):
				continue
			var rect := _structure_obstacle_rect(structure).grow(8.0)
			var closest := _closest_point_on_rect(actor.global_position, rect)
			if actor.global_position.distance_to(closest) <= 58.0:
				candidates.append(structure)
	return _select_best(candidates, actor.global_position, actor)

func _obstacle_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = _static_theater_obstacles.duplicate()
	for building in blue_buildings.get_children() + red_buildings.get_children():
		if _is_alive(building):
			rects.append(_building_obstacle_rect(building))
	if _is_alive(blue_base):
		rects.append(_base_obstacle_rect(blue_base))
	if _is_alive(red_base):
		rects.append(_base_obstacle_rect(red_base))
	return rects


# 建筑和核心基地栅格化为动态阻塞格。建筑死亡阶段结束后重建，临时兵复用同一网格。
func _build_nav_grid() -> void:
	_nav_grid = BattleNavGrid.new(_battle_rect, 12.0)
	for obstacle in _static_theater_obstacles:
		_nav_grid.mark_blocked_rect(obstacle, 0.0)
	for building in blue_buildings.get_children() + red_buildings.get_children():
		if _is_alive(building):
			_nav_grid.mark_blocked_rect(_building_obstacle_rect(building))
	if _is_alive(blue_base):
		_nav_grid.mark_blocked_rect(_base_obstacle_rect(blue_base))
	if _is_alive(red_base):
		_nav_grid.mark_blocked_rect(_base_obstacle_rect(red_base))
	_nav_grid.finalize()
	for unit in blue_units.get_children() + red_units.get_children():
		if _is_alive(unit) and unit.has_method("on_navigation_changed"):
			unit.on_navigation_changed()


func find_path(from: Vector2, to: Vector2) -> Array[Vector2]:
	if _nav_grid == null:
		return []
	return _nav_grid.find_path(from, to)


func path_distance(from: Vector2, to: Vector2) -> float:
	if _nav_grid == null:
		return INF
	return _nav_grid.path_distance(from, to)


func is_reachable(from: Vector2, to: Vector2) -> bool:
	if _nav_grid == null:
		return false
	return _nav_grid.is_reachable(from, to)

func _enemy_structures(team: int) -> Array:
	var structures := []
	if team == TEAM_BLUE:
		structures.append_array(red_buildings.get_children())
		structures.append(red_base)
	else:
		structures.append_array(blue_buildings.get_children())
		structures.append(blue_base)
	return structures

func _structure_obstacle_rect(structure: Node) -> Rect2:
	if structure == blue_base or structure == red_base:
		return _base_obstacle_rect(structure)
	return _building_obstacle_rect(structure)

func _building_obstacle_rect(building: Node) -> Rect2:
	var id := str(building.get("id"))
	var size := GameDB.footprint_size_for(id)
	return Rect2(building.global_position - size * 0.5, size)

func _base_obstacle_rect(base: Node) -> Rect2:
	var size := Vector2(116.0, 96.0)
	return Rect2(base.global_position - size * 0.5, size)

func _push_out_of_obstacles(pos: Vector2) -> Vector2:
	var pushed := pos
	for rect in _obstacle_rects():
		if not rect.has_point(pushed):
			continue
		var distances := {
			"left": absf(pushed.x - rect.position.x),
			"right": absf(rect.end.x - pushed.x),
			"top": absf(pushed.y - rect.position.y),
			"bottom": absf(rect.end.y - pushed.y),
		}
		var side := "left"
		var best := INF
		for key in distances.keys():
			if float(distances[key]) < best:
				best = float(distances[key])
				side = str(key)
		match side:
			"left":
				pushed.x = rect.position.x - 2.0
			"right":
				pushed.x = rect.end.x + 2.0
			"top":
				pushed.y = rect.position.y - 2.0
			"bottom":
				pushed.y = rect.end.y + 2.0
	pushed.x = clampf(pushed.x, _battle_rect.position.x, _battle_rect.end.x)
	pushed.y = clampf(pushed.y, _battle_rect.position.y, _battle_rect.end.y)
	return pushed

func _closest_point_on_rect(pos: Vector2, rect: Rect2) -> Vector2:
	return Vector2(
		clampf(pos.x, rect.position.x, rect.end.x),
		clampf(pos.y, rect.position.y, rect.end.y)
	)

# 己方后排区 = 己方部署区深度后 35% 的纵深条带（靠 base 端）。策划案 §B.9。
func _backline_rect(team: int) -> Rect2:
	var deploy := _blue_deploy_rect if team == TEAM_BLUE else _red_deploy_rect
	var back_depth := deploy.size.x * 0.35
	if team == TEAM_BLUE:
		return Rect2(deploy.position.x, deploy.position.y, back_depth, deploy.size.y)
	return Rect2(deploy.end.x - back_depth, deploy.position.y, back_depth, deploy.size.y)

func find_target_for(actor: Node):
	var team: int = actor.team
	var enemies := _enemy_nodes(team)
	var taunt_target = Mechanics.find_taunt_target(enemies, actor.global_position)
	if _is_alive(taunt_target) and is_reachable(actor.global_position, target_approach_point(actor.global_position, taunt_target)):
		return taunt_target
	# Enemy soldiers physically block movement. Once in contact, resolve that unit
	# before resuming a distant role target; otherwise lancers phase through tanks.
	var contact_target = _contact_enemy_for(actor)
	if _is_alive(contact_target):
		return contact_target
	var role := str(actor.get("role"))
	var target = null
	if role == "lancer":
		# Lancers try to reach fragile backline units before collapsing onto the main fight.
		var priority := []
		for enemy in enemies:
			if not _is_alive(enemy):
				continue
			var enemy_role := str(enemy.get("role")) if enemy.get("role") != null else ""
			var enemy_id := str(enemy.get("id")) if enemy.get("id") != null else ""
			if enemy_role in ["archer", "monk", "marksman"] or enemy_id.contains("tower"):
				priority.append(enemy)
		target = _select_best(priority, actor.global_position, actor)
		if target == null:
			target = _select_best(enemies, actor.global_position, actor)
	elif role == "marksman":
		var priority := []
		for u in _enemy_units(team):
			if _is_alive(u) and str(u.get("role")) in ["monk", "marksman", "archer"]:
				priority.append(u)
		target = _select_best(priority, actor.global_position, actor)
		if target == null:
			target = _select_best(enemies, actor.global_position, actor)
	elif role == "duelist":
		target = _select_highest_damage_enemy(team, actor.global_position)
		if target == null:
			target = _select_best(enemies, actor.global_position, actor)
	elif role == "tank":
		var base = _own_base(team)
		var threats := []
		if is_instance_valid(base):
			for e in enemies:
				if _is_alive(e) and e.global_position.distance_to(base.global_position) <= 360.0:
					threats.append(e)
		target = _select_best(threats, actor.global_position, actor)
		if target == null:
			target = _select_best(_enemy_units(team), actor.global_position, actor)
	elif role == "warrior":
		# 策划案 §B.9：敌方进入己方后排（部署区深度后 35%）才拦截，而非近半战场。
		var base = _own_base(team)
		var back_rect := _backline_rect(team)
		var threats := []
		for e in enemies:
			if _is_alive(e) and back_rect.has_point(e.global_position):
				threats.append(e)
		if not threats.is_empty():
			var ref: Vector2 = base.global_position if is_instance_valid(base) else actor.global_position
			target = _select_best(threats, ref, actor)
		if target == null:
			target = _select_best(enemies, actor.global_position, actor)
	else:
		target = _select_best(enemies, actor.global_position, actor)
	if _is_alive(target):
		return target
	var enemy_core = _enemy_base(team)
	if _is_alive(enemy_core):
		var direct_range := float(actor.get("attack_range")) if actor.get("attack_range") != null else 8.0
		# Continuous movement may legitimately enter a padded navigation cell while
		# closing the last few pixels to a structure. Keep attacking from there even
		# though A* cannot use that cell as a new start node.
		if combat_distance(actor, enemy_core) <= direct_range + STRUCTURE_NAV_CLEARANCE:
			return enemy_core
		if is_reachable(actor.global_position, target_approach_point(actor.global_position, enemy_core)):
			return enemy_core
	return null


func _contact_enemy_for(actor: Node):
	var candidates := []
	for enemy in _enemy_units(int(actor.get("team"))):
		if _is_alive(enemy) and combat_distance(actor, enemy) <= float(actor.get("attack_range")) + 1.0:
			candidates.append(enemy)
	return _select_best(candidates, actor.global_position, actor)

func _select_highest_damage_enemy(team: int, ref_pos: Vector2):
	var best = null
	var best_damage := -INF
	var best_distance := INF
	for enemy in _enemy_units(team):
		if not _is_alive(enemy):
			continue
		var damage := float(enemy.get("damage")) if enemy.get("damage") != null else 0.0
		var distance := ref_pos.distance_to(enemy.global_position)
		if damage > best_damage + 0.001 or (absf(damage - best_damage) <= 0.001 and distance < best_distance):
			best = enemy
			best_damage = damage
			best_distance = distance
	return best

func find_target_id_for(actor: Node) -> int:
	var target = find_target_for(actor)
	return target.get_instance_id() if _is_alive(target) else 0

func find_heal_target(actor: Node, max_range := INF):
	var best = null
	var best_ratio := 0.999
	var best_distance := INF
	var best_id := INF
	for a in _ally_units(actor.team):
		if a == actor or not _is_alive(a):
			continue
		var mhp: float = float(a.get("max_hp"))
		if mhp <= 0.0:
			continue
		var ratio: float = float(a.get("hp")) / mhp
		if ratio >= 0.999:
			continue
		var distance: float = actor.global_position.distance_to(a.global_position)
		if distance > max_range:
			continue
		var sid: int = int(a.get("spawn_id"))
		if ratio < best_ratio - 0.001 \
		or (absf(ratio - best_ratio) <= 0.001 and distance < best_distance - 0.001) \
		or (absf(ratio - best_ratio) <= 0.001 and absf(distance - best_distance) <= 0.001 and sid < best_id):
			best = a
			best_ratio = ratio
			best_distance = distance
			best_id = sid
	return best

func find_heal_target_id(actor: Node) -> int:
	var target = find_heal_target(actor)
	return target.get_instance_id() if _is_alive(target) else 0


func find_heal_follow_target_id(actor: Node) -> int:
	var target = find_heal_target(actor)
	return target.get_instance_id() if _is_alive(target) else 0

func find_target_for_building(actor: Node, max_range: float):
	var enemies := red_units.get_children() + red_buildings.get_children() if actor.team == TEAM_BLUE else blue_units.get_children() + blue_buildings.get_children()
	var best = null
	var best_distance := INF
	for enemy in enemies:
		if enemy.has_method("take_damage") and not bool(enemy.get("is_dead")):
			var distance: float = actor.global_position.distance_to(enemy.global_position)
			if distance <= max_range and distance < best_distance and has_line_of_sight(actor.global_position, enemy.global_position):
				best = enemy
				best_distance = distance
	return best

func allies_for(actor: Node) -> Array:
	if actor.team == TEAM_BLUE:
		return blue_units.get_children()
	return red_units.get_children()

func _spawn_bases() -> void:
	blue_base = CoreBaseScene.instantiate()
	var core_hp := GameDB.rule_int("battle", "core_hp", 360)
	blue_base.setup(TEAM_BLUE, core_hp, preload("res://art/tiny_swords/buildings/blue/castle.png"))
	blue_base.battle_scene = self
	blue_base.global_position = _blue_core_position
	blue_base.destroyed.connect(_on_base_destroyed)
	add_child(blue_base)
	blue_base.sprite.scale = Vector2(0.52, 0.52)
	blue_base.health_bar.y_offset = -42.0

	red_base = CoreBaseScene.instantiate()
	var red_core_hp := core_hp
	if "enemy_core_plus_20" in challenge_modifiers:
		red_core_hp = int(round(float(core_hp) * 1.2))
	red_core_hp = int(round(float(red_core_hp) * clampf(enemy_core_hp_multiplier, 1.0, 1.5)))
	red_base.setup(TEAM_RED, red_core_hp, preload("res://art/tiny_swords/buildings/red/castle.png"))
	red_base.battle_scene = self
	red_base.global_position = _red_core_position
	red_base.destroyed.connect(_on_base_destroyed)
	add_child(red_base)
	red_base.sprite.scale = Vector2(0.52, 0.52)
	red_base.health_bar.y_offset = -42.0

func _spawn_loadout(team: int, entries: Array) -> void:
	var sorted_entries: Array[Dictionary] = []
	for order in entries.size():
		if typeof(entries[order]) != TYPE_DICTIONARY:
			continue
		var normalized: Dictionary = entries[order].duplicate(true)
		normalized["_source_order"] = order
		sorted_entries.append(normalized)
	sorted_entries.sort_custom(func(a: Dictionary, b: Dictionary):
		var a_pos := _entry_normalized_position(a)
		var b_pos := _entry_normalized_position(b)
		if not is_equal_approx(a_pos.y, b_pos.y):
			return a_pos.y < b_pos.y
		if not is_equal_approx(a_pos.x, b_pos.x):
			return a_pos.x < b_pos.x
		return int(a["_source_order"]) < int(b["_source_order"])
	)
	for entry in sorted_entries:
		var id := str(entry["id"])
		var pos := _entry_to_world(team, entry)
		var type := GameDB.type_for(id)
		if type == GameDB.TYPE_UNIT:
			var unit := _spawn_unit(team, id, pos)
			unit.set_formation(_entry_normalized_position(entry), pos)
		elif type == GameDB.TYPE_BUILDING:
			_spawn_building(team, id, pos)


func _entry_normalized_position(entry: Dictionary) -> Vector2:
	var position = entry.get("pos", Vector2.ZERO)
	if position is Vector2:
		return position
	if typeof(position) == TYPE_DICTIONARY:
		return Vector2(float(position.get("x", 0.0)), float(position.get("y", 0.0)))
	return Vector2.ZERO

func _spawn_unit(team: int, data, position: Vector2, temporary := false) -> Node:
	var unit := UnitActorScene.instantiate()
	_spawn_counter += 1
	unit.spawn_id = _spawn_counter
	unit.setup_unit(team, data, self)
	unit.is_temporary = temporary
	unit.global_position = position
	unit.set_formation(Vector2(0.5, 0.5), position)
	unit.died.connect(_on_unit_died)
	if team == TEAM_BLUE:
		blue_units.add_child(unit)
	else:
		red_units.add_child(unit)
	unit.set_physics_process(false)
	return unit

func _spawn_building(team: int, id: String, position: Vector2) -> Node:
	var building := BuildingActorScene.instantiate()
	_spawn_counter += 1
	building.spawn_id = _spawn_counter
	building.setup_building(team, id, self)
	building.global_position = position
	building.died.connect(_on_unit_died)
	if team == TEAM_BLUE:
		blue_buildings.add_child(building)
	else:
		red_buildings.add_child(building)
	building.set_physics_process(false)
	return building

func spawn_temporary_unit(team: int, id: String, position: Vector2, summoner_spawn_id := 0) -> Node:
	var unit := _spawn_unit(team, id, position, true)
	unit.summoner_spawn_id = summoner_spawn_id
	return unit


func temporary_spawn_position(spawner: Node) -> Vector2:
	# Barracks used to emit soldiers only 42 px from their centre. The largest
	# barracks footprint is 82 px wide, so red soldiers were born inside both the
	# sprite and its padded navigation obstacle and could never join the battle.
	var spawner_id := str(spawner.get("id"))
	var half_width: float = GameDB.footprint_size_for(spawner_id).x * 0.5
	var direction := 1.0 if int(spawner.get("team")) == TEAM_BLUE else -1.0
	var forward_x: float = spawner.global_position.x + direction * (half_width + 26.0)
	var candidates: Array[Vector2] = [
		Vector2(forward_x, spawner.global_position.y),
		Vector2(forward_x, spawner.global_position.y - 36.0),
		Vector2(forward_x, spawner.global_position.y + 36.0),
	]
	for candidate in candidates:
		candidate = Vector2(
			clampf(candidate.x, _battle_rect.position.x + 18.0, _battle_rect.end.x - 18.0),
			clampf(candidate.y, _battle_rect.position.y + 18.0, _battle_rect.end.y - 18.0)
		)
		var enemy_core = _enemy_base(int(spawner.get("team")))
		if not is_instance_valid(enemy_core):
			return candidate
		var approach := target_approach_point(candidate, enemy_core)
		if approach != Vector2(-10000.0, -10000.0) and is_reachable(candidate, approach):
			return candidate
	return candidates[0]


func temporary_spawn_count(summoner_spawn_id: int) -> int:
	var count := 0
	for unit in blue_units.get_children() + red_units.get_children():
		if _is_alive(unit) and bool(unit.get("is_temporary")) and int(unit.get("summoner_spawn_id")) == summoner_spawn_id:
			count += 1
	return count

func heal_ally_near(actor: Node, radius: float, amount: int) -> void:
	var allies := blue_units.get_children() if actor.team == TEAM_BLUE else red_units.get_children()
	var best: Node
	var lowest_ratio := 1.0
	for ally in allies:
		if ally.has_method("receive_heal") and not bool(ally.get("is_dead")):
			var distance: float = actor.global_position.distance_to(ally.global_position)
			var ratio: float = float(ally.get("hp")) / float(ally.get("max_hp"))
			if distance <= radius and ratio < lowest_ratio:
				best = ally
				lowest_ratio = ratio
	if best:
		queue_heal(best, amount, int(actor.get("spawn_id")))

func repair_ally_structure_near(actor: Node, radius: float, amount: int) -> bool:
	var structures := blue_buildings.get_children() if actor.team == TEAM_BLUE else red_buildings.get_children()
	var best: Node
	var lowest_ratio := 1.0
	for structure in structures:
		if structure != actor and _is_alive(structure) and structure.has_method("receive_heal"):
			var distance: float = actor.global_position.distance_to(structure.global_position)
			var ratio: float = float(structure.get("hp")) / float(structure.get("max_hp"))
			if distance <= radius and ratio < lowest_ratio:
				best = structure
				lowest_ratio = ratio
	if best:
		best.receive_heal(amount)
		return true
	return false

func apply_shield_near(actor: Node, radius: float, amount: int) -> void:
	if actor == null or amount <= 0:
		return
	for ally in allies_for(actor):
		if _is_alive(ally) and actor.global_position.distance_to(ally.global_position) <= radius:
			Mechanics.apply_shield(ally, amount)

func apply_warcry(team: int, origin: Vector2, warcry: Dictionary) -> void:
	var radius := float(warcry.get("radius", 180.0))
	var duration := float(warcry.get("duration", 5.0))
	var damage_bonus := int(warcry.get("damage_bonus", 0))
	var speed_ratio := float(warcry.get("speed_ratio", 0.0))
	for ally in _ally_units(team):
		if _is_alive(ally) and origin.distance_to(ally.global_position) <= radius and ally.has_method("set_temporary_combat_bonus"):
			ally.set_temporary_combat_bonus(damage_bonus, duration, speed_ratio)

func _on_unit_died(actor: Node) -> void:
	if actor != null:
		var actor_id := str(actor.get("id")) if "id" in actor else ""
		var actor_type := GameDB.type_for(actor_id)
		play_combat_feedback("building_down" if actor_type == GameDB.TYPE_BUILDING else "unit_down", 8)
		event_log.record("building_destroyed" if actor_type == GameDB.TYPE_BUILDING else "unit_died", _simulation_step_count, _event_fields(actor, null, {
			"affected_team": int(actor.get("team")),
			"reason": "hp_zero",
			"temporary": bool(actor.get("is_temporary")) if "is_temporary" in actor else false,
		}))
		if int(actor.get("team")) == TEAM_BLUE:
			red_kills += 1
		else:
			blue_kills += 1
		if "role" in actor:
			var role := str(actor.get("role"))
			if role in ["archer", "monk", "marksman"]:
				stats.mark_backline_died(int(actor.get("team")))
		if actor_id != "" and actor_type == GameDB.TYPE_BUILDING:
			_navigation_dirty = true
	_update_debug_label()


func play_combat_feedback(event_name: String, minimum_step_interval := 10) -> void:
	var last_step := int(_feedback_last_step.get(event_name, -100000))
	if _simulation_step_count - last_step < minimum_step_interval:
		return
	_feedback_last_step[event_name] = _simulation_step_count
	if has_node("/root/AudioFeedback"):
		get_node("/root/AudioFeedback").play_event(event_name)

func _record_damage(team: int, amount: int) -> void:
	stats.record_damage(team, amount)

func _record_heal(team: int, amount: int) -> void:
	stats.record_heal(team, amount)

func _on_base_destroyed(losing_team: int) -> void:
	if battle_over:
		return
	if losing_team not in _pending_destroyed_cores:
		_pending_destroyed_cores.append(losing_team)


func _resolve_pending_core_outcome() -> void:
	if battle_over or _pending_destroyed_cores.is_empty():
		return
	if TEAM_BLUE in _pending_destroyed_cores and TEAM_RED in _pending_destroyed_cores:
		var outcome := BattleOutcome.resolve_pressure(
			_pressure_for(TEAM_BLUE),
			_pressure_for(TEAM_RED),
			_simulation_step_count,
			GameDB.rule_float("battle", "timeout_core_damage_ratio_tolerance", 0.05)
		)
		outcome["details"]["same_step_double_core"] = true
		event_log.record("timeout_tiebreak_stage", _simulation_step_count, {"reason": str(outcome["outcome_reason"]), "value": int(outcome["winner_team"]), "same_step_double_core": true})
		_finish_battle(outcome)
	else:
		var losing_team: int = _pending_destroyed_cores[0]
		var winner_team := TEAM_RED if losing_team == TEAM_BLUE else TEAM_BLUE
		_finish_battle(BattleOutcome.winner(winner_team, "core_destroyed", _simulation_step_count, {"losing_team": losing_team}))
	_pending_destroyed_cores.clear()

func _on_battle_timeout() -> void:
	if battle_over:
		return
	var outcome := BattleOutcome.resolve_pressure(
		_pressure_for(TEAM_BLUE),
		_pressure_for(TEAM_RED),
		_simulation_step_count,
		GameDB.rule_float("battle", "timeout_core_damage_ratio_tolerance", 0.05)
	)
	event_log.record("timeout_tiebreak_stage", _simulation_step_count, {"reason": str(outcome["outcome_reason"]), "value": int(outcome["winner_team"])})
	_finish_battle(outcome)


func _resolve_static_stalemate() -> void:
	if _team_has_future_core_threat(TEAM_BLUE) or _team_has_future_core_threat(TEAM_RED):
		return
	# No living attacker and no surviving spawner means no future simulation step
	# can alter units, structures, or core pressure. Resolve by the exact formal
	# timeout hierarchy instead of making the player watch an inert field to 75s.
	var outcome := BattleOutcome.resolve_pressure(
		_pressure_for(TEAM_BLUE),
		_pressure_for(TEAM_RED),
		_simulation_step_count,
		GameDB.rule_float("battle", "timeout_core_damage_ratio_tolerance", 0.05)
	)
	var reason := str(outcome.get("outcome_reason", "exact_tie"))
	outcome["outcome_reason"] = "stalemate_" + reason.trim_prefix("timeout_")
	outcome["details"]["static_stalemate"] = true
	event_log.record("stalemate_resolved", _simulation_step_count, {"reason": str(outcome["outcome_reason"]), "value": int(outcome["winner_team"])})
	_finish_battle(outcome)


func _resolve_inactive_stalemate() -> void:
	var outcome := BattleOutcome.resolve_pressure(
		_pressure_for(TEAM_BLUE),
		_pressure_for(TEAM_RED),
		_simulation_step_count,
		GameDB.rule_float("battle", "timeout_core_damage_ratio_tolerance", 0.05)
	)
	var formal_reason := str(outcome.get("outcome_reason", "exact_tie"))
	# Frontline can still change while units walk, so only settle a hierarchy level
	# which cannot change without renewed damage. Fifteen quiet seconds exceeds one
	# full-field traversal at the formal movement pace.
	if formal_reason not in ["timeout_core_pressure", "timeout_power"]:
		return
	outcome["outcome_reason"] = "stalemate_" + formal_reason.trim_prefix("timeout_")
	outcome["details"]["inactive_stalemate"] = true
	event_log.record("stalemate_resolved", _simulation_step_count, {"reason": str(outcome["outcome_reason"]), "value": int(outcome["winner_team"])})
	_finish_battle(outcome)


func _team_has_future_core_threat(team: int) -> bool:
	var units := blue_units if team == TEAM_BLUE else red_units
	for unit in units.get_children():
		if _is_alive(unit) and int(unit.get("damage")) > 0:
			return true
	var buildings := blue_buildings if team == TEAM_BLUE else red_buildings
	for building in buildings.get_children():
		if _is_alive(building):
			var building_data = building.get("data")
			if typeof(building_data) == TYPE_DICTIONARY and building_data.has("spawn"):
				return true
	return false

func _base_hp_ratio(base: Node) -> float:
	if not is_instance_valid(base):
		return 0.0
	var max_base_hp := maxf(float(base.get("max_hp")), 1.0)
	return clampf(float(base.get("hp")) / max_base_hp, 0.0, 1.0)

func _base_damage_taken(base: Node) -> int:
	if not is_instance_valid(base):
		return 0
	return maxi(0, int(base.get("max_hp")) - int(base.get("hp")))

func _permanent_cp_total(team: int) -> int:
	var score := 0
	var units := blue_units if team == TEAM_BLUE else red_units
	for unit in units.get_children():
		if not bool(unit.get("is_temporary")):
			score += GameDB.combat_power_for(str(unit.get("id")))
	var buildings := blue_buildings if team == TEAM_BLUE else red_buildings
	for building in buildings.get_children():
		if not str(building.get("id")).begins_with("house"):
			score += GameDB.combat_power_for(str(building.get("id")))
	return score


func _alive_permanent_cp(team: int) -> int:
	var power := 0
	var units := blue_units if team == TEAM_BLUE else red_units
	for unit in units.get_children():
		if _is_alive(unit) and not bool(unit.get("is_temporary")):
			power += GameDB.combat_power_for(str(unit.get("id")))
	var buildings := blue_buildings if team == TEAM_BLUE else red_buildings
	for building in buildings.get_children():
		var id := str(building.get("id"))
		if _is_alive(building) and not id.begins_with("house"):
			power += GameDB.combat_power_for(id)
	return power


func _pressure_for(team: int) -> Dictionary:
	var enemy_team := TEAM_RED if team == TEAM_BLUE else TEAM_BLUE
	var enemy_base := red_base if team == TEAM_BLUE else blue_base
	var enemy_initial_cp := maxi(1, int(_initial_permanent_cp[enemy_team]))
	return {
		"core_damage_ratio": float(_base_damage_taken(enemy_base)) / maxf(float(enemy_base.get("max_hp")), 1.0),
		"permanent_loss_ratio": float(enemy_initial_cp - _alive_permanent_cp(enemy_team)) / float(enemy_initial_cp),
		"frontline_progress": _frontline_progress(team),
	}


func _frontline_progress(team: int) -> float:
	var units := blue_units if team == TEAM_BLUE else red_units
	var progress := 0.0
	for unit in units.get_children():
		if not _is_alive(unit) or bool(unit.get("is_temporary")):
			continue
		var normalized := (float(unit.global_position.x) - _battle_rect.position.x) / _battle_rect.size.x
		if team == TEAM_RED:
			normalized = 1.0 - normalized
		progress = maxf(progress, clampf(normalized, 0.0, 1.0))
	return progress

func _permanent_unit_count(team: int) -> int:
	var container := blue_units if team == TEAM_BLUE else red_units
	var count := 0
	for unit in container.get_children():
		if _is_alive(unit) and not bool(unit.get("is_temporary")):
			count += 1
	return count

func _alive_building_count(team: int) -> int:
	var container := blue_buildings if team == TEAM_BLUE else red_buildings
	var count := 0
	for building in container.get_children():
		if _is_alive(building):
			count += 1
	return count

func _team_name(team: int) -> String:
	return L10n.text("runtime.scripts.battle.battle_scene.1383.01") if team == TEAM_BLUE else L10n.text("runtime.scripts.battle.battle_scene.1383.02")


# Compatibility cleanup entry point used by older tests. Formal outcomes call _finish_battle directly.
func _end_battle(message: String) -> void:
	_finish_battle(BattleOutcome.winner(TEAM_RED, "test_cleanup", _simulation_step_count), message)


func _finish_battle(outcome: Dictionary, message_override := "") -> void:
	if battle_over:
		return
	battle_over = true
	Engine.time_scale = 1.0
	if _speed_button:
		_speed_button.text = L10n.text("runtime.scripts.battle.battle_scene.0149.01")
		_speed_button.disabled = true
	battle_timer.stop()
	_capture_checkpoint(true)
	var blue_won := int(outcome.get("winner_team", TEAM_RED)) == TEAM_BLUE
	var message := message_override if message_override != "" else _outcome_message(outcome)
	battle_message = message
	battle_report = _make_battle_report(outcome, message)
	result_panel.visible = true
	result_label.text = L10n.text("runtime.scripts.battle.battle_scene.1406.01") % [
		L10n.text("runtime.scripts.battle.battle_scene.1407.01") if blue_won else L10n.text("runtime.scripts.battle.battle_scene.1407.02"),
		message,
		int(battle_report["score"]),
		int(battle_report["blue_base_hp"]),
		int(battle_report["red_base_hp"]),
		int(battle_report["blue_kills"]),
		int(battle_report["red_kills"])
	]
	debug_label.text = L10n.text("runtime.scripts.battle.battle_scene.1415.01") % [message, elapsed, int(battle_report["score"])]
	if result_receiver.is_valid():
		result_receiver.call(blue_won, message, battle_report)


func _outcome_message(outcome: Dictionary) -> String:
	var winner_team := int(outcome.get("winner_team", TEAM_RED))
	match str(outcome.get("outcome_reason", "")):
		"core_destroyed": return L10n.text("runtime.scripts.battle.battle_scene.1423.01") % _team_name(winner_team)
		"timeout_core_pressure": return L10n.text("runtime.scripts.battle.battle_scene.1424.01") % _team_name(winner_team)
		"timeout_power": return L10n.text("runtime.scripts.battle.battle_scene.1425.01") % _team_name(winner_team)
		"timeout_frontline": return L10n.text("runtime.scripts.battle.battle_scene.1426.01") % _team_name(winner_team)
		"exact_tie": return L10n.text("runtime.scripts.battle.battle_scene.1427.01")
		_: return L10n.text("runtime.scripts.battle.battle_scene.1428.01") % _team_name(winner_team)


func _make_battle_report(outcome: Dictionary, message: String) -> Dictionary:
	var blue_won := int(outcome.get("winner_team", TEAM_RED)) == TEAM_BLUE
	var blue_base_hp := int(blue_base.get("hp")) if is_instance_valid(blue_base) else 0
	var red_base_hp := int(red_base.get("hp")) if is_instance_valid(red_base) else 0
	var blue_survivors := _permanent_unit_count(TEAM_BLUE)
	var blue_building_count := _alive_building_count(TEAM_BLUE)
	var remaining_time := maxf(0.0, _battle_duration - elapsed)
	var time_bonus := int(remaining_time * 4.0) if blue_won else 0
	var score := blue_kills * 60 + blue_survivors * 35 + blue_building_count * 45 + blue_base_hp * 2 + time_bonus
	if blue_won:
		score += 500
	else:
		if red_base_hp <= 120:
			score += 120
	var report := {
		"won": blue_won,
		"winner_team": int(outcome.get("winner_team", TEAM_RED)),
		"outcome_reason": str(outcome.get("outcome_reason", "")),
		"challenge_succeeded": bool(outcome.get("challenge_succeeded", false)),
		"final_step": int(outcome.get("final_step", _simulation_step_count)),
		"ruleset": str(outcome.get("ruleset", GameDB.RULES.get("ruleset", ""))),
		"theater_id": str(battle_context.get("theater_id", "greenfields")),
		"snapshot_a_id": str(battle_context.get("snapshot_a_id", "local_player")),
		"snapshot_b_id": str(battle_context.get("snapshot_b_id", "")),
		"outcome_details": outcome.get("details", {}).duplicate(true),
		"message": message,
		"score": score,
		"elapsed": elapsed,
		"blue_base_hp": blue_base_hp,
		"red_base_hp": red_base_hp,
		"blue_kills": blue_kills,
		"red_kills": red_kills,
		"blue_survivors": blue_survivors,
		"blue_buildings": blue_building_count,
		"time_bonus": time_bonus,
		"blue_damage": stats.damage_dealt_by(TEAM_BLUE),
		"red_damage": stats.damage_dealt_by(TEAM_RED),
		"blue_heal": int(stats.healing_done[TEAM_BLUE]),
		"red_heal": int(stats.healing_done[TEAM_RED]),
		"blue_backline_died": bool(stats.backline_died[TEAM_BLUE]),
		"red_backline_died": bool(stats.backline_died[TEAM_RED]),
		"loss_cause": stats.detect_loss_cause({"message": message}, TEAM_BLUE) if not blue_won else "",
		"event_log": event_log.ordered_events(),
		"checkpoints": replay_checkpoints.duplicate(true),
		"final_state_hash": _final_state_hash(),
	}
	report.merge(BattleReportBuilder.enrich(report), true)
	report["replay_document"] = ReplayService.build_document(
		blue_loadout,
		red_loadout,
		battle_context,
		report,
		report["event_log"],
		replay_checkpoints
	)
	return report


func _capture_checkpoint(force := false) -> void:
	if not force and not replay_checkpoints.is_empty() and int(replay_checkpoints[-1].get("step", -1)) == _simulation_step_count:
		return
	if force and not replay_checkpoints.is_empty() and int(replay_checkpoints[-1].get("step", -1)) == _simulation_step_count:
		replay_checkpoints[-1] = {"step": _simulation_step_count, "state": _battle_state_payload()}
		return
	replay_checkpoints.append({"step": _simulation_step_count, "state": _battle_state_payload()})


func _battle_state_payload() -> Dictionary:
	var actors: Array[Dictionary] = []
	for actor in _simulation_actors():
		if not is_instance_valid(actor):
			continue
		actors.append({
			"spawn_id": int(actor.get("spawn_id")),
			"id": str(actor.get("id")) if "id" in actor else "",
			"team": int(actor.get("team")),
			"hp": int(actor.get("hp")),
			"shield": int(actor.get("shield")),
			"dead": bool(actor.get("is_dead")),
			"temporary": bool(actor.get("is_temporary")) if "is_temporary" in actor else false,
			"x": roundi(actor.global_position.x * 100.0),
			"y": roundi(actor.global_position.y * 100.0),
			"target_spawn_id": _target_spawn_id_for(actor),
		})
	actors.sort_custom(func(a: Dictionary, b: Dictionary): return int(a["spawn_id"]) < int(b["spawn_id"]))
	var projectiles: Array[Dictionary] = []
	for projectile in _projectiles:
		if projectile != null and is_instance_valid(projectile) and projectile.has_method("state_payload"):
			projectiles.append(projectile.state_payload())
	projectiles.sort_custom(func(a: Dictionary, b: Dictionary): return int(a["projectile_id"]) < int(b["projectile_id"]))
	return {
		"step": _simulation_step_count,
		"blue_core_hp": int(blue_base.get("hp")) if is_instance_valid(blue_base) else 0,
		"red_core_hp": int(red_base.get("hp")) if is_instance_valid(red_base) else 0,
		"actors": actors,
		"projectiles": projectiles,
	}


func _target_spawn_id_for(actor: Node) -> int:
	if not "target_id" in actor:
		return 0
	var instance_id := int(actor.get("target_id"))
	var target = instance_from_id(instance_id) if instance_id != 0 else null
	return int(target.get("spawn_id")) if target != null and is_instance_valid(target) and "spawn_id" in target else 0


func _final_state_hash() -> String:
	return JSON.stringify(_battle_state_payload()).sha256_text()

func _update_debug_label() -> void:
	if battle_over:
		return
	debug_label.text = L10n.text("runtime.scripts.battle.battle_scene.1538.01") % [
		maxf(0.0, _battle_duration - elapsed),
		_permanent_unit_count(TEAM_BLUE),
		_alive_building_count(TEAM_BLUE),
		blue_kills,
		_permanent_unit_count(TEAM_RED),
		_alive_building_count(TEAM_RED),
		red_kills,
	]

func _entry_to_world(team: int, entry: Dictionary) -> Vector2:
	return _field_pos_to_world(team, _entry_normalized_position(entry))

func _field_pos_to_world(team: int, field_pos: Vector2) -> Vector2:
	var zone := _spawn_zone_for(team)
	var x := zone.position.x + field_pos.x * zone.size.x
	if team == TEAM_RED:
		x = zone.end.x - field_pos.x * zone.size.x
	var y := zone.position.y + field_pos.y * zone.size.y
	return Vector2(x, y)

func _spawn_zone_for(team: int) -> Rect2:
	if team == TEAM_BLUE:
		return _blue_deploy_rect
	return _red_deploy_rect

func _draw_battlefield() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(1280, 720)), Color(0.08, 0.15, 0.12))
	var terrain_map := _terrain_texture()
	if terrain_map:
		draw_texture_rect(terrain_map, Rect2(Vector2.ZERO, Vector2(1280, 720)), false)

func _terrain_texture() -> Texture2D:
	if _terrain_texture_cache:
		return _terrain_texture_cache
	var texture := ResourceLoader.load(_terrain_map_path, "Texture2D") as Texture2D
	if texture:
		_terrain_texture_cache = texture
		return _terrain_texture_cache
	push_warning("Failed to load terrain map texture: %s" % _terrain_map_path)
	return null

func _draw_battle_hud() -> void:
	draw_rect(Rect2(Vector2(18, 14), Vector2(1244, 54)), Color(0.08, 0.13, 0.10, 0.90))
	draw_rect(Rect2(Vector2(18, 14), Vector2(1244, 54)), Color(0.28, 0.45, 0.34, 0.95), false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(34, 48), L10n.text("runtime.scripts.battle.battle_scene.1583.01") % maxf(0.0, _battle_duration - elapsed), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.94, 0.98, 0.88))
	draw_string(ThemeDB.fallback_font, Vector2(232, 48), L10n.text("runtime.scripts.battle.battle_scene.1584.01") % [_permanent_unit_count(TEAM_BLUE), _alive_building_count(TEAM_BLUE), blue_kills], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.70, 0.88, 1.0))
	draw_string(ThemeDB.fallback_font, Vector2(742, 48), L10n.text("runtime.scripts.battle.battle_scene.1585.01") % [_permanent_unit_count(TEAM_RED), _alive_building_count(TEAM_RED), red_kills], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.72, 0.68))
	_draw_core_bar(Vector2(90, 78), L10n.text("runtime.scripts.battle.battle_scene.1586.01"), _hp_ratio(blue_base), Color(0.28, 0.68, 1.0))
	_draw_core_bar(Vector2(990, 78), L10n.text("runtime.scripts.battle.battle_scene.1587.01"), _hp_ratio(red_base), Color(1.0, 0.34, 0.30))
	if elapsed < 1.2 and not battle_over:
		draw_string(ThemeDB.fallback_font, Vector2(568, 360), L10n.text("runtime.scripts.battle.battle_scene.1589.01"), HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(1.0, 0.92, 0.52))

func _draw_core_bar(pos: Vector2, label: String, ratio: float, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, pos + Vector2(0, -8), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_rect(Rect2(pos + Vector2(0, 4), Vector2(190, 12)), Color(0.09, 0.10, 0.09, 0.95))
	draw_rect(Rect2(pos + Vector2(0, 4), Vector2(190.0 * ratio, 12)), color)
	draw_rect(Rect2(pos + Vector2(0, 4), Vector2(190, 12)), Color(0.95, 0.95, 0.85, 0.6), false, 1.0)

func _hp_ratio(actor: Node) -> float:
	if not is_instance_valid(actor):
		return 0.0
	return clampf(float(actor.get("hp")) / float(actor.get("max_hp")), 0.0, 1.0)

func _draw_lane(from: Vector2, to: Vector2, width: float) -> void:
	draw_line(from + Vector2(0, 8), to + Vector2(0, 8), Color(0.04, 0.06, 0.04, 0.18), width + 8.0)
	draw_line(from, to, Color(0.26, 0.22, 0.16, 0.72), width)
	draw_line(from, to, Color(0.56, 0.46, 0.29, 0.50), maxf(width - 20.0, 4.0))
	draw_line(from, to, Color(0.80, 0.70, 0.44, 0.20), 3.0)

func _draw_water_feature(area: Rect2) -> void:
	draw_rect(area.grow(8.0), Color(0.05, 0.13, 0.13, 0.36))
	_draw_tiled_texture("res://art/tiny_swords/terrain/tileset/water.png", area, Vector2(96, 48), Color(0.78, 0.96, 1.0, 0.82))
	draw_rect(area, Color(0.32, 0.70, 0.78, 0.20), false, 2.0)

func _draw_base_pad(center: Vector2, color: Color) -> void:
	var pad := Rect2(center - Vector2(106, 76), Vector2(212, 152))
	draw_rect(pad, Color(0.06, 0.08, 0.06, 0.26))
	draw_line(pad.position + Vector2(24, 116), pad.end - Vector2(24, 34), Color(0.56, 0.46, 0.28, 0.52), 28.0)
	draw_rect(pad, Color(color.r, color.g, color.b, 0.24), false, 2.0)

func _draw_camp_zone(zone: Rect2, color: Color, label: String) -> void:
	draw_rect(zone, Color(color.r * 0.35, color.g * 0.35, color.b * 0.35, 0.18))
	draw_rect(zone, Color(color.r, color.g, color.b, 0.34), false, 2.0)
	var back_x := zone.position.x
	var front_x := zone.end.x
	draw_line(Vector2(back_x, zone.position.y), Vector2(back_x, zone.end.y), Color(color.r, color.g, color.b, 0.25), 2.0)
	draw_line(Vector2(front_x, zone.position.y), Vector2(front_x, zone.end.y), Color(1.0, 0.94, 0.68, 0.34), 2.0)
	draw_string(ThemeDB.fallback_font, zone.position + Vector2(10, -10), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.92, 0.96, 0.86, 0.88))

func _draw_midfield_props() -> void:
	_draw_sprite_region("res://art/tiny_swords/terrain/tree3.png", Rect2(Vector2.ZERO, Vector2(192, 192)), Rect2(Vector2(66, 104), Vector2(104, 104)))
	_draw_sprite_region("res://art/tiny_swords/terrain/tree2.png", Rect2(Vector2.ZERO, Vector2(192, 192)), Rect2(Vector2(156, 560), Vector2(76, 76)))
	_draw_sprite_region("res://art/tiny_swords/terrain/tree1.png", Rect2(Vector2.ZERO, Vector2(192, 192)), Rect2(Vector2(1070, 108), Vector2(96, 96)))
	_draw_sprite_region("res://art/tiny_swords/terrain/tree3.png", Rect2(Vector2.ZERO, Vector2(192, 192)), Rect2(Vector2(1132, 548), Vector2(84, 84)))
	_draw_static_texture("res://art/tiny_swords/terrain/rock1.png", Rect2(Vector2(586, 268), Vector2(42, 36)))
	_draw_static_texture("res://art/tiny_swords/terrain/rock1.png", Rect2(Vector2(668, 480), Vector2(36, 32)))
	_draw_static_texture("res://art/tiny_swords/terrain/stump1.png", Rect2(Vector2(520, 514), Vector2(42, 36)))
	_draw_static_texture("res://art/tiny_swords/terrain/bush1.png", Rect2(Vector2(596, 150), Vector2(70, 44)))
	_draw_static_texture("res://art/tiny_swords/terrain/bush2.png", Rect2(Vector2(650, 560), Vector2(78, 48)))
	_draw_static_texture("res://art/tiny_swords/terrain/gold_resource.png", Rect2(Vector2(604, 350), Vector2(46, 46)))
	_draw_static_texture("res://art/tiny_swords/terrain/gold_resource.png", Rect2(Vector2(648, 378), Vector2(34, 34)))

func _draw_static_texture(path: String, rect: Rect2) -> void:
	var texture: Texture2D = load(path)
	if texture:
		draw_texture_rect(texture, rect, false)

func _draw_texture_region(path: String, source: Rect2, dest: Rect2, modulate := Color.WHITE) -> void:
	var texture: Texture2D = load(path)
	if texture:
		draw_texture_rect_region(texture, dest, source, modulate)

func _draw_sprite_region(path: String, source: Rect2, dest: Rect2) -> void:
	_draw_texture_region(path, source, dest)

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

func _default_blue_loadout() -> Array:
	return [
		{"id": "warrior", "pos": Vector2(0.36, 0.38)},
		{"id": "pawn", "pos": Vector2(0.36, 0.64)},
		{"id": "archer", "pos": Vector2(0.18, 0.38)},
		{"id": "archer", "pos": Vector2(0.18, 0.64)},
	]

func _default_red_loadout() -> Array:
	return [
		{"id": "warrior", "pos": Vector2(0.36, 0.38)},
		{"id": "pawn", "pos": Vector2(0.36, 0.64)},
		{"id": "pawn", "pos": Vector2(0.18, 0.80)},
		{"id": "archer", "pos": Vector2(0.18, 0.38)},
	]

func _apply_banner_buffs() -> void:
	_apply_banner_buff_for(TEAM_BLUE)
	_apply_banner_buff_for(TEAM_RED)

func _apply_banner_buff_for(team: int) -> void:
	var buildings := blue_buildings.get_children() if team == TEAM_BLUE else red_buildings.get_children()
	var units := blue_units.get_children() if team == TEAM_BLUE else red_units.get_children()
	for building in buildings:
		if str(building.get("id")).contains("banner"):
			var data: Dictionary = building.get("data")
			for unit in units:
				if unit.global_position.distance_to(building.global_position) <= float(data.get("buff_radius", 0.0)):
					var warcry: Dictionary = data.get("mechanics", {}).get("warcry", {})
					if not warcry.is_empty() and unit.has_method("set_temporary_combat_bonus"):
						var bonus := int(round(float(unit.get("damage")) * float(warcry.get("attack_ratio", 0.0))))
						unit.set_temporary_combat_bonus(bonus, float(warcry.get("duration", 10.0)), float(warcry.get("speed_ratio", 0.0)))
					else:
						unit.add_damage_bonus(int(data.get("buff_damage", 0)))
					var shield_amount := int(data.get("mechanics", {}).get("shield_amount", 0))
					if shield_amount > 0:
						Mechanics.apply_shield(unit, shield_amount)
