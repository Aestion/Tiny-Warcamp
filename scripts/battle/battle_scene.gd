extends Node2D

const UnitActorScene := preload("res://scenes/battle/unit_actor.tscn")
const CoreBaseScene := preload("res://scenes/battle/core_base_actor.tscn")
const BuildingActorScene := preload("res://scenes/battle/building_actor.tscn")

const PAWN := preload("res://data/units/pawn.tres")
const WARRIOR := preload("res://data/units/warrior.tres")
const ARCHER := preload("res://data/units/archer.tres")
const Mechanics = preload("res://scripts/battle/mechanics.gd")
const BattleStats = preload("res://scripts/battle/battle_stats.gd")
const BattleNavGrid = preload("res://scripts/battle/battle_nav_grid.gd")
const TEAM_BLUE := 0
const TEAM_RED := 1
const BATTLE_RECT := Rect2(Vector2(42, 92), Vector2(1196, 548))
const BLUE_DEPLOY_RECT := Rect2(Vector2(210, 164), Vector2(350, 380))
const RED_DEPLOY_RECT := Rect2(Vector2(720, 164), Vector2(350, 380))
const TERRAIN_MAP_PATH := "res://art/tiny_swords/maps/battle_terrain_layout_A_bg.png"
# Flat battlefield: the current art is an open grass field, so movement only
# clamps to the battle rectangle. No invisible high-ground or obstacle data.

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
var blue_loadout: Array = []
var red_loadout: Array = []
var battle_message := "战斗开始"
var battle_report := {}
var stats := BattleStats.new()
var _spawn_counter := 0
var blue_kills := 0
var red_kills := 0
var _terrain_texture_cache: Texture2D
var _speed_index := 0
var _speed_button: Button
var _speed_values := [1.0, 2.0, 3.0]
var _nav_grid: BattleNavGrid

func _ready() -> void:
	_apply_ui_style()
	_create_speed_button()
	background.visible = false
	midline.visible = false
	result_panel.visible = false
	if blue_loadout.is_empty():
		blue_loadout = _default_blue_loadout()
	if red_loadout.is_empty():
		red_loadout = _default_red_loadout()
	_spawn_bases()
	_spawn_loadout(TEAM_BLUE, blue_loadout)
	_spawn_loadout(TEAM_RED, red_loadout)
	_build_nav_grid()
	_apply_banner_buffs()
	battle_timer.timeout.connect(_on_battle_timeout)
	battle_timer.start()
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
	_speed_button.position = Vector2(1136, 22)
	_speed_button.size = Vector2(92, 34)
	_speed_button.custom_minimum_size = Vector2(92, 34)
	_speed_button.text = "速度 1x"
	_speed_button.focus_mode = Control.FOCUS_NONE
	_speed_button.pressed.connect(_cycle_battle_speed)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.20, 0.16, 0.96)
	normal.border_width_left = 2
	normal.border_width_top = 2
	normal.border_width_right = 2
	normal.border_width_bottom = 2
	normal.border_color = Color(0.86, 0.74, 0.32, 0.90)
	normal.corner_radius_top_left = 5
	normal.corner_radius_top_right = 5
	normal.corner_radius_bottom_left = 5
	normal.corner_radius_bottom_right = 5
	var hover := normal.duplicate()
	hover.bg_color = Color(0.18, 0.28, 0.21, 0.98)
	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.08, 0.14, 0.11, 0.98)
	_speed_button.add_theme_stylebox_override("normal", normal)
	_speed_button.add_theme_stylebox_override("hover", hover)
	_speed_button.add_theme_stylebox_override("pressed", pressed)
	_speed_button.add_theme_color_override("font_color", Color(1.0, 0.93, 0.66))
	_speed_button.add_theme_font_size_override("font_size", 16)
	$CanvasLayer.add_child(_speed_button)
	_apply_battle_speed()

func _cycle_battle_speed() -> void:
	if battle_over:
		return
	_speed_index = (_speed_index + 1) % _speed_values.size()
	_apply_battle_speed()

func _apply_battle_speed() -> void:
	var speed := float(_speed_values[_speed_index])
	Engine.time_scale = speed
	if _speed_button:
		_speed_button.text = "速度 %dx" % int(speed)

func configure(player_entries: Array, enemy_entries: Array, callback: Callable = Callable()) -> void:
	blue_loadout = player_entries
	red_loadout = enemy_entries
	result_receiver = callback

