extends GutTest
const BattleScene = preload("res://scenes/battle/battle_scene.tscn")
const FakeActor = preload("res://test/helpers/fake_actor.gd")
const Mechanics = preload("res://scripts/battle/mechanics.gd")

func _loadout() -> Array:
	return [
		{"id": "pawn_ii", "pos": Vector2(0.36, 0.38)},
		{"id": "warrior_ii", "pos": Vector2(0.36, 0.64)},
		{"id": "archer_ii", "pos": Vector2(0.18, 0.38)},
		{"id": "lancer_ii", "pos": Vector2(0.50, 0.50)},
		{"id": "monk_ii", "pos": Vector2(0.20, 0.64)},
		{"id": "shield_guard", "pos": Vector2(0.40, 0.50)},
		{"id": "sword_guard", "pos": Vector2(0.44, 0.30)},
		{"id": "marksman", "pos": Vector2(0.16, 0.50)},
		{"id": "heavy_cavalry", "pos": Vector2(0.55, 0.64)},
		{"id": "bishop", "pos": Vector2(0.18, 0.78)},
		{"id": "arrow_tower", "pos": Vector2(0.12, 0.20)},
		{"id": "great_monastery", "pos": Vector2(0.14, 0.50)},
	]

func test_battle_runs_with_all_mechanism_units() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(_loadout(), [
		{"id": "warrior", "pos": Vector2(0.36, 0.38)},
		{"id": "pawn", "pos": Vector2(0.36, 0.64)},
		{"id": "archer", "pos": Vector2(0.18, 0.38)},
	])
	add_child_autoqfree(bs)
	for i in 90:
		await get_tree().physics_frame
	assert_true(is_instance_valid(bs), "battle scene survived 90 physics frames with all mechanism units")
	bs._end_battle("限时结束，测试收尾")
	var report: Dictionary = bs.battle_report
	assert_true(report.has("blue_damage") and report.has("red_damage"), "report has damage fields")
	assert_true(report.has("blue_heal") and report.has("loss_cause"), "report has heal + loss_cause")
	assert_true(str(report.get("loss_cause", "")) != "", "loss_cause non-empty on blue loss")


