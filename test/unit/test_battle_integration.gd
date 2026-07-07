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
	for i in 300:
		await get_tree().physics_frame
		if not is_instance_valid(blue_warrior):
			break
	assert_true(is_instance_valid(blue_warrior), "blue warrior survived")
	assert_true(
		blue_warrior.global_position.x > tower_x + 50.0,
		"warrior advanced past tower (x=%.1f tower_x=%.1f)" % [blue_warrior.global_position.x, tower_x]
	)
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
	for i in 150:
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