func _process(delta: float) -> void:
	if battle_over:
		return
	elapsed += delta
	_update_debug_label()
	queue_redraw()

func _draw() -> void:
	_draw_battlefield()
	_draw_battle_hud()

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

func _select_best(candidates: Array, ref_pos: Vector2):
	var best = null
	var best_d := INF
	var best_hp := INF
	var best_id := INF
	for c in candidates:
		if not _is_alive(c):
			continue
		var d: float = path_distance(ref_pos, Vector2(c.global_position))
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
	return _select_best(_enemy_nodes(actor.team), actor.global_position)

# --- 地形效果 API（供单位/建筑查询） ---
func on_high_ground(pos: Vector2) -> bool:
	return false

func _on_ramp(pos: Vector2) -> bool:
	return false

func _is_ranged(actor: Node) -> bool:
	if actor == null or actor.get("attack_range") == null:
		return false
	return float(actor.get("attack_range")) > 100.0

func terrain_range_mult(actor: Node) -> float:
	return 1.0

func terrain_attack_mult(attacker: Node, target: Node) -> float:
	return 1.0

func terrain_move_factor(pos: Vector2) -> float:
	return 1.0

func is_walkable(pos: Vector2) -> bool:
	if not BATTLE_RECT.has_point(pos):
		return false
	for rect in _obstacle_rects():
		if rect.has_point(pos):
			return false
	return true

func constrain_to_walkable(from_pos: Vector2, desired_pos: Vector2) -> Vector2:
	var bounded := Vector2(
		clampf(desired_pos.x, BATTLE_RECT.position.x, BATTLE_RECT.end.x),
		clampf(desired_pos.y, BATTLE_RECT.position.y, BATTLE_RECT.end.y)
	)
	if is_walkable(bounded):
		return bounded
	var x_only := Vector2(bounded.x, from_pos.y)
	if is_walkable(x_only):
		return x_only
	var y_only := Vector2(from_pos.x, bounded.y)
	if is_walkable(y_only):
		return y_only
	var pushed := _push_out_of_obstacles(bounded)
	if is_walkable(pushed):
		return pushed
	return from_pos

func obstacle_push(pos: Vector2) -> Vector2:
	var push := Vector2.ZERO
	for rect in _obstacle_rects():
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

func combat_distance(actor: Node, target: Node) -> float:
	if actor == null or target == null:
		return INF
	var center_distance: float = actor.global_position.distance_to(target.global_position)
	return maxf(0.0, center_distance - _target_collision_radius(target))

func _target_collision_radius(target: Node) -> float:
	if target == blue_base or target == red_base:
		return 54.0
	var id = target.get("id") if target != null else null
	if id != null and GameDB.type_for(str(id)) == GameDB.TYPE_BUILDING:
		return GameDB.footprint_radius_for(str(id))
	return 0.0

func find_blocking_target_for(actor: Node, desired_pos: Vector2):
	if actor == null:
		return null
	var candidates := []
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
	return _select_best(candidates, actor.global_position)

func _obstacle_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for building in blue_buildings.get_children() + red_buildings.get_children():
		if _is_alive(building):
			rects.append(_building_obstacle_rect(building))
	if _is_alive(blue_base):
		rects.append(_base_obstacle_rect(blue_base))
	if _is_alive(red_base):
		rects.append(_base_obstacle_rect(red_base))
	return rects


# P1 导航网格：把所有建筑 + 核心基地栅格化为阻塞格（默认 +1 格 padding）。
# 战中建筑不动，网格静态；临时兵用同一网格。
func _build_nav_grid() -> void:
	_nav_grid = BattleNavGrid.new(BATTLE_RECT, 12.0)
	for building in blue_buildings.get_children() + red_buildings.get_children():
		if _is_alive(building):
			_nav_grid.mark_blocked_rect(_building_obstacle_rect(building))
	if _is_alive(blue_base):
		_nav_grid.mark_blocked_rect(_base_obstacle_rect(blue_base))
	if _is_alive(red_base):
		_nav_grid.mark_blocked_rect(_base_obstacle_rect(red_base))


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
	pushed.x = clampf(pushed.x, BATTLE_RECT.position.x, BATTLE_RECT.end.x)
	pushed.y = clampf(pushed.y, BATTLE_RECT.position.y, BATTLE_RECT.end.y)
	return pushed