func test_nav_grid_routes_around_building() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "tower", "pos": Vector2(0.5, 0.5)}],
		[{"id": "warrior", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var building = bs.blue_buildings.get_child(0)
	var bp: Vector2 = building.global_position
	# straight line from left of building to right passes through it -> must detour
	var from := Vector2(bp.x - 140.0, bp.y)
	var to := Vector2(bp.x + 140.0, bp.y)
	assert_true(bs.is_reachable(from, to), "path exists around building")
	var path: Array = bs.find_path(from, to)
	assert_false(path.is_empty(), "find_path returns waypoints")
	var straight := from.distance_to(to)
	var plen := 0.0
	var prev: Vector2 = from
	for wp in path:
		plen += prev.distance_to(wp)
		prev = wp
	assert_true(plen > straight + 1.0, "path detours around building (plen=%f straight=%f)" % [plen, straight])
	bs._end_battle("test")


func test_unit_paths_around_building_to_reach_target() -> void:
	# Blue warrior must path around an allied tower (ally obstacle, not a target)
	# to reach the red warrior. Without pathing it stalls against the tower.
	var bs := BattleScene.instantiate()
	bs.configure(
		[
			{"id": "tower", "pos": Vector2(0.5, 0.5)},
			{"id": "warrior", "pos": Vector2(0.2, 0.5)},
		],
		[{"id": "warrior", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	var building = bs.blue_buildings.get_child(0)
	var tower_x: float = building.global_position.x
	var blue_warrior = bs.blue_units.get_child(0)
	# Allow enough rendered frames for the deterministic detour on every machine.
	for i in 420:
		await get_tree().physics_frame
		if not is_instance_valid(blue_warrior):
			break
	assert_true(is_instance_valid(blue_warrior), "blue warrior survived")
	assert_true(
		blue_warrior.global_position.x > tower_x + 50.0,
		"warrior advanced past tower (x=%.1f tower_x=%.1f)" % [blue_warrior.global_position.x, tower_x]
	)
	bs._end_battle("test")


func test_ranged_attack_uses_flying_projectile_before_damage() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "archer", "pos": Vector2(0.95, 0.5)}],
		[{"id": "warrior", "pos": Vector2(0.95, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var archer = bs.blue_units.get_child(0)
	var warrior = bs.red_units.get_child(0)
	archer.global_position = Vector2(460, 360)
	warrior.global_position = Vector2(540, 360)
	var hp_before: int = warrior.hp
	bs.queue_projectile(archer, warrior, 7, {"style": "arrow"})
	assert_eq(warrior.hp, hp_before, "launch does not deal hitscan damage")
	assert_eq(bs._projectiles.size(), 1, "a visible projectile enters the deterministic queue")
	for _step in 30:
		bs._simulate_projectiles(1.0 / 30.0)
		bs._flush_damage_queue()
		if bs._projectiles.is_empty():
			break
	assert_true(bs._projectiles.is_empty(), "projectile reaches the target")
	assert_true(warrior.hp < hp_before, "damage is applied on impact")
	bs._end_battle("test")


func test_enemy_building_intercepts_projectile_before_unit() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "archer", "pos": Vector2(0.95, 0.5)}],
		[{"id": "house", "pos": Vector2(0.5, 0.5)}, {"id": "warrior", "pos": Vector2(0.95, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var archer = bs.blue_units.get_child(0)
	var house = bs.red_buildings.get_child(0)
	var warrior = bs.red_units.get_child(0)
	archer.global_position = Vector2(360, 360)
	house.global_position = Vector2(460, 360)
	warrior.global_position = Vector2(560, 360)
	var house_hp: int = house.hp
	var warrior_hp: int = warrior.hp
	bs.queue_projectile(archer, warrior, 7, {"style": "arrow"})
	for _step in 45:
		bs._simulate_projectiles(1.0 / 30.0)
		bs._flush_damage_queue()
		if bs._projectiles.is_empty():
			break
	assert_true(house.hp < house_hp, "blocking structure receives the projectile")
	assert_eq(warrior.hp, warrior_hp, "projectile does not pass through the building")
	bs._end_battle("test")


func test_slow_reduces_movement() -> void:
	# A slowed blue warrior advances less toward the red warrior than a normal one.
	var d_normal := await _measure_advance(false)
	var d_slowed := await _measure_advance(true)
	assert_true(
		d_slowed < d_normal * 0.8,
		"slowed unit advances less (slowed=%.1f normal=%.1f)" % [d_slowed, d_normal]
	)


func _measure_advance(slow: bool) -> float:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "warrior", "pos": Vector2(0.2, 0.5)}],
		[{"id": "warrior", "pos": Vector2(0.9, 0.5)}]
	)
	add_child(bs)
	await get_tree().physics_frame
	var w = bs.blue_units.get_child(0)
	var start_x: float = w.global_position.x
	if slow:
		Mechanics.apply_slow(w, 5.0, 0.4)  # 5s slow, 40% speed -- covers the 1s window
	for i in 60:
		await get_tree().physics_frame
	var advance: float = w.global_position.x - start_x
	bs.queue_free()
	await get_tree().physics_frame
	return advance


func test_arrow_tower_slows_target() -> void:
	# arrow_tower shoots the red warrior as it advances into range; the hit applies slow.
	# Red x is mirrored, so (0.99, 0.5) spawns near the blue side (close to the tower).
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "arrow_tower", "pos": Vector2(0.5, 0.5)}],
		[{"id": "warrior", "pos": Vector2(0.99, 0.5)}]
	)
	add_child_autoqfree(bs)
	var red_warrior = bs.red_units.get_child(0)
	for i in 600:
		await get_tree().physics_frame
		if not is_instance_valid(red_warrior):
			break
		if red_warrior.slow_factor() < 1.0:
			break
	assert_true(is_instance_valid(red_warrior), "red warrior alive")
	assert_true(red_warrior.slow_factor() < 1.0, "red warrior slowed by arrow_tower (factor=%.2f)" % red_warrior.slow_factor())
	bs._end_battle("test")


func test_elite_barracks_grants_spawn_shield() -> void:
	# elite_barracks spawned warrior gets a shield; regular barracks does not.
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "elite_barracks", "pos": Vector2(0.5, 0.5)}],
		[{"id": "house", "pos": Vector2(0.5, 0.5)}]  # passive enemy (no damage)
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var barracks = bs.blue_buildings.get_child(0)
	barracks.spawn_timer = 0.3  # spawn quickly instead of waiting 10s
	for i in 30:
		await get_tree().physics_frame
	var temp_units: Array = bs.blue_units.get_children().filter(func(u): return bool(u.get("is_temporary")))
	assert_false(temp_units.is_empty(), "elite_barracks spawned a temp unit")
	assert_true(int(temp_units[0].get("shield")) > 0, "spawned unit has shield (shield=%d)" % int(temp_units[0].get("shield")))
	bs._end_battle("test")