func _closest_point_on_rect(pos: Vector2, rect: Rect2) -> Vector2:
	return Vector2(
		clampf(pos.x, rect.position.x, rect.end.x),
		clampf(pos.y, rect.position.y, rect.end.y)
	)

func find_target_for(actor: Node):
	var team: int = actor.team
	var enemies := _enemy_nodes(team)
	var taunt_target = Mechanics.find_taunt_target(enemies, actor.global_position)
	if _is_alive(taunt_target):
		return taunt_target
	var role := str(actor.get("role"))
	var target = null
	if role == "lancer":
		# Lancers try to reach fragile backline units before collapsing onto the main fight.
		var priority := []
		for u in _enemy_units(team):
			if _is_alive(u) and str(u.get("role")) in ["archer", "monk"]:
				priority.append(u)
		target = _select_best(priority, actor.global_position)
		if target == null:
			target = _select_best(enemies, actor.global_position)
	elif role == "marksman":
		var priority := []
		for u in _enemy_units(team):
			if _is_alive(u) and str(u.get("role")) in ["monk", "marksman", "archer"]:
				priority.append(u)
		target = _select_best(priority, actor.global_position)
		if target == null:
			target = _select_best(enemies, actor.global_position)
	elif role == "duelist":
		target = _select_highest_damage_enemy(team, actor.global_position)
		if target == null:
			target = _select_best(enemies, actor.global_position)
	elif role == "tank":
		var base = _own_base(team)
		var threats := []
		if is_instance_valid(base):
			for e in enemies:
				if _is_alive(e) and e.global_position.distance_to(base.global_position) <= 360.0:
					threats.append(e)
		target = _select_best(threats, actor.global_position)
		if target == null:
			target = _select_best(_enemy_units(team), actor.global_position)
	elif role == "warrior":
		var base = _own_base(team)
		if is_instance_valid(base) and is_instance_valid(blue_base) and is_instance_valid(red_base):
			var zone = blue_base.global_position.distance_to(red_base.global_position) * 0.5
			var threats := []
			for e in enemies:
				if _is_alive(e) and e.global_position.distance_to(base.global_position) <= zone:
					threats.append(e)
			if not threats.is_empty():
				target = _select_best(threats, base.global_position)
		if target == null:
			target = _select_best(enemies, actor.global_position)
	else:
		target = _select_best(enemies, actor.global_position)
	if _is_alive(target):
		return target
	return _enemy_base(team)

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

func find_heal_target(actor: Node):
	var best = null
	var best_ratio := 0.999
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
		var sid: int = int(a.get("spawn_id"))
		if ratio < best_ratio - 0.001 or (absf(ratio - best_ratio) <= 0.001 and sid < best_id):
			best = a
			best_ratio = ratio
			best_id = sid
	return best

func find_heal_target_id(actor: Node) -> int:
	var target = find_heal_target(actor)
	return target.get_instance_id() if _is_alive(target) else 0

func find_target_for_building(actor: Node, max_range: float):
	var enemies := red_units.get_children() + red_buildings.get_children() if actor.team == TEAM_BLUE else blue_units.get_children() + blue_buildings.get_children()
	var best = null
	var best_distance := INF
	for enemy in enemies:
		if enemy.has_method("take_damage") and not bool(enemy.get("is_dead")):
			var distance: float = actor.global_position.distance_to(enemy.global_position)
			if distance <= max_range and distance < best_distance:
				best = enemy
				best_distance = distance
	return best

func allies_for(actor: Node) -> Array:
	if actor.team == TEAM_BLUE:
		return blue_units.get_children()
	return red_units.get_children()

func _spawn_bases() -> void:
	blue_base = CoreBaseScene.instantiate()
	blue_base.setup(TEAM_BLUE, 360, preload("res://art/tiny_swords/buildings/blue/castle.png"))
	blue_base.battle_scene = self
	blue_base.global_position = Vector2(112, 384)
	blue_base.destroyed.connect(_on_base_destroyed)
	add_child(blue_base)
	blue_base.sprite.scale = Vector2(0.52, 0.52)
	blue_base.health_bar.y_offset = -42.0

	red_base = CoreBaseScene.instantiate()
	red_base.setup(TEAM_RED, 360, preload("res://art/tiny_swords/buildings/red/castle.png"))
	red_base.battle_scene = self
	red_base.global_position = Vector2(1168, 384)
	red_base.destroyed.connect(_on_base_destroyed)
	add_child(red_base)
	red_base.sprite.scale = Vector2(0.52, 0.52)
	red_base.health_bar.y_offset = -42.0