func test_regular_barracks_no_spawn_shield() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "barracks", "pos": Vector2(0.5, 0.5)}],
		[{"id": "house", "pos": Vector2(0.5, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var barracks = bs.blue_buildings.get_child(0)
	barracks.spawn_timer = 0.3
	for i in 30:
		await get_tree().physics_frame
	var temp_units: Array = bs.blue_units.get_children().filter(func(u): return bool(u.get("is_temporary")))
	assert_false(temp_units.is_empty(), "barracks spawned a temp unit")
	assert_eq(int(temp_units[0].get("shield")), 0, "regular barracks spawn has no shield")
	bs._end_battle("test")


func test_battle_is_deterministic() -> void:
	# Same loadout + same opponent run twice must yield identical results
	# (design要求: 同阵容同对手同部署 = 同结果). A*, path_distance, and
	# spawn_id-derived variation are all deterministic.
	var r1 := await _run_det_battle()
	var r2 := await _run_det_battle()
	assert_eq(int(r1.get("blue_kills", -1)), int(r2.get("blue_kills", -1)), "blue_kills deterministic")
	assert_eq(int(r1.get("red_kills", -1)), int(r2.get("red_kills", -1)), "red_kills deterministic")
	assert_eq(int(r1.get("blue_base_hp", -1)), int(r2.get("blue_base_hp", -1)), "blue_base_hp deterministic")
	assert_eq(int(r1.get("red_base_hp", -1)), int(r2.get("red_base_hp", -1)), "red_base_hp deterministic")
	assert_eq(str(r1.get("message", "")), str(r2.get("message", "")), "result message deterministic")


func _run_det_battle() -> Dictionary:
	var bs := BattleScene.instantiate()
	bs.configure(_loadout(), [
		{"id": "warrior", "pos": Vector2(0.36, 0.38)},
		{"id": "pawn", "pos": Vector2(0.36, 0.64)},
		{"id": "archer", "pos": Vector2(0.18, 0.38)},
	])
	add_child(bs)
	for i in 360:
		await get_tree().physics_frame
	bs._end_battle("determinism")
	var r: Dictionary = bs.battle_report
	bs.queue_free()
	await get_tree().physics_frame
	return r


func test_select_best_prefers_path_closer() -> void:
	# Tower blocks the straight line to A; B is clear. A is straight-closer,
	# B is path-closer. _select_best should pick B (path_distance tie-break).
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "tower", "pos": Vector2(0.5, 0.5)}],
		[{"id": "warrior", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var ref_pos := Vector2(245.0, 354.0)  # left of the tower
	var A := FakeActor.new()
	A.global_position = Vector2(480.0, 354.0)  # straight-closer, behind tower -> path detour
	A.spawn_id = 1
	var B := FakeActor.new()
	B.global_position = Vector2(480.0, 250.0)  # straight-farther, path clear
	B.spawn_id = 2
	var chosen = bs._select_best([A, B], ref_pos)
	assert_eq(chosen, B, "prefers path-closer candidate over straight-closer")
	bs._end_battle("test")


func test_navigation_rebuild_refreshes_path_for_same_target() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[
			{"id": "tower", "pos": Vector2(0.5, 0.5)},
			{"id": "warrior", "pos": Vector2(0.2, 0.5)},
		],
		[{"id": "warrior", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var actor = bs.blue_units.get_child(0)
	var target = bs.red_units.get_child(0)
	actor._retarget(target.get_instance_id())
	assert_false(actor._path.is_empty(), "initial target has a route")
	actor.on_navigation_changed()
	actor._retarget(target.get_instance_id())
	assert_false(actor._path.is_empty(), "same target is rerouted after navigation rebuild")
	bs._end_battle("test")


func test_path_waypoint_is_not_overridden_by_formation_lane_pull() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "archer", "pos": Vector2(0.2, 0.5)}],
		[{"id": "warrior", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var actor = bs.blue_units.get_child(0)
	actor.home_position = actor.global_position + Vector2(0.0, 140.0)
	actor._lane_offset = 20.0
	var route: Array[Vector2] = [actor.global_position + Vector2(120.0, 0.0)]
	actor._path = route
	var direction: Vector2 = actor._steered_direction(actor.global_position + Vector2(300.0, 120.0), 0.82)
	assert_gt(direction.x, 0.98, "active A* waypoint remains the dominant steering direction")
	assert_lt(absf(direction.y), 0.08, "formation pull does not drag a unit off its A* corridor")
	bs._end_battle("test")


func test_lancer_prioritizes_marksman_over_nearer_frontliner() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "lancer", "pos": Vector2(0.2, 0.5)}],
		[
			{"id": "warrior", "pos": Vector2(0.75, 0.5)},
			{"id": "marksman", "pos": Vector2(0.25, 0.7)},
		]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var lancer = bs.blue_units.get_child(0)
	var target = bs.find_target_for(lancer)
	assert_not_null(target)
	assert_eq(str(target.get("id")), "marksman", "lancer treats marksman as a backline priority")
	bs._end_battle("test")


func test_lancer_prioritizes_tower_over_nearer_frontliner() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "lancer", "pos": Vector2(0.2, 0.5)}],
		[
			{"id": "warrior", "pos": Vector2(0.75, 0.5)},
			{"id": "tower", "pos": Vector2(0.25, 0.72)},
		]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var lancer = bs.blue_units.get_child(0)
	var target = bs.find_target_for(lancer)
	assert_not_null(target)
	assert_eq(str(target.get("id")), "tower", "lancer treats ranged towers as a backline priority")
	bs._end_battle("test")


func test_friendly_units_receive_deterministic_separation_push() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[
			{"id": "warrior", "pos": Vector2(0.2, 0.5)},
			{"id": "warrior", "pos": Vector2(0.2, 0.5)},
		],
		[{"id": "warrior", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var first = bs.blue_units.get_child(0)
	var second = bs.blue_units.get_child(1)
	var first_push: Vector2 = bs.unit_separation_push(first)
	var second_push: Vector2 = bs.unit_separation_push(second)
	assert_gt(first_push.length(), 0.9, "first overlapping ally is pushed apart")
	assert_gt(second_push.length(), 0.9, "second overlapping ally is pushed apart")
	assert_lt(first_push.dot(second_push), -0.9, "exact overlaps resolve in opposite deterministic directions")
	bs._end_battle("test")


func test_overlapping_allies_separate_while_holding_ground() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[
			{"id": "warrior", "pos": Vector2(0.2, 0.5)},
			{"id": "warrior", "pos": Vector2(0.2, 0.5)},
		],
		[{"id": "warrior", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var first = bs.blue_units.get_child(0)
	var second = bs.blue_units.get_child(1)
	for _frame in 30:
		first._hold_ground(1.0 / 30.0)
		second._hold_ground(1.0 / 30.0)
	assert_gt(first.global_position.distance_to(second.global_position), 4.0, "idle/attacking allies spread instead of rendering as one sprite")
	bs._end_battle("test")


func test_leash_return_stops_at_anchor_boundary_not_anchor_center() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "warrior", "pos": Vector2(0.2, 0.5)}],
		[{"id": "warrior", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var actor = bs.blue_units.get_child(0)
	actor.engagement_anchor = actor.global_position
	actor._has_engagement_anchor = true
	actor._returning_to_anchor = true
	actor.global_position += Vector2(100.0, 0.0)
	assert_false(actor._process_leash(1.0 / 30.0), "unit is already back inside the 7wu leash boundary")
	assert_false(actor._returning_to_anchor, "unit does not visibly walk all the way back to the anchor center")
	bs._end_battle("test")


func test_enemy_frontliner_physically_blocks_lancer_backline_target() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "lancer", "pos": Vector2(0.2, 0.5)}],
		[
			{"id": "warrior", "pos": Vector2(0.75, 0.5)},
			{"id": "marksman", "pos": Vector2(0.25, 0.7)},
		]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var lancer = bs.blue_units.get_child(0)
	var warrior = bs.red_units.get_child(0)
	var marksman = bs.red_units.get_child(1)
	lancer.global_position = Vector2(400.0, 360.0)
	warrior.global_position = Vector2(408.0, 360.0)
	marksman.global_position = Vector2(520.0, 360.0)
	assert_eq(str(bs.find_target_for(lancer).get("id")), "warrior", "contact blocker overrides distant backline priority")
	var constrained: Vector2 = bs.constrain_to_walkable(lancer.global_position, Vector2(404.0, 360.0), lancer)
	assert_eq(constrained, lancer.global_position, "lancer cannot pass through the blocking enemy")
	bs._end_battle("test")


func test_melee_move_clips_to_contact_instead_of_rejecting_substep() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "warrior_ii", "pos": Vector2(0.2, 0.5)}],
		[{"id": "heavy_guard", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var actor = bs.blue_units.get_child(0)
	var enemy = bs.red_units.get_child(0)
	actor.global_position = Vector2(400.0, 360.0)
	enemy.global_position = Vector2(416.5, 360.0)
	assert_gt(actor.global_position.distance_to(enemy.global_position), 14.0, "actors remain outside the physical collision circle")
	actor._set_target_id(enemy.get_instance_id())
	# Production battle passes the 2x simulation pace into actor steps.
	actor._move_in_direction(Vector2.RIGHT, 2.0 / 30.0)
	assert_gt(actor.global_position.distance_to(enemy.global_position), 14.0, "clipped move preserves the physical contact circle")
	assert_lt(actor.global_position.x, enemy.global_position.x, "attacker stays on its side of the target")
	assert_lte(bs.combat_distance(actor, enemy), actor.attack_range, "clipped move reaches the original melee range")
	bs._end_battle("test")


func test_pinned_monk_holds_without_retargeting_enemy() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[
			{"id": "monk", "pos": Vector2(0.2, 0.5)},
			{"id": "warrior", "pos": Vector2(0.4, 0.5)},
		],
		[{"id": "warrior", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var monk = bs.blue_units.get_child(0)
	var ally = bs.blue_units.get_child(1)
	var enemy = bs.red_units.get_child(0)
	monk.global_position = Vector2(400.0, 360.0)
	ally.global_position = Vector2(520.0, 360.0)
	enemy.global_position = Vector2(414.0, 360.0)
	monk._set_target_id(ally.get_instance_id())
	monk._stuck_timer = 0.3
	monk._move_in_direction(Vector2.RIGHT, 1.0 / 30.0)
	assert_eq(monk._target_node(), ally, "pinned healer keeps its ally target")
	assert_eq(monk.global_position, Vector2(400.0, 360.0), "pinned healer does not pass through enemy contact")
	assert_eq(str(monk.get("_anim_state")), "idle", "pinned healer does not run in place")
	bs._end_battle("test")


func test_monk_heals_wounded_ally_in_range_before_chasing_lower_hp_ally() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[
			{"id": "monk", "pos": Vector2(0.2, 0.5)},
			{"id": "warrior", "pos": Vector2(0.3, 0.5)},
			{"id": "warrior", "pos": Vector2(0.5, 0.5)},
		],
		[{"id": "warrior", "pos": Vector2(0.9, 0.5)}]
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var monk = bs.blue_units.get_child(0)
	var near_ally = bs.blue_units.get_child(1)
	var far_ally = bs.blue_units.get_child(2)
	near_ally.global_position = monk.global_position + Vector2(monk.attack_range * 0.5, 0.0)
	far_ally.global_position = monk.global_position + Vector2(monk.attack_range * 2.0, 0.0)
	near_ally.hp = int(round(float(near_ally.max_hp) * 0.6))
	far_ally.hp = 1
	assert_eq(bs.find_heal_target(monk, monk.attack_range), near_ally, "in-range healing target wins over unreachable lowest HP")
	assert_eq(instance_from_id(bs.find_heal_follow_target_id(monk)), far_ally, "out-of-range lowest HP remains the follow target")
	bs._end_battle("test")


func test_archer_respects_static_obstacle_line_of_sight() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "archer", "pos": Vector2(0.2, 0.5)}],
		[{"id": "warrior", "pos": Vector2(0.2, 0.5)}],
		Callable(),
		{"theater_id": "riverlands"}
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var archer = bs.blue_units.get_child(0)
	var target = bs.red_units.get_child(0)
	archer.global_position = Vector2(540.0, 340.0)
	target.global_position = Vector2(740.0, 340.0)
	assert_false(bs.has_line_of_sight(archer.global_position, target.global_position))
	assert_gt(bs.combat_distance(archer, target), 10000.0, "archer cannot fire through river obstacles")
	bs._end_battle("test")


func test_close_melee_target_across_river_corner_keeps_astar_route() -> void:
	var bs := BattleScene.instantiate()
	bs.configure(
		[{"id": "warrior_ii", "pos": Vector2(0.2, 0.5)}],
		[{"id": "heavy_guard", "pos": Vector2(0.2, 0.5)}],
		Callable(),
		{"theater_id": "riverlands"}
	)
	add_child_autoqfree(bs)
	await get_tree().physics_frame
	var actor = bs.blue_units.get_child(0)
	var target = bs.red_units.get_child(0)
	# Both endpoints are walkable and within the 32 px close-pursuit radius, but
	# the segment cuts the lower river corner at (714, 518).
	actor.global_position = Vector2(705.0, 510.0)
	target.global_position = Vector2(720.0, 525.0)
	actor._set_target_id(target.get_instance_id())
	actor._path = bs.find_path(actor.global_position, target.global_position)
	assert_false(actor._path.is_empty(), "A* finds a route around the river corner")
	assert_false(bs.has_clear_movement_segment(actor.global_position, target.global_position), "close target is not directly reachable through water")
	var waypoint: Vector2 = actor._nav_goal(target.global_position)
	assert_false(actor._path.is_empty(), "close blocked target keeps its A* route")
	assert_ne(waypoint, target.global_position, "unit follows a waypoint instead of pushing into the river corner")
	bs._end_battle("test")