func _spawn_loadout(team: int, entries: Array) -> void:
	for entry in entries:
		var id := str(entry["id"])
		var pos := _entry_to_world(team, entry)
		var type := GameDB.type_for(id)
		if type == GameDB.TYPE_UNIT:
			var unit := _spawn_unit(team, id, pos)
			unit.set_formation(entry["pos"], pos)
		elif type == GameDB.TYPE_BUILDING:
			_spawn_building(team, id, pos)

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
	return building

func spawn_temporary_unit(team: int, id: String, position: Vector2) -> Node:
	return _spawn_unit(team, id, position, true)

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
		best.receive_heal(amount)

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

func _on_unit_died(actor: Node) -> void:
	if actor != null:
		if int(actor.get("team")) == TEAM_BLUE:
			red_kills += 1
		else:
			blue_kills += 1
		if "role" in actor:
			var role := str(actor.get("role"))
			if role in ["archer", "monk", "marksman"]:
				stats.mark_backline_died(int(actor.get("team")))
	_update_debug_label()

func _record_damage(team: int, amount: int) -> void:
	stats.record_damage(team, amount)

func _record_heal(team: int, amount: int) -> void:
	stats.record_heal(team, amount)

func _on_base_destroyed(losing_team: int) -> void:
	if battle_over:
		return
	var winner: int = TEAM_RED if losing_team == TEAM_BLUE else TEAM_BLUE
	_end_battle("%s摧毁核心获胜" % _team_name(winner))

func _on_battle_timeout() -> void:
	if battle_over:
		return
	var blue_base_ratio := _base_hp_ratio(blue_base)
	var red_base_ratio := _base_hp_ratio(red_base)
	var base_ratio_diff := blue_base_ratio - red_base_ratio
	if absf(base_ratio_diff) > 0.10:
		var better_base_team := TEAM_BLUE if base_ratio_diff > 0.0 else TEAM_RED
		_end_battle("限时结束，%s核心状态更好获胜" % _team_name(better_base_team))
		return
	var blue_base_damage := _base_damage_taken(red_base)
	var red_base_damage := _base_damage_taken(blue_base)
	var base_damage_diff := blue_base_damage - red_base_damage
	if absf(float(base_damage_diff)) > 1.0:
		var better_damage_team := TEAM_BLUE if base_damage_diff > 0 else TEAM_RED
		_end_battle("限时结束，%s推进伤害更高获胜" % _team_name(better_damage_team))
		return
	var blue_score := _timeout_power_score(TEAM_BLUE)
	var red_score := _timeout_power_score(TEAM_RED)
	if blue_score == red_score:
		_end_battle("限时结束，双方平局")
	elif blue_score > red_score:
		_end_battle("限时结束，蓝方存活战力更高获胜")
	else:
		_end_battle("限时结束，红方存活战力更高获胜")

func _base_hp_ratio(base: Node) -> float:
	if not is_instance_valid(base):
		return 0.0
	var max_base_hp := maxf(float(base.get("max_hp")), 1.0)
	return clampf(float(base.get("hp")) / max_base_hp, 0.0, 1.0)

func _base_damage_taken(base: Node) -> int:
	if not is_instance_valid(base):
		return 0
	return maxi(0, int(base.get("max_hp")) - int(base.get("hp")))

func _timeout_power_score(team: int) -> int:
	return _permanent_unit_count(team) * 25 + _alive_building_power(team)

func _alive_building_power(team: int) -> int:
	var container := blue_buildings if team == TEAM_BLUE else red_buildings
	var power := 0
	for building in container.get_children():
		if _is_alive(building):
			var id := str(building.get("id"))
			power += 8 if id.contains("house") else 35
	return power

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
	return "蓝方" if team == TEAM_BLUE else "红方"

func _end_battle(message: String) -> void:
	battle_over = true
	Engine.time_scale = 1.0
	if _speed_button:
		_speed_button.text = "速度 1x"
		_speed_button.disabled = true
	battle_timer.stop()
	var blue_won := message.contains("蓝方")
	battle_message = message
	battle_report = _make_battle_report(blue_won, message)
	result_panel.visible = true
	result_label.text = "%s\n%s\n本场得分 %d\n蓝方核心 %d / 红方核心 %d\n蓝方击破 %d / 红方击破 %d" % [
		"胜利" if blue_won else "失败",
		message,
		int(battle_report["score"]),
		int(battle_report["blue_base_hp"]),
		int(battle_report["red_base_hp"]),
		int(battle_report["blue_kills"]),
		int(battle_report["red_kills"])
	]
	debug_label.text = "%s  |  用时 %.1fs  |  得分 %d" % [message, elapsed, int(battle_report["score"])]
	if result_receiver.is_valid():
		result_receiver.call(blue_won, message, battle_report)

func _make_battle_report(blue_won: bool, message: String) -> Dictionary:
	var blue_base_hp := int(blue_base.get("hp")) if is_instance_valid(blue_base) else 0
	var red_base_hp := int(red_base.get("hp")) if is_instance_valid(red_base) else 0
	var blue_survivors := _permanent_unit_count(TEAM_BLUE)
	var blue_building_count := _alive_building_count(TEAM_BLUE)
	var remaining_time := maxf(0.0, battle_timer.wait_time - elapsed)
	var time_bonus := int(remaining_time * 4.0) if blue_won else 0
	var score := blue_kills * 60 + blue_survivors * 35 + blue_building_count * 45 + blue_base_hp * 2 + time_bonus
	if blue_won:
		score += 500
	else:
		if red_base_hp <= 120:
			score += 120
	return {
		"won": blue_won,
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
	}

func _update_debug_label() -> void:
	if battle_over:
		return
	debug_label.text = "剩余 %.0fs   蓝方: %d 单位 + %d 建筑  击破 %d   红方: %d 单位 + %d 建筑  击破 %d" % [
		battle_timer.time_left,
		_permanent_unit_count(TEAM_BLUE),
		_alive_building_count(TEAM_BLUE),
		blue_kills,
		_permanent_unit_count(TEAM_RED),
		_alive_building_count(TEAM_RED),
		red_kills,
	]

func _entry_to_world(team: int, entry: Dictionary) -> Vector2:
	return _field_pos_to_world(team, entry["pos"])

func _field_pos_to_world(team: int, field_pos: Vector2) -> Vector2:
	var zone := _spawn_zone_for(team)
	var x := zone.position.x + field_pos.x * zone.size.x
	if team == TEAM_RED:
		x = zone.end.x - field_pos.x * zone.size.x
	var y := zone.position.y + field_pos.y * zone.size.y
	return Vector2(x, y)

func _spawn_zone_for(team: int) -> Rect2:
	if team == TEAM_BLUE:
		return BLUE_DEPLOY_RECT
	return RED_DEPLOY_RECT

func _draw_battlefield() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(1280, 720)), Color(0.08, 0.15, 0.12))
	var terrain_map := _terrain_texture()
	if terrain_map:
		draw_texture_rect(terrain_map, Rect2(Vector2.ZERO, Vector2(1280, 720)), false)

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

func _draw_battle_hud() -> void:
	draw_rect(Rect2(Vector2(18, 14), Vector2(1244, 54)), Color(0.08, 0.13, 0.10, 0.90))
	draw_rect(Rect2(Vector2(18, 14), Vector2(1244, 54)), Color(0.28, 0.45, 0.34, 0.95), false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(34, 48), "剩余 %.0fs" % battle_timer.time_left, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.94, 0.98, 0.88))
	draw_string(ThemeDB.fallback_font, Vector2(232, 48), "蓝方  单位 %d  建筑 %d  击破 %d" % [_permanent_unit_count(TEAM_BLUE), _alive_building_count(TEAM_BLUE), blue_kills], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.70, 0.88, 1.0))
	draw_string(ThemeDB.fallback_font, Vector2(742, 48), "红方  单位 %d  建筑 %d  击破 %d" % [_permanent_unit_count(TEAM_RED), _alive_building_count(TEAM_RED), red_kills], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.72, 0.68))
	_draw_core_bar(Vector2(90, 78), "蓝方核心", _hp_ratio(blue_base), Color(0.28, 0.68, 1.0))
	_draw_core_bar(Vector2(990, 78), "红方核心", _hp_ratio(red_base), Color(1.0, 0.34, 0.30))
	if elapsed < 1.2 and not battle_over:
		draw_string(ThemeDB.fallback_font, Vector2(568, 360), "开战", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(1.0, 0.92, 0.52))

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
					unit.add_damage_bonus(int(data.get("buff_damage", 0)))
